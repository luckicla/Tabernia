extends PanelContainer
## Lo que ve un jugador al pulsar una ficha o un objeto que no es suyo: nombre, retrato y solo lo que el master haya mostrado.
## Por defecto: nombre, salud aproximada ("ileso / herido / malherido / casi muerto") y estados.
## datos["revelado"] puede contener "ca", "pg" y "ficha" (ficha completa del bestiario).
## Los aliados (tipo "pj") enseñan siempre CA y PG.
## Señales: pedir_abrir (la ventana se abre sola), ver_ficha(bestiario_id, datos).

signal pedir_abrir()
signal ver_ficha(bestiario_id: String, datos: Dictionary)
## El master cambia qué se muestra de un objeto.
signal objeto_cambiado(objeto: Dictionary)

var _cuerpo: VBoxContainer
var _retrato: TextureRect
var _nombre: Label
var _tipo: Label
var _lineas: VBoxContainer
var _boton: Button
var _actual: Dictionary = {}
var en_ventana := false


func para_ventana() -> void:
	en_ventana = true


static func salud_aproximada(f: Dictionary) -> String:
	var mx := int(f.get("pg_max", 0))
	if mx <= 0:
		return ""
	var pg := int(f.get("pg", 0))
	if pg <= 0:
		return "derrotado"
	var r := float(pg) / float(mx)
	if r >= 1.0:
		return "ileso"
	if r > 0.5:
		return "herido"
	if r > 0.25:
		return "malherido"
	return "casi muerto"


static func revelado(f: Dictionary, clave: String) -> bool:
	if str(f.get("tipo", "pnj")) == "pj" and clave != "ficha":
		return true
	var r = f.get("revelado", [])
	return typeof(r) == TYPE_ARRAY and (r as Array).has(clave)


func _ready() -> void:
	if en_ventana:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		add_theme_stylebox_override("panel", Estilo.caja_pergamino())
	_cuerpo = VBoxContainer.new()
	_cuerpo.add_theme_constant_override("separation", 6)
	add_child(_cuerpo)
	_retrato = TextureRect.new()
	_retrato.custom_minimum_size = Vector2(0, 150)
	_retrato.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_retrato.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_cuerpo.add_child(_retrato)
	_nombre = Label.new()
	_nombre.add_theme_font_override("font", Estilo.fuente_titulo)
	_nombre.add_theme_font_size_override("font_size", 28)
	_nombre.add_theme_color_override("font_color", Estilo.TINTA)
	_nombre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nombre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cuerpo.add_child(_nombre)
	_tipo = Label.new()
	_tipo.add_theme_font_override("font", Estilo.fuente_cursiva)
	_tipo.add_theme_font_size_override("font_size", 17)
	_tipo.add_theme_color_override("font_color", Estilo.TINTA_SUAVE)
	_tipo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cuerpo.add_child(_tipo)
	_cuerpo.add_child(HSeparator.new())
	_lineas = VBoxContainer.new()
	_lineas.add_theme_constant_override("separation", 4)
	_cuerpo.add_child(_lineas)
	_boton = Button.new()
	_boton.text = "Ver ficha completa"
	_boton.pressed.connect(func() -> void: ver_ficha.emit(str(_actual.get("bestiario", "")), _actual))
	_cuerpo.add_child(_boton)
	_boton.visible = false
	visible = false


func _linea(rotulo: String, valor: String, color: Color = Estilo.TINTA) -> void:
	var fila := HBoxContainer.new()
	var a := Label.new()
	a.text = rotulo
	a.add_theme_font_override("font", Estilo.fuente_ui_negrita)
	a.add_theme_font_size_override("font_size", 17)
	a.add_theme_color_override("font_color", Estilo.VINO)
	a.custom_minimum_size.x = 84
	fila.add_child(a)
	var b := Label.new()
	b.text = valor
	b.add_theme_font_override("font", Estilo.fuente_ui)
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_color_override("font_color", color)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fila.add_child(b)
	_lineas.add_child(fila)


func _limpiar() -> void:
	for c in _lineas.get_children():
		_lineas.remove_child(c)
		c.queue_free()


## Ficha de la mesa vista por un jugador.
func mostrar_ficha(_id: String, f: Dictionary, textura: Texture2D = null) -> void:
	_actual = f
	_limpiar()
	_retrato.texture = textura
	_retrato.visible = textura != null
	_nombre.text = str(f.get("nombre", "?"))
	_tipo.text = {"pj": "Aliado", "pnj": "Personaje", "enemigo": "Criatura"}.get(str(f.get("tipo", "pnj")), "")
	if revelado(f, "pg"):
		_linea("Puntos de golpe", "%d / %d" % [int(f.get("pg", 0)), int(f.get("pg_max", 0))])
	else:
		var s := salud_aproximada(f)
		if s != "":
			_linea("Salud", s, Estilo.VINO if s in ["malherido", "casi muerto", "derrotado"] else Estilo.TINTA)
	if revelado(f, "ca"):
		_linea("Clase de armadura", str(int(f.get("ca", 10))))
	var estados: Array = f.get("estados", []) if typeof(f.get("estados")) == TYPE_ARRAY else []
	if not estados.is_empty():
		_linea("Estados", ", ".join(PackedStringArray(estados.map(func(e): return str(e).capitalize()))))
	if str(f.get("descripcion", "")) != "":
		_linea("", str(f["descripcion"]))
	_boton.visible = revelado(f, "ficha") and str(f.get("bestiario", "")) != ""
	visible = true
	pedir_abrir.emit()


## Objeto del mapa (muebles, cofres...) visto por un jugador. datos: {nombre, modelo, desc, stats:{...}, revelado:[...]}.
func mostrar_objeto(o: Dictionary, editable: bool = false) -> void:
	_actual = o
	_limpiar()
	_retrato.texture = null
	_retrato.visible = false
	var nombre := str(o.get("nombre", ""))
	if nombre == "":
		nombre = str(o.get("modelo", "Objeto")).replace("_", " ").replace("-", " ").capitalize()
	_nombre.text = nombre
	_tipo.text = "Objeto"
	if str(o.get("desc", "")) != "":
		_linea("", str(o["desc"]))
	var rev = o.get("revelado", [])
	var visible_stats: bool = typeof(rev) == TYPE_ARRAY and (rev as Array).has("ficha")
	if visible_stats and typeof(o.get("stats")) == TYPE_DICTIONARY:
		for k in o["stats"]:
			_linea(str(k).capitalize(), str(o["stats"][k]))
	elif str(o.get("desc", "")) == "":
		_linea("", "No hay nada especial que ver.")
	if editable:
		var cb := CheckBox.new()
		cb.text = "Mostrar sus detalles a los jugadores"
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			cb.add_theme_color_override(c, Estilo.TINTA)
		var r2: Array = rev if typeof(rev) == TYPE_ARRAY else []
		cb.set_pressed_no_signal(r2.has("ficha"))
		cb.toggled.connect(func(p: bool) -> void:
			var lista: Array = o.get("revelado", []) if typeof(o.get("revelado")) == TYPE_ARRAY else []
			lista.erase("ficha")
			if p:
				lista.append("ficha")
			o["revelado"] = lista
			objeto_cambiado.emit(o))
		_lineas.add_child(cb)
	_boton.visible = false
	visible = true
	pedir_abrir.emit()
