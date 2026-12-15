extends PanelContainer
## Tira de pestañas con miniaturas de los mapas (escenas) abiertos. Compacta, estilo antiguo (Estilo).
## Cada pestaña: miniatura, nombre, marca "activa para el grupo" y marca "preparada".
##   clic: seleccionar. Doble clic: abrir en grande como mapa de trabajo y de fondo.
##   arrastrar: reordenar. Clic derecho: menú (duplicar, renombrar, activar, crear interior, borrar). "+": mapa nuevo.
## Sin red: solo señales. Quien la usa llama a poner(lista) cada vez que cambian las escenas.

signal abrir(id: String)
signal seleccionar(id: String)
signal reordenar(ids: Array)
signal accion(id: String, nombre: String)      ## "duplicar", "activar", "borrar", "crear_interior:<plantilla>" ("renombrar" no sale: ver renombrada)
signal renombrada(id: String, nombre: String)
signal nueva(opciones: Dictionary)             ## {"tipo": "blanco"|"plantilla"|"generado"|"biblioteca"|"importar", "nombre", "plantilla"?, "generado"?, "semilla"?, "id"? (biblioteca)}

const PLANTILLAS := [["taberna", "Taberna"], ["mazmorra", "Mazmorra"], ["casa", "Casa"], ["cueva", "Cueva"], ["torre", "Torre"],
	["calle_aldea", "Calle de aldea"], ["plaza", "Plaza"]]
const INTERIORES := [["taberna", "Taberna"], ["mazmorra", "Mazmorra"], ["casa", "Casa"], ["cueva", "Cueva"], ["torre", "Torre"]]
const GENERADOS := [["continente", "Continente"], ["isla", "Isla"], ["valle", "Valle"], ["montanoso", "Montañoso"], ["archipielago", "Archipiélago"]]
const MINIATURA_ANCHO := 160

const TAB_ANCHO := 116
const TAB_ALTO := 90
const MIN_ANCHO := 104
const MIN_ALTO := 58

signal cerrar_pedido

var con_grupo: bool = true     ## false en el creador: no hay grupo al que activar la escena

var seleccionada: String = ""
var _lista: Array = []
var _scroll: ScrollContainer
var _fila: HBoxContainer
var _mas: Button
var _menu_nuevo: PopupMenu
var _sub_biblioteca: PopupMenu
var _menu: PopupMenu
var _sub_interior: PopupMenu
var _menu_id: String = ""
var _edicion: LineEdit
var _edicion_id: String = ""
var _arrastrando: Pestana = null
var _origen_orden: Array = []


## Una pestaña dibujada a mano con los colores de Estilo (la miniatura es la captura de la escena).
class Pestana extends Control:
	signal entrada(tab: Control, ev: InputEvent)

	var id: String = ""
	var nombre: String = ""
	var activa: bool = false
	var preparada: bool = false
	var miniatura: Texture2D = null
	var elegida: bool = false
	var encima: bool = false
	var arrastrada: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(116, 90)
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE
		mouse_entered.connect(func() -> void:
			encima = true
			queue_redraw())
		mouse_exited.connect(func() -> void:
			encima = false
			queue_redraw())

	func _gui_input(ev: InputEvent) -> void:
		entrada.emit(self, ev)

	func _get_tooltip(_p: Vector2) -> String:
		var t := nombre
		if activa:
			t += "\nActiva para el grupo."
		elif preparada:
			t += "\nPreparada: los jugadores no la ven."
		t += "\nClic: elegir. Doble clic: abrir en grande. Arrastrar: reordenar. Clic derecho: más."
		return t

	func _ajustar(texto: String, fuente: Font, tam: int, ancho: float) -> String:
		if fuente.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x <= ancho:
			return texto
		var t := texto
		while t.length() > 1 and fuente.get_string_size(t + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x > ancho:
			t = t.substr(0, t.length() - 1)
		return t + "..."

	func _draw() -> void:
		var est: Node = get_node_or_null("/root/Estilo")
		if est == null:
			return
		var r := Rect2(Vector2.ZERO, size)
		var fondo: Color = est.MADERA_CLARA
		var borde: Color = est.LATON_OSCURO
		var grosor := 2
		if elegida:
			fondo = est.MADERA_CLARA.lightened(0.14)
			borde = est.LATON_CLARO
			grosor = 3
		elif encima:
			borde = est.LATON
		if activa and not elegida:
			borde = est.VINO.lightened(0.25)
		var sb: StyleBoxFlat = est.caja(fondo, borde, grosor, 4)
		draw_style_box(sb, r)
		var m := Rect2(6, 6, size.x - 12, MIN_ALTO)
		if miniatura != null:
			var ts := miniatura.get_size()
			var rel := m.size.x / m.size.y
			var src := Rect2(Vector2.ZERO, ts)
			if ts.x / ts.y > rel:
				src.size.x = ts.y * rel
				src.position.x = (ts.x - src.size.x) * 0.5
			else:
				src.size.y = ts.x / rel
				src.position.y = (ts.y - src.size.y) * 0.5
			draw_texture_rect_region(miniatura, m, src, Color(1, 1, 1, 0.55 if arrastrada else 1.0))
		else:
			draw_rect(m, est.MADERA)
			var ini := nombre.substr(0, 1).to_upper()
			var ft: Font = est.fuente_titulo
			var tt := ft.get_string_size(ini, HORIZONTAL_ALIGNMENT_LEFT, -1, 34)
			draw_string(ft, Vector2(m.position.x + (m.size.x - tt.x) * 0.5, m.position.y + m.size.y * 0.5 + 11), ini, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, est.LATON)
		draw_rect(m, Color(est.LATON_OSCURO, 0.9), false, 1.0)
		# marcas
		if activa:
			_marca(est, Rect2(m.position.x + 3, m.position.y + 3, 22, 22), "grupo", est.VINO)
		if preparada:
			_marca(est, Rect2(m.end.x - 25, m.position.y + 3, 22, 22), "preparar", est.AMBAR)
		# nombre
		var f: Font = est.fuente_ui_negrita
		var tam := 14
		var txt := _ajustar(nombre, f, tam, size.x - 12)
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
		var col: Color = est.PERGAMINO if (elegida or activa) else est.PERGAMINO_OSCURO
		draw_string(f, Vector2((size.x - w) * 0.5, size.y - 8), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, col)

	func _marca(est: Node, r: Rect2, icono: String, fondo: Color) -> void:
		draw_style_box(est.caja(fondo, est.LATON, 1, 4), r)
		var tex: Texture2D = est.get_node("/root/Catalogo").call("icono", icono) if has_node("/root/Catalogo") else null
		if tex != null:
			draw_texture_rect(tex, r.grow(-2), false)


func _ready() -> void:
	theme = Estilo.tema
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())   # el marco lo pone la Ventana que lo contiene
	mouse_filter = Control.MOUSE_FILTER_STOP
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	add_child(h)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size = Vector2(TAB_ANCHO + 16, TAB_ALTO + 16)
	_scroll.get_h_scroll_bar().modulate = Color(1, 1, 1, 0.0)
	_scroll.get_h_scroll_bar().custom_minimum_size.y = 0
	h.add_child(_scroll)
	_fila = HBoxContainer.new()
	_fila.add_theme_constant_override("separation", 6)
	_fila.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_fila)
	_mas = Button.new()
	_mas.text = "+\nNueva escena"
	_mas.tooltip_text = "Escena nueva: en blanco, desde una imagen, plantilla, biblioteca, importar un .tabmap o mundo generado"
	_mas.custom_minimum_size = Vector2(TAB_ANCHO, TAB_ALTO)
	_mas.focus_mode = Control.FOCUS_NONE
	_mas.add_theme_font_override("font", Estilo.fuente_ui_negrita)
	_mas.add_theme_font_size_override("font_size", 14)
	_mas.add_theme_color_override("font_color", Estilo.PERGAMINO)
	_mas.add_theme_color_override("font_hover_color", Estilo.PERGAMINO_CLARO)
	var n := Estilo.caja(Estilo.MADERA_CLARA, Estilo.LATON_OSCURO, 2, 4)
	var hv := Estilo.caja(Estilo.LATON_BOTON, Estilo.LATON_CLARO, 2, 4)
	var pr := Estilo.caja(Estilo.VINO, Estilo.LATON, 2, 4)
	_mas.add_theme_stylebox_override("normal", n)
	_mas.add_theme_stylebox_override("hover", hv)
	_mas.add_theme_stylebox_override("pressed", pr)
	_mas.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_mas.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mas.pressed.connect(_abrir_menu_nuevo)
	h.add_child(_mas)
	_crear_menus()
	_edicion = LineEdit.new()
	_edicion.visible = false
	_edicion.top_level = true
	_edicion.max_length = 48
	_edicion.text_submitted.connect(_terminar_edicion)
	_edicion.focus_exited.connect(func() -> void: _terminar_edicion(_edicion.text))
	add_child(_edicion)
	_pintar()


func _estilo_menu(m: PopupMenu) -> void:
	var caja := Estilo.caja_madera()
	caja.set_content_margin_all(8)
	m.add_theme_stylebox_override("panel", caja)
	m.add_theme_stylebox_override("hover", Estilo.caja(Estilo.VINO, Estilo.LATON, 1, 3))
	m.add_theme_font_override("font", Estilo.fuente_ui_negrita)
	m.add_theme_font_size_override("font_size", 16)
	m.add_theme_color_override("font_color", Estilo.PERGAMINO)
	m.add_theme_color_override("font_hover_color", Estilo.PERGAMINO_CLARO)
	m.add_theme_color_override("font_disabled_color", Color(Estilo.PERGAMINO, 0.4))
	m.add_theme_color_override("font_separator_color", Estilo.LATON)
	m.add_theme_constant_override("v_separation", 6)


func _crear_menus() -> void:
	_menu_nuevo = PopupMenu.new()
	_estilo_menu(_menu_nuevo)
	_menu_nuevo.add_item("En blanco", 0)
	_menu_nuevo.add_item("Desde una imagen...", 2)
	var sp := PopupMenu.new()
	sp.name = "Plantilla"
	_estilo_menu(sp)
	for e: Array in PLANTILLAS:
		sp.add_item(e[1])
		sp.set_item_metadata(sp.item_count - 1, e[0])
	sp.index_pressed.connect(func(i: int) -> void:
		nueva.emit({"tipo": "plantilla", "plantilla": str(sp.get_item_metadata(i)), "nombre": sp.get_item_text(i)}))
	_menu_nuevo.add_child(sp)
	_menu_nuevo.add_submenu_node_item("Desde plantilla", sp)
	var sg := PopupMenu.new()
	sg.name = "Generado"
	_estilo_menu(sg)
	for e: Array in GENERADOS:
		sg.add_item(e[1])
		sg.set_item_metadata(sg.item_count - 1, e[0])
	sg.index_pressed.connect(func(i: int) -> void:
		nueva.emit({"tipo": "generado", "generado": str(sg.get_item_metadata(i)), "semilla": randi() % 1000000, "nombre": "Mundo " + sg.get_item_text(i).to_lower()}))
	_menu_nuevo.add_child(sg)
	_menu_nuevo.add_submenu_node_item("Mundo generado", sg)
	_sub_biblioteca = PopupMenu.new()
	_sub_biblioteca.name = "Biblioteca"
	_estilo_menu(_sub_biblioteca)
	_sub_biblioteca.index_pressed.connect(func(i: int) -> void:
		var bid := str(_sub_biblioteca.get_item_metadata(i))
		if bid != "":
			nueva.emit({"tipo": "biblioteca", "id": bid, "nombre": _sub_biblioteca.get_item_text(i)}))
	_menu_nuevo.add_child(_sub_biblioteca)
	_menu_nuevo.add_submenu_node_item("Desde la biblioteca de mapas", _sub_biblioteca)
	_menu_nuevo.add_item("Importar mapa (.tabmap)...", 1)
	_menu_nuevo.id_pressed.connect(func(i: int) -> void:
		if i == 0:
			nueva.emit({"tipo": "blanco", "nombre": "Mapa nuevo"})
		elif i == 1:
			nueva.emit({"tipo": "importar"})
		elif i == 2:
			nueva.emit({"tipo": "imagen"}))
	add_child(_menu_nuevo)

	_menu = PopupMenu.new()
	_estilo_menu(_menu)
	_menu.add_item("Duplicar", 1)
	_menu.add_item("Renombrar", 2)
	_menu.add_item("Activar para el grupo", 3)
	_sub_interior = PopupMenu.new()
	_sub_interior.name = "Interior"
	_estilo_menu(_sub_interior)
	for e: Array in INTERIORES:
		_sub_interior.add_item(e[1])
		_sub_interior.set_item_metadata(_sub_interior.item_count - 1, e[0])
	_sub_interior.index_pressed.connect(func(i: int) -> void:
		accion.emit(_menu_id, "crear_interior:" + str(_sub_interior.get_item_metadata(i))))
	_menu.add_child(_sub_interior)
	_menu.add_submenu_node_item("Crear interior", _sub_interior)
	_menu.add_separator()
	_menu.add_item("Borrar", 5)
	_menu.id_pressed.connect(_menu_elegido)
	add_child(_menu)


func _abrir_menu_nuevo() -> void:
	_sub_biblioteca.clear()
	for m: Variant in BibliotecaMapas.listar():
		_sub_biblioteca.add_item("%s (%s x %s)" % [(m as Dictionary).get("nombre", "?"), (m as Dictionary).get("ancho", "?"), (m as Dictionary).get("alto", "?")])
		_sub_biblioteca.set_item_metadata(_sub_biblioteca.item_count - 1, str((m as Dictionary).get("id", "")))
	if _sub_biblioteca.item_count == 0:
		_sub_biblioteca.add_item("(Vacía: guarda mapas desde el creador)")
		_sub_biblioteca.set_item_disabled(0, true)
	var r := _mas.get_global_rect()
	_menu_nuevo.popup(Rect2i(Vector2i(int(r.position.x), int(r.end.y + 4)), Vector2i.ZERO))


# ------------------------------------------------------------------ datos
## lista: Array de {id, nombre, activa, preparada, miniatura: Texture2D}
func poner(lista: Array) -> void:
	_lista = lista.duplicate()
	var ids: Array = _lista.map(func(e: Dictionary) -> String: return str(e.get("id", "")))
	if not ids.has(seleccionada):
		seleccionada = ""
		for e: Dictionary in _lista:
			if bool(e.get("activa", false)):
				seleccionada = str(e.get("id", ""))
		if seleccionada == "" and not ids.is_empty():
			seleccionada = str(ids[0])
	if _fila != null:
		_pintar()


## Marca una pestaña sin emitir señales (p. ej. al cambiar de mapa desde otro sitio).
func elegir(id: String) -> void:
	seleccionada = id
	for t in _tabs():
		t.elegida = t.id == id
		t.queue_redraw()
	_ver(id)


## Cambia solo la miniatura de una pestaña (tras guardar y capturar de nuevo).
func poner_miniatura(id: String, tex: Texture2D) -> void:
	for e: Dictionary in _lista:
		if str(e.get("id", "")) == id:
			e["miniatura"] = tex
	for t in _tabs():
		if t.id == id:
			t.miniatura = tex
			t.queue_redraw()


func ids() -> Array:
	return _tabs().map(func(t: Pestana) -> String: return t.id)


func _tabs() -> Array:
	var r: Array = []
	if _fila == null:
		return r
	for c in _fila.get_children():
		if c is Pestana and not c.is_queued_for_deletion():
			r.append(c)
	return r


func tab(id: String) -> Control:
	for t in _tabs():
		if t.id == id:
			return t
	return null


func _pintar() -> void:
	for c in _fila.get_children():
		_fila.remove_child(c)
		c.queue_free()
	for e: Dictionary in _lista:
		var t := Pestana.new()
		t.id = str(e.get("id", ""))
		t.nombre = str(e.get("nombre", "Mapa"))
		t.activa = bool(e.get("activa", false))
		t.preparada = bool(e.get("preparada", false))
		t.miniatura = e.get("miniatura") as Texture2D
		t.elegida = t.id == seleccionada
		t.entrada.connect(_al_entrar)
		_fila.add_child(t)


func _ver(id: String) -> void:
	var t := tab(id)
	if t == null or _scroll == null:
		return
	await get_tree().process_frame
	if not is_instance_valid(t):
		return
	var x := t.position.x
	if x < _scroll.scroll_horizontal:
		_scroll.scroll_horizontal = int(x)
	elif x + t.size.x > _scroll.scroll_horizontal + _scroll.size.x:
		_scroll.scroll_horizontal = int(x + t.size.x - _scroll.size.x)


# ------------------------------------------------------------------ entrada
var _pulsado: Pestana = null
var _pulsado_pos: Vector2 = Vector2.ZERO
var _moviendo: bool = false


func _al_entrar(t: Control, ev: InputEvent) -> void:
	var tb := t as Pestana
	var b := ev as InputEventMouseButton
	if b != null:
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				_pulsado = tb
				_pulsado_pos = b.global_position
				_moviendo = false
				if b.double_click:
					_pulsado = null
					_marcar(tb.id)
					abrir.emit(tb.id)
			else:
				if _pulsado == tb and not _moviendo:
					_marcar(tb.id)
					seleccionar.emit(tb.id)
				elif _moviendo:
					_terminar_arrastre()
				_pulsado = null
		elif b.button_index == MOUSE_BUTTON_RIGHT and b.pressed:
			_abrir_menu(tb, b.global_position)
		elif b.button_index == MOUSE_BUTTON_WHEEL_UP and b.pressed:
			_scroll.scroll_horizontal -= 60
		elif b.button_index == MOUSE_BUTTON_WHEEL_DOWN and b.pressed:
			_scroll.scroll_horizontal += 60
		if b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			accept_event()
			get_viewport().set_input_as_handled()
		return
	var m := ev as InputEventMouseMotion
	if m != null and _pulsado == tb and (m.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		if not _moviendo and m.global_position.distance_to(_pulsado_pos) > 8.0:
			_moviendo = true
			_origen_orden = ids()
			tb.arrastrada = true
			tb.modulate = Color(1, 1, 1, 0.8)
			_arrastrando = tb
			tb.queue_redraw()
		if _moviendo:
			_mover_a(tb, m.global_position.x)


func _marcar(id: String) -> void:
	seleccionada = id
	for t in _tabs():
		t.elegida = t.id == id
		t.queue_redraw()


func _mover_a(t: Pestana, x_global: float) -> void:
	var idx := 0
	for o in _tabs():
		if o == t:
			continue
		var cx: float = o.global_position.x + o.size.x * 0.5
		if x_global > cx:
			idx += 1
	if idx != t.get_index():
		_fila.move_child(t, idx)


func _terminar_arrastre() -> void:
	if _arrastrando != null and is_instance_valid(_arrastrando):
		_arrastrando.arrastrada = false
		_arrastrando.modulate = Color.WHITE
		_arrastrando.queue_redraw()
	_arrastrando = null
	_moviendo = false
	var nuevos := ids()
	if nuevos != _origen_orden:
		var orden_mapa := {}
		for i in nuevos.size():
			orden_mapa[nuevos[i]] = i
		_lista.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(orden_mapa.get(str(a.get("id", "")), 0)) < int(orden_mapa.get(str(b.get("id", "")), 0)))
		reordenar.emit(nuevos)


func _gui_input(ev: InputEvent) -> void:
	var b := ev as InputEventMouseButton
	if b != null and b.pressed and _scroll != null:
		if b.button_index == MOUSE_BUTTON_WHEEL_UP:
			_scroll.scroll_horizontal -= 60
		elif b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_scroll.scroll_horizontal += 60
	if b != null and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
		accept_event()


# ------------------------------------------------------------------ menú de una pestaña
func _abrir_menu(t: Pestana, pos: Vector2) -> void:
	_menu_id = t.id
	_marcar(t.id)
	seleccionar.emit(t.id)
	_menu.set_item_disabled(_menu.get_item_index(3), t.activa or not con_grupo)
	_menu.set_item_tooltip(_menu.get_item_index(3), "" if con_grupo else "Solo en partida: aquí no hay grupo.")
	_menu.set_item_disabled(_menu.get_item_index(5), t.activa)
	_menu.set_item_tooltip(_menu.get_item_index(5), "La escena activa no se puede borrar: activa otra antes." if t.activa else "")
	_menu.popup(Rect2i(Vector2i(int(pos.x), int(pos.y)), Vector2i.ZERO))


func _menu_elegido(i: int) -> void:
	match i:
		1: accion.emit(_menu_id, "duplicar")
		2: empezar_renombrar(_menu_id)
		3: accion.emit(_menu_id, "activar")
		5: _confirmar_borrar(_menu_id)


func empezar_renombrar(id: String) -> void:
	var t := tab(id) as Pestana
	if t == null:
		return
	_edicion_id = id
	_edicion.text = t.nombre
	_edicion.visible = true
	var r := t.get_global_rect()
	_edicion.global_position = Vector2(r.position.x, r.end.y - 28)
	_edicion.size = Vector2(maxf(r.size.x, 150.0), 28)
	_edicion.grab_focus()
	_edicion.select_all()


func _terminar_edicion(texto: String) -> void:
	if _edicion_id == "":
		return
	var id := _edicion_id
	_edicion_id = ""
	_edicion.visible = false
	var n := texto.strip_edges()
	var t := tab(id) as Pestana
	if n != "" and t != null and n != t.nombre:
		t.nombre = n
		t.queue_redraw()
		for e: Dictionary in _lista:
			if str(e.get("id", "")) == id:
				e["nombre"] = n
		renombrada.emit(id, n)


func _confirmar_borrar(id: String) -> void:
	var t := tab(id) as Pestana
	if t == null:
		return
	Ventana.confirmar("Borrar mapa", "Se borrará \"%s\" con todo lo que tiene. No se puede deshacer." % t.nombre,
		func() -> void: accion.emit(id, "borrar"), "Borrar")


# ------------------------------------------------------------------ miniaturas
## Captura del viewport de la escena, reducida a 160 px de ancho. Devuelve null si no hay imagen (p. ej. headless).
static func capturar_miniatura(vp: Viewport) -> Texture2D:
	if vp == null:
		return null
	var tx := vp.get_texture()
	if tx == null:
		return null
	return miniatura_de_imagen(tx.get_image())


static func miniatura_de_imagen(img: Image) -> Texture2D:
	if img == null or img.is_empty():
		return null
	var i := img.duplicate() as Image
	if i.is_compressed():
		i.decompress()
	var h := maxi(int(round(float(MINIATURA_ANCHO) * float(i.get_height()) / float(i.get_width()))), 1)
	i.resize(MINIATURA_ANCHO, h, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(i)
