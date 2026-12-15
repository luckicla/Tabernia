extends VBoxContainer
## Base de las ventanas del creador: piezas de interfaz con el estilo antiguo (pergamino y latón) y enlace con el editor.
## Cada ventana hereda de esta clase, se construye en _construir() y se pone al día en refrescar().

var editor: Node = null
var _sync: bool = false


func _init() -> void:
	add_theme_constant_override("separation", 7)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func vincular(ed: Node) -> void:
	editor = ed
	_construir()
	refrescar()


func _construir() -> void:
	pass


func refrescar() -> void:
	pass


# ------------------------------------------------------------------ piezas
func etq(t: String, tam: int = 15, atenuada: bool = false) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", tam)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size.x = 120
	if atenuada:
		l.add_theme_color_override("font_color", Color(Estilo.TINTA, 0.7))
	return l


func seccion(t: String) -> Label:
	return Estilo.etiqueta_versalitas(t, 16)


func boton(t: String, cb: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.tooltip_text = tip
	b.pressed.connect(cb)
	return b


func fila(t: String, c: Control, ancho_etq: int = 100) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 15)
	l.custom_minimum_size.x = ancho_etq
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(c)
	return h


func spin(mn: float, mx: float, paso: float, valor: float, cb: Callable) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = mn
	s.max_value = mx
	s.step = paso
	s.value = valor
	s.value_changed.connect(func(v: float) -> void:
		if not _sync:
			cb.call(v))
	return s


func slider(mn: float, mx: float, paso: float, valor: float, cb: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = paso
	s.value = valor
	s.custom_minimum_size = Vector2(0, 22)
	s.focus_mode = Control.FOCUS_NONE
	s.value_changed.connect(func(v: float) -> void:
		if not _sync:
			cb.call(v))
	return s


func check(t: String, valor: bool, cb: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = t
	c.button_pressed = valor
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(func(v: bool) -> void:
		if not _sync:
			cb.call(v))
	return c


## items: [[valor, texto], ...]
func opcion(items: Array, actual: Variant, cb: Callable) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	for i in items.size():
		o.add_item(str(items[i][1]))
		o.set_item_metadata(i, items[i][0])
		if items[i][0] == actual:
			o.select(i)
	o.item_selected.connect(func(i: int) -> void:
		if not _sync:
			cb.call(o.get_item_metadata(i)))
	return o


func color(c: Color, cb: Callable) -> ColorPickerButton:
	var cb2 := ColorPickerButton.new()
	cb2.color = c
	cb2.edit_alpha = false
	cb2.custom_minimum_size = Vector2(0, 28)
	cb2.focus_mode = Control.FOCUS_NONE
	cb2.color_changed.connect(func(col: Color) -> void:
		if not _sync:
			cb.call("#" + col.to_html(false)))
	return cb2


func poner_opcion(o: OptionButton, valor: Variant) -> void:
	for i in o.item_count:
		if str(o.get_item_metadata(i)) == str(valor):
			o.select(i)
			return


func estilizar_lista(il: ItemList) -> void:
	il.add_theme_stylebox_override("panel", Estilo.caja(Estilo.PERGAMINO_CLARO, Estilo.LATON_OSCURO, 2, 3))
	il.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	il.add_theme_stylebox_override("selected", Estilo.caja(Estilo.VINO, Estilo.LATON, 2, 3))
	il.add_theme_stylebox_override("selected_focus", Estilo.caja(Estilo.VINO, Estilo.LATON, 2, 3))
	il.add_theme_stylebox_override("hovered", Estilo.caja(Color(Estilo.LATON, 0.35), Color(0, 0, 0, 0), 0, 3))
	il.add_theme_color_override("font_color", Estilo.TINTA)
	il.add_theme_color_override("font_selected_color", Estilo.PERGAMINO)
	il.add_theme_color_override("font_hovered_color", Estilo.TINTA)
	il.add_theme_font_override("font", Estilo.fuente_ui)
	il.add_theme_font_size_override("font_size", 14)
	il.add_theme_constant_override("icon_margin", 3)
	il.add_theme_constant_override("h_separation", 6)
	il.add_theme_constant_override("v_separation", 6)
	il.icon_mode = ItemList.ICON_MODE_TOP
	il.fixed_icon_size = Vector2i(56, 56)
	il.max_text_lines = 2
	il.same_column_width = true
	il.max_columns = 0
	il.select_mode = ItemList.SELECT_SINGLE
	il.allow_reselect = true
	il.size_flags_horizontal = Control.SIZE_EXPAND_FILL


var _swatches: Dictionary = {}


func swatch(col: Color) -> Texture2D:
	var k := col.to_html()
	if _swatches.has(k):
		return _swatches[k]
	var im := Image.create(48, 48, false, Image.FORMAT_RGBA8)
	im.fill(Estilo.TINTA)
	im.fill_rect(Rect2i(2, 2, 44, 44), col)
	im.fill_rect(Rect2i(2, 2, 44, 3), col.lightened(0.25))
	var t := ImageTexture.create_from_image(im)
	_swatches[k] = t
	return t
