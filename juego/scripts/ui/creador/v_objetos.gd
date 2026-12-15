extends "res://scripts/ui/creador/base.gd"
## Catálogo de objetos al estilo Garry's Mod: categorías, buscador, rejilla de miniaturas grandes y vista previa 3D.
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
	var fav: Array = AjustesCreador.v("cat_favoritas")
	var items: Array = []
	var cats: Array = []
	for c: Variant in editor.mundo.categorias_modelos():
		if str(c) == "sistema":
			continue
		cats.append(str(c))
		for e: Variant in editor.mundo.catalogo_modelos(str(c)):
			var d := e as Dictionary
			var id := str(d.get("id", ""))
			var tex: Texture2D = editor.mundo.miniatura(id)
			if tex == null:
				tex = swatch(editor.mundo.color_respaldo("obj_" + id))
			items.append({"id": id, "nombre": str(d.get("nombre", id)), "categoria": str(c), "miniatura": tex, "favorito": fav.has(id),
				"detalle": "Categoría: %s%s" % [str(c).capitalize(), ("\nAutor: " + str(d.get("autor", ""))) if d.has("autor") else ""]})
	nav.poner_items(items, cats)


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
