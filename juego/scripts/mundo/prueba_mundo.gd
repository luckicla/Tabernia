extends Node3D
## Prueba del constructor sin servidor: abre el editor con una habitación de ejemplo.
## Argumentos tras "--": --captura (recorre las herramientas y guarda capturas en /tmp/tab_*.png), --alta (calidad alta).

const EditorMundo := preload("res://scripts/mundo/editor.gd")
const EditorPanel := preload("res://scripts/ui/editor_panel.gd")

var editor: EditorMundo = EditorMundo.new()
var panel: EditorPanel = EditorPanel.new()
var datos: Dictionary = {}
var _captura: bool = false


func _ready() -> void:
	_captura = "--captura" in OS.get_cmdline_user_args()
	add_child(editor)
	var capa := CanvasLayer.new()
	add_child(capa)
	capa.add_child(panel)
	datos = _habitacion_ejemplo()
	editor.cambiado.connect(func(m: Dictionary) -> void: print("cambiado: suelos=", m["suelos"].size(), " muros=", m["muros"].size(), " objetos=", m["objetos"].size(), " luces=", m["luces"].size()))
	editor.subir_imagen.connect(func(r: String, u: String) -> void: print("subir_imagen ", r, " ", u))
	panel.cerrar_pedido.connect(func() -> void: print("cerrar pedido"))
	editor.abrir(datos, null, 24, 16)
	if "--alta" in OS.get_cmdline_user_args():
		editor.mundo.calidad_alta = true
		editor.mundo.construir(datos)
	panel.vincular(editor)
	if _captura:
		_secuencia()


func _habitacion_ejemplo() -> Dictionary:
	var m := {"suelos": {}, "muros": [], "huecos": [], "objetos": [], "imagenes": [], "luces": [],
		"ambiente": {"hora": 20.0, "cielo": "", "niebla": 0.0, "interior": true}}
	for y in range(5, 11):
		for x in range(6, 14):
			m["suelos"]["%d,%d" % [x, y]] = "suelo_madera"
	for s: Array in [[6, 5, 14, 5], [14, 5, 14, 11], [6, 11, 14, 11], [6, 5, 6, 11]]:
		m["muros"].append({"a": [s[0], s[1]], "b": [s[2], s[3]], "mat": "muro_ladrillo", "alto": 3.0, "grosor": 0.3})
	m["huecos"].append({"muro": 2, "t": 0.5, "tipo": "puerta", "ancho": 1.2, "abierta": false})
	m["huecos"].append({"muro": 0, "t": 0.3, "tipo": "ventana", "ancho": 1.2, "abierta": false})
	m["huecos"].append({"muro": 0, "t": 0.75, "tipo": "arco", "ancho": 1.4, "abierta": false})
	m["objetos"].append({"uid": "o1", "modelo": "mesa", "pos": [10.0, 0.0, 8.0], "rot": 0.0, "esc": 1.0, "oculto": false})
	m["objetos"].append({"uid": "o2", "modelo": "silla", "pos": [9.0, 0.0, 8.0], "rot": 90.0, "esc": 1.0, "oculto": false})
	m["objetos"].append({"uid": "o3", "modelo": "barril", "pos": [7.0, 0.0, 6.0], "rot": 0.0, "esc": 1.0, "oculto": false})
	m["luces"].append({"uid": "l1", "pos": [7.2, 1.4, 8.0], "color": "#ffb070", "energia": 1.8, "radio": 6.0, "parpadeo": true})
	return m


# ------------------------------------------------------------------ secuencia automática de capturas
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
		img.save_png("/tmp/tab_%s.png" % nombre)


func _pantalla(p: Vector3) -> Vector2:
	return editor._cam.unproject_position(p)


func _clic(p: Vector3, doble: bool = false, shift: bool = false) -> void:
	await _arrastre(p, p, doble, shift)


func _arrastre(a: Vector3, b: Vector3, doble: bool = false, shift: bool = false) -> void:
	var vp := get_viewport()
	var mv := InputEventMouseMotion.new()
	mv.position = _pantalla(a)
	vp.push_input(mv)
	await _frames(1)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = _pantalla(a)
	ev.pressed = true
	ev.double_click = doble
	ev.shift_pressed = shift
	vp.push_input(ev)
	await _frames(1)
	if a != b:
		for i in 4:
			var m2 := InputEventMouseMotion.new()
			m2.position = _pantalla(a.lerp(b, float(i + 1) / 4.0))
			m2.relative = Vector2(1, 1)
			m2.button_mask = MOUSE_BUTTON_MASK_LEFT
			vp.push_input(m2)
			await _frames(1)
	var ev2 := InputEventMouseButton.new()
	ev2.button_index = MOUSE_BUTTON_LEFT
	ev2.position = _pantalla(b)
	ev2.pressed = false
	vp.push_input(ev2)
	await _frames(2)


func _tecla(k: Key, ctrl: bool = false) -> void:
	for p in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = p
		e.ctrl_pressed = ctrl
		get_viewport().push_input(e)
	await _frames(2)


func _secuencia() -> void:
	await _frames(8)
	await _foto("01_2d")
	# suelo: rectángulo y relleno
	editor.elegir_herramienta("suelo")
	editor.p_suelo_modo = "rectangulo"
	editor.p_suelo_mat = "suelo_piedra"
	await _arrastre(Vector3(15.5, 0, 5.5), Vector3(19.5, 0, 8.5))
	editor.p_suelo_modo = "relleno"
	editor.p_suelo_mat = "suelo_hierba"
	await _clic(Vector3(8.5, 0, 6.5))
	editor.p_suelo_modo = "pincel"
	editor.p_suelo_mat = "suelo_arena"
	await _arrastre(Vector3(2.5, 0, 12.5), Vector3(6.5, 0, 12.5))
	# muros en cadena
	editor.elegir_herramienta("muro")
	await _clic(Vector3(16, 0, 10))
	await _clic(Vector3(21, 0, 10))
	await _clic(Vector3(21, 0, 13))
	await _clic(Vector3(21, 0, 13), true)
	# habitación
	editor.elegir_herramienta("habitacion")
	editor.p_suelo_mat = "suelo_madera"
	await _arrastre(Vector3(2, 0, 2), Vector3(5, 0, 5))
	# hueco
	editor.elegir_herramienta("hueco")
	editor.p_hueco_tipo = "puerta"
	await _clic(Vector3(3.5, 0, 5))
	# objetos
	editor.elegir_modelo("cofre")
	await _clic(Vector3(3.5, 0, 3.5))
	editor.elegir_modelo("columna")
	await _clic(Vector3(18, 0, 3))
	# luz
	editor.elegir_herramienta("luz")
	await _clic(Vector3(3.5, 0, 3.0))
	# seleccionar y mover con el gizmo
	editor.elegir_herramienta("seleccionar")
	await _clic(Vector3(10, 0.4, 8))
	print("seleccion: ", editor.sel_tipo, " ", editor.sel_i)
	var c := editor.gizmo_centro()
	await _arrastre(c + Vector3(1.0, 0, 0), c + Vector3(3.0, 0, 1.0))
	await _foto("02_2d_editado")
	await _tecla(KEY_D, true)
	await _tecla(KEY_RIGHT)
	await _tecla(KEY_Z, true)
	await _tecla(KEY_Y, true)
	await _tecla(KEY_DELETE)
	await _tecla(KEY_Z, true)
	# 3D
	await _tecla(KEY_TAB)
	await _frames(3)
	await _foto("03_3d")
	editor._yaw = 2.4
	editor._pitch = 0.5
	editor._dist = 14.0
	editor._objetivo = Vector3(9, 0, 7)
	editor._aplicar_camara()
	await _foto("04_3d_interior")
	# plantillas
	for n: String in ["taberna", "mazmorra", "casa"]:
		editor.aplicar_plantilla(n)
		editor._yaw = 0.5
		editor._pitch = 0.9
		editor._dist = 30.0
		editor._objetivo = Vector3(12, 0, 8)
		editor._aplicar_camara()
		await _foto("05_" + n + "_3d")
	editor.set_prop("hora", 14.0)
	editor.set_prop("interior", false)
	await _foto("06_casa_dia")
	await _tecla(KEY_TAB)
	await _foto("07_casa_2d")
	print("secuencia terminada")
	get_tree().quit()
