extends PanelContainer
## Panel del constructor (pergamino): herramientas, catálogo, propiedades de lo seleccionado, ambiente y plantillas.
## Uso: var p := EditorPanel.new(); add_child(p); p.vincular(editor).  Se ancla a la izquierda salvo que anclar = false.

signal cerrar_pedido()

const AmbienteScript := preload("res://scripts/mundo/ambiente.gd")

const TOOLS := [
	["seleccionar", "seleccionar", "Seleccionar (V)"],
	["suelo", "mapa", "Suelo (F): pincel, rectángulo, relleno"],
	["muro", "muros", "Muro (M): clic en esquinas, doble clic termina"],
	["habitacion", "encuentro", "Habitación (H): suelo y cuatro muros"],
	["hueco", "salir", "Puerta, ventana o arco (P)"],
	["objeto", "objeto", "Objeto (O)"],
	["imagen", "imagen", "Imagen propia (I)"],
	["luz", "luz", "Luz (L)"],
	["calle", "movimiento", "Calle (C): traza una calle adoquinada con aceras"],
	["interior", "inicio", "Crear interior aquí (N): elige casillas y crea una escena enlazada"],
]
const NOMBRES := {"seleccionar": "Seleccionar", "suelo": "Suelo", "muro": "Muro", "habitacion": "Habitación", "hueco": "Puerta, ventana o arco",
	"objeto": "Objeto", "imagen": "Imagen", "luz": "Luz", "calle": "Calle", "interior": "Crear interior aquí"}
const PLANTILLAS := [["taberna", "Taberna"], ["mazmorra", "Mazmorra pequeña"], ["casa", "Casa"], ["cueva", "Cueva"], ["torre", "Torre"], ["calle_aldea", "Calle de aldea"], ["plaza", "Plaza"]]

var anclar: bool = true
var editor: Node = null
var _col: VBoxContainer
var _btn_tool: Dictionary = {}
var _grupo := ButtonGroup.new()
var _lbl_tool: Label
var _ctx: Dictionary = {}
var _b_deshacer: Button
var _b_rehacer: Button
var _b_2d: Button
var _b_3d: Button
var _b_gizmo: Dictionary = {}
var _lista_suelo: ItemList
var _lista_muro: ItemList
var _lista_obj: ItemList
var _lista_calle: ItemList
var _cat_obj: OptionButton
var _busqueda: LineEdit
var _props: VBoxContainer
var _oculto: VBoxContainer
var _prop_ctl: Dictionary = {}
var _prop_clave: String = ""
var _dialogo: FileDialog
var _lbl_img: Label
var _amb: Dictionary = {}
var _swatches: Dictionary = {}
var _sync: bool = false


func _ready() -> void:
	theme = Estilo.tema   # dentro de un CanvasLayer el tema global no se hereda
	var sb := Estilo.caja_pergamino()
	sb.set_content_margin_all(26)
	add_theme_stylebox_override("panel", sb)
	custom_minimum_size = Vector2(350, 0)
	if anclar:
		set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
		offset_right = 350
		offset_left = 6
		offset_top = 6
		offset_bottom = -6
	mouse_filter = Control.MOUSE_FILTER_STOP
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	_col = VBoxContainer.new()
	_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_col.add_theme_constant_override("separation", 8)
	sc.add_child(_col)
	_construir_cabecera()
	_construir_contextos()
	for n: Control in [_busqueda, _cat_obj, _lista_obj]:
		n.visible = false
	var col_real := _col
	_col = _oculto  ## ambiente y plantillas van a sus propias ventanas
	_construir_ambiente_y_plantillas()
	_col = col_real


# ------------------------------------------------------------------ piezas sueltas
func _etq(t: String, tam: int = 16, atenuada: bool = false) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", tam)
	if atenuada:
		l.add_theme_color_override("font_color", Color(Estilo.TINTA, 0.7))
	return l


func _seccion(t: String) -> Label:
	return Estilo.etiqueta_versalitas(t, 16)


func _boton(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	return b


func _fila(t: String, c: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := _etq(t)
	l.custom_minimum_size.x = 96
	h.add_child(l)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(c)
	return h


func _spin(minimo: float, maximo: float, paso: float, valor: float, cb: Callable) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = minimo
	s.max_value = maximo
	s.step = paso
	s.value = valor
	s.value_changed.connect(func(v: float) -> void:
		if not _sync:
			cb.call(v))
	return s


func _check(t: String, valor: bool, cb: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = t
	c.button_pressed = valor
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(func(v: bool) -> void:
		if not _sync:
			cb.call(v))
	return c


## items: [[valor, texto], ...]
func _opcion(items: Array, actual: Variant, cb: Callable) -> OptionButton:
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


func _estilizar_lista(il: ItemList) -> void:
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


func _swatch(col: Color) -> Texture2D:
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


# ------------------------------------------------------------------ construcción
func _construir_cabecera() -> void:
	var cab := HBoxContainer.new()
	cab.add_child(Estilo.titulo("Constructor", 30))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cab.add_child(sp)
	cab.add_child(_boton("Cerrar", func() -> void: cerrar_pedido.emit()))
	_col.add_child(cab)

	var vistas := HBoxContainer.new()
	_b_2d = _boton("Plano 2D", func() -> void:
		if editor != null and editor.vista != "2d": editor.alternar_vista())
	_b_3d = _boton("Vista 3D", func() -> void:
		if editor != null and editor.vista != "3d": editor.alternar_vista())
	var gv := ButtonGroup.new()
	for b: Button in [_b_2d, _b_3d]:
		b.toggle_mode = true
		b.button_group = gv
		vistas.add_child(b)
	_b_2d.button_pressed = true
	_col.add_child(vistas)

	var rej := GridContainer.new()
	rej.columns = 4
	rej.add_theme_constant_override("h_separation", 6)
	rej.add_theme_constant_override("v_separation", 6)
	for t: Array in TOOLS:
		var b := Estilo.boton_icono(t[1], t[2], 46)
		b.toggle_mode = true
		b.button_group = _grupo
		b.pressed.connect(func() -> void:
			if editor != null: editor.elegir_herramienta(t[0]))
		_btn_tool[t[0]] = b
		rej.add_child(b)
	_col.add_child(rej)
	_lbl_tool = Estilo.titulo("Seleccionar", 22, Estilo.VINO)
	_col.add_child(_lbl_tool)

	var acc := GridContainer.new()
	acc.columns = 2
	_b_deshacer = _boton("Deshacer", func() -> void: editor.deshacer())
	_b_rehacer = _boton("Rehacer", func() -> void: editor.rehacer())
	acc.add_child(_b_deshacer)
	acc.add_child(_b_rehacer)
	acc.add_child(_boton("Duplicar", func() -> void: editor.duplicar()))
	acc.add_child(_boton("Borrar", func() -> void: editor.borrar()))
	_col.add_child(acc)
	_col.add_child(HSeparator.new())


func _ctx_nuevo(nombre: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.visible = false
	_ctx[nombre] = v
	_col.add_child(v)
	return v


func _construir_contextos() -> void:
	# --- seleccionar
	var s := _ctx_nuevo("seleccionar")
	s.add_child(_seccion("Mover, girar, escalar"))
	var g := HBoxContainer.new()
	var gg := ButtonGroup.new()
	for e: Array in [["mover", "Mover (G)"], ["girar", "Girar (T)"], ["escalar", "Escalar (E)"]]:
		var b := _boton(e[1], func() -> void: editor.elegir_gizmo(e[0]))
		b.toggle_mode = true
		b.button_group = gg
		_b_gizmo[e[0]] = b
		g.add_child(b)
	_b_gizmo["mover"].button_pressed = true
	s.add_child(g)
	s.add_child(_etq("Flechas: empujar. Re Pág y Av Pág: altura. Mays: fino.", 14, true))
	_props = VBoxContainer.new()
	_props.add_theme_constant_override("separation", 6)
	_oculto = VBoxContainer.new()  ## las propiedades viven en su ventana; aqui solo se mantiene el codigo heredado
	_oculto.visible = false
	add_child(_oculto)
	_oculto.add_child(_props)

	# --- suelo
	var su := _ctx_nuevo("suelo")
	su.add_child(_seccion("Modo"))
	var hm := HBoxContainer.new()
	var gm := ButtonGroup.new()
	for e: Array in [["pincel", "Pincel"], ["rectangulo", "Rectángulo"], ["relleno", "Relleno"]]:
		var b := _boton(e[1], func() -> void: editor.p_suelo_modo = e[0])
		b.toggle_mode = true
		b.button_group = gm
		b.button_pressed = e[0] == "pincel"
		hm.add_child(b)
	su.add_child(hm)
	su.add_child(_fila("Tamaño", _spin(1, 8, 1, 1, func(v: float) -> void: editor.p_suelo_radio = int(v))))
	su.add_child(_etq("Mays + clic borra. Clic derecho borra una casilla. El relleno respeta los muros.", 14, true))
	su.add_child(_seccion("Material"))
	_lista_suelo = _lista_materiales(su, ["suelo", "camino", "terreno"], func(id: String) -> void: editor.p_suelo_mat = id)

	# --- muro / habitación comparten el material de muro
	var mu := _ctx_nuevo("muro")
	mu.add_child(_etq("Clic en una esquina y en otra para trazar. Arrastrar también vale. Doble clic o Esc termina; Alt permite diagonales.", 14, true))
	mu.add_child(_fila("Alto (m)", _spin(1, 8, 0.25, 3.0, func(v: float) -> void: editor.p_muro_alto = v)))
	mu.add_child(_fila("Grosor (m)", _spin(0.1, 1.5, 0.05, 0.3, func(v: float) -> void: editor.p_muro_grosor = v)))
	mu.add_child(_seccion("Material del muro"))
	_lista_muro = _lista_materiales(mu, ["muro"], func(id: String) -> void: editor.p_muro_mat = id)

	var ha := _ctx_nuevo("habitacion")
	ha.add_child(_etq("Arrastra un rectángulo: se pone el suelo y los cuatro muros a la vez. Usa el suelo y el muro elegidos en sus herramientas.", 14, true))

	# --- interior
	var it := _ctx_nuevo("interior")
	it.add_child(_etq("Haz clic en una casilla o arrastra varias: se crea una escena interior nueva con la plantilla elegida y un enlace de ida y vuelta. Con algo seleccionado, usa el botón.", 14, true))
	it.add_child(_fila("Plantilla", _opcion([["taberna", "Taberna"], ["mazmorra", "Mazmorra"], ["casa", "Casa"], ["cueva", "Cueva"], ["torre", "Torre"]], "taberna", func(v: Variant) -> void: editor.p_interior_plantilla = str(v))))
	it.add_child(_boton("Crear interior en la selección", func() -> void: editor.crear_interior_aqui()))

	# --- hueco
	var hu := _ctx_nuevo("hueco")
	hu.add_child(_etq("Pasa el ratón por un muro y haz clic. Clic derecho quita el hueco.", 14, true))
	hu.add_child(_fila("Tipo", _opcion([["puerta", "Puerta"], ["ventana", "Ventana"], ["arco", "Arco"]], "puerta", func(v: Variant) -> void: editor.p_hueco_tipo = str(v))))
	hu.add_child(_fila("Ancho (m)", _spin(0.5, 4.0, 0.1, 1.2, func(v: float) -> void: editor.p_hueco_ancho = v)))

	# --- objeto
	var ob := _ctx_nuevo("objeto")
	_busqueda = LineEdit.new()
	_busqueda.placeholder_text = "Buscar objeto..."
	_busqueda.clear_button_enabled = true
	_busqueda.text_changed.connect(func(_t: String) -> void: _llenar_objetos())
	ob.add_child(_busqueda)
	_cat_obj = OptionButton.new()
	_cat_obj.focus_mode = Control.FOCUS_NONE
	_cat_obj.item_selected.connect(func(_i: int) -> void: _llenar_objetos())
	ob.add_child(_cat_obj)
	_lista_obj = ItemList.new()
	_estilizar_lista(_lista_obj)
	_lista_obj.custom_minimum_size = Vector2(0, 260)
	_lista_obj.item_selected.connect(func(i: int) -> void: editor.elegir_modelo(str(_lista_obj.get_item_metadata(i))))
	ob.add_child(_lista_obj)
	ob.add_child(_fila("Escala", _spin(0.1, 6, 0.05, 1.0, func(v: float) -> void:
		editor.p_modelo_esc = v
		editor.refrescar_fantasma())))
	ob.add_child(_etq("R o Mays + rueda: girar el fantasma. En 3D se apila sobre otros objetos.", 14, true))

	# --- imagen
	var im := _ctx_nuevo("imagen")
	im.add_child(_boton("Subir imagen...", func() -> void: _dialogo.popup_centered(Vector2i(760, 480))))
	_lbl_img = _etq("Ninguna imagen elegida.", 14, true)
	im.add_child(_lbl_img)
	im.add_child(_fila("Como", _opcion([["suelo", "Plano en el suelo"], ["cartel", "Cartel en la pared"], ["standee", "Standee de pie"]], "suelo", func(v: Variant) -> void:
		editor.p_img_modo = str(v)
		editor.refrescar_fantasma())))
	im.add_child(_etq("Mays + rueda o R gira antes de colocar. Los PNG con transparencia se recortan.", 14, true))
	_dialogo = FileDialog.new()
	_dialogo.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialogo.access = FileDialog.ACCESS_FILESYSTEM
	_dialogo.use_native_dialog = false
	_dialogo.title = "Subir imagen"
	_dialogo.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Imágenes"])
	_dialogo.file_selected.connect(func(ruta: String) -> void:
		if editor != null and editor.elegir_imagen(ruta):
			_lbl_img.text = ruta.get_file()
		else:
			_lbl_img.text = "No se pudo abrir la imagen.")
	add_child(_dialogo)

	# --- calle
	var ca := _ctx_nuevo("calle")
	ca.add_child(_etq("Clic para poner puntos; doble clic o Intro termina. Clic derecho termina, o borra la calle más cercana si no estás trazando.", 14, true))
	ca.add_child(_fila("Ancho (m)", _spin(2, 14, 0.5, 4.5, func(v: float) -> void: editor.p_calle_ancho = v)))
	ca.add_child(_check("Aceras elevadas", true, func(v: bool) -> void: editor.p_calle_acera = v))
	ca.add_child(_seccion("Adoquín"))
	_lista_calle = _lista_materiales(ca, ["camino"], func(id: String) -> void: editor.p_calle_mat = id)

	# --- luz
	var lu := _ctx_nuevo("luz")
	var cb := ColorPickerButton.new()
	cb.color = Color("ffb070")
	cb.custom_minimum_size = Vector2(0, 30)
	cb.focus_mode = Control.FOCUS_NONE
	cb.color_changed.connect(func(c: Color) -> void: editor.p_luz_color = "#" + c.to_html(false))
	lu.add_child(_fila("Color", cb))
	lu.add_child(_fila("Energía", _spin(0.1, 8, 0.1, 1.5, func(v: float) -> void: editor.p_luz_energia = v)))
	lu.add_child(_fila("Radio", _spin(1, 30, 0.5, 6.0, func(v: float) -> void: editor.p_luz_radio = v)))
	lu.add_child(_check("Parpadeo de antorcha", true, func(v: bool) -> void: editor.p_luz_parpadeo = v))


func _lista_materiales(padre: Control, cats: Array, al_elegir: Callable) -> ItemList:
	var il := ItemList.new()
	_estilizar_lista(il)
	il.custom_minimum_size = Vector2(0, 170)
	il.set_meta("cats", cats)
	if cats.size() > 1:
		var op := OptionButton.new()
		op.focus_mode = Control.FOCUS_NONE
		for c: String in cats:
			op.add_item(c.capitalize())
		op.item_selected.connect(func(i: int) -> void: _llenar_materiales(il, cats[i]))
		padre.add_child(op)
	padre.add_child(il)
	il.item_selected.connect(func(i: int) -> void: al_elegir.call(str(il.get_item_metadata(i))))
	return il


func _llenar_materiales(il: ItemList, cat: String) -> void:
	il.clear()
	for e: Variant in editor.mundo.catalogo_materiales(cat):
		var d := e as Dictionary
		var id := str(d.get("id", ""))
		var tex: Texture2D = editor.mundo.miniatura(id)
		if tex == null:
			tex = _swatch(editor.mundo.color_respaldo(id))
		var i := il.add_item(str(d.get("nombre", id)), tex)
		il.set_item_metadata(i, id)
		il.set_item_tooltip(i, str(d.get("nombre", id)))


func _llenar_objetos() -> void:
	_lista_obj.clear()
	var q := _busqueda.text.strip_edges().to_lower()
	var cats: Array = []
	if q != "":
		cats = editor.mundo.categorias_modelos()
	elif _cat_obj.item_count > 0:
		cats = [_cat_obj.get_item_metadata(_cat_obj.selected)]
	for cat: Variant in cats:
		for e: Variant in editor.mundo.catalogo_modelos(str(cat)):
			var d := e as Dictionary
			var id := str(d.get("id", ""))
			var nombre := str(d.get("nombre", id))
			if q != "" and not (nombre.to_lower().contains(q) or id.to_lower().contains(q)):
				continue
			var tex: Texture2D = editor.mundo.miniatura(id)
			if tex == null:
				tex = _swatch(editor.mundo.color_respaldo("obj_" + id))
			var i := _lista_obj.add_item(nombre, tex)
			_lista_obj.set_item_metadata(i, id)
			_lista_obj.set_item_tooltip(i, nombre)
			if id == editor.p_modelo_id:
				_lista_obj.select(i)


func _construir_ambiente_y_plantillas() -> void:
	_col.add_child(HSeparator.new())
	_col.add_child(_seccion("Ambiente"))
	var hora := HSlider.new()
	hora.min_value = 0.0
	hora.max_value = 24.0
	hora.step = 0.25
	hora.value = 18.0
	hora.custom_minimum_size = Vector2(0, 22)
	hora.focus_mode = Control.FOCUS_NONE
	var lh := _etq("Hora 18:00")
	hora.value_changed.connect(func(v: float) -> void:
		lh.text = "Hora %02d:%02d" % [int(v) % 24, int(fmod(v, 1.0) * 60.0)]
		if not _sync and editor != null:
			editor.set_prop("hora", v))
	_col.add_child(lh)
	_col.add_child(hora)
	var inte := _check("Interior (oscuro, sin sol)", false, func(v: bool) -> void: editor.set_prop("interior", v))
	_col.add_child(inte)
	var nie := HSlider.new()
	nie.min_value = 0.0
	nie.max_value = 1.0
	nie.step = 0.05
	nie.custom_minimum_size = Vector2(0, 22)
	nie.focus_mode = Control.FOCUS_NONE
	nie.value_changed.connect(func(v: float) -> void:
		if not _sync and editor != null:
			editor.set_prop("niebla", v))
	_col.add_child(_fila("Niebla", nie))
	var cielos: Array = [["", "Automático"]]
	var rec := get_node_or_null("/root/Recursos")
	if rec != null and rec.has_method("cielos"):
		for c: Variant in rec.call("cielos"):
			cielos.append([str((c as Dictionary).get("id", "")), str((c as Dictionary).get("nombre", ""))])
	var cie := _opcion(cielos, "", func(v: Variant) -> void:
		if not _sync and editor != null:
			editor.set_prop("cielo", str(v)))
	_col.add_child(_fila("Cielo", cie))
	var cli := _opcion([["despejado", "Despejado"], ["lluvia", "Lluvia"], ["nieve", "Nieve"], ["niebla", "Niebla"]], "despejado", func(v: Variant) -> void:
		if not _sync and editor != null:
			editor.set_prop("clima", str(v)))
	_col.add_child(_fila("Clima", cli))
	_amb = {"hora": hora, "interior": inte, "niebla": nie, "lh": lh, "cielo": cie, "clima": cli}
	_construir_cielo()

	_col.add_child(HSeparator.new())
	_col.add_child(_seccion("Plantillas rápidas"))
	var op := _opcion(PLANTILLAS, "taberna", func(_v: Variant) -> void: pass)
	_col.add_child(op)
	_col.add_child(_boton("Aplicar plantilla", func() -> void:
		editor.aplicar_plantilla(str(op.get_item_metadata(op.selected)))))
	_col.add_child(_seccion("Ajuste a la cuadrícula"))
	_col.add_child(_opcion([[0.0, "Libre"], [0.25, "Un cuarto de casilla"], [0.5, "Media casilla"], [1.0, "Casilla entera"]], 0.5, func(v: Variant) -> void: editor.ajuste = float(v)))
	var luz_ed := _check("Luz del editor en 3D", true, func(v: bool) -> void:
		editor.luz_editor = v
		editor._poner_vista(editor.vista))
	_col.add_child(luz_ed)
	_col.add_child(_etq("Tab: 2D / 3D. Rueda: zoom. Botón central o derecho arrastrando: mover la vista (en 3D, el derecho gira). WASD mueve. Ctrl+Z / Ctrl+Y deshacer y rehacer, Ctrl+D duplicar, Supr borra.", 14, true))


## Cielo editable: preajustes, colores, nubes, estrellas, energías, nieve, relámpagos y ceniza (claves nuevas de ambiente.gd).
func _construir_cielo() -> void:
	_col.add_child(_seccion("Cielo"))
	var items: Array = [["", "Personalizado"]]
	items.append_array(AmbienteScript.lista_preajustes())
	var pre := _opcion(items, "", func(v: Variant) -> void:
		if not _sync and editor != null and str(v) != "":
			editor.aplicar_preajuste(str(v)))
	_col.add_child(_fila("Preajuste", pre))
	_amb["preajuste"] = pre
	for e: Array in [["color_cielo", "Cielo", "#2c63c4"], ["color_horizonte", "Horizonte", "#b7cfe8"], ["color_sol", "Sol", "#fff2da"],
			["color_ambiente", "Ambiente", "#9db3d8"], ["color_niebla", "Niebla", "#b8cce6"]]:
		var cb := ColorPickerButton.new()
		cb.custom_minimum_size = Vector2(0, 28)
		cb.focus_mode = Control.FOCUS_NONE
		cb.edit_alpha = false
		cb.color = Color.html(e[2])
		cb.color_changed.connect(func(c: Color) -> void:
			if not _sync and editor != null:
				editor.set_prop(e[0], "#" + c.to_html(false)))
		_amb[e[0]] = cb
		_col.add_child(_fila(e[1], cb))
	for e: Array in [["nubes", "Nubes", 0.0, 1.0, 0.05, 0.0], ["estrellas", "Estrellas", 0.0, 1.0, 0.05, 0.0],
			["sol_energia", "Luz del sol", 0.0, 3.0, 0.05, 1.0], ["ambiente_energia", "Luz ambiente", 0.0, 3.0, 0.05, 1.0],
			["nieve_suelo", "Nieve en el suelo", 0.0, 1.0, 0.05, 0.0]]:
		var sl := HSlider.new()
		sl.min_value = e[2]
		sl.max_value = e[3]
		sl.step = e[4]
		sl.value = e[5]
		sl.custom_minimum_size = Vector2(0, 22)
		sl.focus_mode = Control.FOCUS_NONE
		sl.value_changed.connect(func(v: float) -> void:
			if not _sync and editor != null:
				editor.set_prop(e[0], v))
		_amb[e[0]] = sl
		_col.add_child(_fila(e[1], sl))
	var rel := _check("Relámpagos y trueno lejano", false, func(v: bool) -> void: editor.set_prop("relampagos", v))
	_amb["relampagos"] = rel
	_col.add_child(rel)
	var cen := _check("Ceniza y brasas", false, func(v: bool) -> void: editor.set_prop("ceniza", v))
	_amb["ceniza"] = cen
	_col.add_child(cen)
	_col.add_child(_boton("Volver al cielo automático", func() -> void: editor.restablecer_cielo()))
	_col.add_child(_etq("El cielo automático sale de la hora. Con un preajuste o un color, el cielo es propio (con nubes y estrellas).", 14, true))


# ------------------------------------------------------------------ vínculo con el editor
func vincular(ed: Node) -> void:
	editor = ed
	editor.margen_izq = 360.0 if anclar else 0.0
	editor.estado_cambiado.connect(_al_cambiar_estado)
	editor.herramienta_cambiada.connect(func(_n: String) -> void: _al_cambiar_estado())
	_llenar_materiales(_lista_suelo, "suelo")
	_llenar_materiales(_lista_muro, "muro")
	_llenar_materiales(_lista_calle, "camino")
	_cat_obj.clear()
	for c: Variant in editor.mundo.categorias_modelos() if editor.mundo != null else []:
		_cat_obj.add_item(str(c).capitalize())
		_cat_obj.set_item_metadata(_cat_obj.item_count - 1, c)
	_llenar_objetos()
	_al_cambiar_estado()


func _al_cambiar_estado() -> void:
	if editor == null or _col == null:
		return
	_sync = true
	var h: String = editor.herramienta
	(_btn_tool[h] as Button).set_pressed_no_signal(true)
	_lbl_tool.text = NOMBRES.get(h, h)
	for k: String in _ctx:
		(_ctx[k] as Control).visible = k == h
	if h == "habitacion":
		(_ctx["muro"] as Control).visible = true
		(_ctx["suelo"] as Control).visible = true
	_b_deshacer.disabled = not editor.puede_deshacer()
	_b_rehacer.disabled = not editor.puede_rehacer()
	_b_2d.set_pressed_no_signal(editor.vista == "2d")
	_b_3d.set_pressed_no_signal(editor.vista == "3d")
	(_b_gizmo[editor.gizmo] as Button).set_pressed_no_signal(true)
	_sync_props()
	var a: Dictionary = editor.datos.get("ambiente", {})
	(_amb["hora"] as HSlider).set_value_no_signal(float(a.get("hora", 18.0)))
	(_amb["interior"] as CheckBox).set_pressed_no_signal(bool(a.get("interior", false)))
	(_amb["niebla"] as HSlider).set_value_no_signal(float(a.get("niebla", 0.0)))
	for k: String in ["cielo", "clima"]:
		var ob := _amb[k] as OptionButton
		var cur := str(a.get(k, "" if k == "cielo" else "despejado"))
		for ii in ob.item_count:
			if str(ob.get_item_metadata(ii)) == cur:
				ob.select(ii)
	var pid := str(a.get("preajuste", ""))
	var pre := _amb["preajuste"] as OptionButton
	for ii in pre.item_count:
		if str(pre.get_item_metadata(ii)) == pid:
			pre.select(ii)
	for k: String in ["color_cielo", "color_horizonte", "color_sol", "color_ambiente", "color_niebla"]:
		if a.has(k):
			(_amb[k] as ColorPickerButton).color = Color.html(str(a[k]))
	for k: String in ["nubes", "estrellas", "sol_energia", "ambiente_energia", "nieve_suelo"]:
		(_amb[k] as HSlider).set_value_no_signal(float(a.get(k, 1.0 if k.ends_with("energia") else 0.0)))
	for k: String in ["relampagos", "ceniza"]:
		(_amb[k] as CheckBox).set_pressed_no_signal(bool(a.get(k, false)))
	var hv := float(a.get("hora", 18.0))
	(_amb["lh"] as Label).text = "Hora %02d:%02d" % [int(hv) % 24, int(fmod(hv, 1.0) * 60.0)]
	_sync = false


# ------------------------------------------------------------------ propiedades de lo seleccionado
func _sync_props() -> void:
	var clave: String = "%s:%d" % [editor.sel_tipo, editor.sel_i]
	if editor.sel_dict().is_empty():
		clave = ""
	if clave != _prop_clave:
		_prop_clave = clave
		for h in _props.get_children():
			_props.remove_child(h)
			h.queue_free()
		_prop_ctl.clear()
		if clave == "":
			_props.add_child(_etq("Nada seleccionado. Haz clic en un objeto, luz, imagen, muro o puerta.", 15, true))
		else:
			_construir_props(str(editor.sel_tipo))
	for k: String in _prop_ctl:
		var c: Control = _prop_ctl[k]
		var v: Variant = editor.get_prop(k)
		if v == null:
			continue
		if c is SpinBox:
			(c as SpinBox).set_value_no_signal(float(v))
		elif c is CheckBox:
			(c as CheckBox).set_pressed_no_signal(bool(v))
		elif c is ColorPickerButton:
			(c as ColorPickerButton).color = Color.html(str(v))
		elif c is OptionButton:
			var ob := c as OptionButton
			for i in ob.item_count:
				if str(ob.get_item_metadata(i)) == str(v):
					ob.select(i)


func _p_num(k: String, t: String, mn: float, mx: float, st: float) -> void:
	var s := _spin(mn, mx, st, 0.0, func(v: float) -> void: editor.set_prop(k, v))
	_prop_ctl[k] = s
	_props.add_child(_fila(t, s))


func _p_check(k: String, t: String) -> void:
	var c := _check(t, false, func(v: bool) -> void: editor.set_prop(k, v))
	_prop_ctl[k] = c
	_props.add_child(c)


func _p_opcion(k: String, t: String, items: Array) -> void:
	var o := _opcion(items, "", func(v: Variant) -> void: editor.set_prop(k, v))
	_prop_ctl[k] = o
	_props.add_child(_fila(t, o))


func _construir_props(tipo: String) -> void:
	match tipo:
		"objetos":
			_props.add_child(_seccion("Objeto: " + str(editor.get_prop("modelo"))))
			_p_num("esc", "Escala", 0.1, 10, 0.05)
			_p_num("rot", "Giro", 0, 360, 5)
			_p_num("y", "Altura", -5, 20, 0.1)
			_p_check("oculto", "Oculto a los jugadores")
		"imagenes":
			_props.add_child(_seccion("Imagen"))
			_p_opcion("modo", "Como", [["suelo", "Suelo"], ["cartel", "Cartel"], ["standee", "Standee"]])
			_p_num("ancho", "Ancho", 0.2, 30, 0.1)
			_p_num("alto", "Alto (0 = auto)", 0, 30, 0.1)
			_p_num("rot", "Giro", 0, 360, 5)
			_p_num("y", "Altura", -5, 20, 0.1)
		"luces":
			_props.add_child(_seccion("Luz"))
			var cb := ColorPickerButton.new()
			cb.custom_minimum_size = Vector2(0, 30)
			cb.focus_mode = Control.FOCUS_NONE
			cb.color_changed.connect(func(c: Color) -> void:
				if not _sync: editor.set_prop("color", "#" + c.to_html(false)))
			_prop_ctl["color"] = cb
			_props.add_child(_fila("Color", cb))
			_p_num("energia", "Energía", 0.1, 8, 0.1)
			_p_num("radio", "Radio", 0.5, 40, 0.5)
			_p_num("y", "Altura", -5, 20, 0.1)
			_p_check("parpadeo", "Parpadeo de antorcha")
		"muros":
			_props.add_child(_seccion("Muro"))
			var mats: Array = []
			for e: Variant in editor.mundo.catalogo_materiales("muro"):
				mats.append([str((e as Dictionary).get("id", "")), str((e as Dictionary).get("nombre", ""))])
			_p_opcion("mat", "Material", mats)
			_p_num("alto", "Alto (m)", 0.5, 10, 0.25)
			_p_num("grosor", "Grosor (m)", 0.1, 2, 0.05)
		"huecos":
			_props.add_child(_seccion("Hueco"))
			_p_opcion("tipo", "Tipo", [["puerta", "Puerta"], ["ventana", "Ventana"], ["arco", "Arco"]])
			_p_num("ancho", "Ancho (m)", 0.5, 4, 0.1)
			_p_check("abierta", "Abierta (sin hoja)")
