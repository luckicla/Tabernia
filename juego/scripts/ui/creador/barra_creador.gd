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
## Arte opcional de la barra (juego/arte/ui/barra/, .png o .webp). Si el archivo existe se usa solo; si no, madera y latón sutiles.
## Nombres fijos (ver PLAN.md, "Arte pendiente: barra"): hueco_normal, hueco_hover, hueco_sel, hueco_pulsado, barra_accion, separador,
## flecha, remate_izq, remate_der, menu_panel, fila_resaltada, marco_barra.
const RUTA_ARTE := "res://arte/ui/barra/"
const MARGEN_ARTE := 10          ## borde fijo (px) de los nine-patch: marco_barra, barra_accion, menu_panel, fila_resaltada
const MARGEN_HUECO := 8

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
var _con_marco := false


## Textura opcional de arte/ui/barra/; null si Armen todavía no la ha puesto.
static func arte(nombre: String) -> Texture2D:
	for ext in ["png", "webp"]:
		var r := "%s%s.%s" % [RUTA_ARTE, nombre, ext]
		if ResourceLoader.exists(r):
			return load(r) as Texture2D
	return null


static func caja_arte(nombre: String, margen: int = MARGEN_ARTE) -> StyleBoxTexture:
	var t := arte(nombre)
	if t == null:
		return null
	var sb := StyleBoxTexture.new()
	sb.texture = t
	sb.set_texture_margin_all(margen)
	sb.set_content_margin_all(margen)
	return sb


## Aureola dorada suave (sin caja plana): hover y selección de los botones redondos.
static func _aureola(relleno: Color, borde: Color, ancho: int, brillo: float, radio: int = 19) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = relleno
	sb.border_color = borde
	sb.set_border_width_all(ancho)
	sb.set_corner_radius_all(radio)
	sb.set_content_margin_all(3)
	sb.anti_aliasing = true
	if brillo > 0.0:
		sb.shadow_color = Color(Estilo.LATON_CLARO, brillo)
		sb.shadow_size = 7
	return sb


func _ready() -> void:
	theme = Estilo.tema
	name = "BarraCreador"
	mouse_filter = Control.MOUSE_FILTER_STOP
	var sb: StyleBox = caja_arte("marco_barra", 12)
	_con_marco = sb != null
	if sb == null:
		var m := Estilo.caja_madera()      # textura de madera con filo de latón; el borde inferior grueso se dibuja en _draw
		m.set_texture_margin_all(0)
		m.set_content_margin_all(5)
		m.content_margin_left = 8
		m.content_margin_right = 8
		m.content_margin_bottom = 8
		sb = m
	add_theme_stylebox_override("panel", sb)
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	custom_minimum_size = Vector2(0, ALTO)
	_fila = HBoxContainer.new()
	_fila.add_theme_constant_override("separation", 4)
	_fila.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(_fila)
	_construir()


func _draw() -> void:
	if _con_marco:
		return
	var w := size.x
	var y := size.y
	draw_rect(Rect2(0, y - 6, w, 6), Color(0, 0, 0, 0.35))                     # sombra bajo la madera
	draw_rect(Rect2(0, y - 5, w, 1), Estilo.LATON_CLARO)                      # filo de latón (brillo)
	draw_rect(Rect2(0, y - 4, w, 2), Estilo.LATON)
	draw_rect(Rect2(0, y - 2, w, 1), Estilo.LATON_OSCURO)
	draw_rect(Rect2(0, y - 1, w, 1), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(0, 0, w, 1), Color(Estilo.LATON_OSCURO, 0.7))


func vincular(ed: Node, ventanas: Array) -> void:
	editor = ed
	_ventanas = ventanas
	editor.estado_cambiado.connect(_refrescar)
	editor.herramienta_cambiada.connect(func(_n: String) -> void: _refrescar())
	_refrescar()


func agregar_ventana(id: String, titulo: String) -> void:
	_ventanas.append([id, titulo])


func poner_estado(t: String) -> void:
	if _estado != null:
		_estado.text = t


# ------------------------------------------------------------------ construcción
func _construir() -> void:
	var ri := arte("remate_izq")
	if ri != null:
		_fila.add_child(_remate(ri))
	# Menús
	_fila.add_child(_menu("Archivo", [
		["nuevo", "Nuevo mapa", "mapa", ""], ["nuevo_grande", "Nuevo mapa grande...", "mapa", ""], ["pintor", "Pintor de mundos...", "mapa", ""], ["abrir", "Abrir (biblioteca)", "campanas", "Ctrl+O"], [],
		["guardar", "Guardar", "guardar", "Ctrl+S"], ["guardar_como", "Guardar como...", "guardar", "Ctrl+Mays+S"], [],
		["exportar", "Exportar mapa (.tabmap)", "invitar", ""], ["importar", "Importar mapa (.tabmap)", "codigo", ""], [],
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
	var b_mundo := _boton_texto("Mundo", "Pintor de mundos: montañas, agua, texturas, bosques y caminos")
	b_mundo.icon = Catalogo.icono("mapa")
	b_mundo.expand_icon = true
	b_mundo.add_theme_constant_override("icon_max_width", 22)
	_estilo_laton(b_mundo)
	b_mundo.pressed.connect(func() -> void: accion.emit("pintor"))
	_fila.add_child(b_mundo)
	for e: Array in [["escenas", "Escenas", "Abre la tira de escenas: cambia de mapa o añade una escena nueva."],
			["cielo", "Cielo y clima", "Galería de cielos, hora del día, clima y tipo de espacio."]]:
		var bt := _boton_texto(str(e[1]), str(e[2]))
		_estilo_laton(bt)
		bt.pressed.connect(func() -> void: accion.emit(str(e[0])))
		_fila.add_child(bt)
	_fila.add_child(_sep())
	# Herramientas
	for g: Array in GRUPOS:
		var dest := _nuevo_grupo()
		for t: Array in g:
			var b := Estilo.boton_icono(str(t[1]), "%s  (%s)" % [t[2], t[3]], TAM)
			_estilo_herramienta(b)
			b.toggle_mode = true
			b.button_group = _grupo
			b.pressed.connect(func() -> void:
				if editor != null:
					editor.elegir_herramienta(str(t[0])))
			_botones[t[0]] = b
			dest.add_child(b)
			if t[0] == "seleccionar":
				dest.add_child(_desplegable("Mover, girar o escalar lo seleccionado", [["mover", "Mover", "G"], ["girar", "Girar", "T"], ["escalar", "Escalar", "E"]],
					func(v: String) -> void: if editor != null: editor.elegir_gizmo(v)))
			elif t[0] == "hueco":
				dest.add_child(_desplegable("Tipo de hueco", (preload("res://scripts/mundo/mundo.gd").tipos_hueco() as Array).map(func(t: Array) -> Array: return [t[0], t[1], ""]),
					func(v: String) -> void:
						if editor != null:
							editor.p_hueco_tipo = v
							editor.elegir_herramienta("hueco")))
			elif t[0] == "suelo":
				dest.add_child(_desplegable("Modo del suelo", [["pincel", "Pincel", ""], ["rectangulo", "Rectángulo", ""], ["relleno", "Relleno", ""]],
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
	var dest_dr := _nuevo_grupo()
	_b_deshacer = Estilo.boton_icono("reaccion", "Deshacer  (Ctrl+Z)", TAM)       # flecha curva de la hoja de acciones
	_b_rehacer = Estilo.boton_icono("reaccion", "Rehacer  (Ctrl+Y)", TAM)
	_b_rehacer.icon = _espejo(Catalogo.icono("reaccion"))                          # la misma flecha, volteada
	_b_deshacer.pressed.connect(func() -> void: accion.emit("deshacer"))
	_b_rehacer.pressed.connect(func() -> void: accion.emit("rehacer"))
	for b: Button in [_b_deshacer, _b_rehacer]:
		_estilo_herramienta(b)
		dest_dr.add_child(b)
	_fila.add_child(_sep())
	var gv := ButtonGroup.new()
	_b_2d = _boton_texto("Plano 2D", "Vista cenital plana  (Tab)")
	_b_3d = _boton_texto("Vista 3D", "Vista en perspectiva  (Tab)")
	var pestanas := HBoxContainer.new()                  # conmutador a modo de pestañas pegadas
	pestanas.add_theme_constant_override("separation", -1)
	pestanas.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fila.add_child(pestanas)
	_estilo_pestana(_b_2d, true)
	_estilo_pestana(_b_3d, false)
	for b: Button in [_b_2d, _b_3d]:
		b.toggle_mode = true
		b.button_group = gv
		pestanas.add_child(b)
	_b_2d.pressed.connect(func() -> void:
		if editor != null and editor.vista != "2d": editor.alternar_vista())
	_b_3d.pressed.connect(func() -> void:
		if editor != null and editor.vista != "3d": editor.alternar_vista())
	_b_2d.button_pressed = true
	_fila.add_child(_sep())
	var s := _boton_texto("Salir", "Salir del creador")
	_estilo_laton(s)
	s.pressed.connect(func() -> void: salir_pedido.emit())
	_fila.add_child(s)
	var rd := arte("remate_der")
	if rd != null:
		_fila.add_child(_remate(rd))


func _boton_texto(t: String, tip: String) -> Button:
	var b := Button.new()
	b.text = t
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, TAM)
	b.add_theme_font_size_override("font_size", 16)
	return b


## Línea vertical fina de latón con sombra (o la pieza "separador" si existe).
class Separador extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(8, TAM)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var x := size.x * 0.5
		draw_rect(Rect2(x - 1.0, 5, 1, size.y - 10), Color(0, 0, 0, 0.7))             # sombra
		draw_rect(Rect2(x, 3, 1, size.y - 6), Estilo.LATON)                           # filo de latón
		draw_rect(Rect2(x + 1.0, 5, 1, size.y - 10), Color(Estilo.LATON_CLARO, 0.35)) # brillo


func _sep() -> Control:
	var t := arte("separador")
	if t != null:
		var r := TextureRect.new()
		r.texture = t
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.custom_minimum_size = Vector2(12, TAM)
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return r
	return Separador.new()


func _remate(t: Texture2D) -> TextureRect:
	var r := TextureRect.new()
	r.texture = t
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.expand_mode = TextureRect.EXPAND_FIT_HEIGHT_PROPORTIONAL
	r.custom_minimum_size = Vector2(0, ALTO - 10)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Contenedor de un grupo de herramientas (con la pieza "barra_accion" detrás si existe). Devuelve donde añadir los botones.
func _nuevo_grupo() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := caja_arte("barra_accion")
	if sb == null:
		_fila.add_child(h)
		return h
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", sb)
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pc.add_child(h)
	_fila.add_child(pc)
	return h


func _espejo(t: Texture2D) -> Texture2D:
	if t == null:
		return null
	var im := t.get_image()
	if im.is_compressed():
		im.decompress()
	im.flip_x()
	return ImageTexture.create_from_image(im)


## Botón redondo de herramienta: sin caja detrás (el medallón ya es del icono). Hover = aureola dorada, seleccionado = anillo de latón.
func _estilo_herramienta(b: Button) -> void:
	var hn := caja_arte("hueco_normal", MARGEN_HUECO)
	var vacio := StyleBoxEmpty.new()
	vacio.set_content_margin_all(3)
	b.add_theme_stylebox_override("normal", hn if hn != null else vacio)
	b.add_theme_stylebox_override("disabled", hn if hn != null else vacio)
	var hh := caja_arte("hueco_hover", MARGEN_HUECO)
	b.add_theme_stylebox_override("hover", hh if hh != null else _aureola(Color(Estilo.LATON_CLARO, 0.14), Color(Estilo.LATON_CLARO, 0.45), 1, 0.35))
	var hs := caja_arte("hueco_sel", MARGEN_HUECO)
	var sel: StyleBox = hs if hs != null else _aureola(Color(0, 0, 0, 0.35), Estilo.LATON_CLARO, 2, 0.5)
	b.add_theme_stylebox_override("pressed", sel)
	var hp := caja_arte("hueco_pulsado", MARGEN_HUECO)
	b.add_theme_stylebox_override("hover_pressed", hp if hp != null else (sel if hs != null else _aureola(Color(0, 0, 0, 0.3), Color.WHITE, 2, 0.7)))
	b.add_theme_stylebox_override("focus", vacio)
	b.add_theme_color_override("icon_hover_color", Color(1.2, 1.12, 0.95))
	b.add_theme_color_override("icon_pressed_color", Color(1.1, 1.05, 0.95))
	b.add_theme_color_override("icon_hover_pressed_color", Color(1.2, 1.12, 0.95))
	b.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.38))


## Botón de texto en latón y madera (Salir y similares).
func _estilo_laton(b: Button) -> void:
	var n := Estilo.caja(Estilo.MADERA_CLARA, Estilo.LATON_OSCURO, 2, 3)
	n.bg_color = Estilo.MADERA_CLARA
	n.set_content_margin_all(5)
	n.content_margin_left = 14
	n.content_margin_right = 14
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Estilo.LATON_BOTON
	h.border_color = Estilo.LATON_CLARO
	var p := n.duplicate() as StyleBoxFlat
	p.bg_color = Estilo.VINO
	p.border_color = Estilo.LATON
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", p)
	b.add_theme_stylebox_override("hover_pressed", p)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Estilo.PERGAMINO)
	b.add_theme_color_override("font_hover_color", Estilo.TINTA)
	b.add_theme_color_override("font_pressed_color", Estilo.PERGAMINO)
	b.add_theme_color_override("font_hover_pressed_color", Estilo.PERGAMINO)


## Pestaña del conmutador 2D/3D: izquierda o derecha pegadas; la activa en vino con filo de latón.
func _estilo_pestana(b: Button, izquierda: bool) -> void:
	var r := 3
	for est: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var sb := Estilo.caja(Estilo.MADERA_CLARA, Estilo.LATON_OSCURO, 2, r)
		sb.set_content_margin_all(5)
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		if izquierda:
			sb.corner_radius_top_right = 0
			sb.corner_radius_bottom_right = 0
		else:
			sb.corner_radius_top_left = 0
			sb.corner_radius_bottom_left = 0
		match est:
			"hover":
				sb.bg_color = Estilo.MADERA_CLARA.lightened(0.18)
				sb.border_color = Estilo.LATON
			"pressed", "hover_pressed":
				sb.bg_color = Estilo.VINO
				sb.border_color = Estilo.LATON_CLARO
		b.add_theme_stylebox_override(est, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Estilo.PERGAMINO_OSCURO)
	b.add_theme_color_override("font_hover_color", Estilo.PERGAMINO)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)


## Desplegable pequeño (flecha) junto a una herramienta: items = [[valor, texto, atajo]].
func _desplegable(tip: String, items: Array, cb: Callable) -> MenuButton:
	var m := MenuButton.new()
	m.icon = arte("flecha") if arte("flecha") != null else load(Estilo.RUTA_UI + "botones/abajo_16.png")   # flecha abajo de la hoja de botones de ventana
	m.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m.tooltip_text = tip
	m.focus_mode = Control.FOCUS_NONE
	m.flat = false
	m.custom_minimum_size = Vector2(20, TAM)
	var vac := StyleBoxEmpty.new()
	m.add_theme_stylebox_override("normal", vac)
	m.add_theme_stylebox_override("hover", _aureola(Color(Estilo.LATON_CLARO, 0.14), Color(Estilo.LATON_CLARO, 0.45), 1, 0.3, 7))
	m.add_theme_stylebox_override("pressed", _aureola(Color(0, 0, 0, 0.35), Estilo.LATON_CLARO, 1, 0.4, 7))
	m.add_theme_stylebox_override("focus", vac)
	m.add_theme_constant_override("h_separation", 0)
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
	var mv := StyleBoxEmpty.new()
	mv.set_content_margin_all(5)
	mv.content_margin_left = 10
	mv.content_margin_right = 10
	var mh := _aureola(Color(Estilo.LATON_CLARO, 0.14), Color(Estilo.LATON, 0.5), 1, 0.0, 3)
	var mp := _aureola(Color(0, 0, 0, 0.4), Estilo.LATON, 1, 0.0, 3)
	for sbm: StyleBoxFlat in [mh, mp]:
		sbm.content_margin_left = 10
		sbm.content_margin_right = 10
		sbm.content_margin_top = 5
		sbm.content_margin_bottom = 5
	m.add_theme_stylebox_override("normal", mv)
	m.add_theme_stylebox_override("hover", mh)
	m.add_theme_stylebox_override("pressed", mp)
	m.add_theme_stylebox_override("focus", mv)
	m.add_theme_color_override("font_color", Estilo.PERGAMINO)
	m.add_theme_color_override("font_hover_color", Color.WHITE)
	m.add_theme_color_override("font_pressed_color", Estilo.LATON_CLARO)
	m.add_theme_color_override("font_hover_pressed_color", Estilo.LATON_CLARO)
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
	var fondo: StyleBox = caja_arte("menu_panel")
	if fondo == null:
		var f := Estilo.caja_madera()
		f.set_texture_margin_all(3)
		f.set_content_margin_all(8)
		fondo = f
	p.add_theme_stylebox_override("panel", fondo)
	var fila_h: StyleBox = caja_arte("fila_resaltada", 6)
	if fila_h == null:
		fila_h = Estilo.caja(Color(Estilo.VINO, 0.85), Estilo.LATON_OSCURO, 1, 3)
	p.add_theme_stylebox_override("hover", fila_h)
	p.add_theme_stylebox_override("separator", _linea_menu())
	p.add_theme_color_override("font_accelerator_color", Estilo.LATON_CLARO)
	p.add_theme_color_override("font_color", Estilo.PERGAMINO)
	p.add_theme_color_override("font_hover_color", Color.WHITE)
	p.add_theme_font_size_override("font_size", 17)
	p.add_theme_constant_override("v_separation", 9)
	p.add_theme_constant_override("h_separation", 14)
	p.add_theme_constant_override("icon_max_width", 22)
	p.add_theme_constant_override("item_start_padding", 6)
	p.add_theme_constant_override("item_end_padding", 6)


func _linea_menu() -> StyleBoxLine:
	var l := StyleBoxLine.new()
	l.color = Color(Estilo.LATON_OSCURO, 0.8)
	l.thickness = 1
	return l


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
