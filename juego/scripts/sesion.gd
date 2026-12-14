extends Node
## Datos de la sesión que pasa el launcher (cuenta, campaña) y peticiones a Supabase.

var valida := false
var demo := false
var url := ""
var clave := ""
var token := ""
var refresco := ""
var expira := 0
var usuario := {}
var campana := {}


func _ready() -> void:
	var ruta := ""
	var args := OS.get_cmdline_user_args()
	args.append_array(OS.get_cmdline_args())
	if args.has("--demo"):
		# Mesa de prueba sin servidor (para probar el juego sin el launcher).
		demo = true
		valida = true
		usuario = {"id": "yo", "nombre": "Master"}
		campana = {"id": "demo", "nombre": "Mesa de prueba", "rol": "jugador" if args.has("--jugador") else "master"}
		return
	for a in args:
		if a.begins_with("--sesion="):
			ruta = a.substr(9)
	if ruta == "" or not FileAccess.file_exists(ruta):
		return
	var texto := FileAccess.get_file_as_string(ruta)
	var d = JSON.parse_string(texto)
	if typeof(d) != TYPE_DICTIONARY:
		return
	url = str(d.get("url", "")).trim_suffix("/")
	clave = str(d.get("clave", ""))
	token = str(d.get("access_token", ""))
	refresco = str(d.get("refresh_token", ""))
	expira = int(d.get("expira", 0))
	usuario = d.get("usuario", {})
	campana = d.get("campana", {})
	valida = url != "" and clave != "" and token != "" and usuario.has("id") and campana.has("id")
	if valida:
		var t := Timer.new()
		t.wait_time = 60.0
		t.autostart = true
		t.timeout.connect(_mirar_token)
		add_child(t)


func es_master() -> bool:
	return str(campana.get("rol", "")) == "master"


func _cabeceras() -> PackedStringArray:
	return PackedStringArray([
		"apikey: " + clave,
		"Authorization: Bearer " + token,
		"Content-Type: application/json",
		"Accept: application/json",
	])


## Petición a la API de Supabase. Devuelve el JSON, o null si falla.
func api(metodo: int, ruta: String, cuerpo = null) -> Variant:
	if demo:
		return await _demo(ruta)
	var h := HTTPRequest.new()
	h.timeout = 20.0
	add_child(h)
	var datos := "" if cuerpo == null else JSON.stringify(cuerpo)
	var err := h.request(url + ruta, _cabeceras(), metodo, datos)
	if err != OK:
		h.queue_free()
		return null
	var res: Array = await h.request_completed
	h.queue_free()
	var codigo: int = res[1]
	var texto: String = (res[3] as PackedByteArray).get_string_from_utf8()
	if codigo < 200 or codigo >= 300:
		push_warning("Supabase %d en %s: %s" % [codigo, ruta, texto.left(300)])
		return null
	if texto.strip_edges() == "":
		return {}
	return JSON.parse_string(texto)


func leer(ruta: String) -> Variant:
	return await api(HTTPClient.METHOD_GET, "/rest/v1/" + ruta)


func rpc_sb(nombre: String, args: Dictionary) -> Variant:
	return await api(HTTPClient.METHOD_POST, "/rest/v1/rpc/" + nombre, args)


## Descarga una imagen (por ejemplo, el avatar de Discord) y la devuelve como textura.
func imagen(direccion: String) -> Texture2D:
	if direccion == "":
		return null
	var h := HTTPRequest.new()
	h.timeout = 15.0
	add_child(h)
	if h.request(direccion) != OK:
		h.queue_free()
		return null
	var res: Array = await h.request_completed
	h.queue_free()
	if res[1] != 200:
		return null
	var bytes: PackedByteArray = res[3]
	var img := Image.new()
	var ok := img.load_png_from_buffer(bytes)
	if ok != OK:
		ok = img.load_webp_from_buffer(bytes)
	if ok != OK:
		ok = img.load_jpg_from_buffer(bytes)
	if ok != OK:
		return null
	return ImageTexture.create_from_image(img)


func _mirar_token() -> void:
	# Renueva la sesión cinco minutos antes de que caduque.
	if expira == 0 or Time.get_unix_time_from_system() < expira - 300:
		return
	var h := HTTPRequest.new()
	add_child(h)
	var cab := PackedStringArray(["apikey: " + clave, "Content-Type: application/json"])
	h.request(url + "/auth/v1/token?grant_type=refresh_token", cab, HTTPClient.METHOD_POST, JSON.stringify({"refresh_token": refresco}))
	var res: Array = await h.request_completed
	h.queue_free()
	if res[1] != 200:
		return
	var d = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	if typeof(d) == TYPE_DICTIONARY and d.has("access_token"):
		token = d["access_token"]
		refresco = d.get("refresh_token", refresco)
		expira = int(d.get("expires_at", Time.get_unix_time_from_system() + 3600))


func _demo(ruta: String) -> Variant:
	await get_tree().process_frame
	if ruta.contains("tab_escenas"):
		return [{"id": "", "nombre": "Prueba", "datos": {"v": 2, "ancho": 24, "alto": 16, "fichas": {
			"e1": {"x": 12, "y": 6, "tipo": "enemigo", "nombre": "Trasgo", "color": "#7a1f22", "pg": 7, "pg_max": 7, "ca": 15, "estados": [], "oculto": false, "mult_dano": 1.0, "tam": 1},
			"e2": {"x": 14, "y": 7, "tipo": "enemigo", "nombre": "Ogro", "color": "#7a1f22", "pg": 59, "pg_max": 59, "ca": 11, "estados": ["derribado"], "oculto": true, "mult_dano": 1.0, "tam": 2}}}}]
	if ruta.contains("tab_miembros"):
		return [{"usuario": "yo", "rol": "master"}, {"usuario": "j1", "rol": "jugador"}, {"usuario": "j2", "rol": "jugador"}, {"usuario": "j3", "rol": "jugador"}]
	if ruta.contains("tab_perfiles"):
		return [{"id": "j1", "nombre": "Lira", "avatar_url": ""}, {"id": "j2", "nombre": "Brom", "avatar_url": ""}, {"id": "j3", "nombre": "Sael", "avatar_url": ""}]
	return null
