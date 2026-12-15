extends VBoxContainer
## Paleta de texturas del Pintor de mundos: las 4 capas del terreno (lo que el terreno admite por rendimiento) con su miniatura,
## cuánto terreno ocupan y cuál se pinta, y debajo todas las texturas del paquete (terreno, caminos y suelos de exterior).
## Pulsar una capa la elige para pintar; pulsar una textura la pone en la capa elegida.

const PM := preload("res://scripts/mundo/pintor_mundo.gd")
const T := preload("res://scripts/mundo/pintor_tipos.gd")

signal capa_elegida(capa: int)
signal textura_cambiada(capa: int, id: String)

var modelo: PM = null
var capa := 0
var _slots: Array = []
var _barras: Array = []
var _nombres: Array = []
var _miniaturas: Array = []
var _rejilla: GridContainer
var _busca: LineEdit
var _botones_mat: Dictionary = {}   # id -> Button
var _usos_etq: Label


func _init() -> void:
	add_theme_constant_override("separation", 6)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func construir(m: PM) -> void:
	modelo = m
	for h in get_children():
		h.queue_free()
	_slots.clear()
	_barras.clear()
	_nombres.clear()
	_miniaturas.clear()
	_botones_mat.clear()
	var tit := Estilo.etiqueta_versalitas("Capas del terreno (4)", 16)
	add_child(tit)
	var ayuda := Label.new()
	ayuda.text = "Por rendimiento el terreno mezcla 4 texturas. Elige una capa para pintarla y, debajo, qué textura lleva."
	ayuda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ayuda.add_theme_font_size_override("font_size", 13)
	add_child(ayuda)
	var grupo := ButtonGroup.new()
	for i in 4:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grupo
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 66)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 54)
		b.button_pressed = i == capa
		b.pressed.connect(func() -> void:
			capa = i
			capa_elegida.emit(i)
			_marcar_uso())
		add_child(b)
		_slots.append(b)
	_usos_etq = Label.new()
	_usos_etq.add_theme_font_size_override("font_size", 13)
	_usos_etq.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_usos_etq)
	var sep := HSeparator.new()
	add_child(sep)
	add_child(Estilo.etiqueta_versalitas("Texturas disponibles", 16))
	_busca = LineEdit.new()
	_busca.placeholder_text = "Buscar (hierba, roca, arena...)"
	_busca.text_changed.connect(func(_t: String) -> void: _filtrar())
	add_child(_busca)
	_rejilla = GridContainer.new()
	_rejilla.columns = 4
	_rejilla.add_theme_constant_override("h_separation", 4)
	_rejilla.add_theme_constant_override("v_separation", 4)
	add_child(_rejilla)
	var rec := PM._recursos()
	var lista: Array = []
	if rec != null and rec.has_method("materiales"):
		for cat: String in ["terreno", "camino"]:
			for e in rec.call("materiales", cat):
				lista.append(e)
	if lista.is_empty():
		var l := Label.new()
		l.text = "No hay paquete de recursos: el terreno usa colores lisos."
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(l)
	for e: Dictionary in lista:
		var id := str(e.get("id", ""))
		var bm := Button.new()
		bm.focus_mode = Control.FOCUS_NONE
		bm.custom_minimum_size = Vector2(70, 70)
		bm.expand_icon = true
		bm.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bm.add_theme_constant_override("icon_max_width", 62)
		bm.tooltip_text = "%s" % str(e.get("nombre", id))
		var tx: Texture2D = rec.call("miniatura", id) if rec != null else null
		if tx != null:
			bm.icon = tx
		else:
			bm.text = str(e.get("nombre", id)).left(8)
		bm.set_meta("nombre", str(e.get("nombre", id)).to_lower())
		bm.pressed.connect(func() -> void:
			modelo.poner_material_capa(capa, id)
			textura_cambiada.emit(capa, id)
			refrescar())
		_rejilla.add_child(bm)
		_botones_mat[id] = bm
	refrescar()


func _filtrar() -> void:
	var q := _busca.text.strip_edges().to_lower()
	for id: String in _botones_mat:
		var b: Button = _botones_mat[id]
		b.visible = q == "" or str(b.get_meta("nombre")).contains(q) or id.contains(q)


## Pone al día miniaturas, nombres y porcentajes de uso.
func refrescar() -> void:
	if modelo == null or _slots.is_empty():
		return
	var rec := PM._recursos()
	var uso: Array = modelo.uso_capas()
	for i in 4:
		var id := str(modelo.capas_mat.get(T.CLAVES_CAPA[i], ""))
		var b: Button = _slots[i]
		var nombre := id
		if rec != null and id != "":
			nombre = str(rec.call("datos_material", id).get("nombre", id))
			var tx: Texture2D = rec.call("miniatura", id)
			if tx != null:
				b.icon = tx
		b.text = "  Capa %d: %s\n  %s - en uso: %d %%" % [i + 1, T.NOMBRES_CAPA[i], nombre if nombre != "" else "color liso", roundi(float(uso[i]) * 100.0)]
		b.modulate = Color.WHITE if float(uso[i]) > 0.002 else Color(1, 1, 1, 0.75)
	_usos_etq.text = "Terreno sin pintar (automático por pendiente y altura): %d %%" % roundi(float(uso[4]) * 100.0)
	_marcar_uso()


func _marcar_uso() -> void:
	for id: String in _botones_mat:
		var b: Button = _botones_mat[id]
		var capa_de := -1
		for i in 4:
			if str(modelo.capas_mat.get(T.CLAVES_CAPA[i], "")) == id:
				capa_de = i
		if capa_de >= 0:
			b.add_theme_stylebox_override("normal", Estilo.caja(Estilo.LATON_BOTON if capa_de != capa else Estilo.VINO, Estilo.LATON_CLARO, 3, 4))
			b.text = ""
			b.tooltip_text = "%s (capa %d)" % [str(b.get_meta("nombre")).capitalize(), capa_de + 1]
		else:
			b.remove_theme_stylebox_override("normal")
			b.tooltip_text = str(b.get_meta("nombre")).capitalize()
