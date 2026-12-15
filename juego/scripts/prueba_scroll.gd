extends Node
## Prueba de la rueda del ratón: sobre cualquier interfaz NO debe moverse la cámara; sobre el mapa libre SÍ debe hacer zoom.
## Uso: godot --path juego res://escenas/prueba_scroll.tscn -- --demo [--creador] [--jugador]   (da 0 fallos o sale con código 1)
var _main: Node
var _fallos := 0
var _creador := false


func _ready() -> void:
	_creador = OS.get_cmdline_user_args().has("--creador")
	_main = load("res://escenas/main.tscn").instantiate()
	add_child(_main)
	_secuencia.call_deferred()


func _ok(c: bool, m: String) -> void:
	if not c:
		_fallos += 1
	print(("OK   " if c else "FALLO ") + m)


func _f(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame


## Estado de la cámara que no debe cambiar.
func _estado() -> Array:
	if _creador:
		var e = _main.editor
		return [e._zoom2d, e._dist, e._objetivo, e._yaw, e._pitch]
	var c = _main.mesa.camara
	return [c.zoom, c.dist_tercera, c.objetivo]


func _rueda(pos: Vector2, arriba: bool, shift := false) -> void:
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	Input.parse_input_event(m)
	await _f(2)
	for pres in [true, false]:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_WHEEL_UP if arriba else MOUSE_BUTTON_WHEEL_DOWN
		b.pressed = pres
		b.position = pos
		b.global_position = pos
		b.shift_pressed = shift
		Input.parse_input_event(b)
		await _f(1)
	await _f(2)


func _centro(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _visibles(raiz: Node, filtro: Callable, r: Array) -> void:
	for h in raiz.get_children():
		if h is CanvasItem and not (h as CanvasItem).is_visible_in_tree():
			continue
		if h is Control and filtro.call(h):
			r.append(h)
		_visibles(h, filtro, r)


func _buscar(filtro: Callable) -> Array:
	var r: Array = []
	_visibles(_main, filtro, r)
	return r


func _probar(nombre: String, c: Control, centro := Vector2.INF) -> void:
	if c == null:
		_ok(false, nombre + ": no existe o no es visible")
		return
	var pos: Vector2 = centro if centro != Vector2.INF else _centro(c)
	var antes := _estado()
	for arriba in [true, false]:
		for shift in [false, true]:
			await _rueda(pos, arriba, shift)
	var hov := get_viewport().gui_get_hovered_control()
	_ok(_estado() == antes, "%s: la rueda no mueve la cámara (encima: %s)%s" % [nombre, hov.get_class() if hov else "nada", "" if _estado() == antes else "  antes=%s despues=%s" % [antes, _estado()]])


func _listo() -> bool:
	if _creador:
		return _main.get("editor") != null
	return _main.get("mesa") != null and _main.mesa.get("camara") != null


func _secuencia() -> void:
	await _f(60)
	var espera := 0
	while not _listo() and espera < 600:     # la escena puede tardar en montarse (carga, mundo, editor)
		await _f(1)
		espera += 1
	await _f(10)
	var tam: Vector2 = get_viewport().get_visible_rect().size
	# El rectángulo de la ventana principal manda: se prueba a 1280x720.
	# 1) barra de ventanas
	var barras := _buscar(func(n: Control) -> bool: return n.name == "BarraVentanas")
	for b in barras:
		await _probar("barra de ventanas", b)
		# sobre un botón concreto, y sobre su hueco entre botones
		var botones: Array = b.find_children("*", "Button", true, false)
		if botones.size() > 1:
			await _probar("botón de la barra de ventanas", botones[1])
	# 2) listas
	var listas := _buscar(func(n: Control) -> bool: return n is ItemList and n.size.x > 20 and n.size.y > 20)
	for i in mini(listas.size(), 3):
		await _probar("lista " + str(listas[i].get_path()), listas[i])
	# 3) tira de escenas
	var tira := _buscar(func(n: Control) -> bool: return n.get_script() != null and str(n.get_script().resource_path).ends_with("pestanas_mapas.gd"))
	for t in tira:
		await _probar("tira de escenas", t)
	if tira.is_empty():
		print("AVISO sin tira de escenas en este modo")
	# 4) ventanas, y sus partes (scroll, pestañas, listas)
	var vents := _buscar(func(n: Control) -> bool: return n is Ventana)
	for v in vents:
		await _probar("ventana " + str((v as Ventana).id), v)
		for sc in v.find_children("*", "ScrollContainer", true, false):
			if (sc as Control).is_visible_in_tree():
				await _probar("scroll dentro de " + str((v as Ventana).id), sc)
	# 5) cualquier otro control que recoja el ratón: barras de la partida, paneles
	var otros := _buscar(func(n: Control) -> bool:
		return n.mouse_filter != Control.MOUSE_FILTER_IGNORE and n.size.x > 30 and n.size.y > 12 and not (n is Ventana) and n.get_global_rect().intersects(Rect2(Vector2.ZERO, tam)))
	var vistos := 0
	for o in otros:
		if o.find_parent("*Ventana*") != null:
			continue
		await _probar("control " + str(o.name), o)
		vistos += 1
		if vistos >= 14:
			break
	# 6) el mapa libre SÍ hace zoom
	var libre := Vector2.INF
	for y in range(100, int(tam.y) - 100, 30):
		for x in range(100, int(tam.x) - 100, 30):
			var m := InputEventMouseMotion.new()
			m.position = Vector2(x, y)
			m.global_position = m.position
			Input.parse_input_event(m)
			await _f(1)
			var h := get_viewport().gui_get_hovered_control()
			if h == null or h.mouse_filter == Control.MOUSE_FILTER_IGNORE:
				libre = Vector2(x, y)
				break
		if libre != Vector2.INF:
			break
	_ok(libre != Vector2.INF, "hay un hueco de mapa libre")
	if libre != Vector2.INF:
		var antes := _estado()
		await _rueda(libre, true)
		_ok(_estado() != antes, "la rueda sobre el mapa libre sí hace zoom")
	print("FALLOS: %d" % _fallos)
	get_tree().quit(1 if _fallos > 0 else 0)
