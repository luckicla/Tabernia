extends "res://scripts/ui/creador/base.gd"
## Catálogo de objetos al estilo Garry's Mod: categorías y subcategorías (comun/categorias.gd), buscador, rejilla de miniaturas grandes y vista previa 3D.
## Un clic crea el objeto delante de la cámara, ya seleccionado con el gizmo; arrastrar una miniatura al mapa lo coloca donde se suelta (R o rueda giran, Alt = sin encaje).

const Nav := preload("res://scripts/ui/navegador.gd")
var nav: Navegador
var _modelos: Array = []


func _construir() -> void:
	nav = Nav.new()
	nav.clic_activa = true
	nav.arrastrable = true     # arrastrar una miniatura hasta el mapa (lo gestiona el editor)
	nav.con_favoritos = true
	nav.tam_miniatura = int(AjustesCreador.v("cat_miniatura"))
	nav.construir_3d = func(id: String) -> Node3D: return editor.mundo.crear_modelo(id)
	nav.activado.connect(func(id: String) -> void: editor.crear_objeto(id, Input.is_key_pressed(KEY_ALT)))
	nav.accion.connect(_accion)
	nav.poner_botones([["pincel", "Poner varios (O)"]])
	add_child(nav)
	AjustesCreador.avisador.cambiado.connect(func(k: String) -> void:
		if k in ["cat_miniatura", "cat_favoritas", "todo"]:
			nav.tam_miniatura = int(AjustesCreador.v("cat_miniatura"))
			_cargar())
	_cargar()


func _cargar() -> void:
	nav.poner_items(lista_items(editor.mundo, AjustesCreador.v("cat_favoritas"), swatch), Categorias.ORDEN.map(func(o: Array) -> String: return o[0]))


## Todo el catálogo listo para un Navegador: clasificado y con las variantes juntas. `solo` limita a una categoría ("Criaturas").
static func lista_items(mundo: Node, fav: Array, color: Callable, solo: String = "") -> Array:
	var items: Array = []
	var por_nombre := {}
	for c: Variant in mundo.categorias_modelos():
		if str(c) == "sistema":
			continue
		for e: Variant in mundo.catalogo_modelos(str(c)):
			var d := e as Dictionary
			var id := str(d.get("id", ""))
			var nv: Array = Categorias.variante(str(d.get("nombre", id)))
			var cs: Array = Categorias.de_objeto(str(nv[0]), str(c))
			if solo != "" and str(cs[0]) != solo:
				continue
			var clave := "%s|%s" % [c, nv[0]]
			if int(nv[1]) > 1 and por_nombre.has(clave):
				(por_nombre[clave]["variantes"] as Array).append(id)
				por_nombre[clave]["favorito"] = bool(por_nombre[clave]["favorito"]) or fav.has(id)
				continue
			var tex: Texture2D = mundo.miniatura(id)
			if tex == null:
				tex = color.call(mundo.color_respaldo("obj_" + id))
			var it := {"id": id, "nombre": str(nv[0]), "categoria": str(cs[0]), "sub": str(cs[1]), "miniatura": tex, "favorito": fav.has(id), "variantes": [id],
				"detalle": "%s > %s%s" % [cs[0], cs[1], ("\nAutor: " + str(d.get("autor", ""))) if d.has("autor") else ""]}
			por_nombre[clave] = it
			items.append(it)
	# los modelos sencillos (low-poly) al final: primero los buenos
	var buenos: Array = items.filter(func(i: Dictionary) -> bool: return not str(i["nombre"]).contains("low-poly"))
	buenos.append_array(items.filter(func(i: Dictionary) -> bool: return str(i["nombre"]).contains("low-poly")))
	return buenos


func _accion(nombre: String, id: String) -> void:
	if nombre == "pincel":
		editor.elegir_modelo(id)
	elif nombre == "favorito":
		var f: Array = (AjustesCreador.v("cat_favoritas") as Array).duplicate()
		if f.has(id):
			f.erase(id)
		else:
			f.append(id)
		AjustesCreador.poner("cat_favoritas", f)
		_cargar()
