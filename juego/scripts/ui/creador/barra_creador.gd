extends PanelContainer
## Barra fija de arriba del creador, a lo ancho: menús clásicos (Archivo, Editar, Ventanas, Vista, Ayuda), herramientas con
## iconos de 38 px agrupadas (con desplegable donde hay subherramientas), deshacer/rehacer, Plano 2D / Vista 3D y Salir.
## Solo señales: EditorPanel y el editor reaccionan.   Uso: var b := BarraCreador.new(); add_child(b); b.vincular(editor, ventanas)

signal accion(nombre: String)          ## una orden de menú (ver EditorPanel._accion)
signal abrir_cerrar_ventana(id: String)
signal salir_pedido()

const ATAJOS := {"Ctrl+O": KEY_MASK_CTRL | KEY_O, "Ctrl+S": KEY_MASK_CTRL | KEY_S, "Ctrl+Mays+S": KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_S,
	"Ctrl+Z": KEY_MASK_CTRL | KEY_Z, "Ctrl+Y": KEY_MASK_CTRL | KEY_Y, "Ctrl+C": KEY_MASK_CTRL | KEY_C, "Ctrl+V": KEY_MASK_CTRL | KEY_V,
	"Ctrl+D": KEY_MASK_CTRL | KEY_D, "Ctrl+A": KEY_MASK_CTRL | KEY_A, "Supr": KEY_DELETE, "Tab": KEY_TAB, "F1": KEY_F1}
const TAM := 38
const ALTO := 56

## [clave de herramienta, icono, nombre, atajo]
const GRUPOS := [
	[["seleccionar", "seleccionar", "Seleccionar", "V"]],
	[["suelo", "mapa", "Suelo: pincel, rectángulo, relleno", "F"], ["muro", "muros", "Muro", "M"], ["habitacion", "encuentro", "Habitación", "H"],
		["hueco", "salir", "Puerta, ventana o arco", "P"]],
	[["objeto", "objeto", "Objeto", "O"], ["imagen", "imagen", "Imagen propia", "I"], ["luz", "luz", "Luz", "L"]],
	[["calle", "movimiento", "Calle", "C"], ["interior", "inicio", "Crear interior aquí", "N"]],
]

var editor: Node = null
var _ventanas: Array = []              # [[id, titulo]]
var _fila: HBoxContainer
var _botones: Dictionary = {}          # herramienta -> Button
var _grupo := ButtonGroup.new()
var _b_deshacer: Button
var _b_rehacer: Button
var _b_2d: Button
var _b_3d: Button
var _estado: Label
var _m_ventanas: PopupMenu
var _m_editar: PopupMenu
var _m_vista: PopupMenu
var _t := 0.0


func _ready() -> void:
	theme = Estilo.tema
	name = "BarraCreador"
	mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := Estilo.caja(Estilo.MADERA, Estilo.LATON_OSCURO, 2, 0)
	sb.border_width_left = 0
	sb.border_width_top = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 3
	sb.set_content_margin_all(5)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	add_theme_stylebox_override("panel", sb)
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	custom_minimum_size = Vector2(0, ALTO)
	_fila = HBoxContainer.new()
	_fila.add_theme_constant_override("separation", 4)
	_fila.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(_fila)
	_construir()


func vincular(ed: Node, ventanas: Array) -> void:
	editor = ed
	_ventanas = ventanas
	editor.estado_cambiado.connect(_refrescar)
	editor.herramienta_cambiada.connect(func(_n: String) -> void: _refrescar())
	_refrescar()


func poner_estado(t: String) -> void:
	if _estado != null:
		_estado.text = t


# ------------------------------------------------------------------ construcción
func _construir() -> void:
	# Menús
	_fila.add_child(_menu("Archivo", [
		["nuevo", "Nuevo mapa", "mapa", ""], ["abrir", "Abrir (biblioteca)", "campanas", "Ctrl+O"], [],
		["guardar", "Guardar", "guardar", "Ctrl+S"], ["guardar_como", "Guardar como...", "guardar", "Ctrl+Mays+S"], [],
		["exportar", "Exportar mapa (.tabmapa)", "invitar", ""], ["importar", "Importar mapa (.tabmapa)", "codigo", ""], [],
		["optimizar", "Optimizar", "actualizar", ""], [], ["salir", "Salir del creador", "salir", ""]]))
	var mb_editar := _menu("Editar", [
		["deshacer", "Deshacer", "", "Ctrl+Z"], ["rehacer", "Rehacer", "", "Ctrl+Y"], [],
		["copiar", "Copiar", "", "Ctrl+C"], ["pegar", "Pegar", "", "Ctrl+V"], ["duplicar", "Duplicar", "", "Ctrl+D"], ["borrar", "Borrar", "", "Supr"], [],
		["todo", "Seleccionar todo", "", "Ctrl+A"]])
	_fila.add_child(mb_editar)
	_m_editar = mb_editar.get_popup()
	var mb_vent := _menu("Ventanas", [])
	_fila.add_child(mb_vent)
	_m_ventanas = mb_vent.get_popup()
	var mb_vista := _menu("Vista", [
		["vista_2d3d", "Alternar 2D / 3D", "", "Tab"], [],
		["v:rejilla_mostrar", "Cuadrícula", "", ""], ["v:ver_colisiones", "Colisiones", "", ""], ["v:ver_info_tecnica", "Técnico", "", ""]])
	_fila.add_child(mb_vista)
	_m_vista = mb_vista.get_popup()
	_fila.add_child(_menu("Ayuda", [["atajos", "Atajos", "reglas", "F1"]]))
	# El menú de ventanas se rellena al abrirse (marca en las abiertas).
	_m_ventanas.about_to_popup.connect(_llenar_ventanas)
	_m_ventanas.id_pressed.connect(func(i: int) -> void: abrir_cerrar_ventana.emit(str(_m_ventanas.get_item_metadata(_m_ventanas.get_item_index(i)))))
	_fila.add_child(_sep())
	# Herramientas
	for g: Array in GRUPOS:
		for t: Array in g:
			var b := Estilo.boton_icono(str(t[1]), "%s  (%s)" % [t[2], t[3]], TAM)
			b.toggle_mode = true
			b.button_group = _grupo
			b.pressed.connect(func() -> void:
				if editor != null:
					editor.elegir_herramienta(str(t[0])))
			_botones[t[0]] = b
			_fila.add_child(b)
			if t[0] == "seleccionar":
				_fila.add_child(_desplegable("Mover, girar o escalar lo seleccionado", [["mover", "Mover", "G"], ["girar", "Girar", "T"], ["escalar", "Escalar", "E"]],
					func(v: String) -> void: if editor != null: editor.elegir_gizmo(v)))
			elif t[0] == "hueco":
				_fila.add_child(_desplegable("Tipo de hueco", [["puerta", "Puerta", ""], ["ventana", "Ventana", ""], ["arco", "Arco", ""]],
					func(v: String) -> void:
						if editor != null:
							editor.p_hueco_tipo = v
							editor.elegir_herramienta("hueco")))
			elif t[0] == "suelo":
				_fila.add_child(_desplegable("Modo del suelo", [["pincel", "Pincel", ""], ["rectangulo", "Rectángulo", ""], ["relleno", "Relleno", ""]],
					func(v: String) -> void:
						if editor != null:
							editor.p_suelo_modo = v
							editor.elegir_herramienta("suelo")))
		_fila.add_child(_sep())
	# Estado (mensajes y FPS): ocupa el hueco
	_estado = Label.new()
	_estado.add_theme_color_override("font_color", Estilo.PERGAMINO)
	_estado.add_theme_font_size_override("font_size", 14)
	_estado.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_estado.custom_minimum_size = Vector2(10, 0)
	_estado.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_estado.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_estado.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fila.add_child(_estado)
	# Derecha
	_b_deshacer = Estilo.boton_icono("reaccion", "Deshacer  (Ctrl+Z)", TAM)
	_b_deshacer.pressed.connect(func() -> void: accion.emit("deshacer"))
	_b_rehacer = Estilo.boton_icono("preparar", "Rehacer  (Ctrl+Y)", TAM)
	_b_rehacer.pressed.connect(func() -> void: accion.emit("rehacer"))
	_fila.add_child(_b_deshacer)
	_fila.add_child(_b_rehacer)
	_fila.add_child(_sep())
	var gv := ButtonGroup.new()
	_b_2d = _boton_texto("Plano 2D", "Vista cenital plana  (Tab)")
	_b_3d = _boton_texto("Vista 3D", "Vista en perspectiva  (Tab)")
	for b: Button in [_b_2d, _b_3d]:
		b.toggle_mode = true
		b.button_group = gv
		_fila.add_child(b)
	_b_2d.pressed.connect(func() -> void:
		if editor != null and editor.vista != "2d": editor.alternar_vista())
	_b_3d.pressed.connect(func() -> void:
		if editor != null and editor.vista != "3d": editor.alternar_vista())
	_b_2d.button_pressed = true
	_fila.add_child(_sep())
	var s := _boton_texto("Salir", "Salir del creador")
	s.pressed.connect(func() -> void: salir_pedido.emit())
	_fila.add_child(s)


func _boton_texto(t: String, tip: String) -> Button:
	var b := Button.new()
	b.text = t
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, TAM)
	b.add_theme_font_size_override("font_size", 16)
	return b


func _sep() -> VSeparator:
	var s := VSeparator.new()
	s.add_theme_constant_override("separation", 10)
	s.add_theme_stylebox_override("separator", Estilo.caja(Color(Estilo.LATON_OSCURO, 0.8), Color(0, 0, 0, 0), 0, 0))
	s.custom_minimum_size = Vector2(3, TAM)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return s


## Desplegable pequeño (flecha) junto a una herramienta: items = [[valor, texto, atajo]].
func _desplegable(tip: String, items: Array, cb: Callable) -> MenuButton:
	var m := MenuButton.new()
	m.text = "▾"
	m.tooltip_text = tip
	m.focus_mode = Control.FOCUS_NONE
	m.flat = false
	m.custom_minimum_size = Vector2(20, TAM)
	m.add_theme_font_size_override("font_size", 14)
	m.add_theme_stylebox_override("normal", Estilo.caja(Estilo.LATON_BOTON, Estilo.LATON_OSCURO.darkened(0.5), 2, 4))
	m.add_theme_stylebox_override("hover", Estilo.caja(Estilo.LATON_CLARO, Estilo.LATON_OSCURO, 2, 4))
	m.add_theme_stylebox_override("pressed", Estilo.caja(Estilo.VINO, Estilo.LATON, 2, 4))
	m.add_theme_color_override("font_color", Estilo.TINTA)
	m.add_theme_color_override("font_hover_color", Estilo.TINTA)
	m.add_theme_color_override("font_pressed_color", Estilo.PERGAMINO)
	m.set_disable_shortcuts(true)   # los atajos son solo texto: los gestiona el editor
	var p := m.get_popup()
	_estilizar(p)
	for i in items.size():
		p.add_item(str(items[i][1]), i)
		p.set_item_metadata(i, items[i][0])
		if str(items[i][2]) != "":
			p.set_item_text(i, "%s    %s" % [items[i][1], items[i][2]])
	p.id_pressed.connect(func(i: int) -> void: cb.call(str(p.get_item_metadata(p.get_item_index(i)))))
	return m


## Menú clásico de programa. items: [id, texto, icono, atajo] o [] (separador). Los ids "v:clave" son casillas de ajustes del creador.
func _menu(titulo: String, items: Array) -> MenuButton:
	var m := MenuButton.new()
	m.text = titulo
	m.focus_mode = Control.FOCUS_NONE
	m.switch_on_hover = true
	m.custom_minimum_size = Vector2(0, TAM)
	m.add_theme_font_size_override("font_size", 17)
	m.add_theme_stylebox_override("normal", Estilo.caja(Color(Estilo.MADERA_CLARA, 0.6), Estilo.LATON_OSCURO, 2, 3))
	m.add_theme_stylebox_override("hover", Estilo.caja(Estilo.LATON_BOTON, Estilo.LATON, 2, 3))
	m.add_theme_stylebox_override("pressed", Estilo.caja(Estilo.VINO, Estilo.LATON, 2, 3))
	m.add_theme_color_override("font_color", Estilo.PERGAMINO)
	m.add_theme_color_override("font_hover_color", Estilo.TINTA)
	m.add_theme_color_override("font_pressed_color", Estilo.PERGAMINO)
	m.set_disable_shortcuts(true)   # los atajos son solo texto: los gestiona el editor
	var p := m.get_popup()
	_estilizar(p)
	for i in items.size():
		var it: Array = items[i]
		if it.is_empty():
			p.add_separator()
			continue
		var id := str(it[0])
		if id.begins_with("v:"):
			p.add_check_item(str(it[1]), i)
		else:
			p.add_item(str(it[1]), i)
			if str(it[2]) != "" and Catalogo.existe(str(it[2])):
				p.set_item_icon(p.get_item_index(i), Catalogo.icono(str(it[2])))
		var ix := p.get_item_index(i)
		p.set_item_metadata(ix, id)
		if ATAJOS.has(str(it[3])):
			p.set_item_accelerator(ix, ATAJOS[str(it[3])])   # solo se dibuja alineado a la derecha: los atajos los gestiona el editor
	if titulo == "Editar" or titulo == "Vista":
		p.about_to_popup.connect(_refrescar)
	p.id_pressed.connect(func(i: int) -> void:
		var ix := p.get_item_index(i)
		var id := str(p.get_item_metadata(ix))
		if id.begins_with("v:"):
			var k := id.substr(2)
			AjustesCreador.poner(k, not bool(AjustesCreador.v(k)))
		else:
			accion.emit(id))
	return m


func _estilizar(p: PopupMenu) -> void:
	var fondo := Estilo.caja(Estilo.MADERA, Estilo.LATON, 2, 4)
	fondo.set_content_margin_all(7)
	fondo.shadow_color = Color(0, 0, 0, 0.55)
	fondo.shadow_size = 8
	p.add_theme_stylebox_override("panel", fondo)
	p.add_theme_stylebox_override("hover", Estilo.caja(Estilo.VINO, Estilo.LATON_OSCURO, 1, 3))
	p.add_theme_color_override("font_accelerator_color", Estilo.LATON_CLARO)
	p.add_theme_color_override("font_color", Estilo.PERGAMINO)
	p.add_theme_color_override("font_hover_color", Color.WHITE)
	p.add_theme_font_size_override("font_size", 17)
	p.add_theme_constant_override("v_separation", 9)
	p.add_theme_constant_override("h_separation", 14)
	p.add_theme_constant_override("icon_max_width", 22)
	p.add_theme_constant_override("item_start_padding", 6)
	p.add_theme_constant_override("item_end_padding", 6)


func _llenar_ventanas() -> void:
	_m_ventanas.clear()
	for i in _ventanas.size():
		var d: Array = _ventanas[i]
		_m_ventanas.add_check_item(str(d[1]), i)
		_m_ventanas.set_item_metadata(i, d[0])
		var v := Ventana.buscar(str(d[0]))
		_m_ventanas.set_item_checked(i, v != null and v.esta_abierta())


# ------------------------------------------------------------------ estado
func _refrescar() -> void:
	if editor == null or _b_2d == null:
		return
	var h: String = editor.herramienta
	if _botones.has(h):
		(_botones[h] as Button).set_pressed_no_signal(true)
	else:
		for b: Button in _botones.values():
			b.set_pressed_no_signal(false)
	_b_deshacer.disabled = not editor.puede_deshacer()
	_b_rehacer.disabled = not editor.puede_rehacer()
	_b_2d.set_pressed_no_signal(editor.vista == "2d")
	_b_3d.set_pressed_no_signal(editor.vista == "3d")
	for i in _m_editar.item_count:
		match str(_m_editar.get_item_metadata(i)):
			"deshacer": _m_editar.set_item_disabled(i, not editor.puede_deshacer())
			"rehacer": _m_editar.set_item_disabled(i, not editor.puede_rehacer())
	for i in _m_vista.item_count:
		var id := str(_m_vista.get_item_metadata(i))
		if id.begins_with("v:"):
			_m_vista.set_item_checked(i, bool(AjustesCreador.v(id.substr(2))))
