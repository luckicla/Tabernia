extends Control
## Prueba de la tira de pestañas de mapas con 4 mapas falsos. Con --captura simula clic, doble clic, arrastre y menú, comprueba las
## señales (líneas "OK" / "FALLO" en la salida), guarda capturas en /tmp/pestanas_*.png y sale.

const Pestanas := preload("res://scripts/ui/pestanas_mapas.gd")

var _tira: Pestanas
var _log: RichTextLabel
var _vistas: Array = []   # señales recibidas, en texto
var _mapas: Array = []


func _ready() -> void:
	var fondo := TextureRect.new()
	fondo.texture = load("res://arte/fondo_taberna.webp")
	fondo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fondo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fondo)
	_tira = Pestanas.new()
	_tira.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_tira.offset_left = 80
	_tira.offset_right = -80
	_tira.offset_top = 8
	add_child(_tira)
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_log.offset_top = -260
	_log.offset_right = 520
	_log.offset_left = 12
	_log.offset_bottom = -12
	_log.theme = Estilo.tema
	add_child(_log)
	for s in ["abrir", "seleccionar", "reordenar", "accion", "renombrada", "nueva"]:
		var sig: Signal = _tira.get(s)
		sig.connect(func(a = null, b = null) -> void: _al_senal(s, a, b))
	_crear_mapas()
	_tira.poner(_mapas)
	if "--captura" in OS.get_cmdline_user_args():
		_secuencia()


func _al_senal(nombre: String, a: Variant, b: Variant) -> void:
	var t := "%s(%s%s)" % [nombre, str(a), "" if b == null else ", " + str(b)]
	_vistas.append(t)
	_log.append_text(t + "\n")


func _crear_mapas() -> void:
	var tx := load("res://arte/fondo_taberna.webp") as Texture2D
	var img := tx.get_image()
	var w := img.get_width()
	var h := img.get_height()
	var nombres := ["Taberna del Cuervo", "Mazmorra de Karn", "Camino real", "Cueva del lobo con un nombre muy largo"]
	for i in 4:
		var cr := img.get_region(Rect2i(int(w * 0.1 * i), int(h * 0.05 * i), int(w * 0.6), int(h * 0.6)))
		_mapas.append({"id": "m%d" % (i + 1), "nombre": nombres[i], "activa": i == 0, "preparada": i != 0,
			"miniatura": Pestanas.miniatura_de_imagen(cr) if i != 3 else null})


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _foto(nombre: String) -> void:
	await _frames(3)
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		img.save_png("/tmp/pestanas_%s.png" % nombre)


func _bot(pos: Vector2, indice: int, pulsado: bool, doble: bool = false) -> void:
	var b := InputEventMouseButton.new()
	b.button_index = indice
	b.pressed = pulsado
	b.position = pos
	b.global_position = pos
	b.double_click = doble
	if pulsado:
		b.button_mask = MOUSE_BUTTON_MASK_LEFT if indice == MOUSE_BUTTON_LEFT else 0
	get_viewport().push_input(b)


func _mov(pos: Vector2, izq: bool) -> void:
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	m.button_mask = MOUSE_BUTTON_MASK_LEFT if izq else 0
	get_viewport().push_input(m)


func _centro(id: String) -> Vector2:
	return _tira.tab(id).get_global_rect().get_center()


func _ok(cond: bool, texto: String) -> void:
	print(("OK    " if cond else "FALLO ") + texto)


func _ultima() -> String:
	return "" if _vistas.is_empty() else str(_vistas[_vistas.size() - 1])


func _secuencia() -> void:
	await _frames(6)
	await _foto("inicio")
	# clic: seleccionar
	var p := _centro("m2")
	_mov(p, false)
	await _frames(1)
	_bot(p, MOUSE_BUTTON_LEFT, true)
	await _frames(1)
	_bot(p, MOUSE_BUTTON_LEFT, false)
	await _frames(2)
	_ok(_ultima() == "seleccionar(m2)", "clic selecciona m2: " + _ultima())
	await _foto("seleccion")
	# doble clic: abrir
	p = _centro("m3")
	_bot(p, MOUSE_BUTTON_LEFT, true)
	await _frames(1)
	_bot(p, MOUSE_BUTTON_LEFT, false)
	await _frames(1)
	_bot(p, MOUSE_BUTTON_LEFT, true, true)
	await _frames(1)
	_bot(p, MOUSE_BUTTON_LEFT, false)
	await _frames(2)
	_ok(_vistas.has("abrir(m3)"), "doble clic abre m3")
	# arrastrar m1 hasta detrás de m3
	var a := _centro("m1")
	var z := _centro("m3") + Vector2(40, 0)
	_bot(a, MOUSE_BUTTON_LEFT, true)
	await _frames(1)
	for i in 8:
		_mov(a.lerp(z, float(i + 1) / 8.0), true)
		await _frames(1)
	await _foto("arrastrando")
	_bot(z, MOUSE_BUTTON_LEFT, false)
	await _frames(2)
	_ok(_tira.ids() == ["m2", "m3", "m1", "m4"], "reordenar: " + str(_tira.ids()))
	_ok(_vistas.any(func(t: String) -> bool: return t.begins_with("reordenar(")), "señal reordenar emitida")
	# clic derecho: menú (se abre sin error) y acciones
	_bot(_centro("m4"), MOUSE_BUTTON_RIGHT, true)
	await _frames(2)
	_bot(_centro("m4"), MOUSE_BUTTON_RIGHT, false)
	await _frames(2)
	_tira._menu_elegido(1)
	_ok(_ultima() == "accion(m4, duplicar)", "menú duplicar: " + _ultima())
	_tira._menu_elegido(3)
	_ok(_ultima() == "accion(m4, activar)", "menú activar: " + _ultima())
	_tira._sub_interior.index_pressed.emit(3)
	_ok(_ultima() == "accion(m4, crear_interior:cueva)", "crear interior: " + _ultima())
	_tira.empezar_renombrar("m4")
	await _frames(2)
	await _foto("renombrar")
	_tira._edicion.text = "Cueva del lobo"
	_tira._edicion.text_submitted.emit("Cueva del lobo")
	await _frames(2)
	_ok(_ultima() == "renombrada(m4, Cueva del lobo)", "renombrar: " + _ultima())
	_tira._menu_elegido(5)
	await _frames(2)
	var conf := Ventana.buscar("confirmar")
	if conf != null:
		(conf.find_child("ok", true, false) as Button).pressed.emit()
	await _frames(2)
	_ok(_ultima() == "accion(m4, borrar)", "borrar con confirmación: " + _ultima())
	# botón +
	_tira._menu_nuevo.id_pressed.emit(0)
	_ok(_ultima().begins_with("nueva({") and _ultima().contains("blanco"), "nueva en blanco: " + _ultima())
	var sp := _tira._menu_nuevo.get_node("Plantilla") as PopupMenu
	sp.index_pressed.emit(3)
	_ok(_ultima().contains("cueva"), "nueva desde plantilla: " + _ultima())
	var sg := _tira._menu_nuevo.get_node("Generado") as PopupMenu
	sg.index_pressed.emit(1)
	_ok(_ultima().contains("isla"), "nueva generada: " + _ultima())
	# poner() con una lista nueva conserva la selección
	var l2: Array = _mapas.duplicate()
	l2.remove_at(3)
	_tira.poner(l2)
	await _frames(2)
	_ok(_tira.ids().size() == 3, "poner() repinta")
	# muchas pestañas: desplazamiento
	var muchas: Array = []
	for i in 12:
		muchas.append({"id": "x%d" % i, "nombre": "Mapa %d" % (i + 1), "activa": i == 0, "preparada": i > 0, "miniatura": (_mapas[i % 3] as Dictionary)["miniatura"]})
	_tira.poner(muchas)
	await _frames(3)
	await _foto("muchas")
	var cap := Pestanas.capturar_miniatura(get_viewport())
	_ok(cap != null and cap.get_width() == 160, "capturar_miniatura 160 px: " + str(cap.get_size() if cap != null else "null"))
	get_tree().quit()
