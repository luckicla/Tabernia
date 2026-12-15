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
var _mat_boton: OptionButton
var _botones: Dictionary = {}              # caras -> Button
static var _cache: Dictionary = {}         # "caras_material" -> Texture2D (miniaturas renderizadas una vez)
var _generando := false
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
	ayuda.text = "Pulsa un dado, arrástralo y suelta para lanzarlo"
	ayuda.add_theme_font_override("font", Estilo.fuente_cursiva)
	ayuda.add_theme_font_size_override("font_size", 14)
	ayuda.add_theme_color_override("font_color", Estilo.PERGAMINO_OSCURO)
	ayuda.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cuerpo.add_child(ayuda)
	var rejilla := GridContainer.new()
	rejilla.columns = 5
	rejilla.add_theme_constant_override("h_separation", 6)
	rejilla.add_theme_constant_override("v_separation", 6)
	_cuerpo.add_child(rejilla)
	for c in TIPOS:
		var b := Button.new()
		b.text = "d%d" % c
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", 56)
		b.custom_minimum_size = Vector2(66, 66)
		_botones[c] = b
		for est: String in ["normal", "hover", "pressed"]:
			var sb := Estilo.tema.get_stylebox(est, "Button").duplicate() as StyleBoxFlat
			sb.set_content_margin_all(3)
			b.add_theme_stylebox_override(est, sb)
		b.focus_mode = Control.FOCUS_NONE
		b.set_meta("sin_sonido", true)
		b.add_theme_font_override("font", Estilo.fuente_titulo)
		b.add_theme_font_size_override("font_size", 22)
		b.tooltip_text = "Coge un d%d" % c
		b.button_down.connect(func() -> void: coger.emit(c))
		rejilla.add_child(b)
	var fm := HBoxContainer.new()
	fm.add_theme_constant_override("separation", 8)
	_cuerpo.add_child(fm)
	var lm := Label.new()
	lm.text = "Material"
	lm.add_theme_color_override("font_color", Estilo.PERGAMINO_OSCURO)
	fm.add_child(lm)
	_mat_boton = OptionButton.new()
	_mat_boton.focus_mode = Control.FOCUS_NONE
	_mat_boton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for n: String in Dado.NOMBRES_MATERIAL:
		_mat_boton.add_item(n)
	EstiloBarra.popup(_mat_boton.get_popup())
	_mat_boton.item_selected.connect(_poner_material)
	fm.add_child(_mat_boton)
	var campo := LineEdit.new()
	campo.placeholder_text = "2d6+3"
	campo.add_theme_font_override("font", Estilo.fuente_ui)
	campo.text_submitted.connect(func(t: String) -> void:
		if t.strip_edges() != "":
			formula_pedida.emit(t)
		campo.release_focus())
	_cuerpo.add_child(campo)
	_actualizar()
	_poner_miniaturas.call_deferred()


## Dentro de una Ventana: sin cabecera propia (la ventana ya tiene título) y con texto oscuro sobre el pergamino.
func para_ventana() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	if _cab:
		_cab.visible = false
	for l in find_children("*", "Label", true, false):
		(l as Label).add_theme_color_override("font_color", Estilo.TINTA_SUAVE)
	if not abierta:
		alternar()


func _poner_material(i: int) -> void:
	_mat_i = i
	material_elegido.emit(_mat_i)
	_actualizar()
	_poner_miniaturas()


## Pone en cada botón la imagen del dado 3D (renderizada una vez por material y guardada); mientras tanto queda el texto.
func _poner_miniaturas() -> void:
	if _generando or not is_inside_tree():
		return
	_generando = true
	var mat := _mat_i
	for c in TIPOS:
		var clave := "%d_%d" % [c, mat]
		if not _cache.has(clave):
			var t: Texture2D = await _renderizar(c, mat)
			if t != null:
				_cache[clave] = t
		var b: Button = _botones.get(c)
		if b != null and _cache.has(clave) and mat == _mat_i:
			b.icon = _cache[clave]
			b.text = ""
			b.add_theme_font_size_override("font_size", 1)
	_generando = false
	if mat != _mat_i:
		_poner_miniaturas()


## Imagen de un dado de `caras` en el material `mat`: un SubViewport propio con el modelo 3D, una luz y una cámara ortogonal.
func _renderizar(caras: int, mat: int) -> Texture2D:
	var vp := SubViewport.new()
	vp.size = Vector2i(128, 128)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.68, 0.62)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var luz := DirectionalLight3D.new()
	luz.light_energy = 1.1
	luz.rotation_degrees = Vector3(-50, -30, 0)
	vp.add_child(luz)
	var d := Dado.new()
	var decenas := false
	var c_real := caras
	if caras == 100 and not Dado.hay_glb("d100esfera", mat):
		c_real = 10
		decenas = true
	d.configurar(c_real, decenas, mat, true, 1.0, "")
	vp.add_child(d)
	d.rotation_degrees = Vector3(28.0, 35.0, 8.0)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.05
	cam.far = 80.0
	vp.add_child(cam)
	await get_tree().process_frame
	var caja := AABB()
	var primero := true
	for n in d.find_children("*", "VisualInstance3D", true, false):
		var vi := n as VisualInstance3D
		if vi is Label3D or vi is Light3D:
			continue
		var a: AABB = (vi.global_transform * vi.get_aabb())
		caja = a if primero else caja.merge(a)
		primero = false
	var centro := caja.get_center() if not primero else d.global_position
	var lado := maxf(maxf(caja.size.x, caja.size.y), caja.size.z) if not primero else 1.5
	cam.size = maxf(lado * 1.35, 0.1)
	cam.global_position = centro + Vector3(0.0, 0.0, 6.0)
	cam.look_at(centro)
	await get_tree().process_frame
	await get_tree().process_frame
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if img == null or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)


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
		_mat_boton.select(_mat_i)
