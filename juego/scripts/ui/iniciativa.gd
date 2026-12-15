extends PanelContainer
## Orden de turnos. poner(orden, turno, ronda, nombres) redibuja la lista.
## orden: Array de {"id": String, "valor": int}; nombres: {id: String}.

signal siguiente()
signal tirar_todos()
signal quitar(id: String)
signal ordenar(orden: Array)

## Si es false (jugadores) se ocultan los botones y los valores no se editan.
var es_master := true:
	set(v):
		es_master = v
		_repintar()

var _orden: Array = []
var _turno := 0
var _ronda := 1
var _nombres: Dictionary = {}
## true cuando vive dentro de una Ventana (sin marco propio ni título; lo pone la ventana).
var en_ventana := false

var _lista: VBoxContainer
var _etq_ronda: Label
var _pie: HBoxContainer


## Lo llama Ventana.crear(): quita el marco y el título propios.
func para_ventana() -> void:
	en_ventana = true
	if is_node_ready():
		_aplicar_marco()


func _aplicar_marco() -> void:
	if en_ventana:
		custom_minimum_size.x = 0
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		custom_minimum_size.x = 260
		add_theme_stylebox_override("panel", Estilo.caja_pergamino())


func _ready() -> void:
	_aplicar_marco()
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	add_child(col)
	var cab := HBoxContainer.new()
	col.add_child(cab)
	var t := Estilo.titulo("Iniciativa", 26)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.visible = not en_ventana
	cab.add_child(t)
	_etq_ronda = Estilo.etiqueta_versalitas("Ronda 1", 17)
	if en_ventana:
		_etq_ronda.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cab.add_child(_etq_ronda)
	col.add_child(HSeparator.new())
	_lista = VBoxContainer.new()
	_lista.add_theme_constant_override("separation", 3)
	_lista.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_lista)
	_pie = HBoxContainer.new()
	_pie.add_theme_constant_override("separation", 6)
	col.add_child(_pie)
	var todos := Button.new()
	todos.text = "Tirar todos"
	todos.icon = Catalogo.icono("dado")
	todos.add_theme_constant_override("icon_max_width", 24)
	todos.tooltip_text = "Tirar la iniciativa de todas las fichas"
	todos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	todos.pressed.connect(func(): tirar_todos.emit())
	_pie.add_child(todos)
	var sig := Button.new()
	sig.text = "Siguiente"
	sig.icon = Catalogo.icono("reaccion")
	sig.add_theme_constant_override("icon_max_width", 24)
	sig.tooltip_text = "Pasar al siguiente turno"
	sig.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sig.pressed.connect(func(): siguiente.emit())
	_pie.add_child(sig)
	_repintar()


func poner(orden: Array, turno: int, ronda: int, nombres: Dictionary) -> void:
	_orden = orden.duplicate(true)
	_turno = turno
	_ronda = ronda
	_nombres = nombres
	_repintar()


func _repintar() -> void:
	if _lista == null:
		return
	_etq_ronda.text = "Ronda %d" % _ronda
	_pie.visible = es_master
	for c in _lista.get_children():
		c.queue_free()
		_lista.remove_child(c)
	if _orden.is_empty():
		var vacio := Label.new()
		vacio.text = "Nadie en combate."
		vacio.add_theme_font_override("font", Estilo.fuente_cursiva)
		_lista.add_child(vacio)
		return
	for i in _orden.size():
		_lista.add_child(_fila(i))


func _fila(i: int) -> Control:
	var e: Dictionary = _orden[i]
	var id := str(e.get("id", ""))
	var activo := i == _turno
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Estilo.VINO if activo else Color(Estilo.PERGAMINO_OSCURO, 0.45)
	sb.border_color = Estilo.LATON if activo else Color(Estilo.LATON_OSCURO, 0.6)
	sb.set_border_width_all(2 if activo else 1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8
	sb.content_margin_right = 4
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	p.add_child(h)
	if activo:
		var marca := TextureRect.new()
		marca.texture = Catalogo.icono("movimiento")
		marca.custom_minimum_size = Vector2(24, 24)
		marca.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		marca.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		marca.tooltip_text = "Le toca"
		h.add_child(marca)
	var n := Label.new()
	n.text = str(_nombres.get(id, id))
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.clip_text = true
	n.add_theme_font_override("font", Estilo.fuente_ui_negrita if activo else Estilo.fuente_ui)
	n.add_theme_font_size_override("font_size", 18)
	n.add_theme_color_override("font_color", Estilo.PERGAMINO if activo else Estilo.TINTA)
	h.add_child(n)
	if es_master:
		var v := SpinBox.new()
		v.min_value = -5
		v.max_value = 40
		v.step = 1
		v.value = int(e.get("valor", 0))
		v.custom_minimum_size.x = 70
		v.tooltip_text = "Valor de iniciativa"
		v.value_changed.connect(func(x: float): _valor_cambiado(id, int(x)))
		h.add_child(v)
		var q := Button.new()
		q.text = "×"
		q.tooltip_text = "Quitar del combate"
		q.focus_mode = Control.FOCUS_NONE
		q.pressed.connect(func(): quitar.emit(id))
		h.add_child(q)
	else:
		var vl := Label.new()
		vl.text = str(int(e.get("valor", 0)))
		vl.add_theme_font_override("font", Estilo.fuente_titulo)
		vl.add_theme_font_size_override("font_size", 22)
		vl.add_theme_color_override("font_color", Estilo.LATON_CLARO if activo else Estilo.VINO)
		h.add_child(vl)
	return p


func _valor_cambiado(id: String, valor: int) -> void:
	for e in _orden:
		if str(e.get("id", "")) == id:
			e["valor"] = valor
	var turno_id := ""
	if _turno >= 0 and _turno < _orden.size():
		turno_id = str(_orden[_turno].get("id", ""))
	_orden.sort_custom(func(a, b): return int(a.get("valor", 0)) > int(b.get("valor", 0)))
	if turno_id != "":
		for i in _orden.size():
			if str(_orden[i].get("id", "")) == turno_id:
				_turno = i
	ordenar.emit(_orden.duplicate(true))
