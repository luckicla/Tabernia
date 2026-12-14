extends Control
## Escena de prueba de la interfaz con datos falsos, colocada como en la partida.

const BarraMaster := preload("res://scripts/ui/barra_master.gd")
const BarraCamara := preload("res://scripts/ui/barra_camara.gd")
const Cronica := preload("res://scripts/ui/cronica.gd")
const Iniciativa := preload("res://scripts/ui/iniciativa.gd")
const PanelFicha := preload("res://scripts/ui/panel_ficha.gd")

var _cronica: Cronica
var _ini: Iniciativa
var _ficha: PanelFicha
var _nombres := {"a": "Milo", "b": "Goblin 1", "c": "Goblin 2", "d": "Sir Aldric", "e": "Lyra"}
var _orden := [{"id": "d", "valor": 19}, {"id": "a", "valor": 15}, {"id": "b", "valor": 12}, {"id": "e", "valor": 9}, {"id": "c", "valor": 4}]
var _turno := 1
var _ronda := 3


func _ready() -> void:
	var fondo := TextureRect.new()
	fondo.texture = load("res://arte/fondo_taberna.webp")
	fondo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fondo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fondo)

	var master := BarraMaster.new()
	master.position = Vector2(10, 10)
	add_child(master)
	master.herramienta_elegida.connect(func(n): _log("Herramienta: " + n))
	master.accion.connect(func(n): _log("Acción: " + n))

	var cam := BarraCamara.new()
	cam.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	cam.position = Vector2(-10, 10)
	cam.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(cam)
	cam.modo_elegido.connect(func(m): _log("Cámara: " + m))

	_ini = Iniciativa.new()
	_ini.position = Vector2(76, 10)
	add_child(_ini)
	_ini.poner(_orden, _turno, _ronda, _nombres)
	_ini.siguiente.connect(_siguiente)
	_ini.tirar_todos.connect(func(): _log("Tirar iniciativa de todos"))
	_ini.quitar.connect(func(id): _log("Quitar " + id))
	_ini.ordenar.connect(func(o): _orden = o; _ini.poner(_orden, _turno, _ronda, _nombres))

	_cronica = Cronica.new()
	_cronica.anchor_left = 1.0
	_cronica.anchor_right = 1.0
	_cronica.anchor_top = 1.0
	_cronica.anchor_bottom = 1.0
	_cronica.offset_left = -340
	_cronica.offset_right = -8
	_cronica.offset_top = -214
	_cronica.offset_bottom = -8
	add_child(_cronica)
	_cronica.escrito.connect(func(t): _log("[b]Tú[/b]: " + t))

	_ficha = PanelFicha.new()
	_ficha.anchor_left = 1.0
	_ficha.anchor_right = 1.0
	_ficha.offset_left = -346
	_ficha.offset_right = -8
	_ficha.offset_top = 52
	add_child(_ficha)
	_ficha.cambiado.connect(func(id, d): _log("Ficha %s cambiada: PG %d/%d, estados %s" % [id, d.pg, d.pg_max, str(d.estados)]))
	_ficha.dano.connect(func(id, n, t): _log("[color=#7a1f22]%d de daño %s a %s[/color]" % [n, t, id]))
	_ficha.curar.connect(func(id, n): _log("[color=#4d6b2f]%d de curación a %s[/color]" % [n, id]))
	_ficha.borrar.connect(func(id): _log("Borrar " + id); _ficha.ocultar())
	_ficha.mostrar("b", {"nombre": "Goblin 1", "tipo": "enemigo", "pg": 5, "pg_max": 7, "ca": 15, "mult_dano": 1.0,
		"oculto": false, "estados": ["envenenado", "derribado"], "agotamiento": 1}, true)

	_log("[i]Te sientas a la mesa de prueba.[/i]")
	_log("[b]Milo[/b] tira 1d20: [b]17[/b]")
	_log("[color=#7a1f22]Goblin 1[/color] recibe 4 de daño cortante.")

	if OS.get_cmdline_user_args().has("--captura"):
		for i in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/ui.png")
		get_tree().quit()


func _siguiente() -> void:
	_turno += 1
	if _turno >= _orden.size():
		_turno = 0
		_ronda += 1
	_ini.poner(_orden, _turno, _ronda, _nombres)


func _log(t: String) -> void:
	_cronica.apuntar(t)
