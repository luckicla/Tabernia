extends Node3D
## Prueba del creador completo. Sin argumentos: comprobaciones automáticas. Con --captura: guarda /tmp/cr_*.png (usar xvfb-run).
const EditorMundo := preload("res://scripts/mundo/editor.gd")
const EditorPanel := preload("res://scripts/ui/editor_panel.gd")
var editor: EditorMundo = EditorMundo.new()
var panel: EditorPanel = EditorPanel.new()
var datos: Dictionary = {}
var _cap: bool = false
var _fallos: int = 0


func _ready() -> void:
	_cap = "--captura" in OS.get_cmdline_user_args()
	add_child(editor)
	var capa := CanvasLayer.new()
	add_child(capa)
	capa.add_child(panel)
	datos = {"suelos": {}, "muros": [], "huecos": [], "objetos": [], "imagenes": [], "luces": [], "caminos": [],
		"ambiente": {"hora": 20.0, "cielo": "", "niebla": 0.0, "interior": false}}
	for y in range(5, 11):
		for x in range(6, 14):
			datos["suelos"]["%d,%d" % [x, y]] = "suelo_madera"
	editor.abrir(datos, null, 24, 16)
	panel.vincular(editor)
	_secuencia.call_deferred()


func _ok(c: bool, m: String) -> void:
	if not c:
		_fallos += 1
	print(("OK   " if c else "FALLO ") + m)


func _f(n: int = 4) -> void:
	for i in n:
		await get_tree().process_frame


func _foto(n: String) -> void:
	await _f(4)
	if _cap and DisplayServer.get_name() != "headless":
		get_viewport().get_texture().get_image().save_png("/tmp/cr_%s.png" % n)


func _secuencia() -> void:
	await _f(5)
	await _foto("1_inicio")
	var n0: int = editor.datos["objetos"].size()
	editor.crear_objeto("mesa")
	await _f(2)
	_ok(editor.datos["objetos"].size() == n0 + 1, "crear_objeto crea uno")
	_ok(editor.num_seleccion() == 1, "queda seleccionado")
	await _foto("2_objeto_gizmo")
	editor.duplicar()
	_ok(editor.datos["objetos"].size() == n0 + 2, "duplicar")
	editor.deshacer()
	_ok(editor.datos["objetos"].size() == n0 + 1, "deshacer duplicar")
	editor.rehacer()
	editor.seleccionar("objetos", editor.datos["objetos"].size() - 1)
	editor.copiar()
	editor.pegar()
	_ok(editor.datos["objetos"].size() >= n0 + 3 or editor.datos["objetos"].size() > n0 + 2, "copiar y pegar")
	editor.crear_terreno(0.0, -0.5)
	await _f(3)
	_ok(editor.hay_terreno(), "terreno creado")
	editor.crear_luz("foco")
	editor.crear_luz("ambiental")
	panel.abrir_ventana("ed_capas")
	panel.abrir_ventana("ed_props")
	panel.abrir_ventana("ed_terr")
	await _foto("3_ventanas")
	panel.ventana("ed_herr").cerrar()
	panel.ventana("ed_obj").cerrar()
	panel.abrir_ventana("ed_obj")
	await _foto("4_catalogo")
	editor.set_prop("clima", "lluvia")
	editor.set_prop("hora", 18.0)
	editor.aplicar_ajustes()
	panel.ventana("ed_terr").cerrar()
	panel.ventana("ed_capas").cerrar()
	panel.ventana("ed_props").cerrar()
	panel.ventana("ed_obj").cerrar()
	editor.alternar_vista()
	await _f(40)
	await _foto("5_lluvia")
	editor.alternar_vista()
	var a := Performance.get_monitor(Performance.TIME_PROCESS)
	print("TIEMPO CPU/fotograma (process, s): ", a)
	panel.abrir_ventana("ed_fondo")
	editor.set_prop("hora", 14.0)
	editor.set_fondo2d("catalogo", "res://arte/fondo_taberna.webp")
	editor.set_fondo2d_opcion("luz", true)
	editor.terreno().visible = false  ## con terreno el fondo 2D queda tapado: se oculta solo para esta captura
	editor.crear_luz("puntual")
	panel.ventana("ed_props").cerrar()
	panel.ventana("ed_terr").cerrar()
	panel.ventana("ed_obj").cerrar()
	panel.ventana("ed_capas").cerrar()
	await _foto("6_fondo2d")
	editor.terreno().visible = true
	# propiedades y capas con algo seleccionado, generador, luces especiales
	editor.seleccionar("objetos", 0)
	panel.abrir_ventana("ed_props")
	panel.abrir_ventana("ed_capas")
	await _foto("7_props_capas")
	var il: int = editor.crear_luz("foco")
	editor.crear_luz("ambiental")
	await _f(3)
	var nl: Node3D = editor.mundo.nodo_de("luces", str(editor.datos["luces"][il]["uid"]))
	_ok(nl != null and nl.get_node_or_null("LuzEspecial") is SpotLight3D, "luz foco real")
	panel.ventana("ed_props").cerrar()
	panel.ventana("ed_capas").cerrar()
	panel.abrir_ventana("ed_gen")
	await _foto("8_generador")
	panel.abrir_ventana("ed_herr")
	await _foto("9_herramientas")
	# Horneado: mover un objeto horneado
	var ho := {"objetos": [], "suelos": {}, "luces": [], "ambiente": {}}
	for i in 4:
		ho["objetos"].append({"uid": "h%d" % i, "modelo": "barril", "pos": [3.0 + i, 0.0, 3.0], "rot": 0.0, "esc": 1.0, "oculto": false})
	OptimizarMapa.asegurar_cache(ho)
	var hz := Horneado.new()
	add_child(hz)
	var ng: int = hz.construir(editor.mundo, ho)
	_ok(ng > 0 or hz.num_grupos() > 0, "horneado crea grupos (%d)" % hz.num_grupos())
	_ok(hz.sacar("h1"), "sacar objeto del grupo para moverlo")
	hz.queue_free()
	# .tabmapa ida y vuelta
	var esc := {"nombre": "rt", "ancho": 24, "alto": 16, "mundo": editor.datos.duplicate(true)}
	var ruta := "user://prueba_rt.tabmapa"
	var r: Dictionary = BibliotecaMapas.exportar("", ruta, esc, "rt")
	_ok(bool(r.get("ok", false)) and FileAccess.file_exists(ruta), "exportar .tabmapa")
	var nid := BibliotecaMapas.importar(ruta)
	_ok(nid != "", "importar .tabmapa")
	var im: Dictionary = BibliotecaMapas.leer(nid)
	var m0: Dictionary = esc["mundo"]
	var m1: Dictionary = im.get("mundo", {})
	_ok((m1.get("objetos", []) as Array).size() == (m0["objetos"] as Array).size() and (m1.get("luces", []) as Array).size() == (m0["luces"] as Array).size(), "tabmapa conserva objetos y luces")
	_ok(JSON.stringify(m1.get("terreno", {})).length() > 2 or not m0.has("terreno"), "tabmapa conserva terreno")
	BibliotecaMapas.borrar(nid)
	DirAccess.remove_absolute(ruta)
	# ida y vuelta (P11)
	var a1 := JSON.stringify(JSON.parse_string(JSON.stringify(editor.datos)))
	var id := BibliotecaMapas.guardar("prueba_rt", editor.datos)
	var b: Dictionary = BibliotecaMapas.leer(id)
	_ok(JSON.stringify(JSON.parse_string(JSON.stringify(b))) == a1, "guardar y cargar da el mismo diccionario")
	BibliotecaMapas.borrar(id)
	var comp := OptimizarMapa.expandir(OptimizarMapa.compactar(editor.datos.duplicate(true)))
	_ok(comp["objetos"].size() == editor.datos["objetos"].size(), "compactar y expandir conserva objetos")
	await _barra_y_menus()
	print("RESULTADO fallos=", _fallos)
	get_tree().quit()


## Barra de arriba (herramientas, menús) y exportar -> importar -> el mismo mapa.
func _barra_y_menus() -> void:
	for v: Ventana in Ventana.todas():
		v.cerrar()
	await _f(8)
	var barra: Control = panel.get_node("BarraCreador")
	_ok(barra != null and barra.get_global_rect().position.y <= 1.0 and barra.size.x >= get_viewport().get_visible_rect().size.x - 2.0, "barra de herramientas fija arriba y a lo ancho")
	_ok(Ventana.buscar("ed_herr") == null or Ventana.buscar("ed_herr").titulo != "Constructor", "no hay ventana Constructor")
	var tool_btns: Array = []
	for b in barra.find_children("*", "Button", true, false):
		if (b as Button).toggle_mode and (b as Button).icon != null:
			tool_btns.append(b)
	_ok(tool_btns.size() >= 10, "diez herramientas en la barra (%d)" % tool_btns.size())
	for b: Button in tool_btns:
		_ok(b.size.x >= 36.0 and b.size.y >= 36.0 and b.tooltip_text != "", "icono de al menos 36 px con tooltip: " + b.tooltip_text)
		break
	(tool_btns[1] as Button).pressed.emit()
	await _f(3)
	_ok(editor.herramienta == "suelo", "pulsar el icono elige la herramienta")
	(tool_btns[0] as Button).pressed.emit()
	await _f(3)
	# menús: capturas con cada uno abierto
	var menus: Dictionary = {}
	for m in barra.find_children("*", "MenuButton", true, false):
		if (m as MenuButton).text.length() > 1:
			menus[(m as MenuButton).text] = m
	for n: String in ["Archivo", "Editar", "Ventanas", "Vista", "Ayuda"]:
		_ok(menus.has(n), "menú " + n)
		if not menus.has(n):
			continue
		var mb: MenuButton = menus[n]
		mb.show_popup()
		await _f(6)
		await _foto("menu_" + n.to_lower())
		print("  menú %s: %d entradas" % [n, mb.get_popup().item_count])
		mb.get_popup().hide()
		await _f(3)
	# Ayuda > Atajos
	panel.call("_accion", "atajos")
	await _f(8)
	await _foto("menu_atajos")
	Ventana.buscar("ed_atajos").cerrar()
	# Exportar e importar: el mismo mapa
	var antes := JSON.stringify(JSON.parse_string(JSON.stringify(OptimizarMapa.expandir(OptimizarMapa.compactar(editor.datos_escena().duplicate(true)))["mundo"])))
	var ruta := "user://ida_vuelta.tabmapa"
	_ok(panel.exportar_a(ruta) and FileAccess.file_exists(ruta), "Archivo > Exportar escribe el .tabmapa")
	var nid: String = panel.importar_de(ruta)
	_ok(nid != "", "Archivo > Importar lee el .tabmapa")
	var despues := JSON.stringify(BibliotecaMapas.leer(nid).get("mundo", {}))
	_ok(antes == despues, "exportar y luego importar da el mismo mapa (%d / %d bytes)" % [antes.length(), despues.length()])
	if antes != despues:
		var k := 0
		while k < mini(antes.length(), despues.length()) and antes[k] == despues[k]:
			k += 1
		print("  difiere en %d: antes=%s despues=%s" % [k, antes.substr(maxi(k - 40, 0), 90), despues.substr(maxi(k - 40, 0), 90)])
	BibliotecaMapas.borrar(nid)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta))
	# Guardar y Guardar como
	var gid: String = panel.guardar("prueba_menu", true)
	_ok(gid != "" and not BibliotecaMapas.leer(gid).is_empty(), "Archivo > Guardar como crea el mapa")
	BibliotecaMapas.borrar(gid)
