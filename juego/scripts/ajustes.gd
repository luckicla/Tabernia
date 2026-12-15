extends Node
## Autoload Ajustes: lee el ajustes.json del launcher (--ajustes=<ruta>) y aplica gráficos y sonido.
## Otros scripts consultan Ajustes.calidad ("baja", "media", "alta").

## Ajustes del juego guardados por el jugador (user://ajustes_juego.json). Mandan sobre los del launcher (--ajustes), que son el valor inicial.
const ARCHIVO := "user://ajustes_juego.json"
signal cambiado(seccion: String, clave: String)

var datos := {}
var propios := {}
var calidad := "media"
var muy_baja := false   ## preajuste para PCs muy modestos; Ajustes.calidad vale "baja" en ese caso
var escala_3d := 1.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	args.append_array(OS.get_cmdline_args())
	for a in args:
		if a.begins_with("--ajustes="):
			var f := FileAccess.open(a.substr(10), FileAccess.READ)
			if f:
				var j = JSON.parse_string(f.get_as_text())
				if typeof(j) == TYPE_DICTIONARY:
					datos = j
	_leer_propios()
	aplicar.call_deferred()


func _leer_propios() -> void:
	var f := FileAccess.open(ARCHIVO, FileAccess.READ)
	if f == null:
		return
	var j = JSON.parse_string(f.get_as_text())
	if typeof(j) == TYPE_DICTIONARY:
		propios = j


## Valor de una sección: primero lo del jugador, luego lo del launcher, luego el defecto.
func valor(seccion: String, clave: String, defecto: Variant = null) -> Variant:
	var p = propios.get(seccion)
	if typeof(p) == TYPE_DICTIONARY and (p as Dictionary).has(clave):
		return p[clave]
	var d = datos.get(seccion)
	if typeof(d) == TYPE_DICTIONARY and (d as Dictionary).has(clave):
		return d[clave]
	return defecto


## Cambia un ajuste, lo guarda y lo aplica al momento.
func poner(seccion: String, clave: String, v: Variant, guardar_ya := true) -> void:
	if typeof(propios.get(seccion)) != TYPE_DICTIONARY:
		propios[seccion] = {}
	propios[seccion][clave] = v
	if seccion == "cursor":
		_aplicar_cursor()
	aplicar()
	cambiado.emit(seccion, clave)
	if guardar_ya:
		guardar()


## Criaturas en la mesa: true = modelos 3D animados, false = imagen en 2D. 3D por defecto; "Muy baja" arranca en 2D.
func criaturas_3d() -> bool:
	return str(valor("mesa", "criaturas", "2d" if muy_baja else "3d")) != "2d"


func guardar() -> void:
	var f := FileAccess.open(ARCHIVO, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(propios, "\t"))


func _aplicar_cursor() -> void:
	var cu := get_node_or_null("/root/Cursor")
	if cu:
		cu.aplicar(str(valor("cursor", "esquema", "laton")), str(valor("cursor", "especial", "")), int(valor("cursor", "tamano", 32)))


## Primer arranque: elige el preajuste segun RAM y GPU (solo si el usuario no ha elegido calidad).
func _autodetectar() -> void:
	if propios.has("graficos") and propios["graficos"].has("calidad"):
		return
	if propios.get("_auto", false):
		return
	var ram_mb := int(OS.get_memory_info().get("physical", 0)) / 1048576
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	var integrada := gpu.contains("intel") or gpu.contains("uhd") or gpu.contains("llvmpipe") or gpu.contains("mesa") or gpu == ""
	var c := "alta"
	if (ram_mb > 0 and ram_mb <= 6144) or (integrada and ram_mb <= 8192):
		c = "muy_baja"
	elif integrada or (ram_mb > 0 and ram_mb <= 12288):
		c = "baja"
	elif ram_mb <= 16384 and ram_mb > 0:
		c = "media"
	propios["_auto"] = true
	if not propios.has("graficos"):
		propios["graficos"] = {}
	propios["graficos"]["calidad"] = c
	if c == "muy_baja":
		if not propios.has("mesa"):
			propios["mesa"] = {}
		if not propios["mesa"].has("criaturas"):
			propios["mesa"]["criaturas"] = "2d"
	print("[Ajustes] equipo detectado: %d MB, %s -> calidad %s" % [ram_mb, gpu, c])
	guardar()


func aplicar() -> void:
	var s: Dictionary = datos.get("sonido", {}) if typeof(datos.get("sonido")) == TYPE_DICTIONARY else {}
	_autodetectar()
	calidad = str(valor("graficos", "calidad", "media"))
	muy_baja = calidad == "muy_baja"
	if muy_baja:
		calidad = "baja"
	escala_3d = clampf(float(valor("graficos", "escala_3d", 70 if muy_baja else 100)) / 100.0, 0.4, 1.0)
	get_viewport().scaling_3d_scale = escala_3d
	# Calidad baja: las mallas pasan a su LOD más grosero antes (mesh_lod_threshold sube) y en "Muy baja" los modelos y materiales del
	# paquete se cargan a 512 (Recursos.calidad_alta se fija ANTES de que nadie cargue modelos; --recursos-calidad=alta lo fuerza).
	get_viewport().mesh_lod_threshold = 4.0 if muy_baja else (2.0 if calidad == "baja" else 1.0)
	var rec := get_node_or_null("/root/Recursos")
	if rec != null and not OS.get_cmdline_args().has("--recursos-calidad=alta") and not OS.get_cmdline_user_args().has("--recursos-calidad=alta"):
		rec.set("calidad_alta", not muy_baja)
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(valor("graficos", "vsync", true)) else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(valor("graficos", "limite_fps", 60))
	if bool(valor("graficos", "pantalla_completa", false)):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var r := str(valor("graficos", "resolucion", "auto"))
		if r.contains("x") and not propios.has("graficos"):
			DisplayServer.window_set_size(Vector2i(int(r.get_slice("x", 0)), int(r.get_slice("x", 1))))
	get_tree().root.content_scale_factor = float(valor("interfaz", "escala", valor("graficos", "escala_ui", 100))) / 100.0
	get_viewport().msaa_3d = Viewport.MSAA_4X if calidad == "alta" else (Viewport.MSAA_2X if calidad == "media" else Viewport.MSAA_DISABLED)
	var general := float(valor("sonido", "general", s.get("general", 80))) / 100.0
	var sonido := get_node_or_null("/root/Sonido")
	if sonido:
		sonido.volumen = general * float(valor("sonido", "efectos", s.get("efectos", 80))) / 100.0
		sonido.volumen_musica = general * float(valor("sonido", "musica", s.get("musica", 60))) / 100.0 * 0.6
		sonido.aplicar_volumen_musica()
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(general, 0.001)))
	var vp := get_viewport()
	var sombras := bool(valor("graficos", "sombras", calidad != "baja")) and not muy_baja
	RenderingServer.directional_shadow_atlas_set_size(4096 if calidad == "alta" else 2048, true)
	vp.set_meta("sombras", sombras)
	var est := get_node_or_null("/root/Estilo")
	if est and est.has_method("aplicar_texto"):
		est.aplicar_texto(str(valor("interfaz", "fuente", "alegreya")), int(valor("interfaz", "tam_texto", 16)))
