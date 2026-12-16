extends FilaMenus
## Menú de abajo del creador: Herramientas, Archivo, Editar, Construir, Terreno, Cielo, Escenas, Vista, deshacer y rehacer,
## Plano 2D / Vista 3D y Salir. Aparte construye `herramientas`, el contenido de la ventana "Herramientas".
## Solo señales: EditorPanel y el editor reaccionan.   Uso: var b := BarraCreador.new(); b.vincular(editor)

signal accion(nombre: String)          ## una orden de menú (ver EditorPanel._accion)
signal salir_pedido()

const TAM := 38
## Arte opcional de las herramientas (juego/arte/ui/barra/, .png o .webp). Si el archivo existe se usa solo; si no, madera y latón.
## Nombres fijos: hueco_normal, hueco_hover, hueco_sel, hueco_pulsado, barra_accion, separador, flecha, menu_panel, fila_resaltada.
const RUTA_ARTE := "res://arte/ui/barra/"
const MARGEN_ARTE := 10          ## borde fijo (px) de los nine-patch: marco_barra, barra_accion, menu_panel, fila_resaltada
const MARGEN_HUECO := 8

## [clave de herramienta, icono, nombre, atajo]
const GRUPOS := [
	[["seleccionar", "seleccionar", "Seleccionar", "V"]],
	[["suelo", "mapa", "Suelo: pincel, rectángulo, relleno", "F"], ["muro", "muros", "Muro", "M"], ["habitacion", "encuentro", "Habitación", "H"],
		["hueco", "salir", "Puerta, ventana o arco", "P"]],
	[["objeto", "objeto", "Objeto", "O"], ["imagen", "imagen", "Imagen propia", "I"], ["luz", "luz", "Luz", "L"]],
	[["calle", "movimiento", "Calle o camino", "C"], ["interior", "inicio", "Crear interior aquí", "N"]],
]

var editor: Node = null
var herramientas := HFlowContainer.new()   ## contenido de la ventana Herramientas
var _b_herr: Dictionary = {}           # herramienta -> Button
var _grupo := ButtonGroup.new()
var _b_gizmo: Dictionary = {}          # mover, girar, escalar -> Button
var _b_deshacer: Button
var _b_rehacer: Button
var _b_2d: Button
var _b_3d: Button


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


func _init() -> void:
	name = "BarraCreador"
	add_theme_constant_override("separation", 4)
	herramientas.add_theme_constant_override("h_separation", 4)
	herramientas.add_theme_constant_override("v_separation", 4)
	_construir()


func vincular(ed: Node) -> void:
	editor = ed
	editor.estado_cambiado.connect(_refrescar)
	editor.herramienta_cambiada.connect(func(_n: String) -> void: _refrescar())
	_refrescar()


# ------------------------------------------------------------------ construcción
func _construir() -> void:
	iconos = {"nuevo": "mapa", "pintor": "dibujar", "win:ed_mapas": "campanas", "guardar": "guardar", "exportar": "invitar", "importar": "codigo", "optimizar": "actualizar",
		"win:ed_obj": "objeto", "win:ed_herr": "seleccionar", "win:ed_props": "ajustes", "win:ed_capas": "mapa", "win:ed_luces": "luz", "win:ed_plant": "inicio",
		"win:ed_fondo": "imagen", "win:ed_terr": "movimiento", "win:ed_gen": "magia", "win:ed_cielo": "clima", "win:ed_amb": "clima", "win:ed_escenas": "mapa",
		"win:ed_ajustes": "ajustes", "atajos": "reglas"}
	teclas = {"abrir": KEY_MASK_CTRL | KEY_O, "guardar": KEY_MASK_CTRL | KEY_S, "guardar_como": KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_S,
		"deshacer": KEY_MASK_CTRL | KEY_Z, "rehacer": KEY_MASK_CTRL | KEY_Y, "copiar": KEY_MASK_CTRL | KEY_C, "pegar": KEY_MASK_CTRL | KEY_V,
		"duplicar": KEY_MASK_CTRL | KEY_D, "todo": KEY_MASK_CTRL | KEY_A, "borrar": KEY_DELETE, "vista_2d3d": KEY_TAB, "atajos": KEY_F1}
	construir([
		{"id": "herramientas", "t": "Herramientas", "icono": "seleccionar", "tip": "Suelo, muro, habitación, puertas, objetos, luces y calles", "ventana": "ed_herramientas"},
		{"id": "archivo", "t": "Archivo", "icono": "guardar", "tip": "Crear, abrir, guardar y compartir mapas", "items": [
			["nuevo", "Nuevo mapa"], ["nuevo_grande", "Nuevo mundo grande"], ["win:ed_mapas", "Mis mapas"], ["-", "Guardar"],
			["guardar", "Guardar"], ["guardar_como", "Guardar como..."], ["-", "Compartir"],
			["exportar", "Exportar (.tabmap)"], ["importar", "Importar (.tabmap)"], ["-"], ["optimizar", "Optimizar el mapa"]]},
		{"id": "editar", "t": "Editar", "icono": "dibujar", "items": [
			["deshacer", "Deshacer"], ["rehacer", "Rehacer"], ["-"], ["copiar", "Copiar"], ["pegar", "Pegar"], ["duplicar", "Duplicar"], ["borrar", "Borrar"], ["-"],
			["todo", "Seleccionar todo"]]},
		{"id": "construir", "t": "Construir", "icono": "muros", "tip": "Objetos, capas, luces y plantillas", "items": [
			["win:ed_obj", "Objetos"], ["win:ed_plant", "Plantillas"], ["win:ed_luces", "Luces"], ["win:ed_fondo", "Fondo"], ["-", "Lo seleccionado"],
			["win:ed_herr", "Opciones de la herramienta"], ["win:ed_props", "Propiedades"], ["win:ed_capas", "Capas"]]},
		{"id": "terreno", "t": "Terreno", "icono": "movimiento", "tip": "Montañas, agua, bosques y mundos enteros", "items": [
			["pintor", "Pintor de mundos"], ["-"], ["win:ed_terr", "Pinceles de terreno"], ["win:ed_gen", "Generador"]]},
		{"id": "cielo", "t": "Cielo", "icono": "clima", "items": [["win:ed_cielo", "Cielo y clima"], ["win:ed_amb", "Ambiente y música"]]},
		{"id": "escenas", "t": "Escenas", "icono": "mapa", "tip": "Cambiar de mapa o añadir una escena", "ventana": "ed_escenas"},
		{"id": "vista", "t": "Vista", "icono": "buscar", "items": [
			["vista_2d3d", "Alternar 2D / 3D"], ["-", "Mostrar"], ["v:rejilla_mostrar", "Cuadrícula", "check"], ["v:ver_colisiones", "Colisiones", "check"],
			["v:ver_info_tecnica", "Datos técnicos", "check"], ["-"], ["win:ed_ajustes", "Ajustes del creador"], ["atajos", "Atajos de teclado"], ["vent_cerrar", "Cerrar todas las ventanas"]]},
	])
	grupo_abierto.connect(func(_g: String) -> void: _marcar_vista())
	elegido.connect(func(id: String) -> void:
		if id.begins_with("v:"):
			AjustesCreador.poner(id.substr(2), not bool(AjustesCreador.v(id.substr(2))))
		else:
			accion.emit(id))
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
			_b_herr[t[0]] = b
			dest.add_child(b)
			if t[0] == "hueco":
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
	add_child(EstiloBarra.Separador.new())
	# Lo seleccionado: mover, girar, escalar, duplicar y borrar
	var gs := _nuevo_grupo()
	for t: Array in [["mover", "Mover", "Mover lo seleccionado (G)", "movimiento"], ["girar", "Girar", "Girar lo seleccionado (T)", "reaccion"], ["escalar", "Escalar", "Cambiar el tamaño de lo seleccionado (E)", "imagen"]]:
		var b := EstiloBarra.boton_menu(str(t[1]), str(t[2]), str(t[3]))
		b.custom_minimum_size = Vector2(0, TAM)
		b.toggle_mode = true
		b.pressed.connect(func() -> void:
			if editor != null:
				if str(editor.herramienta) != "seleccionar":
					editor.elegir_herramienta("seleccionar")
				editor.elegir_gizmo(str(t[0]))
			_refrescar())
		_b_gizmo[str(t[0])] = b
		gs.add_child(b)
	for t: Array in [["duplicar", "Duplicar", "Duplicar lo seleccionado (Ctrl+D)", "invitar"], ["borrar", "Borrar", "Borrar lo seleccionado (Supr)", "calavera_necrotica"]]:
		var b := EstiloBarra.boton_menu(str(t[1]), str(t[2]), str(t[3]))
		b.custom_minimum_size = Vector2(0, TAM)
		b.pressed.connect(func() -> void: accion.emit(str(t[0])))
		gs.add_child(b)
	# Derecha
	_b_deshacer = Estilo.boton_icono("reaccion", "Deshacer  (Ctrl+Z)", TAM)       # flecha curva de la hoja de acciones
	_b_rehacer = Estilo.boton_icono("reaccion", "Rehacer  (Ctrl+Y)", TAM)
	_b_rehacer.icon = _espejo(Catalogo.icono("reaccion"))                          # la misma flecha, volteada
	_b_deshacer.pressed.connect(func() -> void: accion.emit("deshacer"))
	_b_rehacer.pressed.connect(func() -> void: accion.emit("rehacer"))
	for b: Button in [_b_deshacer, _b_rehacer]:
		_estilo_herramienta(b)
		b.custom_minimum_size = Vector2(32, 32)
		add_child(b)
	var gv := ButtonGroup.new()
	_b_2d = EstiloBarra.boton_menu("Plano 2D", "Vista cenital plana  (Tab)")
	_b_3d = EstiloBarra.boton_menu("Vista 3D", "Vista en perspectiva  (Tab)")
	var pestanas := HBoxContainer.new()                  # conmutador a modo de pestañas pegadas
	pestanas.add_theme_constant_override("separation", -1)
	pestanas.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(pestanas)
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
	var s := EstiloBarra.boton_menu("Salir", "Salir del creador", "salir")
	s.pressed.connect(func() -> void: salir_pedido.emit())
	add_child(s)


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


## Contenedor de un grupo de herramientas (con la pieza "barra_accion" detrás si existe). Devuelve donde añadir los botones.
func _nuevo_grupo() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	if herramientas.get_child_count() > 0:
		h.add_child(_sep())
	h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := caja_arte("barra_accion")
	if sb == null:
		herramientas.add_child(h)
		return h
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", sb)
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pc.add_child(h)
	herramientas.add_child(pc)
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


## Pestaña del conmutador 2D/3D: izquierda o derecha pegadas; la activa en vino con filo de latón.
func _estilo_pestana(b: Button, izquierda: bool) -> void:
	var r := 3
	for est: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var sb := Estilo.caja(Estilo.MADERA_CLARA, Estilo.LATON_OSCURO, 2, r)
		sb.set_content_margin_all(5)
		sb.content_margin_left = 11
		sb.content_margin_right = 11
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


# ------------------------------------------------------------------ estado
func _marcar_vista() -> void:
	for k: String in ["rejilla_mostrar", "ver_colisiones", "ver_info_tecnica"]:
		marcar("v:" + k, bool(AjustesCreador.v(k)))


func _refrescar() -> void:
	if editor == null or _b_2d == null:
		return
	var h: String = editor.herramienta
	for k: String in _b_herr:
		(_b_herr[k] as Button).set_pressed_no_signal(k == h)
	for k: String in _b_gizmo:
		(_b_gizmo[k] as Button).set_pressed_no_signal(h == "seleccionar" and str(editor.gizmo) == k)
	_b_deshacer.disabled = not editor.puede_deshacer()
	_b_rehacer.disabled = not editor.puede_rehacer()
	_b_2d.set_pressed_no_signal(editor.vista == "2d")
	_b_3d.set_pressed_no_signal(editor.vista == "3d")
