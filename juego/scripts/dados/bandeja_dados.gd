extends PanelContainer
## Bandeja de dados, abajo a la derecha y desplegable. Pulsa un dado y, sin soltar el botón, arrástralo por la mesa
## (agitarlo) y suelta para lanzarlo. También acepta una fórmula escrita.

signal coger(caras: int)
signal material_elegido(indice: int)
signal formula_pedida(texto: String)

const Dado := preload("res://scripts/dados/dado.gd")
const TIPOS := [2, 3, 4, 6, 8, 10, 12, 20, 100]

var abierta: bool = true
var _cuerpo: VBoxContainer
var _cab: Button
var _mat_i: int = 0
var _mat_boton: Button
var _tween: Tween


func _init() -> void:
	name = "BandejaDados"
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_right = -16.0
	offset_bottom = -16.0
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	add_theme_stylebox_override("panel", Estilo.caja_madera())
	var raiz := VBoxContainer.new()
	raiz.add_theme_constant_override("separation", 6)
	add_child(raiz)
	_cab = Button.new()
	_cab.flat = true
	_cab.add_theme_font_override("font", Estilo.fuente_versalitas)
	_cab.add_theme_font_size_override("font_size", 18)
	_cab.add_theme_color_override("font_color", Estilo.LATON_CLARO)
	_cab.pressed.connect(alternar)
	raiz.add_child(_cab)
	_cuerpo = VBoxContainer.new()
	_cuerpo.add_theme_constant_override("separation", 6)
	_cuerpo.clip_contents = true
	raiz.add_child(_cuerpo)
	var ayuda := Label.new()
	ayuda.text = "Pulsa un dado, arrástralo\ny suelta para lanzarlo"
	ayuda.add_theme_font_override("font", Estilo.fuente_cursiva)
	ayuda.add_theme_font_size_override("font_size", 14)
	ayuda.add_theme_color_override("font_color", Estilo.PERGAMINO_OSCURO)
	ayuda.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cuerpo.add_child(ayuda)
	var rejilla := GridContainer.new()
	rejilla.columns = 4
	rejilla.add_theme_constant_override("h_separation", 6)
	rejilla.add_theme_constant_override("v_separation", 6)
	_cuerpo.add_child(rejilla)
	for c in TIPOS:
		var b := Button.new()
		b.text = "d%d" % c
		b.custom_minimum_size = Vector2(52, 44)
		b.focus_mode = Control.FOCUS_NONE
		b.set_meta("sin_sonido", true)
		b.add_theme_font_override("font", Estilo.fuente_titulo)
		b.add_theme_font_size_override("font_size", 22)
		b.tooltip_text = "Coge un d%d" % c
		b.button_down.connect(func() -> void: coger.emit(c))
		rejilla.add_child(b)
	_mat_boton = Button.new()
	_mat_boton.focus_mode = Control.FOCUS_NONE
	_mat_boton.add_theme_font_override("font", Estilo.fuente_ui)
	_mat_boton.pressed.connect(_siguiente_material)
	rejilla.add_child(_mat_boton)
	var campo := LineEdit.new()
	campo.placeholder_text = "2d6+3"
	campo.add_theme_font_override("font", Estilo.fuente_ui)
	campo.text_submitted.connect(func(t: String) -> void:
		if t.strip_edges() != "":
			formula_pedida.emit(t)
		campo.release_focus())
	_cuerpo.add_child(campo)
	_actualizar()


## Dentro de una Ventana: sin cabecera propia (la ventana ya tiene título) y con texto oscuro sobre el pergamino.
func para_ventana() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	if _cab:
		_cab.visible = false
	for l in find_children("*", "Label", true, false):
		(l as Label).add_theme_color_override("font_color", Estilo.TINTA_SUAVE)
	if not abierta:
		alternar()


func _siguiente_material() -> void:
	_mat_i = (_mat_i + 1) % Dado.MATERIALES.size()
	material_elegido.emit(_mat_i)
	_actualizar()


func alternar() -> void:
	abierta = not abierta
	if _tween:
		_tween.kill()
	_tween = create_tween()
	if abierta:
		_cuerpo.visible = true
		_cuerpo.modulate.a = 0.0
		_tween.tween_property(_cuerpo, "modulate:a", 1.0, 0.18)
	else:
		_tween.tween_property(_cuerpo, "modulate:a", 0.0, 0.12)
		_tween.tween_callback(func() -> void:
			_cuerpo.visible = false
			reset_size())
	_actualizar()
	reset_size.call_deferred()


func _actualizar() -> void:
	if _cab:
		_cab.text = ("Dados  [-]" if abierta else "Dados  [+]")
	if _mat_boton:
		_mat_boton.text = Dado.NOMBRES_MATERIAL[_mat_i]
