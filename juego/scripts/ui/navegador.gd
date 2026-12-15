class_name Navegador
extends HBoxContainer
## Navegador común: a la izquierda, categorías con sus subcategorías y cuántas cosas hay en cada una; en el centro, buscador (busca
## en todo, sin tildes) y rejilla de miniaturas; a la derecha, vista previa. Las variantes de un mismo objeto salen como una sola
## miniatura y se eligen en la vista previa.
## Items: además de lo de abajo, "sub" (subcategoría) y "variantes": [ids] (la primera es el propio id).
## (miniatura grande o vista 3D girable en un SubViewport). Lo usan el catálogo de objetos y el navegador de mapas.
## Uso:
##   var n := Navegador.new(); n.construir_3d = func(id) -> Node3D: ...; n.clic_activa = true
##   n.poner_items([{"id","nombre","categoria","miniatura": Texture2D,"detalle": "texto","favorito": false}], ["muebles", ...])
##   n.elegido.connect(...)  n.activado.connect(...)  n.accion.connect(func(nombre, id): ...)
##   n.poner_botones([["crear", "Crear"], ["exportar", "Exportar"]])   # botones del panel de vista previa
## Se mete dentro de una Ventana (tiene para_ventana()).

signal elegido(id: String)
signal activado(id: String)             ## doble clic, o un solo clic si clic_activa
signal accion(nombre: String, id: String)

var clic_activa: bool = false
var arrastrable: bool = false             ## si true, se puede arrastrar una miniatura fuera de la lista (datos: {"tipo": "objeto_catalogo", "id": id})
var construir_3d: Callable = Callable()   ## (id) -> Node3D con el modelo, o null
var tam_miniatura: int = 84 : set = _poner_tam
var con_favoritos: bool = false
var texto_busqueda_vacio := "Buscar..."

var _items: Array = []
var _cats: Array = []
var _cat: String = ""
var _busqueda: LineEdit
var _arbol: Tree
var _sub: String = ""
var _fila_var: HBoxContainer
var _cuenta: Label
var _var_de: Dictionary = {}      # id base -> id de la variante elegida
var _lista: ItemList
var _foto: TextureRect
var _vp_cont: SubViewportContainer
var _vp: SubViewport
var _cam: Camera3D
var _pivote: Node3D
var _modelo: Node3D = null
var _nombre: Label
var _detalle: Label
var _botones: HBoxContainer
var _b_3d: Button
var _b_fav: Button
var _actual: String = ""
var _arrastrando := false
var _clic_pendiente := false
var n_arrastres := 0
var _ver_3d := true
var _auto_giro := true
var _botones_def: Array = []


func _init() -> void:
	add_theme_constant_override("separation", 10)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func para_ventana() -> void:
	pass


func _ready() -> void:
	_arbol = Tree.new()
	_arbol.custom_minimum_size = Vector2(196, 0)
	_arbol.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_arbol.hide_root = true
	_arbol.focus_mode = Control.FOCUS_NONE
	_arbol.visible = false
	_arbol.add_theme_stylebox_override("panel", Estilo.caja(Estilo.PERGAMINO_CLARO, Estilo.LATON_OSCURO, 2, 3))
	for c: String in ["font_color", "font_hovered_color", "font_disabled_color"]:
		_arbol.add_theme_color_override(c, Estilo.TINTA)
	_arbol.add_theme_color_override("font_selected_color", Estilo.PERGAMINO)
	_arbol.add_theme_color_override("font_hovered_selected_color", Estilo.PERGAMINO)
	_arbol.add_theme_font_override("font", Estilo.fuente_ui)
	for c: String in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
		_arbol.add_theme_stylebox_override(c, Estilo.caja(Estilo.VINO, Estilo.LATON, 1, 3))
	_arbol.add_theme_stylebox_override("hovered", Estilo.caja(Color(Estilo.LATON, 0.35), Color(0, 0, 0, 0), 0, 3))
	_arbol.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_arbol.add_theme_color_override("guide_color", Color(Estilo.LATON_OSCURO, 0.35))
	_arbol.add_theme_font_size_override("font_size", 14)
	_arbol.add_theme_constant_override("icon_max_width", 22)
	_arbol.item_selected.connect(_al_categoria)
	add_child(_arbol)
	var izq := VBoxContainer.new()
	izq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	izq.size_flags_vertical = Control.SIZE_EXPAND_FILL
	izq.add_theme_constant_override("separation", 6)
	add_child(izq)
	_busqueda = LineEdit.new()
	_busqueda.placeholder_text = texto_busqueda_vacio
	_busqueda.clear_button_enabled = true
	_busqueda.text_changed.connect(func(_t: String) -> void: _llenar())
	izq.add_child(_busqueda)
	_cuenta = Label.new()
	_cuenta.add_theme_font_size_override("font_size", 14)
	_cuenta.add_theme_color_override("font_color", Estilo.VINO)
	izq.add_child(_cuenta)
	_lista = ItemList.new()
	_estilizar(_lista)
	_lista.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lista.custom_minimum_size = Vector2(130, 90)
	_lista.item_selected.connect(_al_elegir)
	_lista.item_activated.connect(func(i: int) -> void: activado.emit(_elegida(str(_lista.get_item_metadata(i)))))
	_lista.gui_input.connect(_al_lista)
	_lista.set_drag_forwarding(_datos_arrastre, Callable(), Callable())
	izq.add_child(_lista)

	var der := VBoxContainer.new()
	der.custom_minimum_size = Vector2(240, 0)
	der.size_flags_vertical = Control.SIZE_EXPAND_FILL
	der.add_theme_constant_override("separation", 6)
	add_child(der)
	var marco := PanelContainer.new()
	marco.add_theme_stylebox_override("panel", Estilo.caja(Color(0.12, 0.09, 0.06), Estilo.LATON_OSCURO, 2, 3))
	marco.custom_minimum_size = Vector2(200, 110)
	marco.size_flags_vertical = Control.SIZE_EXPAND_FILL
	der.add_child(marco)
	_foto = TextureRect.new()
	_foto.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_foto.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_foto.custom_minimum_size = Vector2(120, 100)
	marco.add_child(_foto)
	_vp_cont = SubViewportContainer.new()
	_vp_cont.stretch = true
	_vp_cont.custom_minimum_size = Vector2(120, 100)
	_vp_cont.visible = false
	_vp_cont.gui_input.connect(_al_vista_3d)
	marco.add_child(_vp_cont)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.size = Vector2i(230, 200)
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED  ## solo se redibuja al cambiar (rendimiento en PCs modestos)
	_vp_cont.add_child(_vp)
	_cam = Camera3D.new()
	_cam.fov = 35.0
	_vp.add_child(_cam)
	_pivote = Node3D.new()
	_vp.add_child(_pivote)
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-40, 35, 0)
	luz.light_energy = 1.2
	_vp.add_child(luz)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.13, 0.1, 0.07)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.ambient_light_energy = 0.6
	_cam.environment = env
	_nombre = Estilo.titulo("", 20, Estilo.VINO)
	_nombre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_nombre.custom_minimum_size.x = 220
	der.add_child(_nombre)
	_fila_var = HBoxContainer.new()
	_fila_var.add_theme_constant_override("separation", 4)
	_fila_var.visible = false
	der.add_child(_fila_var)
	_detalle = Label.new()
	_detalle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detalle.add_theme_font_size_override("font_size", 14)
	_detalle.custom_minimum_size.x = 220
	_detalle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	der.add_child(_detalle)
	var fila := HBoxContainer.new()
	der.add_child(fila)
	_b_3d = Button.new()
	_b_3d.text = "Vista 3D"
	_b_3d.toggle_mode = true
	_b_3d.button_pressed = true
	_b_3d.focus_mode = Control.FOCUS_NONE
	_b_3d.toggled.connect(func(v: bool) -> void:
		_ver_3d = v
		_mostrar_vista())
	fila.add_child(_b_3d)
	_b_fav = Button.new()
	_b_fav.text = "Favorito"
	_b_fav.toggle_mode = true
	_b_fav.focus_mode = Control.FOCUS_NONE
	_b_fav.visible = con_favoritos
	_b_fav.pressed.connect(func() -> void:
		if _actual != "":
			accion.emit("favorito", _actual))
	fila.add_child(_b_fav)
	_botones = HBoxContainer.new()
	_botones.add_theme_constant_override("separation", 4)
	der.add_child(_botones)
	_hacer_botones()
	_hacer_categorias()
	_llenar()


func _estilizar(il: ItemList) -> void:
	il.add_theme_stylebox_override("panel", Estilo.caja(Estilo.PERGAMINO_CLARO, Estilo.LATON_OSCURO, 2, 3))
	il.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	il.add_theme_stylebox_override("selected", Estilo.caja(Estilo.VINO, Estilo.LATON, 2, 3))
	il.add_theme_stylebox_override("selected_focus", Estilo.caja(Estilo.VINO, Estilo.LATON, 2, 3))
	il.add_theme_stylebox_override("hovered", Estilo.caja(Color(Estilo.LATON, 0.35), Color(0, 0, 0, 0), 0, 3))
	il.add_theme_color_override("font_color", Estilo.TINTA)
	il.add_theme_color_override("font_selected_color", Estilo.PERGAMINO)
	il.add_theme_color_override("font_hovered_color", Estilo.TINTA)
	il.add_theme_font_override("font", Estilo.fuente_ui)
	il.add_theme_font_size_override("font_size", 13)
	il.add_theme_constant_override("icon_margin", 3)
	il.add_theme_constant_override("h_separation", 6)
	il.add_theme_constant_override("v_separation", 6)
	il.icon_mode = ItemList.ICON_MODE_TOP
	il.max_text_lines = 2
	il.same_column_width = true
	il.fixed_column_width = 110
	il.icon_mode = ItemList.ICON_MODE_TOP
	il.max_columns = 0
	il.select_mode = ItemList.SELECT_SINGLE
	il.allow_reselect = true
	il.fixed_icon_size = Vector2i(tam_miniatura, tam_miniatura)


func _poner_tam(v: int) -> void:
	tam_miniatura = clampi(v, 40, 160)
	if _lista != null:
		_lista.fixed_icon_size = Vector2i(tam_miniatura, tam_miniatura)
		_lista.fixed_column_width = tam_miniatura + 24


# ------------------------------------------------------------------ datos
func poner_items(items: Array, categorias: Array = []) -> void:
	_items = items
	_cats = categorias
	if _cat != "" and _cat != "favoritas" and not items.any(func(i: Dictionary) -> bool: return str(i.get("categoria", "")) == _cat):
		_cat = ""
		_sub = ""
	if is_node_ready():
		_hacer_categorias()
		_llenar()


func poner_botones(defs: Array) -> void:
	_botones_def = defs
	if is_node_ready():
		_hacer_botones()


func _hacer_botones() -> void:
	for h in _botones.get_children():
		_botones.remove_child(h)
		h.queue_free()
	for d: Array in _botones_def:
		var b := Button.new()
		b.text = str(d[1])
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: accion.emit(str(d[0]), _actual))
		_botones.add_child(b)


func _hacer_categorias() -> void:
	var cuentas := {}          # cat -> {"n": total, "subs": {sub: n}}
	var favs := 0
	for it: Dictionary in _items:
		var c := str(it.get("categoria", ""))
		if bool(it.get("favorito", false)):
			favs += 1
		if c == "":
			continue
		if not cuentas.has(c):
			cuentas[c] = {"n": 0, "subs": {}}
		cuentas[c]["n"] += 1
		var s := str(it.get("sub", ""))
		if s != "":
			cuentas[c]["subs"][s] = int(cuentas[c]["subs"].get(s, 0)) + 1
	_arbol.visible = cuentas.size() > 1
	var abiertas := {}
	if _arbol.get_root() != null:
		for h in _arbol.get_root().get_children():
			if not h.collapsed:
				abiertas[str(h.get_metadata(0)[0])] = true
	_arbol.set_block_signals(true)
	_arbol.clear()
	var raiz := _arbol.create_item()
	_rama(raiz, "Todo", "buscar", _items.size(), ["", ""])
	if con_favoritos:
		_rama(raiz, "Favoritos", "concentracion", favs, ["favoritas", ""])
	var orden: Array = _cats.filter(func(c: Variant) -> bool: return cuentas.has(str(c)))
	for c: String in cuentas:
		if not orden.has(c):
			orden.append(c)
	for c: Variant in orden:
		var r := _rama(raiz, str(c).capitalize() if str(c) == str(c).to_lower() else str(c), Categorias.icono(str(c)), int(cuentas[str(c)]["n"]), [str(c), ""])
		var subs: Array = (cuentas[str(c)]["subs"] as Dictionary).keys()
		subs.sort_custom(func(x: String, y: String) -> bool: return y.begins_with("Otr") or (not x.begins_with("Otr") and x.naturalnocasecmp_to(y) < 0))
		if subs.size() > 1:
			for s: String in subs:
				_rama(r, s, "", int(cuentas[str(c)]["subs"][s]), [str(c), s])
		r.collapsed = not (abiertas.has(str(c)) or str(c) == _cat)
	_arbol.set_block_signals(false)


func _rama(padre: TreeItem, texto: String, icono: String, n: int, meta: Array) -> TreeItem:
	var t := _arbol.create_item(padre)
	t.set_text(0, "%s  (%d)" % [texto, n])
	t.set_metadata(0, meta)
	if icono != "" and Catalogo.existe(icono):
		t.set_icon(0, Catalogo.icono(icono))
		t.set_icon_max_width(0, 22)
	if meta == [_cat, _sub]:
		t.select(0)
	return t


func _al_categoria() -> void:
	var t := _arbol.get_selected()
	if t == null:
		return
	var m: Array = t.get_metadata(0)
	_cat = str(m[0])
	_sub = str(m[1])
	if _sub == "" and _cat != "":       # abrir una categoría enseña sus subcategorías y recoge las demás
		for h in _arbol.get_root().get_children():
			h.collapsed = h != t
	_busqueda.clear()
	_llenar()


## Elige una categoría por código.
func poner_categoria(cat: String, sub: String = "") -> void:
	_cat = cat
	_sub = sub
	_hacer_categorias()
	_llenar()


func _llenar() -> void:
	if _lista == null:
		return
	_lista.clear()
	var q := Categorias.llano(_busqueda.text.strip_edges())
	for it: Dictionary in _items:
		if q != "":
			# el buscador mira en todo: nombre, categoría y subcategoría
			var donde := Categorias.llano("%s %s %s %s" % [it.get("nombre", ""), it.get("categoria", ""), it.get("sub", ""), it.get("id", "")])
			var ok := true
			for pal in q.split(" ", false):
				ok = ok and donde.contains(pal)
			if not ok:
				continue
		elif _cat == "favoritas":
			if not bool(it.get("favorito", false)):
				continue
		elif _cat != "" and (str(it.get("categoria", "")) != _cat or (_sub != "" and str(it.get("sub", "")) != _sub)):
			continue
		var nv: int = (it.get("variantes", []) as Array).size()
		var i := _lista.add_item(str(it.get("nombre", it.get("id", ""))), it.get("miniatura"))
		_lista.set_item_metadata(i, str(it.get("id", "")))
		_lista.set_item_tooltip(i, str(it.get("nombre", "")) + ("\n%d variantes: elígelas a la derecha" % nv if nv > 1 else ""))
		if str(it.get("id", "")) == _base_de(_actual):
			_lista.select(i)
	_cuenta.text = ("%d resultados en todo" % _lista.item_count) if q != "" else ("%s  ·  %d" % ["Todo" if _cat == "" else (("Favoritos" if _cat == "favoritas" else _cat) + (" > " + _sub if _sub != "" else "")), _lista.item_count])
	_cuenta.visible = _arbol.visible


## id base (el de la miniatura) de un objeto o de una de sus variantes.
func _base_de(id: String) -> String:
	for it: Dictionary in _items:
		if str(it.get("id", "")) == id or (it.get("variantes", []) as Array).has(id):
			return str(it.get("id", ""))
	return id


## Lo que hay que colocar al pulsar una miniatura: la variante elegida.
func _elegida(base: String) -> String:
	return str(_var_de.get(base, base))


func _pintar_variantes() -> void:
	for h in _fila_var.get_children():
		_fila_var.remove_child(h)
		h.queue_free()
	var base := _base_de(_actual)
	var vs: Array = _item(base).get("variantes", [])
	_fila_var.visible = vs.size() > 1
	if vs.size() < 2:
		return
	var l := Label.new()
	l.text = "Variante"
	_fila_var.add_child(l)
	for i in vs.size():
		var b := Button.new()
		b.text = str(i + 1)
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.x = 34
		b.button_pressed = str(vs[i]) == _actual
		b.pressed.connect(func() -> void:
			_var_de[base] = str(vs[i])
			_actual = str(vs[i])
			_pintar_variantes()
			_mostrar_vista()
			elegido.emit(_actual))
		_fila_var.add_child(b)


func _item(id: String) -> Dictionary:
	for it: Dictionary in _items:
		if str(it.get("id", "")) == id or (it.get("variantes", []) as Array).has(id):
			return it
	return {}


func elegir(id: String) -> void:
	_actual = id
	var it := _item(id)
	if it.is_empty():
		return
	_nombre.text = str(it.get("nombre", id))
	_detalle.text = str(it.get("detalle", ""))
	_foto.texture = it.get("miniatura_grande", it.get("miniatura"))
	_b_fav.button_pressed = bool(it.get("favorito", false))
	_pintar_variantes()
	_mostrar_vista()
	elegido.emit(id)


func _al_elegir(i: int) -> void:
	elegir(_elegida(str(_lista.get_item_metadata(i))))
	if clic_activa:
		if arrastrable:
			_clic_pendiente = true    # se activa al soltar el botón sin haber arrastrado (ver _al_lista)
		else:
			activado.emit(_actual)


## Al pasar el ratón sobre una miniatura se ve su vista previa sin elegirla.
func _al_lista(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and not (ev as InputEventMouseButton).pressed:
		if _clic_pendiente and clic_activa:
			activado.emit(_actual)
		_clic_pendiente = false
	if ev is InputEventMouseMotion:
		var i := _lista.get_item_at_position((ev as InputEventMouseMotion).position, true)
		if i >= 0:
			var id := _elegida(str(_lista.get_item_metadata(i)))
			if id != _actual:
				_actual = id
				var it := _item(id)
				_nombre.text = str(it.get("nombre", id))
				_detalle.text = str(it.get("detalle", ""))
				_foto.texture = it.get("miniatura_grande", it.get("miniatura"))
				_b_fav.button_pressed = bool(it.get("favorito", false))
				_pintar_variantes()
				_mostrar_vista()


## Arrastre de una miniatura (get_drag_data del ItemList). Lo recoge el editor al soltar sobre el mapa.
func _datos_arrastre(pos: Vector2) -> Variant:
	if not arrastrable:
		return null
	var i := _lista.get_item_at_position(pos, true)
	if i < 0:
		return null
	var id := _elegida(str(_lista.get_item_metadata(i)))
	_clic_pendiente = false     # esto es un arrastre, no un clic
	n_arrastres += 1
	var it := _item(id)
	var tr := TextureRect.new()
	tr.texture = it.get("miniatura")
	tr.custom_minimum_size = Vector2(56, 56)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.modulate = Color(1, 1, 1, 0.8)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lista.set_drag_preview(tr)
	return {"tipo": "objeto_catalogo", "id": id}


func actual() -> String:
	return _actual


func _mostrar_vista() -> void:
	var puede_3d := construir_3d.is_valid() and _actual != ""
	_b_3d.visible = construir_3d.is_valid()
	var usar_3d := puede_3d and _ver_3d
	if usar_3d:
		_cargar_modelo(_actual)
		usar_3d = _modelo != null
	_vp_cont.visible = usar_3d
	_foto.visible = not usar_3d
	_auto_giro = true
	_t_vida = 0.0


func _cargar_modelo(id: String) -> void:
	if _modelo != null:
		_pivote.remove_child(_modelo)
		_modelo.queue_free()
		_modelo = null
	var n: Variant = construir_3d.call(id)
	if not (n is Node3D):
		return
	_modelo = n
	_pivote.add_child(_modelo)
	_pivote.rotation = Vector3.ZERO
	var bb := _aabb(_modelo, Transform3D.IDENTITY)
	if bb.size == Vector3.ZERO:
		bb = AABB(Vector3(-0.5, 0, -0.5), Vector3.ONE)
	var radio := maxf(bb.size.length() * 0.5, 0.1)
	_modelo.position = -(bb.position + bb.size * 0.5)
	_cam.position = Vector3(0, radio * 0.35, radio / tan(deg_to_rad(_cam.fov * 0.5)) * 1.05)
	_cam.look_at(Vector3.ZERO)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _aabb(n: Node, xf: Transform3D) -> AABB:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	var r := AABB()
	var vacio := true
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		r = t * (n as MeshInstance3D).mesh.get_aabb()
		vacio = false
	for h in n.get_children():
		var s := _aabb(h, t)
		if s.size != Vector3.ZERO:
			r = s if vacio else r.merge(s)
			vacio = false
	return r


func _al_vista_3d(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_arrastrando = mb.pressed
			_auto_giro = false
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam.position *= 0.92
			_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam.position *= 1.08
			_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_vp_cont.accept_event()
	elif ev is InputEventMouseMotion and _arrastrando:
		var rel := (ev as InputEventMouseMotion).relative
		_pivote.rotate_y(rel.x * 0.012)
		_pivote.rotation.x = clampf(_pivote.rotation.x + rel.y * 0.008, -1.2, 1.2)
		_vp_cont.accept_event()


var _t_giro: float = 0.0
var _t_vida: float = 0.0


func _process(dt: float) -> void:
	if _vp_cont == null or not _vp_cont.visible or _modelo == null:
		return
	if _auto_giro:
		_t_vida += dt
		if _t_vida > 6.0:
			_auto_giro = false  ## deja de girar solo: no gasta GPU en reposo
		_t_giro += dt
		if _t_giro >= 1.0 / 15.0:
			_pivote.rotate_y(_t_giro * 0.6)
			_t_giro = 0.0
			_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	elif _arrastrando:
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## Para pruebas: gira la vista 3D como si se arrastrase.
func girar_vista(rx: float, ry: float) -> void:
	_pivote.rotate_y(ry)
	_pivote.rotation.x += rx
	_auto_giro = false


func vista_3d_visible() -> bool:
	return _vp_cont != null and _vp_cont.visible and _modelo != null


func num_items_visibles() -> int:
	return _lista.item_count if _lista != null else 0
