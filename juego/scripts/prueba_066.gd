extends Node
## Prueba 0.6.6: el menú de abajo, todas las ventanas dentro de la zona útil y el clic derecho que quita sin mover la cámara,
## en la partida, el creador y el pintor de mundos.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path juego --rendering-driver opengl3 --resolution 1280x720 res://escenas/prueba_066.tscn -- --demo [--fotos]
var _main: Node
var fallos := 0


func _ok(c: bool, t: String) -> void:
	if not c:
		fallos += 1
	print("  ok  " if c else "  FALLO  ", t)


func _f(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame


func _foto(n: String) -> void:
	if "--fotos" in OS.get_cmdline_user_args():
		await _f(20)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/t66_%s.png" % n)


func _boton(nodo: Object, metodo: String, b: MouseButton, abajo: bool, pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = b
	ev.pressed = abajo
	ev.position = pos
	nodo.call(metodo, ev)


func _mover(nodo: Object, metodo: String, desde: Vector2, pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.relative = pos - desde
	nodo.call(metodo, ev)


## Abre una a una y luego maximiza todas las ventanas de la pantalla actual.
func _ventanas(donde: String) -> void:
	await get_tree().create_timer(0.4).timeout
	for v0 in Ventana.todas():
		var v: Ventana = v0
		if v.get_parent() != Ventana._raiz:
			continue
		var estaba := v.esta_abierta()
		v.abrir()
		await _f(14)
		var util := v._pantalla()
		var r := Rect2(v.position, v.size)
		_ok(r.position.x >= -1.0 and r.position.y >= -1.0 and r.end.x <= util.x + 1.0 and r.end.y <= util.y + 1.0, "%s: %s cabe entera (%s en %s)" % [donde, v.titulo, r, util])
		v._mover_a(Vector2(5000, 5000))
		_ok(v.position.x + v.size.x <= util.x + 1.0 and v.position.y + v.size.y <= util.y + 1.0, "%s: %s no se puede sacar de la pantalla" % [donde, v.titulo])
		v.alternar_maximizada()
		await _f(3)
		_ok(v.size.y <= util.y + 1.0 and v.size.x <= util.x + 1.0, "%s: %s maximizada no tapa el menú" % [donde, v.titulo])
		v.alternar_maximizada()
		v.position = r.position
		if not estaba:
			v.cerrar()
			await _f(14)


func _ready() -> void:
	_main = load("res://escenas/main.tscn").instantiate()
	add_child(_main)
	await get_tree().create_timer(3.0).timeout
	await _ventanas("partida")
	print("== herramientas pegadas arriba")
	var vh: Ventana = Ventana.buscar("herramientas")
	vh.abrir()
	await get_tree().create_timer(0.4).timeout
	var ini := vh._barra.global_position + Vector2(60, 12)
	_boton_g(vh, MOUSE_BUTTON_LEFT, true, ini)
	for k in 12:
		_mover_g(vh, ini.lerp(Vector2(600, 2), float(k + 1) / 12.0))
		await _f(1)
	_boton_g(vh, MOUSE_BUTTON_LEFT, false, Vector2(600, 2))
	await _f(10)
	_ok(vh.acoplada and vh.position == Vector2.ZERO and absf(vh.size.x - get_viewport().get_visible_rect().size.x) < 2.0, "arrastrarla al borde de arriba la pega a lo ancho (%s)" % Rect2(vh.position, vh.size))
	_ok(vh.size.y < 62.0, "pegada ocupa una sola fila (%d px)" % int(vh.size.y))
	await _foto("pegada")
	var tapadas := 0
	for v in Ventana.todas():
		if v != vh and (v as Ventana).esta_abierta() and (v as Ventana).position.y < vh.size.y:
			tapadas += 1
	_ok(tapadas == 0, "ninguna ventana queda debajo de ella")
	for n: String in ["gz_mover", "gz_rotar", "gz_escalar"]:
		(_main._barra_master._botones[n] as Button).pressed.emit()
		_ok(_main.mesa.herramienta == "gizmo", "%s activa el gizmo" % n)
	vh._b_despegar.pressed.emit()
	await _f(10)
	_ok(not vh.acoplada and vh._barra.visible and vh.size.x < 500.0, "se despega y recupera su tamaño")
	print("== escena desde una imagen")
	var mapa := Image.create(1400, 910, false, Image.FORMAT_RGB8)
	mapa.fill(Color(0.3, 0.5, 0.3))
	mapa.fill_rect(Rect2i(0, 0, 700, 455), Color(0.6, 0.3, 0.2))
	mapa.save_png("/tmp/mapa_prueba.png")
	var n_esc: int = _main._escenas.size()
	var vi: Ventana = EscenaImagen.abrir("/tmp/mapa_prueba.png", _main._crear_escena_imagen)
	await _f(20)
	var ei: EscenaImagen = vi.contenido
	_ok(ei.casillas() == Vector2i(20, 13), "70 píxeles por casilla: 20 x 13 (%s)" % ei.casillas())
	ei._ancho.value = 28
	_ok(absf(ei._px.value - 50.0) < 1.0 and ei.casillas() == Vector2i(28, 18), "28 a lo ancho: 50 píxeles, 28 x 18 (%s)" % ei.casillas())
	await _foto("escena_imagen")
	ei._crear.pressed.emit()
	await get_tree().create_timer(2.0).timeout
	_ok(_main._escenas.size() == n_esc + 1 and int(_main.datos["ancho"]) == 28 and int(_main.datos["alto"]) == 18 and str(_main.datos.get("fondo", "")).begins_with("file://"), "se crea, se abre y tiene su fondo y su cuadrícula (%sx%s)" % [_main.datos["ancho"], _main.datos["alto"]])
	await _foto("escena_imagen_hecha")
	await _main._abrir_mapa("esc1")
	await _f(30)
	print("== imagen y modelo de un enemigo")
	await _imagen_ficha()
	await _main._poner_imagen_ficha("e1", Image.load_from_file("/tmp/mapa_prueba.png"))
	var fe: Dictionary = _main.datos["fichas"]["e1"]
	_ok(str(fe["imagen"]).begins_with("file://") and (fe["criatura3d"] as Dictionary).is_empty(), "el enemigo lleva la imagen elegida y no vuelve el modelo del bestiario")
	_main._elegir_modelo_ficha("e1")
	await _f(40)
	var vm: Ventana = Ventana.buscar("modelo_ficha")
	_ok(vm != null and vm.contenido.num_items_visibles() >= 40, "el navegador de modelos enseña las criaturas (%d)" % (vm.contenido.num_items_visibles() if vm != null else 0))
	if vm != null:
		var navm: Navegador = vm.contenido
		navm.elegir("huargo_v2" if not navm._item("huargo_v2").is_empty() else navm._items[0]["id"])
		await _f(10)
		await _foto("modelos")
		navm.accion.emit("usar", navm.actual())
		await _f(10)
		_ok(str((_main.datos["fichas"]["e1"]["criatura3d"] as Dictionary).get("id", "")) != "", "se le cambia el modelo en partida (%s)" % str(_main.datos["fichas"]["e1"]["criatura3d"]))
	print("== modo sencillo del master")
	var pf = _main._panel
	_main._al_pulsar_ficha("e1")
	await _f(20)
	_ok(pf.sencillo and pf._nombre.is_visible_in_tree() and pf._oculto.is_visible_in_tree() and not pf._pg.is_visible_in_tree() and not pf._fila_dano.is_visible_in_tree() and not pf._tipo.is_visible_in_tree(), "por defecto, solo el nombre y lo básico")
	await _foto("sencillo")
	pf._nombre.text = "Trasgo Pepe"
	pf._nombre.text_submitted.emit("Trasgo Pepe")
	_ok(str(_main.datos["fichas"]["e1"]["nombre"]) == "Trasgo Pepe" and int(_main.datos["fichas"]["e1"]["pg"]) == 7 and str(_main.datos["fichas"]["e1"]["tipo"]) == "enemigo", "cambiar el nombre no toca lo demás")
	pf._b_modo.pressed.emit()
	await _f(5)
	_ok(pf._pg.is_visible_in_tree() and pf._fila_dano.is_visible_in_tree(), "«Todas las opciones» enseña la ficha completa")
	pf._b_modo.pressed.emit()
	await _f(5)
	_ok(not pf._pg.is_visible_in_tree(), "y se vuelve al modo sencillo")
	print("== foto propia")
	var foto := Image.create(200, 200, false, Image.FORMAT_RGB8)
	foto.fill(Color.RED)
	_main.perfiles["j1"] = {"id": "j1", "avatar_url": "https://ejemplo/discord.png"}
	Sesion.usuario["id"] = "j1"
	await _main._cambiar_foto(foto)
	var ref := str(_main.datos["fichas"]["j1"]["imagen"])
	var tf: Texture2D = await _main.Nube.textura(ref)
	_ok(tf != null and tf.get_width() == 200 and tf.get_height() == 200, "la foto llega a la ficha")
	_main._asegurar_pjs()
	_ok(str(_main.datos["fichas"]["j1"]["imagen"]) == ref, "al volver a cargar la mesa sigue la foto elegida, no la de Discord")
	_main._al_recibir("foto", {"usuario": "j1", "ref": "sb://tab_imagenes/perfiles/otro/x.webp"})
	_ok(str(_main.datos["fichas"]["j1"]["imagen"]) == ref, "nadie puede cambiar la foto de otro")
	await _main._guardar_foto("")
	_ok(str(_main.datos["fichas"]["j1"]["imagen"]).begins_with("https"), "se puede volver a la de Discord")
	print("== arrastrar del bestiario y puertas")
	for v in Ventana.todas():
		(v as Ventana).cerrar()
	await get_tree().create_timer(0.4).timeout
	_main._abrir_bestiario()
	await _f(20)
	var vbe: Ventana = Ventana.buscar("bestiario")
	vbe.position = Vector2(20, 20)
	await _f(5)
	var fila: Control = vbe.contenido._lista.get_child(0)
	var n0: int = _main.datos["fichas"].size()
	var de := fila.get_global_rect().position + Vector2(80, 20)
	var a := Vector2(800, 420)
	var cel: Vector3 = _main.mesa.punto_mundo(a)
	_raton_real(de, 0)
	await _f(2)
	_raton_real(de, 1)
	for k in 12:
		_raton_real(de.lerp(a, float(k + 1) / 12.0), 2)
		await _f(2)
	_raton_real(a, 3)
	await _f(10)
	_ok(_main.datos["fichas"].size() == n0 + 1, "arrastrar una criatura al mapa la añade (%d -> %d)" % [n0, _main.datos["fichas"].size()])
	var ult: Dictionary = _main.datos["fichas"][_main.datos["fichas"].keys()[-1]]
	_ok(absi(int(ult["x"]) - floori(cel.x)) <= 1 and absi(int(ult["y"]) - floori(cel.z)) <= 1, "en la casilla donde se suelta (%s, %s frente a %s)" % [ult["x"], ult["y"], cel])
	_ok(Ventana.buscar("criatura:" + str(ult["bestiario"])) == null, "y arrastrar no abre su ficha")
	print("== borrar plantillas de área")
	_main._al_crear_marca({"tipo": "circulo", "puntos": [[16, 8], [18, 8]], "color": "#ff0000"})
	_main.mesa.poner_marca(_main.datos["dibujos"][-1])
	_main._al_crear_marca({"tipo": "cubo", "puntos": [[6, 12], [8, 12]], "color": "#00ff00"})
	_main.mesa.poner_marca(_main.datos["dibujos"][-1])
	var nm: int = _main.datos["dibujos"].size()
	var pc0: Vector2 = _main.mesa.camara.camara.unproject_position(Vector3(16.5, 0, 8.5))
	for abajo: bool in [true, false]:
		_boton(_main.mesa, "_unhandled_input", MOUSE_BUTTON_RIGHT, abajo, pc0)
	_ok(_main.datos["dibujos"].size() == nm - 1 and _main.mesa.marcas.en_punto(Vector2(16.5, 8.5)).is_empty() and not _main.mesa.marcas.en_punto(Vector2(7, 12)).is_empty(), "clic derecho borra esa plantilla y deja las demás (%d -> %d)" % [nm, _main.datos["dibujos"].size()])
	_main._aplicar_evento("quitar_marca", {"dibujo": {"tipo": "cubo", "puntos": [[6.0, 12.0], [8.0, 12.0]]}})
	_ok(_main.mesa.marcas.en_punto(Vector2(7, 12)).is_empty(), "y a los demás les llega")
	_main.datos["mundo"] = {"suelos": {}, "muros": [{"a": [4, 4], "b": [10, 4]}], "huecos": [{"muro": 0, "t": 0.5, "tipo": "puerta", "ancho": 1.0, "alto": 2.0, "abierta": false}], "objetos": [], "luces": [], "imagenes": [], "caminos": []}
	_main._aplicar_mundo()
	await _f(10)
	_main.mundo.alternar_puerta(0)
	_ok(bool(_main.datos["mundo"]["huecos"][0]["abierta"]), "abrir una puerta queda guardado en la escena")
	_main.mundo.poner_puerta(0, false)
	_ok(not bool(_main.mundo.datos["huecos"][0]["abierta"]), "y lo que llega por la red la mueve")
	print("== ficha de criatura desde el bestiario")
	for v in Ventana.todas():
		(v as Ventana).cerrar()
	await get_tree().create_timer(0.4).timeout
	_main._abrir_bestiario()
	await _f(20)
	await _foto("bestiario")
	var bestia: Dictionary = {}
	for b: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://datos/bestiario.json")).get("criaturas", []):
		if str(b.get("nombre", "")) == "Araña":
			bestia = b
	_ok(not bestia.is_empty(), "la Araña está en el bestiario")
	var vb: Ventana = VentanaCriatura.abrir(bestia) if not bestia.is_empty() else null
	await _f(40)
	if vb != null:
		var u := vb._pantalla()
		_ok(vb.position.y >= 0.0 and vb.position.y + vb.size.y <= u.y + 1.0, "la ficha de la Araña cabe entera (%s de %s)" % [Rect2(vb.position, vb.size), u])
		_ok(Rect2(Vector2.ZERO, u).has_point(vb._b_cerrar.global_position), "y su botón de cerrar está a mano")
		await _foto("arana")
		vb._b_cerrar.pressed.emit()
		await get_tree().create_timer(0.5).timeout
		_ok(not is_instance_valid(vb) or not vb.visible, "se cierra")
	_main._abrir_editor()
	await _f(20)
	await _foto("creador")
	var no: Navegador = _main._editor_capa.get_child(0).ventana("ed_obj").contenido.find_children("*", "HBoxContainer", true, false).filter(func(x: Node) -> bool: return x is Navegador)[0]
	_ok(no._arbol.visible and no._arbol.get_root().get_child_count() >= 12, "objetos: categorías a la vista (%d)" % no._arbol.get_root().get_child_count())
	var todo := no.num_items_visibles()
	no.poner_categoria("Naturaleza", "Árboles")
	_ok(no.num_items_visibles() >= 8 and no.num_items_visibles() < 20, "Naturaleza > Árboles: %d de %d" % [no.num_items_visibles(), todo])
	no.elegir("roble_naturaleza_v1" if not no._item("roble_naturaleza_v1").is_empty() else str(no._items.filter(func(i: Dictionary) -> bool: return str(i["nombre"]) == "Roble")[0]["id"]))
	await _f(20)
	_ok(no._fila_var.visible, "las variantes se eligen en la vista previa")
	await _foto("objetos")
	no._busqueda.text = "arbol muerto"
	no._llenar()
	_ok(no.num_items_visibles() == 1, "el buscador encuentra sin tildes y en todo (%d)" % no.num_items_visibles())
	no._busqueda.text = ""
	no.poner_categoria("")
	await _ventanas("creador")
	var ed = _main.editor
	var panel = _main._editor_capa.get_child(0)
	print("== cambiar el tamaño desde todos los lados")
	var vo: Ventana = panel.ventana("ed_obj")
	for b in vo._bordes.get_children():
		vo.position = Vector2(300, 120)
		vo.size = Vector2(800, 420)
		await _f(2)
		var l: Vector2i = b.lado
		var r0 := Rect2(vo.position, vo.size)
		var g0: Vector2 = b.get_global_rect().get_center()
		for paso: Array in [[true, g0], [null, g0 + Vector2(l) * 30.0], [false, g0 + Vector2(l) * 30.0]]:
			if paso[0] == null:
				var mm := InputEventMouseMotion.new()
				mm.global_position = paso[1]
				b._gui_input(mm)
			else:
				var mb := InputEventMouseButton.new()
				mb.button_index = MOUSE_BUTTON_LEFT
				mb.pressed = paso[0]
				mb.global_position = paso[1]
				b._gui_input(mb)
		var r1 := Rect2(vo.position, vo.size)
		_ok((r1.size - r0.size - Vector2(absi(l.x), absi(l.y)) * 30.0).length() < 1.5 and (r1.position - r0.position - Vector2(mini(l.x, 0), mini(l.y, 0)) * 30.0).length() < 1.5, "lado %s: %s -> %s" % [l, r0, r1])
	print("== clic derecho en una luz: sus ajustes")
	for v in Ventana.todas():
		if (v as Ventana).get_parent() == Ventana._raiz:
			(v as Ventana).cerrar()
	await get_tree().create_timer(0.4).timeout
	(ed.datos["luces"] as Array).append({"uid": "l_prueba", "pos": [12.0, 1.0, 8.0], "color": "#ffaa55", "energia": 2.0, "radio": 6.0, "parpadeo": false})
	ed.mundo.actualizar_parte("luces")
	await _f(10)
	var pl: Vector2 = ed._cam.unproject_position(Vector3(12, 1, 8))
	ed.elegir_herramienta("luz")
	_boton(ed, "_boton", MOUSE_BUTTON_RIGHT, true, pl)
	_boton(ed, "_boton", MOUSE_BUTTON_RIGHT, false, pl)
	await _f(20)
	_ok(ed.sel_tipo == "luces" and panel.ventana("ed_props").esta_abierta() and (ed.datos["luces"] as Array).any(func(x: Dictionary) -> bool: return x["uid"] == "l_prueba"), "se elige y se abren sus propiedades, sin borrarla")
	ed.set_prop("energia", 5.0)
	_ok(float(ed.sel_dict().get("energia", 0)) == 5.0, "y se le cambia la intensidad")
	await _foto("luz_props")
	print("== clic derecho en el creador")
	for v in Ventana.todas():
		if (v as Ventana).get_parent() == Ventana._raiz:
			(v as Ventana).cerrar()
	await get_tree().create_timer(0.5).timeout
	ed.crear_terreno(0.0, -5.0)
	if ed.vista != "3d":
		ed.alternar_vista()
	await _f(20)
	ed.elegir_herramienta("terreno")
	ed.p_terr_modo = "subir"
	var c := get_viewport().get_visible_rect().size * 0.5
	for lado: Array in [[MOUSE_BUTTON_LEFT, 1.0, "izquierdo sube"], [MOUSE_BUTTON_RIGHT, -1.0, "derecho baja"]]:
		ed._movimiento(_raton(c))
		var p: Vector3 = ed._hover
		var a0: float = ed.terreno().altura(p.x, p.z) if ed.terreno().has_method("altura") else ed.mundo.altura_en(p.x, p.z)
		var cam0: Transform3D = ed._cam.global_transform
		_boton(ed, "_boton", lado[0], true, c)
		for i in 25:
			_mover(ed, "_movimiento", c, c + Vector2(i % 3, 0))
			await _f(1)
		_boton(ed, "_boton", lado[0], false, c)
		await _f(3)
		var a1: float = ed.terreno().altura(p.x, p.z) if ed.terreno().has_method("altura") else ed.mundo.altura_en(p.x, p.z)
		_ok((a1 - a0) * float(lado[1]) > 0.01, "creador: clic %s el terreno (%.2f -> %.2f)" % [lado[2], a0, a1])
		_ok(ed._cam.global_transform.is_equal_approx(cam0), "creador: la cámara no se mueve")
	var y0: float = ed._yaw
	_boton(ed, "_boton", MOUSE_BUTTON_MIDDLE, true, c)
	_mover(ed, "_movimiento", c, c + Vector2(80, 0))
	_boton(ed, "_boton", MOUSE_BUTTON_MIDDLE, false, c)
	_ok(absf(ed._yaw - y0) > 0.01, "creador: el botón central gira la cámara")
	print("== pintor de mundos")
	var pm = panel.abrir_pintor(true)
	await _f(10)
	pm._asistente.empezar.emit({"tam": 128, "forma": "blanco", "semilla": 3, "mar": 0.0, "estilo": "templado"})
	await pm.listo_para_pintar
	await get_tree().create_timer(0.5).timeout
	await _foto("pintor")
	_ok(pm.z_index > 50 and pm._menu.is_visible_in_tree(), "pintor: se ve su propio menú, no el del creador")
	await _ventanas("pintor")
	pm.poner_modo("esculpir")
	pm.poner_herramienta("subir")
	pm.radio = 6.0
	pm._sincronizar_pinceles()
	var v3 = pm._v3d
	pm.poner_vista("3d")
	await _f(30)
	var pc: Vector2 = v3.size * 0.5
	for lado: Array in [[MOUSE_BUTTON_LEFT, 1.0, "izquierdo sube"], [MOUSE_BUTTON_RIGHT, -1.0, "derecho baja"]]:
		var s: Vector3 = v3._suelo_en(pc)
		var h0: float = pm.modelo.alt_en(s.x, s.z)
		var cy: Array = [v3._o_yaw, v3._o_elev, v3._o_foco]
		_boton(v3, "_gui_input", lado[0], true, pc)
		for i in 20:
			_mover(v3, "_gui_input", pc, pc + Vector2(i % 3, 0))
			await _f(1)
		_boton(v3, "_gui_input", lado[0], false, pc)
		await pm.esperar_fin()
		var h1: float = pm.modelo.alt_en(s.x, s.z)
		_ok((h1 - h0) * float(lado[1]) > 0.01, "pintor: clic %s el terreno (%.2f -> %.2f)" % [lado[2], h0, h1])
		_ok(cy == [v3._o_yaw, v3._o_elev, v3._o_foco], "pintor: la cámara no se mueve")
	# río: poner con el izquierdo, quitar con el derecho y deshacer
	pm.poner_modo("agua")
	pm.poner_herramienta("rio")
	pm.pincel_evento(0, Vector2(40, 40), MOUSE_BUTTON_LEFT)
	for i in 12:
		pm.pincel_evento(1, Vector2(40 + i * 3, 40 + i * 2), MOUSE_BUTTON_LEFT)
	pm.pincel_evento(2, Vector2(76, 64), MOUSE_BUTTON_LEFT)
	await pm.esperar_fin()
	var n: int = pm.modelo.rios.size()
	pm.pincel_evento(0, Vector2(58, 52), MOUSE_BUTTON_RIGHT)
	pm.pincel_evento(2, Vector2(58, 52), MOUSE_BUTTON_RIGHT)
	await pm.esperar_fin()
	_ok(n == 1 and pm.modelo.rios.is_empty(), "pintor: clic derecho quita el río (%d -> %d)" % [n, pm.modelo.rios.size()])
	pm.deshacer()
	await _f(5)
	_ok(pm.modelo.rios.size() == 1, "pintor: deshacer lo devuelve")
	pm.cerrar()
	await _f(5)
	_ok(Ventana._raiz == panel, "al salir del pintor vuelven las ventanas del creador")
	print("FIN fallos=", fallos)
	get_tree().quit(1 if fallos > 0 else 0)


func _boton_g(v: Ventana, b: MouseButton, abajo: bool, g: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = b
	ev.pressed = abajo
	ev.global_position = g
	v._al_barra(ev)


func _mover_g(v: Ventana, g: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.global_position = g
	v._al_barra(ev)


## Ratón de verdad (pasa por Godot): 0 mover, 1 pulsar, 2 arrastrar, 3 soltar.
var _ult := Vector2.ZERO


func _raton_real(p: Vector2, que: int) -> void:
	if que == 0 or que == 2:
		var m := InputEventMouseMotion.new()
		m.position = p
		m.global_position = p
		m.relative = p - _ult
		m.button_mask = MOUSE_BUTTON_MASK_LEFT if que == 2 else 0
		Input.parse_input_event(m)
	else:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = que == 1
		b.position = p
		b.global_position = p
		Input.parse_input_event(b)
	_ult = p


func _raton(p: Vector2) -> InputEventMouseMotion:
	var ev := InputEventMouseMotion.new()
	ev.position = p
	return ev


## Clic derecho en una ficha, encuadrar la imagen y que se vea de verdad en la mesa.
func _imagen_ficha() -> void:
	for v in Ventana.todas():
		(v as Ventana).cerrar()
	await _f(20)
	var mesa: Node = _main.mesa
	for modo: String in ["cenital", "libre"]:
		mesa.modo_camara(modo)
		await get_tree().create_timer(0.8).timeout
		_main._panel.ocultar()
		for v in Ventana.todas():
			(v as Ventana).cerrar()
		await get_tree().create_timer(0.4).timeout
		var f: Node3D = mesa.fichas["e1"]
		var p: Vector2 = mesa.camara.camara.unproject_position(f.centro_picking())
		for pul: bool in [true, false]:
			var b := InputEventMouseButton.new()
			b.button_index = MOUSE_BUTTON_RIGHT
			b.pressed = pul
			b.position = p
			b.global_position = p
			Input.parse_input_event(b)
			await _f(3)
		_ok(_main._panel._id == "e1" and _main._panel.is_visible_in_tree(), "clic derecho en la ficha abre sus propiedades (%s)" % modo)
	# una foto vertical en WebP con nombre .png
	var im := Image.create(600, 1000, false, Image.FORMAT_RGB8)
	im.fill(Color(0.1, 0.2, 0.5))
	im.fill_rect(Rect2i(0, 0, 600, 600), Color(0.9, 0.7, 0.2))
	im.fill_rect(Rect2i(200, 150, 200, 300), Color(0.8, 0.1, 0.1))
	im.save_webp("/tmp/retrato_raro.webp")
	DirAccess.copy_absolute("/tmp/retrato_raro.webp", "/tmp/retrato_raro.png")
	var hecho := func(i: Image) -> String: return await _main._poner_imagen_ficha("e1", i)
	var v2: Ventana = EncuadreImagen.abrir("Imagen de prueba", "/tmp/retrato_raro.png", hecho, func(_cb: Callable) -> void: pass)
	_ok(v2 != null, "lee un WebP que se llama .png")
	if v2 == null:
		return
	await _f(10)
	var e: EncuadreImagen = v2.contenido
	var r := e.vista.recorte()
	_ok(r.get_size() == Vector2i(512, 512) and r.get_pixel(256, 5).g > 0.5 and r.get_pixel(256, 506).g > 0.5, "de entrada encuadra la parte de arriba")
	await _foto("encuadre")
	e.vista.zoom = 3.0
	e.vista.limitar()
	r = e.vista.recorte()
	_ok(r.get_pixel(r.get_width() / 2, r.get_height() / 2).r > 0.7 and r.get_pixel(3, 3).g < 0.3, "al acercar solo queda el centro")
	e.vista.zoom = 0.0
	e.vista.limitar()
	r = e.vista.recorte()
	_ok(r.get_pixel(2, 256).a < 0.1 and r.get_pixel(256, 506).b > 0.4, "entera: se ve toda, con los lados transparentes")
	e.vista.centro = Vector2(-5, 9)
	e.vista.zoom = 1.0
	e.vista.limitar()
	_ok(e.vista.recorte().get_pixel(256, 506).a > 0.9, "no se puede sacar la imagen del círculo")
	e.vista.poner(e.vista.img)
	e._poner.pressed.emit()
	await get_tree().create_timer(0.6).timeout
	var f1: Node3D = _main.mesa.fichas["e1"]
	_ok(f1._retrato_real and f1._criatura == null, "la imagen queda puesta en la ficha (no el icono de relleno)")
	_ok(f1._tex_retrato.get_image().get_pixel(128, 128).r > 0.7, "y es la que se ha encuadrado")
	_ok(Ventana.buscar("encuadre_imagen") == null or not Ventana.buscar("encuadre_imagen").esta_abierta(), "la ventana se cierra sola")
	for v in Ventana.todas():
		(v as Ventana).cerrar()
	await get_tree().create_timer(0.4).timeout
	await _foto("ficha_con_imagen")
	# lo que hace un jugador al recibirlo
	var otra: Dictionary = (_main.datos["fichas"]["e1"] as Dictionary).duplicate(true)
	f1.poner_textura(null)
	_main.datos["fichas"]["e1"]["imagen"] = ""
	_main._al_recibir("ficha", {"id": "e1", "datos": otra})
	await _f(5)
	_ok(f1._retrato_real, "a los demás también les cambia la imagen")
