extends "res://scripts/ui/creador/base.gd"
## Capas o escena: árbol de todo lo colocado con seleccionar, ocultar (ojo), bloquear (candado) y borrar.

const GRUPOS := [["objetos", "Objetos"], ["luces", "Luces"], ["imagenes", "Imágenes"], ["muros", "Muros"], ["huecos", "Puertas y ventanas"],
	["lagos", "Lagos"], ["zonas_niebla", "Zonas de niebla"], ["caminos", "Caminos y calles"]]
var _arbol: Tree
var _buscar: LineEdit
var _t: float = 0.0
var _pendiente: bool = false


func _construir() -> void:
	_buscar = LineEdit.new()
	_buscar.placeholder_text = "Filtrar..."
	_buscar.clear_button_enabled = true
	_buscar.text_changed.connect(func(_t2: String) -> void: refrescar())
	add_child(_buscar)
	_arbol = Tree.new()
	_arbol.columns = 4
	_arbol.column_titles_visible = false
	_arbol.set_column_title(0, "Nombre")
	_arbol.set_column_title(1, "Ver")
	_arbol.set_column_title(2, "Fijo")
	_arbol.set_column_title(3, "")
	_arbol.set_column_expand(0, true)
	for c in [1, 2, 3]:
		_arbol.set_column_expand(c, false)
		_arbol.set_column_custom_minimum_width(c, 42)
	_arbol.hide_root = true
	_arbol.select_mode = Tree.SELECT_ROW
	_arbol.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_arbol.custom_minimum_size = Vector2(280, 260)
	_arbol.add_theme_stylebox_override("panel", Estilo.caja(Estilo.PERGAMINO_CLARO, Estilo.LATON_OSCURO, 2, 3))
	for c in ["font_color", "font_selected_color"]:
		_arbol.add_theme_color_override(c, Estilo.TINTA if c == "font_color" else Estilo.PERGAMINO)
	_arbol.add_theme_stylebox_override("selected", Estilo.caja(Estilo.VINO, Estilo.LATON, 2, 3))
	_arbol.add_theme_stylebox_override("selected_focus", Estilo.caja(Estilo.VINO, Estilo.LATON, 2, 3))
	_arbol.item_selected.connect(_al_elegir)
	_arbol.button_clicked.connect(_al_boton)
	_arbol.item_edited.connect(_al_editar)
	add_child(_arbol)
	var f := HBoxContainer.new()
	f.add_child(boton("Todo visible", func() -> void: _todo("ed_oculto", false)))
	f.add_child(boton("Desbloquear todo", func() -> void: _todo("bloq", false)))
	add_child(f)
	editor.estado_cambiado.connect(func() -> void: _pendiente = true)
	editor.cambiado.connect(func(_m: Dictionary) -> void: _pendiente = true)


func _process(dt: float) -> void:
	_t += dt
	if _pendiente and _t > 0.25 and is_visible_in_tree():
		_t = 0.0
		_pendiente = false
		refrescar()


func _todo(clave: String, v: bool) -> void:
	for g: Array in GRUPOS:
		for d: Variant in editor.datos.get(g[0], []):
			if d is Dictionary and (d as Dictionary).has(clave):
				(d as Dictionary)[clave] = v
	editor._post_todo()
	editor._reconstruir_extras()
	refrescar()


func _nombre(tipo: String, d: Dictionary, i: int) -> String:
	match tipo:
		"objetos": return "%s" % str(d.get("modelo", "?")).capitalize().replace("_", " ")
		"luces": return "Luz %d%s" % [i + 1, " (de lámpara)" if d.has("padre") else ""]
		"imagenes": return "Imagen %d (%s)" % [i + 1, str(d.get("modo", ""))]
		"muros": return "Muro %d (%s)" % [i + 1, str(d.get("mat", ""))]
		"huecos": return "%s %d" % [str(d.get("tipo", "hueco")).capitalize(), i + 1]
		"lagos": return "Lago %d" % (i + 1)
		"zonas_niebla": return "Niebla %d" % (i + 1)
		"caminos": return ("Calle %d" if bool(d.get("calle", false)) else "Camino %d") % (i + 1)
	return tipo


func refrescar() -> void:
	if _arbol == null:
		return
	_arbol.clear()
	var raiz := _arbol.create_item()
	var q := _buscar.text.strip_edges().to_lower()
	var sel_uids: Dictionary = {}
	for e: Dictionary in editor.seleccion():
		sel_uids[str((e["d"] as Dictionary).get("uid", e["t"] + str(e["i"])))] = true
	var a_elegir: TreeItem = null
	for g: Array in GRUPOS:
		var lista: Array = editor.datos.get(g[0], [])
		var cab := _arbol.create_item(raiz)
		cab.set_text(0, "%s (%d)" % [g[1], lista.size()])
		cab.set_selectable(0, false)
		cab.set_selectable(1, false)
		cab.set_selectable(2, false)
		cab.set_custom_color(0, Estilo.VINO)
		cab.collapsed = lista.size() > 40
		for i in lista.size():
			var d: Dictionary = lista[i]
			var nm := _nombre(g[0], d, i)
			if q != "" and not nm.to_lower().contains(q):
				continue
			var it := _arbol.create_item(cab)
			it.set_text(0, nm)
			it.set_metadata(0, [g[0], i])
			if g[0] in ["objetos", "luces", "imagenes", "lagos", "zonas_niebla"]:
				it.set_cell_mode(1, TreeItem.CELL_MODE_CHECK)
				it.set_checked(1, not bool(d.get("ed_oculto", false)))
				it.set_editable(1, true)
				it.set_cell_mode(2, TreeItem.CELL_MODE_CHECK)
				it.set_checked(2, bool(d.get("bloq", false)))
				it.set_editable(2, true)
			it.add_button(3, _icono_borrar(), 0, false, "Borrar")
			if sel_uids.has(str(d.get("uid", g[0] + str(i)))) or (editor.sel_tipo == g[0] and editor.sel_i == i):
				a_elegir = it
	if a_elegir != null:
		a_elegir.select(0)
		_arbol.scroll_to_item(a_elegir)


func _al_elegir() -> void:
	var it := _arbol.get_selected()
	if it == null or it.get_metadata(0) == null:
		return
	var m: Array = it.get_metadata(0)
	if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_SHIFT):
		editor.alternar_en_seleccion(str(m[0]), int(m[1]))
	else:
		editor.seleccionar(str(m[0]), int(m[1]))


func _al_boton(it: TreeItem, _col: int, _id: int, _b: int) -> void:
	var m: Array = it.get_metadata(0)
	editor.borrar_item(str(m[0]), int(m[1]))


func _al_editar() -> void:
	var it := _arbol.get_edited()
	if it == null:
		return
	var m: Array = it.get_metadata(0)
	var col := _arbol.get_edited_column()
	if col == 1:
		editor.ocultar_item(str(m[0]), int(m[1]), not it.is_checked(1))
	elif col == 2:
		editor.bloquear_item(str(m[0]), int(m[1]), it.is_checked(2))


var _tex_borrar: Texture2D = null


func _icono_borrar() -> Texture2D:
	if _tex_borrar == null:
		var im := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		im.fill(Color(0, 0, 0, 0))
		for i in range(3, 13):  ## aspa funcional
			for d in [0, 1]:
				im.set_pixel(i, i + d - 0, Color(0.55, 0.12, 0.14))
				im.set_pixel(15 - i, i + d, Color(0.55, 0.12, 0.14))
		_tex_borrar = ImageTexture.create_from_image(im)
	return _tex_borrar
