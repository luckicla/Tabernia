extends Node
## Prueba de interfaz 0.6.2 con la partida en --demo: barra única arriba, ventana Cielo y clima, menú de nueva escena,
## clic persistente, selección con Mayús, punto de aparición y .tabmap. Uso: escenas/prueba_062_ui.tscn -- --demo [--jugador] [--captura]
var _main: Node
var fallos := 0
var captura := false


func _ok(c: bool, t: String) -> void:
	if c:
		print("  ok  ", t)
	else:
		fallos += 1
		print("  FALLO  ", t)


func _f(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame


func _foto(nombre: String) -> void:
	await _f(4)
	if DisplayServer.get_name() == "headless" or not captura:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		DirAccess.make_dir_recursive_absolute("/tmp/t62")
		img.save_png("/tmp/t62/%s.png" % nombre)


func _ready() -> void:
	captura = "--fotos" in OS.get_cmdline_user_args()
	_main = load("res://escenas/main.tscn").instantiate()
	add_child(_main)
	_secuencia.call_deferred()


func _secuencia() -> void:
	await get_tree().create_timer(3.0).timeout
	var master: bool = not ("--jugador" in OS.get_cmdline_user_args())
	print("== barra única (%s)" % ("master" if master else "jugador"))
	var bm = _main._barra_master
	_ok(bm != null and Ventana.buscar("herramientas").esta_abierta(), "la ventana Herramientas está abierta")
	var pant: Vector2 = get_viewport().get_visible_rect().size
	var menu: Rect2 = _main._barra_vent.get_global_rect()
	_ok(_main._barra_vent.is_ancestor_of(_main._barra_inf), "un solo menú abajo")
	_ok(menu.end.y > pant.y - 12.0 and menu.position.x >= 0.0 and menu.end.x <= pant.x, "el menú va abajo y cabe (%s)" % str(menu))
	_ok(menu.size.y < 52.0, "y de una sola fila (%d px de alto)" % int(menu.size.y))
	for vx: Ventana in Ventana.todas():
		if vx.esta_abierta():
			var rx := vx.get_global_rect()
			_ok(rx.position.x >= -1.0 and rx.position.y >= -1.0 and rx.end.x <= pant.x + 1.0 and rx.end.y <= menu.position.y + 1.0, "%s entera en la zona útil (%s)" % [vx.titulo, str(rx)])
			for vy: Ventana in Ventana.todas():
				if vy != vx and vy.esta_abierta() and vy.get_index() > vx.get_index():
					_ok(not rx.grow(-2.0).intersects(vy.get_global_rect()), "al empezar, %s y %s no se tapan" % [vx.titulo, vy.titulo])
	_ok(not _main._barra_camara.is_inside_tree(), "la barra de cámara suelta ya no existe")
	await _foto("10_barra_unica")
	if master:
		print("== (1) ventana Cielo y clima")
		var v: Ventana = _main._vs.get("cielo")
		_ok(v != null, "existe la ventana Cielo y clima")
		if v != null:
			v.abrir()
			await _f(30)
			await _foto("11_cielo_y_clima")
			_main._cielo_ui._poner_clima("tormenta")
			_ok(str(_main.datos["mundo"]["ambiente"].get("clima", "")) == "lluvia" and bool(_main.datos["mundo"]["ambiente"].get("relampagos", false)), "clima tormenta se aplica al momento")
			_main._cielo_ui._poner_espacio("cueva")
			_ok(bool(_main.datos["mundo"]["ambiente"].get("interior", false)), "tipo de espacio cueva = interior")
			_main._cielo_ui._poner_espacio("exterior")
			_main._cielo_ui._elegir_cielo("pre:atardecer")
			_ok(str(_main.datos["mundo"]["ambiente"].get("preajuste", "")) == "atardecer", "preajuste de cielo")
			_main._cielo_ui._poner_clima("arena")
			_ok(str(_main.datos["mundo"]["ambiente"].get("clima", "")) == "arena", "clima arena")
			_main._cielo_ui._poner_clima("despejado")
			v.cerrar()
		print("== (3) nueva escena")
		var tira = _main._pest
		_ok(tira != null and tira._menu_nuevo != null, "la tira tiene el menú de nueva escena")
		if tira != null:
			var pm: PopupMenu = tira._menu_nuevo
			var txt := []
			for i in pm.item_count:
				txt.append(pm.get_item_text(i))
			_ok(txt.has("En blanco") and txt.has("Desde plantilla") and txt.has("Desde la biblioteca de mapas") and txt.has("Importar mapa (.tabmap)...") and txt.has("Mundo generado"), "menú de nueva escena completo: %s" % str(txt))
			var vp: Ventana = _main._vs["pestanas"]
			vp.abrir()
			await _f(10)
			tira._abrir_menu_nuevo()
			await _f(10)
			await _foto("12_menu_nueva_escena")
			pm.hide()
		var bi = _main._barra_inf
		var pe: PopupMenu = bi.menu("escena")
		_ok(pe != null and pe.item_count > 0, "el menú Escena de la barra tiene entradas")
		_ok(bi.menu("luz") != null, "menú Luz y clima")
		for g: String in ["escena", "mundo"]:
			(bi.boton(g) as MenuButton).show_popup()
			await _f(6)
			var pr: Window = bi.menu(g)
			_ok(pr.position.y + pr.size.y <= _main._barra_vent.get_global_rect().position.y + 1.0 and pr.position.y >= 0, "el submenú %s sale hacia arriba sin tapar la barra" % g)
			await _foto("14_menu_" + g)
			bi.menu(g).hide()
	print("== (6) clic abre la información y se queda")
	var mesa = _main.mesa
	mesa.modo_camara("cenital")
	await _f(15)
	var cam: Camera3D = mesa.camara.camara
	var ajeno := ""
	for id in _main.datos["fichas"]:
		if str(id) != _main.yo and mesa.fichas.has(id):
			ajeno = str(id)
			break
	_ok(ajeno != "", "hay una ficha que pulsar (%s)" % ajeno)
	if ajeno != "":
		var fn: Node3D = mesa.fichas[ajeno]
		mesa.camara.poner_modo("cenital", true)
		mesa.mirar(fn.casilla)
		await _f(120)
		var pos := cam.unproject_position(fn.centro_picking())
		var hit = mesa._ficha_en(pos)
		mesa._movimiento(pos)
		await _f(3)
		_ok(hit != null, "la ficha se puede pulsar en pantalla")
		_ok(_main._info.visible, "pasar el ratón enseña la info breve")
		mesa._izq_pulsado(pos)
		mesa._izq_soltado(pos)
		await _f(40)
		var vent: Ventana = _main._vs["ficha"] if (master and _main._vs.has("ficha")) else _main._vs["stats"]
		_ok(vent.esta_abierta() and vent.is_visible_in_tree(), "tras pulsar y soltar, la ventana de información sigue abierta")
		await _f(60)
		_ok(vent.esta_abierta(), "y sigue abierta un rato después")
		await _foto("13_clic_ficha")
	print("== (6b) al cerrar una ventana vuelve la herramienta Seleccionar")
	if master:
		mesa.herramienta = "medir"
		_main._barra_master.elegir("medir")
		var vc: Ventana = _main._vs["cielo"]
		vc.abrir()
		await _f(10)
		vc.cerrar()
		await _f(40)
		_ok(mesa.herramienta == "seleccionar", "cerrar una ventana devuelve la herramienta a Seleccionar")
		_ok(_main._barra_master.herramienta_actual == "seleccionar", "y la barra marca Seleccionar")
		print("== (9) punto de aparición y traer aquí")
		_main._modo_aparicion = true
		_main._al_pulsar_casilla(Vector2i(5, 5), MOUSE_BUTTON_LEFT)
		_ok(_main.datos.get("aparicion", []) == [5, 5], "el punto de aparición se guarda en la escena")
		var pj := ""
		for id in _main.datos["fichas"]:
			if str(_main.datos["fichas"][id].get("tipo", "")) == "pj":
				pj = str(id)
				break
		if pj != "":
			_main.datos["fichas"][pj]["x"] = 1
			_main.datos["fichas"][pj]["y"] = 1
			mesa.seleccionar_varios([])
			mesa.seleccionar("")
			_main._traer_al_punto()
			var fp: Dictionary = _main.datos["fichas"][pj]
			_ok(absi(int(fp["x"]) - 5) <= 2 and absi(int(fp["y"]) - 5) <= 2, "traer al grupo: el jugador aparece junto al punto (%s,%s)" % [fp["x"], fp["y"]])
	print("fallos: ", fallos)
	get_tree().quit(1 if fallos > 0 else 0)
