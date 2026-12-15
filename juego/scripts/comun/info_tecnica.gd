class_name InfoTecnica
extends PanelContainer
## Superposición técnica común (creador y partida): FPS, tiempo de fotograma, memoria, llamadas de dibujo, triángulos,
## chunks cargados, luces activas, red (latencia, mensajes por segundo, reconexiones, estado) y versiones.
## Uso: var it := InfoTecnica.new(); capa.add_child(it); it.fuente_mundo = nodo_mundo (o it.fuente_chunks = Callable -> int)
##      it.fuente_red = Callable -> {"latencia_ms", "mensajes_s", "reconexiones", "estado"}; it.alternar()
## Los dos agentes (partida y creador) usan este mismo archivo. Los Ajustes pueden poner `it.visible` y `it.red_visible`.

var fuente_mundo: Node = null
var fuente_chunks: Callable = Callable()
var fuente_red: Callable = Callable()
var red_visible: bool = true
var version_launcher: String = ""
var _etq: Label
var _t: float = 0.0
var _luces_cache: int = 0
var _t_luces: float = 0.0
var _ft: PackedFloat32Array = PackedFloat32Array()


func _init() -> void:
	name = "InfoTecnica"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -250
	offset_top = 6
	offset_right = -6
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.07, 0.04, 0.82)
	sb.border_color = Color("8c6d3c")
	sb.set_border_width_all(1)
	sb.set_content_margin_all(6)
	add_theme_stylebox_override("panel", sb)
	_etq = Label.new()
	_etq.add_theme_font_size_override("font_size", 13)
	_etq.add_theme_color_override("font_color", Color("e0c48a"))
	_etq.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_etq)


func alternar() -> void:
	visible = not visible
	if visible:
		_actualizar()


func _contar_luces(n: Node) -> int:
	var c := 0
	if (n is OmniLight3D or n is SpotLight3D or n is DirectionalLight3D) and (n as Light3D).is_visible_in_tree():
		c += 1
	for h in n.get_children():
		c += _contar_luces(h)
	return c


func texto() -> String:
	var fps := Engine.get_frames_per_second()
	var ms := 1000.0 / maxf(fps, 1.0)
	var mem := OS.get_static_memory_usage() / 1048576.0
	var vram := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	var llamadas := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var tris := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var s := "FPS %d   fotograma %.1f ms\n" % [fps, ms]
	s += "Memoria %.0f MB   vídeo %.0f MB\n" % [mem, vram]
	s += "Llamadas de dibujo %d\nTriángulos %s\n" % [llamadas, _miles(tris)]
	var chunks := -1
	if fuente_chunks.is_valid():
		chunks = int(fuente_chunks.call())
	elif fuente_mundo != null:
		chunks = _chunks_de(fuente_mundo)
	if chunks >= 0:
		s += "Chunks cargados %d\n" % chunks
	s += "Luces activas %d\n" % _luces_cache
	if red_visible and fuente_red.is_valid():
		var r: Dictionary = fuente_red.call()
		s += "Red: %s   %d ms   %.1f msg/s   reconexiones %d\n" % [str(r.get("estado", "-")), int(r.get("latencia_ms", 0)), float(r.get("mensajes_s", 0.0)), int(r.get("reconexiones", 0))]
	var ver := str(ProjectSettings.get_setting("application/config/version", "")) 
	var rec := get_node_or_null("/root/Recursos")
	var paq := str(rec.call("version")) if rec != null and rec.has_method("version") else ""
	s += "Juego %s   paquete %s   launcher %s" % [ver if ver != "" else "-", paq if paq != "" else "-", version_launcher if version_launcher != "" else "-"]
	return s


func _chunks_de(mundo: Node) -> int:
	var t: Variant = mundo.get("_terreno")
	if t is Object and (t as Object).has_method("stats"):
		var st: Dictionary = (t as Object).call("stats")
		for k: String in ["chunks", "chunks_cargados", "cargados"]:
			if st.has(k):
				return int(st[k])
	return -1


func _miles(n: int) -> String:
	var s := str(n)
	var r := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			r += "."
		r += s[i]
	return r


func _actualizar() -> void:
	_etq.text = texto()


func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	_t_luces += dt
	if _t_luces > 1.0:
		_t_luces = 0.0
		_luces_cache = _contar_luces(get_tree().root)
	if _t > 0.4:
		_t = 0.0
		_actualizar()
