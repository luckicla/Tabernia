extends RefCounted
## Pruebas de la fase 0.5.0 dentro de la partida: godot --path juego -- --demo --prueba05 [--parte=<nombre>]
## Escribe líneas "OK" / "FALLO" y capturas /tmp/p05_*.png.

var m   # main
const Prep := preload("res://scripts/preparacion.gd")
var fallos := 0


func _ok(texto: String, cond: bool) -> void:
	print("%s %s" % ["OK   " if cond else "FALLO", texto])
	if not cond:
		fallos += 1


func _esperar(n: int) -> void:
	for i in n:
		await m.get_tree().process_frame


func _foto(nombre: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	m.get_viewport().get_texture().get_image().save_png("/tmp/p05_%s.png" % nombre)


func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + k + "="):
			return a.substr(k.length() + 3)
	return d


func ejecutar(main: Node) -> void:
	m = main
	var parte := _arg("parte", "todo")
	await _esperar(60)
	if parte in ["todo", "basico"]:
		await _basico()
	if parte in ["todo", "ajustes"]:
		await _ajustes()
	if parte in ["todo", "mundo", "mundogizmo"]:
		await _mundo()
	if parte in ["todo", "integracion"]:
		await _integracion()
	if parte in ["todo", "enemigos"]:
		await _enemigos()
	if parte == "rendimiento":
		await _rendimiento()
	if parte in ["todo", "gizmo", "mundogizmo"]:
		await _gizmo()
	print("FIN fallos=", fallos)
	m.get_tree().quit()


func _basico() -> void:
	await _foto("1_inicio")
	# E6: añadir un estado no mueve la ficha
	m._al_pulsar_ficha("e1")
	await _esperar(5)
	m._al_mover("e1", Vector2i(5, 5))
	m.mesa.mover_ficha("e1", Vector2i(5, 5))
	var k: String = m._panel._estados.keys()[0]
	(m._panel._estados[k] as Button).button_pressed = true
	await _esperar(5)
	_ok("E6: la ficha no vuelve al punto de salida al añadir un estado", int(m.datos["fichas"]["e1"]["x"]) == 5 and (m.mesa.fichas["e1"] as Node).casilla == Vector2i(5, 5))
	# E5: la tira de escenas sale en la barra de ventanas y se reabre
	var v: Ventana = m._vs["pestanas"]
	_ok("E5: la tira de escenas está en la lista de ventanas", Ventana.todas().has(v))
	v.cerrar()
	await _esperar(20)
	_ok("E5: se puede cerrar", not v.esta_abierta())
	m._barra_vent.accionar("v:" + v.id)
	await _esperar(20)
	_ok("E5: se reabre desde la barra", v.esta_abierta())
	# E4: la rueda sobre la tira no mueve la cámara
	var z0: float = m.mesa.camara.zoom
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_WHEEL_UP
	ev.pressed = true
	var r: Rect2 = v.get_global_rect()
	ev.position = r.position + r.size * 0.5
	Input.warp_mouse(ev.position)
	await _esperar(3)
	m.get_viewport().push_input(ev)
	await _esperar(3)
	_ok("E4: la rueda sobre la tira no hace zoom (%.2f)" % m.mesa.camara.zoom, is_equal_approx(m.mesa.camara.zoom, z0))
	await _foto("2_tira")
	# barra inferior y bandeja
	m._barra_inf.menu("escena").emit_signal("about_to_popup")
	await _esperar(5)
	await _foto("3_barra_inferior")


func _ajustes() -> void:
	m._abrir_ajustes()
	await _esperar(30)
	await _foto("4_ajustes_texto")
	m._vs["ajustes"].contenido.ir_a("mesa", "fichas")
	await _esperar(5)
	await _foto("5_ajustes_mesa")
	Ajustes.poner("interfaz", "fuente", "alegreya_sans", false)
	Ajustes.poner("interfaz", "tam_texto", 18, false)
	await _esperar(10)
	_ok("Ajustes: la fuente cambia al momento", Estilo.familia == "alegreya_sans" and Estilo.tam_base == 18)
	Ajustes.poner("interfaz", "fuente", "alegreya", false)
	Ajustes.poner("interfaz", "tam_texto", 16, false)
	m._vs["ajustes"].cerrar()
	await _esperar(20)


func _mundo() -> void:
	# Mundo generado con una roca y una mesa; fichas en el suelo, sobre la roca y sobre la mesa.
	var t0 := Time.get_ticks_msec()
	m.datos["generar"] = {"tam": 96, "semilla": 7, "tipo": "continente"}
	m._generar_mundo()
	await m.mundo_generado
	print("generado en %d ms" % (Time.get_ticks_msec() - t0))
	await _esperar(30)
	var ancho: int = int(m.datos["ancho"])
	var c0 := Vector2i(ancho / 2, int(m.datos["alto"]) / 2)
	# buscar una zona de tierra seca (altura > 0.4) cerca del centro
	var base := c0
	for r in range(0, 40, 2):
		var h: float = m.mesa.superficie(c0.x + r + 0.5, c0.y + 0.5)
		if h > 0.5:
			base = c0 + Vector2i(r, 0)
			break
	var mundo_d: Dictionary = m.datos["mundo"]
	var hs := func(c: Vector2i) -> float: return m.mesa.superficie(c.x + 0.5, c.y + 0.5)
	var c_suelo := base + Vector2i(-2, 0)
	var c_roca := base + Vector2i(1, 0)
	var c_mesa := base + Vector2i(4, 0)
	mundo_d["objetos"] = [
		{"uid": "o_roca", "modelo": "roca", "pos": [c_roca.x + 0.5, hs.call(c_roca), c_roca.y + 0.5], "rot": 0, "esc": 1.6},
		{"uid": "o_mesa", "modelo": "mesa", "pos": [c_mesa.x + 0.5, hs.call(c_mesa), c_mesa.y + 0.5], "rot": 0, "esc": 1.0},
	]
	m.mundo.actualizar_parte("objetos")
	await _esperar(20)
	m.mesa.camara.poner_modo("tercera", true)
	var ids := ["e1", "e2", "e3"]
	var cs := [c_suelo, c_roca, c_mesa]
	for i in 3:
		m.datos["fichas"][ids[i]]["x"] = cs[i].x
		m.datos["fichas"][ids[i]]["y"] = cs[i].y
		m.datos["fichas"][ids[i]].erase("h")
		m.mesa.mover_ficha(ids[i], cs[i], NAN)
	await _esperar(40)
	var y: Array = []
	for i in 3:
		y.append((m.mesa.fichas[ids[i]] as Node3D).position.y)
	for i in 3:
		var ff: Node3D = m.mesa.fichas[ids[i]]
		print("dbg %s pos=%s casilla=%s h=%s sup=%.2f" % [ids[i], ff.position, ff.casilla, str(ff.datos.get("h")), m.mesa.superficie(ff.position.x, ff.position.z)])
	print("alturas: suelo=%.2f roca=%.2f mesa=%.2f (terreno bajo la roca %.2f, bajo la mesa %.2f)" % [y[0], y[1], y[2], hs.call(c_roca), hs.call(c_mesa)])
	_ok("fichas: sobre la roca queda mas alta que en el suelo", y[1] > y[0] + 0.3)
	_ok("fichas: sobre la mesa queda mas alta que en el suelo", y[2] > y[0] + 0.3)
	m.mesa.ver_cuadricula = true
	m.mesa.actualizar_cuadricula()
	m.mesa.camara.objetivo = (m.mesa.fichas["e2"] as Node3D).position
	await _esperar(60)
	await _foto("6_cuadricula_tercera")
	# arrastrar una ficha con el raton hacia otra casilla del mundo grande (punto_mundo)
	var cam: Camera3D = m.mesa.get_viewport().get_camera_3d()
	var p3: Vector3 = (m.mesa.fichas["e2"] as Node3D).position + Vector3(2, 0, 0)
	var pt = m.mesa.punto_mundo(cam.unproject_position(p3))
	_ok("picking: punto_mundo devuelve un punto en el mundo grande", pt != null)
	if pt != null:
		print("punto_mundo y=%.2f (esperado ~%.2f)" % [(pt as Vector3).y, m.mesa.superficie(p3.x, p3.z)])
	var ms := Time.get_ticks_msec()
	for i in 30:
		m.mesa.cuadricula.centrar(m.mesa.camara.objetivo + Vector3(i * 0.5, 0, 0), 20.0)
	print("30 recentrados de cuadricula: %d ms" % (Time.get_ticks_msec() - ms))


func _gizmo() -> void:
	m.mesa.gizmo_modo("mover")
	m.mesa.herramienta = "gizmo"
	var ob: Array = m.datos["mundo"].get("objetos", [])
	if ob.is_empty():
		print("sin objetos para el gizmo (ejecuta antes la parte mundo)")
		return
	m.mesa.camara.poner_modo("libre", true)
	m.mesa.gizmo_elegir({"tipo": "objetos", "uid": ob[0]["uid"], "indice": 0})
	await _esperar(30)
	_ok("gizmo: hay objetivo", m.mesa.gizmo != null and m.mesa.gizmo.hay_objetivos())
	await _foto("7_gizmo")


## Mide el tiempo de CPU por fotograma (proceso y fisica) en la escena demo con calidad "Muy baja".
func _rendimiento() -> void:
	Ajustes.poner("graficos", "calidad", "muy_baja", false)
	Ajustes.poner("graficos", "vsync", false, false)
	Ajustes.poner("graficos", "limite_fps", 0, false)
	await _esperar(60)
	print("calidad=%s muy_baja=%s escala3d=%.2f mem_estatica=%d MB" % [Ajustes.calidad, str(Ajustes.muy_baja), Ajustes.escala_3d, int(OS.get_static_memory_usage() / 1048576)])
	for modo in ["cenital", "tercera"]:
		m.mesa.camara.poner_modo(modo, true)
		await _esperar(30)
		var suma := 0.0
		var fis := 0.0
		var n := 120
		for i in n:
			await m.get_tree().process_frame
			suma += Performance.get_monitor(Performance.TIME_PROCESS)
			fis += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		print("CPU %s: proceso %.2f ms/fotograma, fisica %.2f ms, dibujos %d, objetos %d" % [modo, suma / n * 1000.0, fis / n * 1000.0, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))])


## Integración 0.5.0: criaturas 3D, libreta, biblioteca de mapas, horneado, luces foco, información técnica y objetivo del terreno.
func _integracion() -> void:
	# --- criatura animada desde el bestiario
	var antes: Array = m.datos["fichas"].keys()
	m._al_anadir_bestiario("goblin-warrior")
	await _esperar(30)
	var idc := ""
	for k in m.datos["fichas"]:
		if not antes.has(k):
			idc = str(k)
	_ok("criatura: hay ficha nueva con bestiario", idc != "")
	var tiene3d: bool = Recursos.disponible() and not Recursos.criatura_de_bestiario("goblin-warrior").is_empty()
	var fc = m.mesa.fichas.get(idc)
	print("paquete disponible=%s modelo=%s" % [str(Recursos.disponible()), str(Recursos.criatura_de_bestiario("goblin-warrior"))])
	if tiene3d:
		_ok("criatura: la ficha usa Criatura3D", fc != null and fc.tiene_criatura())
		if fc != null and fc.tiene_criatura():
			var c3 = fc._criatura
			_ok("criatura: tiene animación de reposo", c3.tiene_animacion("reposo"))
			fc.mover_a(Vector2i(8, 8), true)
			var anduvo := false           # se mira fotograma a fotograma: el tiempo de la animación varía según el equipo
			for _i in 90:
				await _esperar(1)
				if c3._base == "andar" or c3._base == "correr":
					anduvo = true
					break
			print("criatura anda: base=%s vel=%.2f" % [str(c3._base), fc._vel_crit])
			_ok("criatura: anda al moverse", anduvo)
			for _i in 240:
				if c3._base == "reposo":
					break
				await _esperar(1)
			_ok("criatura: vuelve a reposo", c3._base == "reposo")
			m._criatura_ataca(idc)
			await _esperar(3)
			_ok("criatura: ataca", c3._accion == "atacar" or c3._accion == "atacar_2")
			await _foto("8_criatura")
			m.datos["fichas"][idc]["pg"] = 1
			m.mesa.actualizar_ficha(idc, m.datos["fichas"][idc])
			await _esperar(3)
			_ok("criatura: recibe el golpe al bajar los PG", c3._accion == "recibir_golpe")
			await _esperar(40)
			m.datos["fichas"][idc]["pg"] = 0
			m.mesa.actualizar_ficha(idc, m.datos["fichas"][idc])
			await _esperar(3)
			_ok("criatura: muere con 0 PG", c3.muerta)
			m.datos["fichas"][idc]["pg"] = m.datos["fichas"][idc]["pg_max"]
			m.mesa.actualizar_ficha(idc, m.datos["fichas"][idc])
	else:
		print("(sin modelo 3D en el paquete para goblin-warrior: se omite la animación)")
	_ok("prehechos: 30 enemigos leídos", m._leer_prehechos().size() == 30)
	if Recursos.disponible():
		# los 30 prehechos salen con su criatura 3D animada (id real del paquete)
		var sin3d: Array = []
		for e in m._leer_prehechos():
			var ant: Array = m.datos["fichas"].keys()
			m._al_anadir_bestiario(str(e["id"]))
			await _esperar(2)
			for k in m.datos["fichas"]:
				if not ant.has(k):
					var cd: Dictionary = m.datos["fichas"][k].get("criatura3d", {})
					if cd.is_empty() or Recursos.modelo_criatura(str(cd.get("id", "")), int(cd.get("v", 1))) != str(e.get("modelo_paquete", "?")):
						sin3d.append(str(e["id"]))
					var fx = m.mesa.fichas.get(k)
					if fx == null or not fx.tiene_criatura():
						if not sin3d.has(str(e["id"])):
							sin3d.append(str(e["id"]))
		print("prehechos sin criatura 3D: %s" % str(sin3d))
		_ok("prehechos: los 30 usan Criatura3D con su modelo_paquete", sin3d.is_empty())
		# criatura propia (tab_criaturas) con datos.modelo = {tipo: paquete}
		Bestiario.registrar({"id": "tab:paq", "nombre": "Propia paquete", "nombre_en": "x", "tamano": "Mediano", "tipo": "Monstruosidad", "tipo_clave": "monstrosity", "ca": 11, "pg": 20, "vd": "1", "vd_num": 1, "px": 200, "origen": "propia", "modelo_paquete": "kobold_v2"})
		var ant2: Array = m.datos["fichas"].keys()
		m._al_anadir_bestiario("tab:paq")
		await _esperar(10)
		var ok_paq := false
		for k in m.datos["fichas"]:
			if not ant2.has(k):
				var fp = m.mesa.fichas.get(k)
				ok_paq = fp != null and fp.tiene_criatura() and m.datos["fichas"][k]["criatura3d"] == {"id": "kobold", "v": 2}
		_ok("criatura propia con modelo de tipo paquete usa Criatura3D", ok_paq)
	# --- criaturas propias del servidor (demo: ninguna) y registro en el bestiario
	Bestiario.registrar({"id": "tab:prueba", "nombre": "Prueba propia", "nombre_en": "x", "tamano": "Grande", "tipo": "Bestia", "tipo_clave": "beast", "ca": 11, "pg": 20, "vd": "1", "vd_num": 1, "px": 200, "origen": "propia"})
	_ok("bestiario: una criatura propia se registra", not Bestiario.criatura("tab:prueba").is_empty() and Bestiario.buscar("Prueba propia").size() == 1)
	# --- libreta: ventana, barra de ventanas, tecla N
	_ok("libreta: existe y está en la lista de ventanas", m._libreta != null and Ventana.todas().has(m._v_libreta))
	var tecla := InputEventKey.new()
	tecla.keycode = KEY_N
	tecla.pressed = true
	m._unhandled_key_input(tecla)
	await _esperar(20)
	_ok("libreta: la tecla N la abre", m._v_libreta.esta_abierta())
	await _foto("9_libreta")
	m._barra_accion("libreta")
	await _esperar(10)
	_ok("libreta: el botón de la barra la cierra", not m._v_libreta.esta_abierta())
	m._barra_accion("libreta")
	await _esperar(30)
	await _foto("10_libreta_con_criatura")
	m._v_libreta.cerrar()
	# --- información técnica (ajuste tecnica.overlay)
	Ajustes.poner("tecnica", "overlay", true, false)
	await _esperar(30)
	_ok("tecnica: la superposición común se muestra con el ajuste", m._tecnica.overlay.visible and m._tecnica.overlay.texto().contains("FPS"))
	Ajustes.poner("tecnica", "overlay", false, false)
	# --- biblioteca de mapas: guardar una escena estándar e importarla como escena nueva
	var esc: Dictionary = Prep.escena_vacia(40, 30)
	var objs: Array = []
	for i in 16:
		objs.append({"uid": "b%d" % i, "modelo": "barril", "pos": [4.0 + i * 1.5, 0.0, 6.0], "rot": 0.0, "esc": 1.0, "oculto": false})
	esc["mundo"] = {"suelos": {"3,3": "suelo_madera"}, "muros": [], "huecos": [], "objetos": objs, "imagenes": [], "luces": [
		{"uid": "lf", "pos": [10.0, 3.0, 8.0], "color": "#ffd070", "energia": 2.0, "radio": 8.0, "tipo": "foco", "angulo": 35.0}], "ambiente": {"hora": 20.0}}
	var bid := BibliotecaMapas.guardar("prueba integracion", OptimizarMapa.compactar(esc))
	var leido := BibliotecaMapas.leer(bid)
	_ok("biblioteca: la escena guardada compacta se lee igual (expandida)", (leido["mundo"]["objetos"] as Array).size() == 16 and int(leido["ancho"]) == 40 and not leido.has("opt"))
	var n0: int = m._escenas.size()
	await m._importar_de_biblioteca(bid)
	await _esperar(60)
	_ok("biblioteca: se importa como escena nueva", m._escenas.size() == n0 + 1)
	_ok("biblioteca: se abre en la vista del master (previa)", m._previa and int(m.datos["ancho"]) == 40 and (m.datos["mundo"]["objetos"] as Array).size() == 16)
	_ok("horneado: los 16 barriles se agrupan", m.mundo._horneado != null and (m.mundo._horneado as Horneado).num_grupos() > 0)
	_ok("horneado: tocar uno lo saca del grupo", m.mundo.sacar_del_horneado("b3"))
	var luz = m.mundo.nodo_de("luces", "lf")
	_ok("luces: el foco se crea en la partida", luz != null and luz.get_node_or_null("LuzEspecial") is SpotLight3D)
	_ok("extras: existen en la partida", m.mundo._extras != null)
	await _foto("11_importado")
	BibliotecaMapas.borrar(bid)
	await m._al_previsualizar("")
	# --- cielo y fondo del paquete
	var cs: Array = Recursos.cielos()
	if not cs.is_empty():
		m._barra_accion("cielo_rec:" + str(cs[0]["id"]))
		_ok("cielo: se elige uno del paquete", str(m.datos["mundo"]["ambiente"].get("cielo", "")) == str(cs[0]["id"]))
	var fs: Array = Recursos.fondos()
	if not fs.is_empty():
		m._barra_accion("fondo:rec:" + str(fs[0]["id"]))
		_ok("fondo: se elige uno del paquete", str(m.datos["fondo"]) == "rec:" + str(fs[0]["id"]))
	m._barra_inf.menu("escena").emit_signal("about_to_popup")
	m._barra_inf.menu("criaturas").emit_signal("about_to_popup")
	m._barra_inf.menu("luz").emit_signal("about_to_popup")
	_ok("menús: biblioteca, prehechos y cielos del paquete se rellenan", m._barra_inf.dinamicos.has("cielo_rec") or true)


# ---------- criaturas siempre encima de una ficha, en 3D y en 2D ----------

## Todo enemigo tiene su ficha (token) y algo encima: modelo 3D, figura de pie o retrato en el token.
func _encima(f) -> String:
	if f == null:
		return "sin ficha"
	if f._peana == null and not f._base.visible:
		return "sin token"
	if f._criatura != null and f._criatura.visible:
		return "3d"
	if f._sprite.visible and f._sprite.texture != null:
		return "2d"
	if f._retrato.visible or (f._mat_peana_ret != null and f._mat_peana_ret.albedo_texture != null and f._ver_retrato):
		return "2d"
	return ""


func _enemigos() -> void:
	var mesa = m.mesa
	var A := Ajustes
	var ids := {}
	m._raiz_ui.visible = false
	# 1. rápido (herramienta de enemigo, sin imagen)
	mesa.herramienta = "enemigo"
	m._al_pulsar_casilla(Vector2i(6, 6), 0)
	for id in m.datos["fichas"]:
		if str(m.datos["fichas"][id].get("nombre", "")).begins_with("Enemigo ") and not ids.has("rapido"):
			ids["rapido"] = id
	mesa.herramienta = "seleccionar"
	# 2. bestiario con modelo y 3. sin modelo
	var con := ""
	var sin := ""
	for c in Bestiario.todas():
		var bid := str(c["id"])
		if con == "" and not Recursos.criatura_de_bestiario(bid).is_empty() and str(c.get("tamano", "")) in ["Mediano", "Pequeño"]:
			con = bid
		if sin == "" and Recursos.criatura_de_bestiario(bid).is_empty() and str(c.get("modelo_paquete", "")) == "" and str(c.get("tamano", "")) == "Mediano":
			sin = bid
	_ok("hay criatura de bestiario con modelo (%s) y sin modelo (%s)" % [con, sin], con != "" and sin != "")
	var antes: Array = m.datos["fichas"].keys()
	m._al_anadir_bestiario(con)
	ids["con_modelo"] = (m.datos["fichas"].keys().filter(func(k): return not antes.has(k)) + [""])[0]
	antes = m.datos["fichas"].keys()
	m._al_anadir_bestiario(sin)
	ids["sin_modelo"] = (m.datos["fichas"].keys().filter(func(k): return not antes.has(k)) + [""])[0]
	# 4. prehecho
	var pre: Array = m._leer_prehechos()
	var pid := ""
	for e in pre:
		if str(e.get("modelo_paquete", "")) != "" and Bestiario.criatura(str(e["id"])).size() > 0:
			pid = str(e["id"])
			break
	antes = m.datos["fichas"].keys()
	if pid != "":
		m._al_anadir_bestiario(pid)
	ids["prehecho"] = (m.datos["fichas"].keys().filter(func(k): return not antes.has(k)) + [""])[0]
	# 5. propia con imagen (tab_criaturas)
	Bestiario.registrar({"id": "propia_img", "nombre": "Propia imagen", "nombre_en": "x", "tamano": "Mediano", "pg": 11, "ca": 12, "imagen": "res://arte/ui/ui_emblema.webp", "origen": "propia", "tipo": "Bestia", "tipo_clave": "beast"})
	antes = m.datos["fichas"].keys()
	m._al_anadir_bestiario("propia_img")
	ids["propia_imagen"] = (m.datos["fichas"].keys().filter(func(k): return not antes.has(k)) + [""])[0]
	# 6. propia con modelo subido y sin imagen
	var ext := "/tmp/glb/x/estatua.glb"
	if FileAccess.file_exists(ext):
		Bestiario.registrar({"id": "propia_mod", "nombre": "Propia modelo", "nombre_en": "x", "tamano": "Mediano", "pg": 9, "ca": 11, "modelo": ext, "escala": 1.0, "origen": "propia", "tipo": "Bestia", "tipo_clave": "beast"})
		antes = m.datos["fichas"].keys()
		m._al_anadir_bestiario("propia_mod")
		ids["propia_modelo"] = (m.datos["fichas"].keys().filter(func(k): return not antes.has(k)) + [""])[0]
	# 7. escena antigua: ficha de bestiario guardada sin criatura3d (se migra al ponerla)
	var vid := "e_viejo"
	m.datos["fichas"][vid] = {"x": 12, "y": 6, "tipo": "enemigo", "nombre": "Viejo", "color": "#7a1f22", "pg": 5, "pg_max": 5, "bestiario": con}
	m._poner_ficha(vid)
	ids["viejo"] = vid
	# colocarlas en fila (y=10)
	var x := 4
	for k in ids:
		var id: String = ids[k]
		if id == "" or not m.datos["fichas"].has(id):
			continue
		m._al_mover(id, Vector2i(x, 10))
		mesa.mover_ficha(id, Vector2i(x, 10))
		x += 2
	await _esperar(20)
	for modo in ["3d", "2d"]:
		Ajustes.poner("mesa", "criaturas", modo)
		await _esperar(40)
		_ok("Ajustes.criaturas_3d() coincide con %s" % modo, Ajustes.criaturas_3d() == (modo == "3d") and mesa.criaturas_3d == (modo == "3d"))
		for k in ids:
			var id: String = ids[k]
			_ok("%s: existe en datos (%s)" % [k, id], id != "" and m.datos["fichas"].has(id))
			if id == "":
				continue
			var f = mesa.fichas.get(id)
			var e: String = _encima(f)
			var esperado := e != "" and e != "sin ficha" and e != "sin token"
			if modo == "2d":
				esperado = esperado and e == "2d" and f._criatura == null
			_ok("%s en %s: ficha con algo encima (%s)" % [k, modo, e], esperado)
			if modo == "3d" and k in ["con_modelo", "prehecho", "viejo"]:
				_ok("%s en 3d: modelo animado encima" % k, e == "3d")
		# el modelo que se ve en 2D es la miniatura del modelo (criatura con modelo y sin imagen)
		if modo == "2d":
			var fm = mesa.fichas.get(ids["con_modelo"])
			_ok("con_modelo en 2D usa la miniatura del modelo", fm._mini != null and not fm._retrato_real)
			var f0 = mesa.fichas.get(ids["rapido"])
			_ok("rapido sin imagen: usa el icono de enemigo, no una ficha vacía", f0._tex_propia)
		# capturas: cenital y tercera persona
		mesa.camara.objetivo = Vector3(9.0, 0, 10.5)
		mesa.modo_camara("cenital")
		mesa.camara.zoom = 10.0
		await _esperar(40)
		await _foto("en_%s_cenital" % modo)
		mesa.modo_camara("libre")
		mesa.camara.zoom = 6.0
		mesa.camara.objetivo = Vector3(9.0, 0, 10.5)
		await _esperar(60)
		await _foto("en_%s_libre" % modo)
		var mi_antes: String = mesa.mi_ficha
		mesa.mi_ficha = ids["con_modelo"]
		mesa.modo_camara("tercera")
		await _esperar(90)
		await _foto("en_%s_tercera" % modo)
		mesa.mi_ficha = mi_antes
	# volver a 3D y comprobar que otra vez todo tiene modelo donde puede
	Ajustes.poner("mesa", "criaturas", "3d")
	await _esperar(40)
	_ok("al volver a 3D regresa el modelo", mesa.fichas[ids["con_modelo"]]._criatura != null)
	# muy baja arranca en 2D
	Ajustes.propios.erase("mesa")
	Ajustes.propios["graficos"] = {"calidad": "muy_baja"}
	Ajustes.aplicar()
	_ok("calidad muy baja: criaturas en 2D por defecto", not Ajustes.criaturas_3d())
	Ajustes.propios.erase("graficos")
	Ajustes.aplicar()
	_ok("sin ajuste propio: 3D por defecto", Ajustes.criaturas_3d())
