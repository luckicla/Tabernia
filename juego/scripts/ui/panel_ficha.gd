extends PanelContainer
## Edita la ficha seleccionada en la mesa. Sin red: solo señales.
## datos: {nombre, tipo, pg, pg_max, ca, estados:[...], oculto, mult_dano, agotamiento}
## dano(id, cantidad, tipo) usa la clave del tipo sin tildes ("acido", "relampago"...).

signal cambiado(id: String, datos: Dictionary)
signal dano(id: String, cantidad: int, tipo: String)
signal curar(id: String, cantidad: int)
signal borrar(id: String)
## La ventana que contiene este panel se abre al oír esto (mostrar() lo emite siempre).
signal pedir_abrir()
## El master pide la ficha completa de la criatura (si viene del bestiario).
signal abrir_ficha(id: String)

## true cuando vive dentro de una Ventana (sin marco propio).
var en_ventana := false

const ESTADOS := [
	["agarrado", "Agarrado"], ["apresado", "Apresado"], ["asustado", "Asustado"],
	["aturdido", "Aturdido"], ["cegado", "Cegado"], ["derribado", "Derribado"],
	["encantado", "Encantado"], ["envenenado", "Envenenado"], ["ensordecido", "Ensordecido"],
	["incapacitado", "Incapacitado"], ["inconsciente", "Inconsciente"], ["invisible", "Invisible"],
	["paralizado", "Paralizado"], ["petrificado", "Petrificado"],
]
const TIPOS_DANO := [
	["acido", "Ácido"], ["contundente", "Contundente"], ["cortante", "Cortante"], ["frio", "Frío"],
	["fuego", "Fuego"], ["fuerza", "Fuerza"], ["necrotico", "Necrótico"], ["perforante", "Perforante"],
	["psiquico", "Psíquico"], ["radiante", "Radiante"], ["relampago", "Relámpago"],
	["trueno", "Trueno"], ["veneno", "Veneno"],
]
const TIPOS_FICHA := [["pj", "Jugador"], ["pnj", "PNJ"], ["enemigo", "Enemigo"]]

## Modo sencillo (por defecto): del personaje solo se ve el retrato, el nombre, Oculto y Borrar. Lo demás, con "Todas las opciones".
var sencillo := true
signal modo_sencillo_pedido(activo: bool)
signal cambiar_imagen(id: String)
signal cambiar_modelo(id: String)

var _fila_aspecto: HBoxContainer

var _avanzado: Array[Control] = []
var _b_modo: Button
var _id := ""
var _datos: Dictionary = {}
var _editable := false
var _cargando := false

var _nombre: LineEdit
var _tipo: OptionButton
var _barra: ProgressBar
var _pg: SpinBox
var _pg_max: SpinBox
var _ca: SpinBox
var _mult: SpinBox
var _oculto: CheckBox
var _agot: SpinBox
var _estados: Dictionary = {}
var _cantidad: SpinBox
var _tipo_dano: OptionButton
var _fila_master: Control
var _fila_dano: Control
var _boton_borrar: Button
var _fila_revelar: Control
var _revelar: Dictionary = {}
var _boton_completa: Button


## Lo llama Ventana.crear(): quita el marco propio.
func para_ventana() -> void:
	en_ventana = true


func _ready() -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	add_child(col)
	if en_ventana:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		custom_minimum_size.x = 320
		add_theme_stylebox_override("panel", _caja_compacta())

	_nombre = LineEdit.new()
	_nombre.placeholder_text = "Nombre"
	_nombre.add_theme_font_override("font", Estilo.fuente_titulo)
	_nombre.add_theme_font_size_override("font_size", 24)
	_nombre.text_submitted.connect(func(_t): _emitir())
	_nombre.focus_exited.connect(_emitir)
	col.add_child(_nombre)

	# PG con barra
	var f_pg := HBoxContainer.new()
	f_pg.add_theme_constant_override("separation", 6)
	col.add_child(f_pg)
	f_pg.add_child(_etq("PG"))
	_pg = _spin(-999, 9999, 1)
	_pg.tooltip_text = "Puntos de golpe actuales"
	_pg.value_changed.connect(func(_v): _emitir())
	f_pg.add_child(_pg)
	f_pg.add_child(_etq("/"))
	_pg_max = _spin(1, 9999, 1)
	_pg_max.tooltip_text = "Puntos de golpe máximos"
	_pg_max.value_changed.connect(func(_v): _emitir())
	f_pg.add_child(_pg_max)
	_barra = ProgressBar.new()
	_barra.show_percentage = false
	_barra.custom_minimum_size.y = 14
	col.add_child(_barra)

	# CA y multiplicador
	var f_ca := HBoxContainer.new()
	f_ca.add_theme_constant_override("separation", 6)
	col.add_child(f_ca)
	f_ca.add_child(_etq("CA"))
	_ca = _spin(0, 40, 1)
	_ca.tooltip_text = "Clase de armadura"
	_ca.value_changed.connect(func(_v): _emitir())
	f_ca.add_child(_ca)
	_fila_master = HBoxContainer.new()
	_fila_master.add_theme_constant_override("separation", 6)
	f_ca.add_child(_fila_master)
	var mult_etq := _etq("Daño ×")
	_fila_master.add_child(mult_etq)
	_mult = _spin(0, 10, 0.25)
	_mult.tooltip_text = "Multiplicador del daño que recibe (0 = inmune, 0,5 = resistente, 2 = vulnerable)"
	_mult.value_changed.connect(func(_v): _emitir())
	_fila_master.add_child(_mult)

	# Tipo y oculto
	var f_tipo := HBoxContainer.new()
	f_tipo.add_theme_constant_override("separation", 6)
	col.add_child(f_tipo)
	_tipo = OptionButton.new()
	for t in TIPOS_FICHA:
		_tipo.add_item(t[1])
		_tipo.set_item_metadata(_tipo.item_count - 1, t[0])
	_tipo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tipo.tooltip_text = "Tipo de ficha"
	_tipo.item_selected.connect(func(_i): _emitir())
	f_tipo.add_child(_tipo)
	_oculto = CheckBox.new()
	_oculto.text = "Oculto"
	_oculto.tooltip_text = "Los jugadores no ven esta ficha"
	_oculto.toggled.connect(func(_b): _emitir())
	f_tipo.add_child(_oculto)

	_fila_revelar = VBoxContainer.new()
	col.add_child(_fila_revelar)
	_fila_revelar.add_child(Estilo.etiqueta_versalitas("Mostrar a los jugadores", 16))
	var f_rev := HBoxContainer.new()
	f_rev.add_theme_constant_override("separation", 8)
	_fila_revelar.add_child(f_rev)
	for r in [["ca", "CA", "Los jugadores ven su clase de armadura"], ["pg", "PG", "Los jugadores ven sus puntos de golpe exactos"], ["ficha", "Ficha", "Los jugadores pueden abrir su ficha completa"]]:
		var cb := CheckBox.new()
		cb.text = r[1]
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			cb.add_theme_color_override(c, Estilo.TINTA)
		cb.tooltip_text = r[2]
		cb.toggled.connect(func(_b): _emitir())
		f_rev.add_child(cb)
		_revelar[r[0]] = cb
	_boton_completa = Button.new()
	_boton_completa.text = "Abrir ficha completa"
	_boton_completa.pressed.connect(func(): abrir_ficha.emit(_id))
	_fila_revelar.add_child(_boton_completa)

	col.add_child(Estilo.etiqueta_versalitas("Estados", 16))
	var cuadricula := GridContainer.new()
	cuadricula.columns = 7
	cuadricula.add_theme_constant_override("h_separation", 6)
	cuadricula.add_theme_constant_override("h_separation", 4)
	cuadricula.add_theme_constant_override("v_separation", 4)
	col.add_child(cuadricula)
	for e in ESTADOS:
		var b := Estilo.boton_icono(e[0], e[1], 36)
		b.toggle_mode = true
		b.toggled.connect(func(_p): _emitir())
		cuadricula.add_child(b)
		_estados[e[0]] = b
	var f_ag := HBoxContainer.new()
	f_ag.add_theme_constant_override("separation", 6)
	col.add_child(f_ag)
	var ico_ag := TextureRect.new()
	ico_ag.texture = Catalogo.icono("agotamiento")
	ico_ag.custom_minimum_size = Vector2(30, 30)
	ico_ag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ico_ag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ico_ag.tooltip_text = "Agotamiento (0 a 6)"
	ico_ag.mouse_filter = Control.MOUSE_FILTER_PASS
	f_ag.add_child(ico_ag)
	f_ag.add_child(_etq("Agotamiento"))
	_agot = _spin(0, 6, 1)
	_agot.tooltip_text = "Niveles de agotamiento (0 a 6)"
	_agot.value_changed.connect(func(_v): _emitir())
	f_ag.add_child(_agot)

	# Daño y curación
	_fila_dano = VBoxContainer.new()
	_fila_dano.add_theme_constant_override("separation", 6)
	col.add_child(_fila_dano)
	_fila_dano.add_child(Estilo.etiqueta_versalitas("Daño y curación", 16))
	var f_d := HBoxContainer.new()
	f_d.add_theme_constant_override("separation", 6)
	_fila_dano.add_child(f_d)
	_cantidad = _spin(0, 9999, 1)
	_cantidad.custom_minimum_size.x = 84
	_cantidad.tooltip_text = "Cantidad"
	f_d.add_child(_cantidad)
	_tipo_dano = OptionButton.new()
	_tipo_dano.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tipo_dano.tooltip_text = "Tipo de daño"
	_tipo_dano.add_theme_constant_override("icon_max_width", 22)
	for t in TIPOS_DANO:
		_tipo_dano.add_icon_item(Catalogo.icono(t[0]), t[1])
		_tipo_dano.set_item_metadata(_tipo_dano.item_count - 1, t[0])
	f_d.add_child(_tipo_dano)
	var f_b := HBoxContainer.new()
	f_b.add_theme_constant_override("separation", 6)
	_fila_dano.add_child(f_b)
	var b_d := Button.new()
	b_d.text = "Dañar"
	b_d.icon = Catalogo.icono("atacar")
	b_d.add_theme_constant_override("icon_max_width", 24)
	b_d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_d.pressed.connect(_al_danar)
	f_b.add_child(b_d)
	var b_c := Button.new()
	b_c.text = "Curar"
	b_c.icon = Catalogo.icono("ayudar")
	b_c.add_theme_constant_override("icon_max_width", 24)
	b_c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_c.pressed.connect(_al_curar)
	f_b.add_child(b_c)

	# todo lo que no sea nombre, tipo y oculto es del modo completo
	for c in col.get_children():
		if c != _nombre and c != f_tipo:
			_avanzado.append(c)
	_fila_aspecto = HBoxContainer.new()
	_fila_aspecto.add_theme_constant_override("separation", 6)
	col.add_child(_fila_aspecto)
	for t: Array in [["Imagen...", "Pon una imagen tuya a esta ficha", func() -> void: cambiar_imagen.emit(_id)], ["Modelo 3D...", "Elige el modelo 3D de esta ficha", func() -> void: cambiar_modelo.emit(_id)]]:
		var ba := Button.new()
		ba.text = t[0]
		ba.tooltip_text = t[1]
		ba.focus_mode = Control.FOCUS_NONE
		ba.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ba.pressed.connect(t[2])
		_fila_aspecto.add_child(ba)
	_b_modo = Button.new()
	_b_modo.focus_mode = Control.FOCUS_NONE
	_b_modo.pressed.connect(func() -> void: modo_sencillo_pedido.emit(not sencillo))
	col.add_child(_b_modo)
	_boton_borrar = Button.new()
	_boton_borrar.text = "Borrar ficha"
	_boton_borrar.tooltip_text = "Quitar esta ficha de la mesa"
	_boton_borrar.pressed.connect(func(): borrar.emit(_id))
	col.add_child(_boton_borrar)
	visible = false


func _caja_compacta() -> StyleBoxTexture:
	var sb := Estilo.caja_pergamino()
	return sb


func _etq(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Estilo.fuente_ui_negrita)
	l.add_theme_font_size_override("font_size", 17)
	return l


func _spin(minimo: float, maximo: float, paso: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = minimo
	s.max_value = maximo
	s.step = paso
	s.custom_minimum_size.x = 82
	s.select_all_on_focus = true
	return s


## Muestra la ficha. editable = true para el master (todos los campos y borrar);
## false para solo lectura.
func mostrar(id: String, datos: Dictionary, editable: bool) -> void:
	if _id != "" and _id != id and _editable and _nombre.text != str(_datos.get("nombre", "")):
		_emitir()            # el nombre a medio escribir no se pierde al pulsar otra ficha
	_id = id
	_datos = datos.duplicate(true)
	_editable = editable
	_cargando = true
	_nombre.text = str(datos.get("nombre", ""))
	var tipo := str(datos.get("tipo", "pnj"))
	for i in _tipo.item_count:
		if str(_tipo.get_item_metadata(i)) == tipo:
			_tipo.select(i)
	_pg_max.value = float(datos.get("pg_max", 10))
	_pg.value = float(datos.get("pg", 10))
	_ca.value = float(datos.get("ca", 10))
	_mult.value = float(datos.get("mult_dano", 1.0))
	_oculto.button_pressed = bool(datos.get("oculto", false))
	_agot.value = float(datos.get("agotamiento", 0))
	var rev: Array = datos.get("revelado", []) if typeof(datos.get("revelado")) == TYPE_ARRAY else []
	for k in _revelar:
		(_revelar[k] as CheckBox).set_pressed_no_signal(rev.has(k))
	var activos: Array = datos.get("estados", [])
	for k in _estados:
		(_estados[k] as Button).set_pressed_no_signal(activos.has(k))
	_cargando = false
	_aplicar_permisos()
	_pintar_barra()
	visible = true
	pedir_abrir.emit()


func ocultar() -> void:
	_id = ""
	visible = false


func _aplicar_permisos() -> void:
	for c in [_nombre, _pg, _pg_max, _ca, _agot, _tipo, _mult, _oculto]:
		if c is SpinBox:
			c.editable = _editable
		elif c is LineEdit:
			c.editable = _editable
		else:
			c.disabled = not _editable
	for k in _estados:
		(_estados[k] as Button).disabled = not _editable
	_fila_master.visible = _editable
	_fila_revelar.visible = _editable and str(_datos.get("tipo", "pnj")) != "pj"
	_boton_completa.visible = str(_datos.get("bestiario", "")) != ""
	_tipo.visible = _editable
	_oculto.visible = _editable
	_fila_dano.visible = _editable
	_boton_borrar.visible = _editable
	_b_modo.visible = _editable
	_fila_aspecto.visible = _editable and str(_datos.get("tipo", "pnj")) != "pj"     # la foto de un jugador la cambia él
	_b_modo.text = "Todas las opciones" if sencillo else "Modo sencillo"
	_b_modo.tooltip_text = "Puntos de golpe, armadura, estados, daño..." if sencillo else "Deja solo el nombre y lo básico"
	for c in _avanzado:
		c.visible = not (_editable and sencillo) and (c != _fila_revelar or _fila_revelar.visible) and (c != _fila_dano or _editable)
	_tipo.visible = _editable and not sencillo


## Cambia entre sencillo y completo con la ficha que haya abierta.
func poner_sencillo(v: bool) -> void:
	sencillo = v
	if is_node_ready() and _id != "":
		_aplicar_permisos()


func _pintar_barra() -> void:
	var mx := maxf(1.0, _pg_max.value)
	_barra.max_value = mx
	_barra.value = clampf(_pg.value, 0.0, mx)
	var r := _pg.value / mx
	var color := Estilo.VERDE if r > 0.5 else (Estilo.AMBAR if r > 0.25 else Estilo.VINO)
	var sb := Estilo.caja(color, color.darkened(0.4), 1, 2)
	_barra.add_theme_stylebox_override("fill", sb)


func _emitir() -> void:
	if _cargando or _id == "" or not _editable:
		return
	var estados: Array = []
	for k in _estados:
		if (_estados[k] as Button).button_pressed:
			estados.append(k)
	_datos["nombre"] = _nombre.text
	_datos["tipo"] = str(_tipo.get_item_metadata(maxi(_tipo.selected, 0)))
	_datos["pg_max"] = int(_pg_max.value)
	_datos["pg"] = int(_pg.value)
	_datos["ca"] = int(_ca.value)
	_datos["mult_dano"] = _mult.value
	_datos["oculto"] = _oculto.button_pressed
	_datos["agotamiento"] = int(_agot.value)
	_datos["estados"] = estados
	var rev: Array = []
	for k in _revelar:
		if (_revelar[k] as CheckBox).button_pressed:
			rev.append(k)
	_datos["revelado"] = rev
	_fila_revelar.visible = str(_datos["tipo"]) != "pj" and not sencillo
	_pintar_barra()
	cambiado.emit(_id, _datos.duplicate(true))


func _al_danar() -> void:
	var n := int(_cantidad.value)
	if _id != "" and n > 0:
		dano.emit(_id, n, str(_tipo_dano.get_item_metadata(maxi(_tipo_dano.selected, 0))))


func _al_curar() -> void:
	var n := int(_cantidad.value)
	if _id != "" and n > 0:
		curar.emit(_id, n)
