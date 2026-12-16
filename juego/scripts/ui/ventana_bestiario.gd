class_name VentanaBestiario
extends VBoxContainer
## Bestiario del SRD 5.2 con buscador y filtros por VD y tipo. Es el contenido de una Ventana.
## VentanaBestiario.abrir(es_master) lo abre (o lo trae al frente) y devuelve la Ventana.
## Señales:
##   anadir(id)                 "Añadir a la mesa" (botón de la fila o de la ficha abierta)
##   tirada(formula, etiqueta)  reenviada desde las fichas de criatura que se abran desde aquí

signal anadir(id: String)
signal tirada(texto_formula: String, etiqueta: String)

const MAX_FILAS := 60
const VALORES_VD := [0.0, 0.125, 0.25, 0.5, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 13.0, 14.0,
	15.0, 16.0, 17.0, 18.0, 19.0, 20.0, 21.0, 22.0, 23.0, 24.0, 25.0, 26.0, 30.0]

var es_master := true

var _buscador: LineEdit
var _tipo: OptionButton
var _vd_min: OptionButton
var _vd_max: OptionButton
var _cuenta: Label
var _lista: VBoxContainer


static func abrir(master: bool = true, al_anadir: Callable = Callable(), al_tirar: Callable = Callable()) -> Ventana:
	var existente := Ventana.buscar("bestiario")
	if existente != null:
		existente.abrir()
		return existente
	var c := VentanaBestiario.new()
	c.es_master = master
	if al_anadir.is_valid():
		c.anadir.connect(al_anadir)
	if al_tirar.is_valid():
		c.tirada.connect(al_tirar)
	var v := Ventana.crear("bestiario", "Bestiario", c, "reglas")
	v.tam_defecto = Vector2(430, 600)
	v.tam_min = Vector2(340, 300)
	v.abrir()
	return v


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	_buscador = LineEdit.new()
	_buscador.placeholder_text = "Buscar criatura: trasgo, dragón, lobo..."
	_buscador.clear_button_enabled = true
	_buscador.text_changed.connect(func(_t: String) -> void: _buscar())
	add_child(_buscador)

	var f := HBoxContainer.new()
	f.add_theme_constant_override("separation", 6)
	add_child(f)
	_tipo = OptionButton.new()
	_tipo.add_item("Todos los tipos")
	_tipo.set_item_metadata(0, "")
	for t in Bestiario.tipos():
		_tipo.add_item(str(t[1]))
		_tipo.set_item_metadata(_tipo.item_count - 1, str(t[0]))
	_tipo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tipo.item_selected.connect(func(_i: int) -> void: _buscar())
	f.add_child(_tipo)
	_vd_min = _selector_vd("VD desde")
	f.add_child(_vd_min)
	_vd_max = _selector_vd("VD hasta")
	f.add_child(_vd_max)

	_cuenta = Label.new()
	_cuenta.add_theme_font_override("font", Estilo.fuente_cursiva)
	add_child(_cuenta)

	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.custom_minimum_size.y = 120
	add_child(sc)
	_lista = VBoxContainer.new()
	_lista.add_theme_constant_override("separation", 4)
	_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_lista)
	_buscar()


func _selector_vd(rotulo: String) -> OptionButton:
	var o := OptionButton.new()
	o.add_item(rotulo)
	o.set_item_metadata(0, -1.0)
	for v in VALORES_VD:
		o.add_item(_texto_vd(v))
		o.set_item_metadata(o.item_count - 1, v)
	o.tooltip_text = rotulo
	o.item_selected.connect(func(_i: int) -> void: _buscar())
	return o


func _texto_vd(v: float) -> String:
	if v == 0.125:
		return "1/8"
	if v == 0.25:
		return "1/4"
	if v == 0.5:
		return "1/2"
	return str(int(v))


func _buscar() -> void:
	var tipo := str(_tipo.get_item_metadata(maxi(_tipo.selected, 0)))
	var mn := float(_vd_min.get_item_metadata(maxi(_vd_min.selected, 0)))
	var mx := float(_vd_max.get_item_metadata(maxi(_vd_max.selected, 0)))
	var res := Bestiario.buscar(_buscador.text, mn, mx, tipo)
	res.sort_custom(func(a, b): return float(a["vd_num"]) < float(b["vd_num"]) if a["vd_num"] != b["vd_num"] else str(a["nombre"]) < str(b["nombre"]))
	for c in _lista.get_children():
		c.queue_free()
		_lista.remove_child(c)
	var n := 0
	for c in res:
		if n >= MAX_FILAS:
			break
		_lista.add_child(_fila(c))
		n += 1
	if res.is_empty():
		_cuenta.text = "No hay criaturas que coincidan."
	elif res.size() > MAX_FILAS:
		_cuenta.text = "Mostrando %d de %d. Afina la búsqueda." % [MAX_FILAS, res.size()]
	else:
		_cuenta.text = "%d criaturas." % res.size()


func _fila(c: Dictionary) -> Control:
	var p := PanelContainer.new()
	var normal := Estilo.caja(Color(Estilo.PERGAMINO_OSCURO, 0.5), Estilo.LATON_OSCURO, 1, 4)
	normal.set_content_margin_all(5)
	var encima := Estilo.caja(Color(Estilo.LATON, 0.55), Estilo.VINO, 2, 4)
	encima.set_content_margin_all(5)
	p.add_theme_stylebox_override("panel", normal)
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	p.tooltip_text = "Abrir la ficha de %s" % c["nombre"]
	p.mouse_entered.connect(func() -> void: p.add_theme_stylebox_override("panel", encima))
	p.mouse_exited.connect(func() -> void: p.add_theme_stylebox_override("panel", normal))
	p.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and not ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and Rect2(Vector2.ZERO, p.size).has_point(ev.position):
			_abrir_ficha(str(c["id"])))     # al soltar: si se ha arrastrado, no es un clic
	if es_master:
		p.tooltip_text = "Clic: abrir su ficha. Arrástrala al mapa para ponerla donde quieras."
		p.set_drag_forwarding(func(_pos: Vector2) -> Variant:
			var m3: Dictionary = Recursos.criatura_de_bestiario(str(c["id"]))
			var mini: Texture2D = Recursos.miniatura(Recursos.modelo_criatura(str(m3.get("modelo", "")), int(m3.get("variante", 1)))) if not m3.is_empty() else null
			var tr := TextureRect.new()
			tr.texture = mini if mini != null else Catalogo.icono(VentanaCriatura.icono_tipo(str(c["tipo_clave"])))
			tr.custom_minimum_size = Vector2(72, 72)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.modulate = Color(1, 1, 1, 0.8)
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			p.set_drag_preview(tr)
			return {"tipo": "criatura_bestiario", "id": str(c["id"])}, Callable(), Callable())
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	p.add_child(h)
	var ico := TextureRect.new()
	ico.texture = Catalogo.icono(VentanaCriatura.icono_tipo(str(c["tipo_clave"])))
	ico.custom_minimum_size = Vector2(38, 38)
	ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ico)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var n := Label.new()
	n.text = str(c["nombre"])
	n.clip_text = true
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.add_theme_font_override("font", Estilo.fuente_ui_negrita)
	n.add_theme_font_size_override("font_size", 18)
	v.add_child(n)
	var s := Label.new()
	s.text = "VD %s  ·  %s %s  ·  CA %d  ·  PG %d" % [c["vd"], c["tamano"], str(c["tipo"]).to_lower(), int(c["ca"]), int(c["pg"])]
	s.clip_text = true
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_theme_font_override("font", Estilo.fuente_ui)
	s.add_theme_font_size_override("font_size", 14)
	v.add_child(s)
	if es_master:
		var b := Button.new()
		b.text = "Añadir"
		b.icon = Catalogo.icono("invitar")
		b.add_theme_constant_override("icon_max_width", 20)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Añadir a la mesa"
		b.pressed.connect(func() -> void: anadir.emit(str(c["id"])))
		h.add_child(b)
	return p


func _abrir_ficha(id: String) -> void:
	var d := Bestiario.criatura(id)
	if d.is_empty():
		return
	VentanaCriatura.abrir(d, es_master, es_master,
		func(f: String, e: String) -> void: tirada.emit(f, e), Callable(),
		func(i: String) -> void: anadir.emit(i))
