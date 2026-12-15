extends "res://scripts/ui/creador/base.gd"
## Biblioteca de mapas sobre el Navegador: abrir, guardar aquí, duplicar, renombrar, borrar, favorito, exportar e importar .tabmap.
signal abrir_mapa(datos: Dictionary, nombre: String)
const Nav := preload("res://scripts/ui/navegador.gd")
var nav: Navegador
var _dlg: FileDialog
var _modo_dlg: String = ""
var _nombre: LineEdit


func _construir() -> void:
	_nombre = LineEdit.new()
	_nombre.placeholder_text = "Nombre del mapa"
	add_child(_nombre)
	nav = Nav.new()
	nav.con_favoritos = true
	nav.clic_activa = false
	nav.activado.connect(func(id: String) -> void: _abrir(id))
	nav.accion.connect(_accion)
	nav.poner_botones([["abrir", "Abrir"], ["guardar", "Guardar aquí"], ["duplicar", "Duplicar"], ["renombrar", "Renombrar"],
		["borrar", "Borrar"], ["exportar", "Exportar .tabmap"], ["importar", "Importar .tabmap"]])
	add_child(nav)
	refrescar()


func refrescar() -> void:
	if nav == null:
		return
	var items: Array = []
	var cats: Array = []
	for m: Variant in BibliotecaMapas.listar():
		var d := m as Dictionary
		var c := str(d.get("carpeta", "")) if str(d.get("carpeta", "")) != "" else "Sin carpeta"
		if not cats.has(c):
			cats.append(c)
		var tex: Texture2D = null
		var ruta := BibliotecaMapas.raiz + "/" + str(d.get("id", "")) + ".png"
		if FileAccess.file_exists(ruta):
			var im := Image.load_from_file(ruta)
			if im != null:
				tex = ImageTexture.create_from_image(im)
		items.append({"id": str(d.get("id", "")), "nombre": str(d.get("nombre", "")), "categoria": c, "miniatura": tex if tex != null else swatch(Color(0.3, 0.2, 0.12)),
			"favorito": bool(d.get("favorito", false)), "detalle": "%s x %s casillas, %s objetos" % [d.get("ancho", "?"), d.get("alto", "?"), d.get("objetos", 0)]})
	nav.poner_items(items, cats)


func _abrir(id: String) -> void:
	var datos := BibliotecaMapas.leer(id)
	if not datos.is_empty():
		abrir_mapa.emit(datos, id)


func _accion(nombre: String, id: String) -> void:
	match nombre:
		"abrir": _abrir(id)
		"guardar":
			var n := _nombre.text.strip_edges()
			if n == "":
				n = "Mapa sin nombre"
			var esc: Dictionary = editor.datos_escena()
			BibliotecaMapas.guardar(n, OptimizarMapa.compactar(esc), editor.miniatura(), id if id != "" and id != "nuevo" else "")
			editor.mensaje.emit("Mapa guardado. " + str(OptimizarMapa.informe(esc).get("texto", "")))
		"duplicar": BibliotecaMapas.duplicar(id)
		"renombrar":
			if _nombre.text.strip_edges() != "": BibliotecaMapas.renombrar(id, _nombre.text.strip_edges())
		"borrar": BibliotecaMapas.borrar(id)
		"favorito": BibliotecaMapas.poner_favorito(id, not _es_fav(id))
		"exportar": _dialogo("exportar", id)
		"importar": _dialogo("importar", id)
	refrescar()


func _es_fav(id: String) -> bool:
	for m: Variant in BibliotecaMapas.listar():
		if str((m as Dictionary).get("id", "")) == id:
			return bool((m as Dictionary).get("favorito", false))
	return false


func _dialogo(modo: String, id: String) -> void:
	if _dlg == null:
		_dlg = FileDialog.new()
		_dlg.access = FileDialog.ACCESS_FILESYSTEM
		_dlg.use_native_dialog = true
		_dlg.filters = PackedStringArray(["*.tabmap,*.tabmapa ; Mapa de Tabernia"])
		add_child(_dlg)
		_dlg.file_selected.connect(func(r: String) -> void:
			if _modo_dlg == "exportar":
				BibliotecaMapas.exportar(_id_dlg, r)
			else:
				BibliotecaMapas.importar(r)
			refrescar())
	_modo_dlg = modo
	_id_dlg = id
	_dlg.file_mode = FileDialog.FILE_MODE_SAVE_FILE if modo == "exportar" else FileDialog.FILE_MODE_OPEN_FILE
	_dlg.popup_centered(Vector2i(700, 480))


var _id_dlg: String = ""
