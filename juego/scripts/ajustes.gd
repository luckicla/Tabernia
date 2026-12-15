extends Node
## Autoload Ajustes: lee el ajustes.json del launcher (--ajustes=<ruta>) y aplica gráficos y sonido.
## Otros scripts consultan Ajustes.calidad ("baja", "media", "alta").

var datos := {}
var calidad := "media"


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
	aplicar.call_deferred()


func aplicar() -> void:
	var g: Dictionary = datos.get("graficos", {})
	var s: Dictionary = datos.get("sonido", {})
	calidad = str(g.get("calidad", "media"))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(g.get("vsync", true)) else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(g.get("limite_fps", 60))
	if bool(g.get("pantalla_completa", false)):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		var r := str(g.get("resolucion", "auto"))
		if r.contains("x"):
			DisplayServer.window_set_size(Vector2i(int(r.get_slice("x", 0)), int(r.get_slice("x", 1))))
	get_tree().root.content_scale_factor = float(g.get("escala_ui", 100)) / 100.0
	get_viewport().msaa_3d = Viewport.MSAA_4X if calidad == "alta" else (Viewport.MSAA_2X if calidad == "media" else Viewport.MSAA_DISABLED)
	var general := float(s.get("general", 80)) / 100.0
	var sonido := get_node_or_null("/root/Sonido")
	if sonido:
		sonido.volumen = general * float(s.get("efectos", 80)) / 100.0
		sonido.volumen_musica = general * float(s.get("musica", 60)) / 100.0 * 0.6
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(general, 0.001)))
