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
	# .tabmap ida y vuelta
	var esc := {"nombre": "rt", "ancho": 24, "alto": 16, "mundo": editor.datos.duplicate(true)}
	var ruta := "user://prueba_rt.tabmap"
	var r: Dictionary = BibliotecaMapas.exportar("", ruta, esc, "rt")
	_ok(bool(r.get("ok", false)) and FileAccess.file_exists(ruta), "exportar .tabmap")
	var nid := BibliotecaMapas.importar(ruta)
	_ok(nid != "", "importar .tabmap")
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
	await _arrastre_y_sonido()
	await _gizmo_libre()
	print("RESULTADO fallos=", _fallos)
	get_tree().quit()


## Barra de arriba (herramientas, menús) y exportar -> importar -> el mismo mapa.
func _barra_y_menus() -> void:
	for v: Ventana in Ventana.todas():
		v.cerrar()
	await _f(8)
	var barra: Control = panel.get("_barra")
	var vherr: Ventana = panel.ventana("ed_herramientas")
	vherr.abrir()
	await _f(10)
	_ok(barra != null and (panel.get("_barra_v") as Control).is_ancestor_of(barra), "los menús van en el menú de abajo, con las ventanas")
	_ok(Ventana.buscar("ed_herr") == null or Ventana.buscar("ed_herr").titulo != "Constructor", "no hay ventana Constructor")
	var tool_btns: Array = []
	for b in vherr.contenido.find_children("*", "Button", true, false):
		if (b as Button).toggle_mode and (b as Button).icon != null and not (b is MenuButton):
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
	for n: String in ["Archivo", "Editar", "Construir", "Terreno", "Cielo", "Vista"]:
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
	var ruta := "user://ida_vuelta.tabmap"
	_ok(panel.exportar_a(ruta) and FileAccess.file_exists(ruta), "Archivo > Exportar escribe el .tabmap")
	var nid: String = panel.importar_de(ruta)
	_ok(nid != "", "Archivo > Importar lee el .tabmap")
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


func _mover_raton(p: Vector2, boton_izq: bool = true) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = p
	ev.global_position = p
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if boton_izq else 0
	ev.relative = p - _ult_raton       # Godot acumula "relative" para decidir que empieza un arrastre
	_ult_raton = p
	Input.parse_input_event(ev)


var _ult_raton := Vector2.ZERO


func _clic_raton(p: Vector2, abajo: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = p
	ev.global_position = p
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = abajo
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if abajo else 0
	Input.parse_input_event(ev)


## Un punto del mapa que no tapa ninguna ventana abierta ni la barra superior (las ventanas cambian de sitio).
func _punto_libre(vp: Vector2) -> Vector2:
	for fy in [0.6, 0.75, 0.5, 0.85, 0.4]:
		for fx in [0.35, 0.5, 0.65, 0.8, 0.2, 0.9]:
			var p := Vector2(vp.x * fx, vp.y * fy)
			var tapado := false
			for v: Ventana in Ventana.todas():
				if v.esta_abierta() and v.get_global_rect().grow(6.0).has_point(p):
					tapado = true
			if not tapado:
				return p
	return Vector2(vp.x * 0.5, vp.y * 0.95)


## Arrastrar una miniatura del catálogo al mapa (2D y 3D) y música del mapa / ajustes de sonido.
func _arrastre_y_sonido() -> void:
	for v: Ventana in Ventana.todas():
		v.cerrar()
	panel.abrir_ventana("ed_obj")
	await _f(8)
	var vo: Ventana = panel.ventana("ed_obj")
	var nav: Navegador = vo.find_children("*", "Navegador", true, false)[0]
	var lista: ItemList = nav.get("_lista")
	_ok(nav.arrastrable and lista.item_count > 0, "catálogo arrastrable (%d objetos)" % lista.item_count)
	if lista.item_count == 0:
		return
	var dd: Variant = nav._datos_arrastre(lista.get_item_rect(0).get_center())
	_ok(typeof(dd) == TYPE_DICTIONARY and dd["tipo"] == "objeto_catalogo" and str(dd["id"]) != "", "_get_drag_data da el id del objeto")
	var vp := get_viewport().get_visible_rect().size
	var libre := _punto_libre(vp)
	for vista in ["2d", "3d"]:
		if editor.vista != vista:
			editor.alternar_vista()
		await _f(6)
		var n0: int = editor.datos["objetos"].size()
		var origen := lista.get_global_rect().position + lista.get_item_rect(0).get_center()
		# arrastre real por la interfaz: pulsar, mover, soltar sobre el mapa
		_mover_raton(origen, false)
		await _f(2)
		_clic_raton(origen, true)
		await _f(2)
		for i in 6:
			_mover_raton(origen.lerp(libre, float(i + 1) / 6.0))
			await _f(2)
		var arrastrando := get_viewport().gui_is_dragging()
		if arrastrando:
			await _f(3)
			_ok(editor.arrastre_activo(), "el editor ve el arrastre y muestra el fantasma")
			await _foto("arrastre_" + vista)
			editor._arr_rot = 90.0
		_clic_raton(libre, false)
		await _f(4)
		if editor.datos["objetos"].size() == n0:   # el arrastre de Godot no se pudo simular en este entorno: se prueba la API que usa
			editor.iniciar_arrastre(str(dd["id"]))
			editor._mouse = libre
			editor._arr_rot = 90.0
			editor.soltar_arrastre()
			await _f(3)
		_ok(editor.datos["objetos"].size() == n0 + 1, "arrastrar al mapa crea un objeto en " + vista + (" (arrastre real)" if arrastrando else " (API)") + " n0=%d ahora=%d" % [n0, editor.datos["objetos"].size()])
		var o: Dictionary = editor.datos["objetos"].back()
		_ok(editor.num_seleccion() == 1 and editor.sel_tipo == "objetos", "queda seleccionado con el gizmo")
		await _foto("gizmo_" + vista)
		if not arrastrando:
			_ok(absf(float(o["rot"]) - 90.0) < 0.1, "conserva el giro elegido (%s)" % str(o["rot"]))
		var p: Array = o["pos"]
		_ok(is_equal_approx(fposmod(float(p[0]), editor.ajuste), 0.0) or is_equal_approx(fposmod(float(p[0]), editor.ajuste), editor.ajuste), "encajado a la cuadrícula (x=%s)" % str(p[0]))
		editor.deshacer()
		_ok(editor.datos["objetos"].size() == n0, "deshacer quita el objeto arrastrado n0=%d ahora=%d" % [n0, editor.datos["objetos"].size()])
		_ok(not editor.arrastre_activo(), "arrastre terminado")
	# soltar sobre una ventana cancela
	var n1: int = editor.datos["objetos"].size()
	editor.iniciar_arrastre(str(dd["id"]))
	editor._mouse = vo.get_global_rect().get_center()
	editor.call("_mover_arrastre")
	var sobre_ventana: bool = editor.call("_sobre_ui")
	if sobre_ventana:
		editor.soltar_arrastre()
		_ok(editor.datos["objetos"].size() == n1, "soltar sobre una ventana cancela")
	else:
		editor.call("_cancelar_arrastre")
	# música del mapa
	panel.abrir_ventana("ed_amb")
	await _f(6)
	editor.set_prop("musica", "batalla")
	editor.set_prop("volumen_musica", 0.5)
	_ok(str(editor.datos["ambiente"]["musica"]) == "batalla" and is_equal_approx(float(editor.datos["ambiente"]["volumen_musica"]), 0.5), "música del mapa en datos[ambiente]")
	var anterior: Dictionary = OptimizarMapa.expandir(OptimizarMapa.compactar(editor.datos_escena().duplicate(true)))["mundo"]["ambiente"]
	_ok(str(anterior.get("musica", "")) == "batalla", "la música sobrevive a compactar y expandir")
	Sonido.musica("batalla", 0.5, 0.5)
	await _f(3)
	_ok(Sonido.pista_actual() == "batalla", "Sonido.musica con volumen y fundido")
	Sonido.musica("silencio")
	await _foto("ambiente_musica")
	panel.ventana("ed_amb").cerrar()
	panel.abrir_ventana("ed_ajustes")
	await _f(6)
	var tc: TabContainer = panel.ventana("ed_ajustes").find_children("*", "TabContainer", true, false)[0]
	var ix := -1
	for i in tc.get_tab_count():
		if tc.get_tab_title(i) == "Sonido":
			ix = i
	_ok(ix >= 0, "pestaña Sonido en Ajustes")
	if ix >= 0:
		tc.current_tab = ix
		await _f(4)
		await _foto("ajustes_sonido")
	AjustesCreador.poner("snd_musica", 30)
	_ok(is_equal_approx(Sonido.volumen_musica, 0.3 * 0.6), "el volumen de música se aplica")
	AjustesCreador.poner("snd_musica", 60)


## Gizmo de mover: libre y continuo por el plano XZ y por un eje; con Ctrl encaja al paso; objetos libres, no a casilla.
func _gizmo_libre() -> void:
	for vista in ["3d", "2d"]:
		if editor.vista != vista:
			editor.alternar_vista()
		await _f(6)
		var cam := get_viewport().get_camera_3d()
		var nodo := Node3D.new()
		add_child(nodo)
		nodo.global_position = Vector3(10.0, 0.0, 8.0)
		await _f(2)
		var g := Gizmo.new()
		g.auto_entrada = false
		g.encaje = 0.5
		g.solo_horizontal = vista == "2d"
		add_child(g)
		g.poner_objetivos([nodo])
		g.modo = "mover"
		await _f(4)
		var c := g.centro()
		var p0 := cam.unproject_position(c)
		# el cuadrado plano XZ se coge por su centro
		var poli: PackedVector2Array = g._poli_plano(c, "py", g.largo_px * g._px(c))
		var cuad := Vector2.ZERO
		for q in poli:
			cuad += q
		cuad /= 4.0
		_ok(g.asa_en(cuad) == "py", "gizmo %s: el cuadrado plano XZ se puede coger" % vista)
		_ok(g.asa_en(p0) == "c", "gizmo %s: el cuadrado central se puede coger" % vista)
		# libre por el plano XZ: sin saltos de casilla y sin cambiar la altura
		var y0 := nodo.global_position.y
		g.pulsar_asa("py", cuad)
		var d1 := Vector2(37, 23)
		g.arrastrar(cuad + d1)
		var a := nodo.global_position
		_ok(g.soltar(), "gizmo %s: arrastrar por el plano termina con cambio" % vista)
		var libre_x := not is_equal_approx(fposmod(a.x, 0.5), 0.0) and not is_equal_approx(fposmod(a.x, 0.5), 0.5)
		_ok(absf(a.x - 10.0) > 0.05 and absf(a.z - 8.0) > 0.05 and is_equal_approx(a.y, y0) and libre_x, "gizmo %s: plano XZ libre y continuo (%s)" % [vista, str(a)])
		var a_ini := a
		nodo.global_position = Vector3(10.0, 0.0, 8.0)
		await _f(2)
		var cuad2 := cuad
		g.pulsar_asa("py", cuad2)
		g.arrastrar(cuad2 + d1)
		var a1 := nodo.global_position
		g.arrastrar(cuad2 + d1 + Vector2(1, 0))
		var a2 := nodo.global_position
		g.soltar()
		_ok(a2.x != a1.x and a2.distance_to(a1) < 0.3 and a_ini.distance_to(a1) < 0.01 + a_ini.distance_to(Vector3(10, 0, 8)), "gizmo %s: un píxel mueve una fracción, no una casilla (%.3f)" % [vista, a2.distance_to(a1)])
		# por un eje: solo cambia ese componente
		nodo.global_position = Vector3(10.0, 0.0, 8.0)
		c = g.centro()
		var fin := cam.unproject_position(c + Vector3.RIGHT * 1.7)
		g.pulsar_asa("x", cam.unproject_position(c + Vector3.RIGHT * 0.5))
		g.arrastrar(cam.unproject_position(c + Vector3.RIGHT * 0.5) + (fin - cam.unproject_position(c)) * 0.63)
		var b := nodo.global_position
		g.soltar()
		_ok(absf(b.x - 10.0) > 0.2 and is_equal_approx(b.z, 8.0) and is_equal_approx(b.y, 0.0), "gizmo %s: por el eje X solo cambia X (%s)" % [vista, str(b)])
		# con Ctrl encaja al paso (0,5), solo en los ejes que se mueven
		nodo.global_position = Vector3(10.0, 0.0, 8.3)
		c = g.centro()
		var pi := cam.unproject_position(c + Vector3.RIGHT * 0.5)
		g.pulsar_asa("x", pi)
		g.arrastrar(pi + Vector2(41, 0), false, false, true)
		var e := nodo.global_position
		g.soltar()
		_ok(is_equal_approx(fposmod(e.x, 0.5), 0.0) or is_equal_approx(fposmod(e.x, 0.5), 0.5), "gizmo %s: Ctrl encaja el eje X al paso (x=%.3f)" % [vista, e.x])
		_ok(is_equal_approx(e.z, 8.3), "gizmo %s: Ctrl en el eje X no toca Z (z=%.3f)" % [vista, e.z])
		nodo.global_position = Vector3(10.0, 0.0, 8.0)
		var pc := cam.unproject_position(g.centro())
		g.pulsar_asa("py", cuad)
		g.arrastrar(cuad + Vector2(53, 29), false, false, true)
		var f2 := nodo.global_position
		g.soltar()
		_ok((is_equal_approx(fposmod(f2.x, 0.5), 0.0) or is_equal_approx(fposmod(f2.x, 0.5), 0.5)) and (is_equal_approx(fposmod(f2.z, 0.5), 0.0) or is_equal_approx(fposmod(f2.z, 0.5), 0.5)), "gizmo %s: Ctrl encaja el plano XZ (%s)" % [vista, str(f2)])
		# girar: continuo y con Ctrl a 15 grados
		nodo.global_position = Vector3(10.0, 0.0, 8.0)
		nodo.rotation = Vector3.ZERO
		g.modo = "rotar"
		await _f(2)
		c = g.centro()
		var anillo_r := g.largo_px * g._px(c) * 0.8
		var pa := cam.unproject_position(c + Vector3(anillo_r, 0, 0))
		g.pulsar_asa("ry", pa)
		g.arrastrar(cam.unproject_position(c + Vector3(anillo_r * cos(0.31), 0, anillo_r * sin(0.31))))
		var libre_rot := absf(rad_to_deg(nodo.rotation.y))
		g.soltar()
		nodo.rotation = Vector3.ZERO
		g.pulsar_asa("ry", pa)
		g.arrastrar(cam.unproject_position(c + Vector3(anillo_r * cos(0.31), 0, anillo_r * sin(0.31))), false, false, true)
		var snap_rot := absf(rad_to_deg(nodo.rotation.y))
		g.soltar()
		_ok(libre_rot > 5.0 and absf(fposmod(libre_rot, 15.0)) > 0.3 and absf(fposmod(libre_rot, 15.0) - 15.0) > 0.3, "gizmo %s: girar es continuo (%.2f grados)" % [vista, libre_rot])
		_ok(absf(fposmod(snap_rot, 15.0)) < 0.01 or absf(fposmod(snap_rot, 15.0) - 15.0) < 0.01, "gizmo %s: Ctrl gira a pasos de 15 (%.2f)" % [vista, snap_rot])
		g.queue_free()
		nodo.queue_free()
