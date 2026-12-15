extends Node3D
## Prueba de los mapas 3D inmersivos sin servidor: taberna (plantilla del editor) con una calle fuera, mi ficha y otra,
## en tercera persona y luego en primera. Argumentos tras "--": --captura (guarda /tmp/inm_*.png y sale), --alta (calidad alta).

const MESA := preload("res://scripts/mesa/mesa.gd")
const MUNDO := preload("res://scripts/mundo/mundo.gd")
const EDITOR := preload("res://scripts/mundo/editor.gd")

var mesa: MESA = MESA.new()
var mundo: MUNDO = MUNDO.new()
var editor: EDITOR = EDITOR.new()
var _captura: bool = false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_captura = "--captura" in args
	add_child(mesa)
	for n in mesa.get_children():
		if n is WorldEnvironment or n is DirectionalLight3D:
			n.queue_free()
	mundo.gestiona_ambiente = true
	mundo.calidad_alta = "--alta" in args
	mesa.add_child(mundo)
	add_child(editor)
	editor.mundo = mundo
	var m: Dictionary = _mapa()
	mesa.configurar(24, 26, null)
	mundo.construir(m, 24, 26)
	mesa.es_master = false
	mesa.mi_ficha = "yo"
	mesa.puede_mover = func(id: String) -> bool: return id == "yo"
	mesa.poner_ficha("yo", {"x": 11, "y": 17, "tipo": "pj", "nombre": "Aldric", "color": "#c9a56a", "pg": 9, "pg_max": 12, "tam": 1})
	mesa.poner_ficha("otra", {"x": 14, "y": 16, "tipo": "pj", "nombre": "Brisa", "color": "#4a8f5a", "pg": 7, "pg_max": 9, "tam": 1})
	var emb := load("res://arte/ui/ui_emblema.webp") as Texture2D
	mesa.textura_ficha("yo", emb)
	mesa.textura_ficha("otra", emb)
	var hoja := Image.load_from_file(ProjectSettings.globalize_path("res://").path_join("../arte/generado/hojas/mapa_13_criaturas_del_mapa.webp"))
	if hoja != null and not hoja.is_empty():
		mesa.textura_figura("otra", ImageTexture.create_from_image(hoja.get_region(Rect2i(256, 256, 256, 256))))
		mesa.textura_figura("yo", ImageTexture.create_from_image(hoja.get_region(Rect2i(256, 256, 256, 256))))
	(mesa.fichas["yo"] as Node3D).poner_pos(Vector3(12.0, 0.0, 17.5))
	mesa.ficha_movida.connect(func(id: String, c: Vector2i) -> void: print("ficha_movida ", id, " ", c))
	var n_and := [0]
	mesa.ficha_andando.connect(func(_id: String, _p: Vector3) -> void: n_and[0] += 1)
	set_meta("n_andando", n_and)
	mesa.modo_camara("tercera")
	_secuencia.call_deferred()


func _mapa() -> Dictionary:
	var base: Dictionary = editor._crear_plantilla("taberna")
	var pasto: String = editor._mat_id("terreno", ["grass", "hierba"], "suelo_hierba")
	var suelos: Dictionary = {}
	for y in range(26):
		for x in range(24):
			suelos["%d,%d" % [x, y]] = pasto
	for k in base["suelos"]:
		suelos[k] = base["suelos"][k]
	base["suelos"] = suelos
	if not base.has("caminos"):
		base["caminos"] = []
	editor._t_calle(base, [[0.0, 16.2], [8.0, 16.2], [12.0, 16.6], [16.0, 16.2], [24.0, 16.2]])
	var fachada: String = editor._mat_id("muro", ["ladrill", "brick", "blocks", "wall"], "muro_ladrillo")
	for e: Array in [[1, 19, 8, 24, "n"], [9, 19, 15, 24, "n"], [16, 19, 23, 24, "n"]]:
		editor._t_fachada(base, e[0], e[1], e[2], e[3], fachada, e[4])
	for p: Array in [[2.0, 14.2], [22.0, 14.5], [8.0, 25.2], [15.5, 25.3]]:
		editor._t_obj(base, "naturaleza", ["arbol_comun", "roble"], "arbol", p[0], p[1])
	for p: Array in [[9.0, 14.3], [15.2, 14.3]]:
		editor._t_obj(base, "contenedores", ["barrel", "barril"], "barril", p[0], p[1])
	for p: Array in [[6.0, 14.2], [18.0, 14.2], [6.0, 18.3], [18.0, 18.3]]:
		editor._t_luz(base, p[0], 1.8, p[1], "#ffb070", 1.8, 6.0)
	base["ambiente"] = {"hora": 17.5, "cielo": "", "niebla": 0.1, "interior": false, "clima": "despejado", "particulas": true}
	return base


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _foto(nombre: String) -> void:
	await _frames(4)
	if DisplayServer.get_name() == "headless" or not _captura:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		img.save_png("/tmp/inm_%s.png" % nombre)


func _tecla(k: Key, pulsada: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = pulsada
	Input.parse_input_event(e)


func _andar(seg: float, k: Key = KEY_W) -> void:
	_tecla(k, true)
	await get_tree().create_timer(seg).timeout
	_tecla(k, false)


func _secuencia() -> void:
	await get_tree().create_timer(3.0).timeout
	await _foto("01_tercera_calle")
	var yo: Node3D = mesa.fichas["yo"]
	print("pos inicial ", yo.position)
	# andar hacia el norte, hacia la puerta de la taberna
	_tecla(KEY_W, true)
	await get_tree().create_timer(1.0).timeout
	await _foto("02_tercera_andando")
	await get_tree().create_timer(2.4).timeout
	_tecla(KEY_W, false)
	print("tras andar (debe haber entrado por la puerta, y<13): ", yo.position, " andando emitido ", (get_meta("n_andando") as Array)[0])
	await get_tree().create_timer(0.6).timeout
	print("encajada: ", yo.position)
	await _foto("03_tercera_dentro")
	# colisión: ir contra la pared lateral
	mesa.mover_ficha("yo", Vector2i(10, 14))
	await get_tree().create_timer(0.5).timeout
	mesa.camara._yaw_dest = PI * 0.5   # mirar al oeste
	await _frames(10)
	await _andar(1.5)
	print("contra el muro oeste de la taberna (x debe ser >= 3.3 si entro; si no, parado fuera): ", yo.position)
	# otra ficha anda suave
	mesa.mover_ficha_suave("otra", Vector3(14.0, 0.0, 16.0))
	mesa.mover_ficha_suave("otra", Vector3(15.5, 0.0, 17.0))
	mesa.mover_ficha("yo", Vector2i(11, 17))
	mesa.camara._yaw_dest = 0.0
	await get_tree().create_timer(0.6).timeout
	mesa.camara._yaw_dest = -PI * 0.5
	mesa.modo_camara("primera")
	await get_tree().create_timer(1.2).timeout
	await _foto("04_primera")
	mesa.camara._yaw_dest = -PI * 0.5 - 0.7
	await get_tree().create_timer(0.5).timeout
	await _foto("05_primera_mirando_otra")
	mesa.modo_camara("tercera")
	mesa.camara._yaw_dest = 0.9
	mesa.camara._pitch_dest = 0.25
	await get_tree().create_timer(1.2).timeout
	await _foto("06_tercera_otra")
	for est: String in ["standee", "incrustado"]:
		mesa.estilo_ficha = est
		await _foto("07_estilo_" + est)
	mesa.estilo_ficha = "ambos"
	mesa.modo_camara("libre")
	await get_tree().create_timer(1.2).timeout
	await _foto("08_libre")
	mesa.modo_camara("cenital")
	await get_tree().create_timer(1.2).timeout
	await _foto("09_cenital")
	mesa.modo_camara("tercera")
	for clima: String in ["lluvia", "nieve", "niebla"]:
		(mundo.datos["ambiente"] as Dictionary)["clima"] = clima
		mundo.actualizar_parte("ambiente")
		await get_tree().create_timer(1.5).timeout
		await _foto("10_clima_" + clima)
	(mundo.datos["ambiente"] as Dictionary)["clima"] = "despejado"
	(mundo.datos["ambiente"] as Dictionary)["hora"] = 22.0
	mundo.actualizar_parte("ambiente")
	await get_tree().create_timer(1.5).timeout
	await _foto("11_noche")
	(mundo.datos["ambiente"] as Dictionary)["hora"] = 12.0
	mundo.actualizar_parte("ambiente")
	await get_tree().create_timer(1.0).timeout
	await _foto("12_mediodia")
	print("secuencia terminada")
	get_tree().quit()   # siempre: sin captura también termina (antes se quedaba abierta)
