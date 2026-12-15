extends VBoxContainer
## Ajustes > Información técnica: superposición de rendimiento, red y versiones. Sirve en la mesa y en el creador.
## `overlay` es el Label que main.gd cuelga de la capa alta; se muestra con el ajuste tecnica.overlay (o el botón de aquí).
## `tiempo_real` (opcional): el nodo TiempoReal para medir el canal; `mundo` (opcional): para chunks.
## Si existe scripts/comun/info_tecnica.gd (del creador), esta pieza solo añade la parte de red y versiones.

var overlay: InfoTecnica = InfoTecnica.new()   ## superposición común (comun/info_tecnica.gd); main la cuelga de la capa alta
var tiempo_real: Node = null
var mundo: Node = null
var _rend := Label.new()
var _red := Label.new()
var _ver := Label.new()
var _t := 0.0
var _luces := 0
var _t_luces := 99.0
var _lat_sb := -1.0
var _check: CheckBox


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	custom_minimum_size = Vector2(520, 260)
	_enlazar_overlay()
	_check = CheckBox.new()
	_check.text = "Mostrar la superposición (FPS, fotograma, memoria, dibujo, triángulos, chunks y luces)"
	_check.button_pressed = bool(Ajustes.valor("tecnica", "overlay", false))
	_check.focus_mode = Control.FOCUS_NONE
	_check.toggled.connect(func(v: bool) -> void: Ajustes.poner("tecnica", "overlay", v))
	add_child(_check)
	add_child(HSeparator.new())
	add_child(Estilo.etiqueta_versalitas("Rendimiento", 15))
	add_child(_rend)
	add_child(Estilo.etiqueta_versalitas("Red", 15))
	add_child(_red)
	var b := Button.new()
	b.text = "Medir latencia con Supabase y el canal"
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(medir)
	add_child(b)
	add_child(Estilo.etiqueta_versalitas("Versiones", 15))
	add_child(_ver)
	Ajustes.cambiado.connect(func(sec: String, _k: String) -> void:
		if sec == "tecnica":
			_aplicar())
	_aplicar()
	_texto_versiones()


## Conecta la superposición común con la red y el mundo (la llama main al crear el panel y también _ready).
func _enlazar_overlay() -> void:
	overlay.fuente_mundo = mundo
	overlay.fuente_red = func() -> Dictionary:
		if tiempo_real == null or not is_instance_valid(tiempo_real):
			return {"estado": "sin canal", "latencia_ms": 0, "mensajes_s": 0.0, "reconexiones": 0}
		return {"estado": "conectado" if tiempo_real.call("conectado") else "desconectado", "latencia_ms": maxf(float(tiempo_real.get("latencia_ms")), 0.0),
			"mensajes_s": float(tiempo_real.get("msg_por_s")), "reconexiones": int(tiempo_real.get("reconexiones"))}
	overlay.version_launcher = str(Ajustes.datos.get("version_launcher", Ajustes.datos.get("launcher_version", "")))


func _aplicar() -> void:
	var v := bool(Ajustes.valor("tecnica", "overlay", false))
	overlay.visible = v
	if _check != null and _check.button_pressed != v:
		_check.set_pressed_no_signal(v)


func medir() -> void:
	if tiempo_real != null and is_instance_valid(tiempo_real) and tiempo_real.has_method("medir_latencia"):
		tiempo_real.medir_latencia()
	if Sesion.demo or not Sesion.valida:
		_lat_sb = -1.0
		return
	var t0 := Time.get_ticks_usec()
	var r: Variant = await Sesion.leer("tab_perfiles?select=id&limit=1")
	if r != null:
		_lat_sb = float(Time.get_ticks_usec() - t0) / 1000.0


func _texto_versiones() -> void:
	var f := FileAccess.open("res://version.txt", FileAccess.READ)
	var juego := f.get_as_text().strip_edges() if f else "?"
	var paquete := "sin paquete"
	var rec := get_node_or_null("/root/Recursos")
	if rec and rec.has_method("disponible") and rec.call("disponible"):
		paquete = str(rec.call("version"))
	var lanz := str(Ajustes.datos.get("version_launcher", Ajustes.datos.get("launcher_version", "no informada")))
	_ver.text = "Juego %s\nPaquete de recursos: %s\nLauncher: %s\nGodot %s" % [juego, paquete, lanz, Engine.get_version_info().get("string", "")]


func _process(delta: float) -> void:
	_t += delta
	_t_luces += delta
	if _t < 0.5 or not (overlay.visible or is_visible_in_tree()):
		return
	_t = 0.0
	var fps := Engine.get_frames_per_second()
	var ms := (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	var mem := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var llamadas := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var tris := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var chunks := -1
	if mundo != null and is_instance_valid(mundo):
		var tn: Variant = mundo.get("_terreno")
		if tn != null and is_instance_valid(tn) and (tn as Object).has_method("stats"):
			var st: Variant = (tn as Object).call("stats")
			if typeof(st) == TYPE_DICTIONARY:
				for k in ["chunks", "chunks_cargados", "cargados", "visibles"]:
					if (st as Dictionary).has(k):
						chunks = int(st[k])
						break
	if _t_luces > 2.0:
		_t_luces = 0.0
		_luces = 0
		for n in get_tree().root.find_children("*", "Light3D", true, false):
			if (n as Light3D).is_visible_in_tree():
				_luces += 1
	var txt := "%d FPS   fotograma %.1f ms\nMemoria %.0f MB   dibujo %d llamadas   %s triángulos\nChunks %s   luces %d" % [
		fps, ms, mem, llamadas, _miles(tris), str(chunks) if chunks >= 0 else "-", _luces]
	_rend.text = txt
	var red := "Sin canal (modo demo o sin conexión)"
	if tiempo_real != null and is_instance_valid(tiempo_real) and tiempo_real.has_method("conectado"):
		var c: bool = tiempo_real.call("conectado")
		var lat: float = float(tiempo_real.get("latencia_ms"))
		red = "Estado: %s\nCanal: %s   Supabase: %s\nMensajes: %.1f por segundo   enviados %d   recibidos %d   reconexiones %d" % [
			"conectado" if c else "desconectado", ("%.0f ms" % lat) if lat >= 0.0 else "sin medir", ("%.0f ms" % _lat_sb) if _lat_sb >= 0.0 else "sin medir",
			float(tiempo_real.get("msg_por_s")), int(tiempo_real.get("enviados")), int(tiempo_real.get("recibidos")), int(tiempo_real.get("reconexiones"))]
	_red.text = red


func _miles(n: float) -> String:
	if n >= 1000000.0:
		return "%.1f M" % (n / 1000000.0)
	if n >= 1000.0:
		return "%.0f k" % (n / 1000.0)
	return str(int(n))
