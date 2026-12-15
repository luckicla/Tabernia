extends Node
const Nube := preload("res://scripts/nube.gd")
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
		usuario = {"id": "j1", "nombre": "Lira"} if args.has("--jugador") else {"id": "yo", "nombre": "Master"}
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
		return await _demo(ruta, cuerpo, metodo)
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
	if not direccion.begins_with("http"):
		# "sb://" (Storage), "file://", "res://" o ruta local
		return await Nube.textura(direccion)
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


# ------------------------------------------------------------------ demo (sin servidor)
const Prep := preload("res://scripts/preparacion.gd")
var _demo_escenas: Array = []   # [{id, nombre, datos, activa, preparada, orden}]


func _demo_fichas() -> Dictionary:
	return {
		"e1": {"x": 12, "y": 6, "tipo": "enemigo", "nombre": "Trasgo guerrero", "color": "#7a1f22", "pg": 7, "pg_max": 10, "ca": 15, "estados": [], "oculto": false,
			"mult_dano": 1.0, "tam": 1, "bestiario": "goblin-warrior", "revelado": ["ca"]},
		"e2": {"x": 14, "y": 7, "tipo": "enemigo", "nombre": "Ogro", "color": "#7a1f22", "pg": 59, "pg_max": 68, "ca": 11, "estados": ["derribado"], "oculto": false,
			"mult_dano": 1.0, "tam": 2, "bestiario": "ogre"},
		"e3": {"x": 9, "y": 10, "tipo": "pnj", "nombre": "Tabernero", "color": "#8fb6e0", "pg": 9, "pg_max": 9, "ca": 10, "estados": [], "oculto": false, "mult_dano": 1.0, "tam": 1}}


func _demo_iniciar() -> void:
	if not _demo_escenas.is_empty():
		return
	var d1 := Prep.escena_vacia(24, 16)
	d1["fichas"] = _demo_fichas()
	d1["preparado"]["notas"] = "Los bandidos entran cuando suene la campana."
	var enc := Prep.crear_encuentro(d1, "Emboscada de bandidos")
	for i in 3:
		Prep.anadir_ficha(d1, enc, {"nombre": "Trasgo %d" % (i + 1), "pg": 10, "pg_max": 10, "ca": 15, "x": 18 + i, "y": 4, "bestiario": "goblin-warrior"})
	Prep.anadir_ficha(d1, enc, {"nombre": "Ogro bruto", "pg": 68, "pg_max": 68, "ca": 11, "tam": 2, "x": 19, "y": 9, "bestiario": "ogre"})
	Prep.anadir_imagen(d1, "Mapa de la región", "res://arte/fondo_taberna.webp")
	Prep.anadir_texto(d1, "Entrada de los bandidos", "La puerta trasera estalla en astillas. Cuatro figuras entran con las espadas en alto.")
	Prep.anadir_tirada(d1, "Percepción del guardia", "1d20+3")
	d1["enlaces"] = [{"id": "en_demo1", "nombre": "Puerta al camino", "casillas": [[22, 8], [22, 9]], "escena_destino": "esc2", "aviso": "Salen de la taberna."}]
	var d2 := Prep.escena_vacia(32, 20)
	d2["fichas"] = {}
	d2["enlaces"] = [{"id": "en_demo2", "nombre": "Vuelta a la taberna", "casillas": [[1, 10]], "escena_destino": "esc1", "aviso": ""}]
	_demo_escenas = [
		{"id": "esc1", "nombre": "Taberna del Cuervo", "datos": d1, "activa": true, "preparada": false, "orden": 1},
		{"id": "esc2", "nombre": "Camino del bosque", "datos": d2, "activa": false, "preparada": true, "orden": 2},
	]


func _demo_escena(id: String) -> Dictionary:
	for e in _demo_escenas:
		if str(e["id"]) == id:
			return e
	return {}


func _demo_fila(e: Dictionary, con_datos: bool, para_jugador: bool = false) -> Dictionary:
	var r := {"id": e["id"], "nombre": e["nombre"], "orden": e["orden"], "activa": e["activa"], "preparada": e["preparada"]}
	if con_datos:
		var d: Dictionary = (e["datos"] as Dictionary).duplicate(true)
		r["datos"] = Prep.datos_para_jugadores(d) if para_jugador else d
	return r


func _demo(ruta: String, cuerpo = null, metodo: int = 0) -> Variant:
	await get_tree().process_frame
	_demo_iniciar()
	var para_jugador := not es_master()
	if ruta.contains("/rpc/"):
		var fn := ruta.get_slice("/rpc/", 1)
		var a: Dictionary = cuerpo if typeof(cuerpo) == TYPE_DICTIONARY else {}
		match fn:
			"tab_escena_activa":
				for e in _demo_escenas:
					if bool(e["activa"]):
						return [_demo_fila(e, true, para_jugador)]
			"tab_activar_escena":
				for e in _demo_escenas:
					e["activa"] = str(e["id"]) == str(a.get("p_escena", ""))
					e["preparada"] = not e["activa"]
				return {}
			"tab_crear_escena":
				var id := "esc%d" % (_demo_escenas.size() + 1)
				var datos_n = a.get("p_datos")
				var e := {"id": id, "nombre": str(a.get("p_nombre", "Escena nueva")), "datos": datos_n if typeof(datos_n) == TYPE_DICTIONARY else Prep.escena_vacia(),
					"activa": false, "preparada": true, "orden": _demo_escenas.size() + 1}
				_demo_escenas.append(e)
				return _demo_fila(e, false)
			"tab_borrar_escena":
				var e2 := _demo_escena(str(a.get("p_escena", "")))
				if not e2.is_empty() and not bool(e2["activa"]):
					_demo_escenas.erase(e2)
				return {}
			"tab_ordenar_escenas":
				var ids: Array = a.get("p_ids", [])
				for e3 in _demo_escenas:
					var k := ids.find(e3["id"])
					e3["orden"] = k + 1 if k >= 0 else ids.size() + int(e3["orden"])
				return {}
			"tab_guardar_escena":
				var e4 := _demo_escena(str(a.get("p_escena", "")))
				if not e4.is_empty() and typeof(a.get("p_datos")) == TYPE_DICTIONARY:
					e4["datos"] = (a["p_datos"] as Dictionary).duplicate(true)
				return {}
			"tab_mover_ficha":
				return {}
		return {}
	if ruta.contains("tab_escenas"):
		if metodo == HTTPClient.METHOD_PATCH:
			var rid := RegEx.create_from_string("[?&]id=eq\\.([^&]+)").search(ruta)
			if rid and typeof(cuerpo) == TYPE_DICTIONARY:
				var e5 := _demo_escena(rid.get_string(1))
				if not e5.is_empty() and (cuerpo as Dictionary).has("nombre"):
					e5["nombre"] = cuerpo["nombre"]
			return {}
		if ruta.contains("activa=eq.true"):
			for e in _demo_escenas:
				if bool(e["activa"]):
					return [_demo_fila(e, true)]
		var m := RegEx.create_from_string("[?&]id=eq\\.([^&]+)").search(ruta)
		if m:
			var e6 := _demo_escena(m.get_string(1))
			return [_demo_fila(e6, true)] if not e6.is_empty() else []
		var lista: Array = []
		for e in _demo_escenas:
			lista.append(_demo_fila(e, false))
		lista.sort_custom(func(x, y): return int(x["orden"]) < int(y["orden"]))
		return lista
	if ruta.contains("tab_criaturas"):
		return []
	if ruta.contains("tab_miembros"):
		return [{"usuario": "yo", "rol": "master"}, {"usuario": "j1", "rol": "jugador"}, {"usuario": "j2", "rol": "jugador"}, {"usuario": "j3", "rol": "jugador"}]
	if ruta.contains("tab_perfiles"):
		return [{"id": "j1", "nombre": "Lira", "avatar_url": ""}, {"id": "j2", "nombre": "Brom", "avatar_url": ""}, {"id": "j3", "nombre": "Sael", "avatar_url": ""}]
	return null
