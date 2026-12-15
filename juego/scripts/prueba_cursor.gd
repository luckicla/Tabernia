extends Control
## Prueba del cursor (autoload Cursor): simula el ratón sobre la barra de título de una ventana, fuera de ella (vista),
## con y sin herramienta, arrastrando, cerrando la ventana y perdiendo el foco, y comprueba qué cursor queda en cada paso.
## Sin servidor. Sale con código 1 si algo falla.

var _fallos := 0
var _v: Ventana


func _ok(c: bool, t: String) -> void:
	if c:
		print("OK   ", t)
	else:
		_fallos += 1
		print("FALLO ", t)


func _frames(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame


func _raton(p: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = p
	ev.global_position = p
	get_viewport().push_input(ev)
	await _frames(2)
	Cursor.actualizar()


func _boton(p: Vector2, pulsar: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pulsar
	ev.position = p
	ev.global_position = p
	Input.parse_input_event(ev)
	get_viewport().push_input(ev)
	await _frames(2)
	Cursor.actualizar()


func _esperar_forma(f: int, clave: String, texto: String) -> void:
	var u: Dictionary = Cursor.ultimo
	_ok(u["forma"] == f and (clave == "" or u["clave"] == clave), "%s (forma %s, imagen %s, origen %s)" % [texto, u["forma"], u["clave"], u["origen"]])


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	await _frames(3)
	print("tamaño de la ventana de prueba: ", get_viewport().get_visible_rect().size)
	var fondo := Control.new()    # hace de vista 3D: un control a pantalla completa marcado como vista
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fondo.set_meta("vista", true)
	add_child(fondo)
	var raiz := Control.new()
	raiz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(raiz)
	Ventana.poner_raiz(raiz)
	var cont := Control.new()
	cont.custom_minimum_size = Vector2(300, 200)
	_v = Ventana.crear("prueba_cursor", "Prueba", cont)
	_v.pos_defecto = Vector2(100, 100)
	_v.tam_defecto = Vector2(300, 240)
	_v.abrir()
	await _frames(30)
	_v.position = Vector2(400, 226)    # la posición se guarda entre ejecuciones: fijarla
	await _frames(3)
	_correr.call_deferred()


func _correr() -> void:
	print("--- catalogo y formas")
	_ok(not Cursor.catalogo.is_empty(), "catalogo cargado")
	var tabla := {}
	for forma in Cursor.FORMAS:
		var clave: String = Cursor.FORMAS[forma]
		var e: Dictionary = Cursor._entrada(clave)
		_ok(not e.is_empty(), "forma %d -> %s tiene imagen y hotspot %s" % [forma, clave, e.get("hot", "-")])
		tabla[forma] = clave
	_ok(tabla[Input.CURSOR_WAIT] == "ocupado" and tabla[Input.CURSOR_BUSY] == "segundo_plano", "WAIT=reloj de arena, BUSY=flecha con reloj")
	for h in Cursor.HERRAMIENTAS:
		var k: String = Cursor.HERRAMIENTAS[h]
		_ok(not Cursor._entrada(k).is_empty(), "herramienta %s -> %s tiene imagen" % [h, k])

	var vista := Vector2(60, 60)
	var barra := _v.position + Vector2(60, 18)
	var cuerpo := _v.position + Vector2(100, 150)
	print("--- ventana ", _v.get_global_rect(), " barra ", barra)

	Cursor.herramienta("medir")
	await _raton(vista)
	await _esperar_forma(Input.CURSOR_ARROW, "precision", "vista con herramienta medir: cursor de la herramienta")
	await _raton(barra)
	await _esperar_forma(Input.CURSOR_MOVE, "", "barra de titulo: forma mover")
	_ok(Cursor.ultimo["forma"] == Input.CURSOR_MOVE, "la barra pide MOVE (origen %s)" % Cursor.ultimo["origen"])
	await _raton(cuerpo)
	await _esperar_forma(Input.CURSOR_ARROW, "normal", "cuerpo de la ventana: flecha normal, NO la herramienta")
	await _raton(vista)
	await _esperar_forma(Input.CURSOR_ARROW, "precision", "salir a la vista: vuelve a la herramienta")

	print("--- cambiar de herramienta sobre la vista")
	Cursor.herramienta("enemigo")
	await _raton(vista + Vector2(5, 5))
	await _esperar_forma(Input.CURSOR_ARROW, "@calavera_flecha", "herramienta enemigo")
	Cursor.herramienta("")
	await _raton(vista)
	await _esperar_forma(Input.CURSOR_ARROW, "normal", "sin herramienta: flecha normal")
	Cursor.herramienta("muros")
	await _raton(barra)
	await _esperar_forma(Input.CURSOR_MOVE, "", "barra con herramienta activa: mover")
	Cursor.herramienta("luz")
	await _raton(vista)
	await _esperar_forma(Input.CURSOR_ARROW, "precision", "cambio de herramienta y vista")

	print("--- arrastrar la ventana")
	await _raton(barra)
	await _boton(barra, true)
	await _raton(barra + Vector2(150, 100))
	await _esperar_forma(Input.CURSOR_MOVE, "", "arrastrando la barra, el ratón ya fuera: sigue mover")
	await _boton(barra + Vector2(150, 100), false)
	await _raton(vista)
	await _esperar_forma(Input.CURSOR_ARROW, "precision", "al soltar y salir a la vista: herramienta")

	print("--- cerrar la ventana con el ratón encima de la barra")
	var barra2 := _v.global_position + Vector2(60, 18)
	await _raton(barra2)
	_ok(Cursor.ultimo["forma"] == Input.CURSOR_MOVE, "de nuevo sobre la barra: mover")
	_v.cerrar()
	await _frames(40)
	Cursor.actualizar()
	await _esperar_forma(Input.CURSOR_ARROW, "precision", "ventana cerrada con el ratón encima: herramienta, sin mover pegado")

	print("--- perder el foco / salir de la ventana del juego")
	Cursor._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	Cursor.actualizar()
	await _esperar_forma(Input.CURSOR_ARROW, "normal", "sin foco: flecha normal")
	Cursor._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	await _raton(vista)
	await _esperar_forma(Input.CURSOR_ARROW, "precision", "con foco otra vez: herramienta")
	Cursor._notification(NOTIFICATION_WM_MOUSE_EXIT)
	Cursor.actualizar()
	await _esperar_forma(Input.CURSOR_ARROW, "normal", "ratón fuera de la ventana: normal")
	Cursor._notification(NOTIFICATION_WM_MOUSE_ENTER)

	print("--- respaldo: sin imagen se usa el cursor del sistema")
	var antes: Dictionary = Cursor.catalogo
	Cursor.esquema = "esquema_que_no_existe"
	Cursor._cache.clear()
	_ok(Cursor._entrada("normal").is_empty(), "esquema inexistente: sin imagen (cursor del sistema)")
	Cursor.catalogo = {"esquemas": [{"id": "x", "cursores": {"normal": {"base": "x/no_existe", "32": {"x": 0, "y": 0}}}}], "especiales": []}
	Cursor.esquema = "x"
	_ok(Cursor._entrada("normal").is_empty(), "imagen que falta: sin imagen (cursor del sistema)")
	Cursor.catalogo = antes
	Cursor.aplicar("laton", "", 32)

	print("FALLOS: ", _fallos)
	get_tree().quit(1 if _fallos > 0 else 0)
