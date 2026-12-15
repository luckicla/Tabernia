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
	var foto := Image.create(300, 200, false, Image.FORMAT_RGB8)
	foto.fill(Color.RED)
	foto.save_png("/tmp/foto_prueba.png")
	_main.perfiles["j1"] = {"id": "j1", "avatar_url": "https://ejemplo/discord.png"}
	Sesion.usuario["id"] = "j1"
	await _main._cambiar_foto("/tmp/foto_prueba.png")
	var ref := str(_main.datos["fichas"]["j1"]["imagen"])
	var tf: Texture2D = await _main.Nube.textura(ref)
	_ok(tf != null and tf.get_width() == 200 and tf.get_height() == 200, "la foto se recorta cuadrada y llega a la ficha")
	_main._asegurar_pjs()
	_ok(str(_main.datos["fichas"]["j1"]["imagen"]) == ref, "al volver a cargar la mesa sigue la foto elegida, no la de Discord")
	_main._al_recibir("foto", {"usuario": "j1", "ref": "sb://tab_imagenes/perfiles/otro/x.webp"})
	_ok(str(_main.datos["fichas"]["j1"]["imagen"]) == ref, "nadie puede cambiar la foto de otro")
	await _main._guardar_foto("")
	_ok(str(_main.datos["fichas"]["j1"]["imagen"]).begins_with("https"), "se puede volver a la de Discord")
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
	await _ventanas("creador")
	var ed = _main.editor
	var panel = _main._editor_capa.get_child(0)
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


func _raton(p: Vector2) -> InputEventMouseMotion:
	var ev := InputEventMouseMotion.new()
	ev.position = p
	return ev
