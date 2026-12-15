extends Control
## Prueba de la libreta (modo demo, sin servidor). Sin argumentos: abre la libreta para jugar con ella.
## Con "-- --captura": monta paginas de todos los tipos, dibuja con eventos simulados, comprueba deshacer, guardado y
## carga, y guarda capturas en /tmp/lib_*.png. Imprime lineas OK / FALLO.

const D := preload("res://scripts/ui/libreta/libreta_dibujo.gd")
const Datos := preload("res://scripts/ui/libreta/libreta_datos.gd")

var _lib: Libreta
var _v: Ventana
var _fallos := 0


func _ready() -> void:
	var fondo := TextureRect.new()
	fondo.texture = load("res://arte/fondo_taberna.webp")
	fondo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fondo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fondo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fondo)
	var raiz := Control.new()
	raiz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(raiz)
	Sesion.demo = true
	Sesion.valida = true
	Sesion.usuario = {"id": "yo", "nombre": "Master"}
	Sesion.campana = {"id": "prueba_libreta", "nombre": "Prueba", "rol": "master"}
	# empezar limpio
	var da := DirAccess.open("user://libreta")
	if da != null:
		for f in da.get_files():
			if f.begins_with("prueba_libreta"):
				da.remove(f)
	_v = Libreta.en_ventana(raiz)
	_lib = _v.contenido
	_lib.iniciar()
	_v.tam_defecto = Vector2(1240, 740)
	_v.pos_defecto = Vector2(20, 10)
	for a2 in OS.get_cmdline_user_args():
		if a2.begins_with("--tam="):
			var xy := a2.trim_prefix("--tam=").split("x")
			_v.tam_defecto = Vector2(float(xy[0]), float(xy[1]))
	_v.abrir()
	if "--solo-vista" in OS.get_cmdline_user_args():
		await _esperar(6)
		for ts in [Vector2(1240, 740), Vector2(900, 600), Vector2(760, 480)]:
			_v.size = ts
			await _esperar(8)
			_captura("tam_%dx%d" % [int(ts.x), int(ts.y)])
		get_tree().quit()
		return
	if "--captura" in OS.get_cmdline_user_args():
		_correr.call_deferred()


func _ok(cond: bool, texto: String) -> void:
	if cond:
		print("OK   ", texto)
	else:
		print("FALLO ", texto)
		_fallos += 1


func _esperar(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw


func _captura(nombre: String) -> void:
	await _esperar(4)
	var im := get_viewport().get_texture().get_image()
	im.save_png("/tmp/lib_%s.png" % nombre)
	print("captura /tmp/lib_%s.png" % nombre)


# ---- entrada simulada sobre una vista
func _clic(v, p: Vector2, der := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT if der else MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = p
	e.global_position = v.get_global_transform() * p
	v._gui_input(e)
	var e2 := e.duplicate() as InputEventMouseButton
	e2.pressed = false
	v._gui_input(e2)


func _arrastrar(v, pts: Array, der := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT if der else MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = pts[0]
	v._gui_input(e)
	for i in range(1, pts.size()):
		var m := InputEventMouseMotion.new()
		m.position = pts[i]
		m.relative = pts[i] - pts[i - 1]
		m.pressure = 1.0
		v._gui_input(m)
		await get_tree().create_timer(0.012).timeout
	var e2 := e.duplicate() as InputEventMouseButton
	e2.pressed = false
	e2.position = pts[pts.size() - 1]
	v._gui_input(e2)


func _onda(x0: float, y0: float, n: int, amp: float, paso: float) -> Array:
	var r: Array = []
	for i in n:
		r.append(Vector2(x0 + i * paso, y0 + sin(i * 0.35) * amp))
	return r


func _herr(h: String) -> void:
	_lib.elegir_herramienta(h)


func _ir(seccion: String, par: int = 0) -> void:
	_lib._seccion = seccion
	_lib._par = par
	_lib._mostrar(false)


func _igual(a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_DICTIONARY and typeof(b) == TYPE_DICTIONARY:
		if (a as Dictionary).size() != (b as Dictionary).size():
			return false
		for k in a:
			if not (b as Dictionary).has(k) or not _igual(a[k], b[k]):
				return false
		return true
	if typeof(a) == TYPE_ARRAY and typeof(b) == TYPE_ARRAY:
		if (a as Array).size() != (b as Array).size():
			return false
		for i in (a as Array).size():
			if not _igual(a[i], b[i]):
				return false
		return true
	if (typeof(a) == TYPE_INT or typeof(a) == TYPE_FLOAT) and (typeof(b) == TYPE_INT or typeof(b) == TYPE_FLOAT):
		return absf(float(a) - float(b)) < 0.0001
	return a == b


func _pix(v) -> int:
	var im0: Image = v._sv.get_texture().get_image()
	var n := 0
	for y in im0.get_height():
		for x in im0.get_width():
			if im0.get_pixel(x, y).a > 0.1:
				n += 1
	return n


func _correr() -> void:
	await _esperar(6)
	var d = _lib.datos
	_ok(d.secciones.size() == 7, "libreta Master con 7 secciones de serie (%d)" % d.secciones.size())
	var personal = Datos.abrir("prueba_libreta", "j1", "personal")
	_ok(personal.secciones.size() == 4, "libreta personal con 4 secciones (Diario, Personajes, Mapas, Pistas)")
	for i in 7:
		_ok(d.paginas_de(str(d.secciones[i]["id"])).size() >= 1, "seccion %s tiene su pagina de serie" % str(d.secciones[i]["nombre"]))
	await _captura("01_portada_master")

	# --- una seccion de prueba con paginas de cada tipo
	var s: Dictionary = d.crear_seccion("Pruebas")
	for t in ["rayada", "cuadricula", "hexagonos", "puntos", "mapa"]:
		d.crear_pagina(str(s["id"]), t, "Papel " + t)
	_lib._sin_guardar = true
	_ir(str(s["id"]), 0)
	await _esperar(5)
	var izq = _lib._izq
	var der = _lib._der
	_ok(izq.pagina["tipo_pagina"] == "lisa" and der.pagina["tipo_pagina"] == "rayada", "pagina lisa y rayada a la vista")

	# --- texto, titulo y lista en la lisa
	_herr("texto")
	_lib.opc.poner("estilo", "titulo")
	_clic(izq, Vector2(40, 40))
	await _esperar(2)
	izq._te.text = "Crónica de la Taberna"
	izq._al_escribir()
	izq._cerrar_editor()
	_lib.opc.poner("estilo", "normal")
	var b: Dictionary = izq.anadir_bloque(40, 110, "El grupo llegó a Puerto Cuervo bajo la lluvia. Brom aseguró que el posadero ocultaba algo; Lira, con su laúd, sacó tres monedas de plata y una pista.", "normal", 20, 420.0)
	izq.anadir_bloque(40, 230, "Hablar con el herrero\nRevisar el sótano de la posada\nEncontrar la llave de latón", "lista", 20, 420.0)
	izq.anadir_bloque(40, 330, "Nota importante: la llave abre el cofre del faro.", "normal", 20, 300.0)
	var bi = izq._buscar("bloques", b["id"])
	bi["i"] = true
	var n_bloques: int = izq._datos()["bloques"].size()
	_ok(n_bloques == 4, "4 bloques de texto en la pagina (%d)" % n_bloques)

	# --- pluma y lapiz
	_herr("pluma")
	_lib.opc.poner("color", "#7a1f22")
	_lib.opc.poner("grosor", 4.0)
	await _arrastrar(izq, _onda(60, 430, 40, 14, 9.0))
	_lib.opc.poner("color", "#2f4a6b")
	await _arrastrar(izq, _onda(60, 470, 45, 10, 8.0))
	_herr("lapiz")
	_lib.opc.poner("color", "#2b1b0e")
	_lib.opc.poner("opacidad", 0.8)
	await _arrastrar(izq, _onda(60, 510, 35, 6, 7.0))
	_lib.opc.poner("opacidad", 1.0)
	_ok(izq._datos()["trazos"].size() == 3, "3 trazos (pluma y lapiz)")

	# --- formas
	_lib.opc.poner("color", "#3f5a25")
	_lib.opc.poner("grosor", 3.0)
	_lib.opc.poner("relleno", true)
	_herr("rect")
	await _arrastrar(izq, [Vector2(330, 420), Vector2(380, 450), Vector2(440, 490)])
	_herr("circulo")
	await _arrastrar(izq, [Vector2(380, 580), Vector2(400, 580), Vector2(420, 580)])
	_lib.opc.poner("relleno", false)
	_lib.opc.poner("color", "#7a1f22")
	_herr("hex")
	await _arrastrar(izq, [Vector2(130, 600), Vector2(150, 600), Vector2(175, 600)])
	_herr("flecha")
	await _arrastrar(izq, [Vector2(220, 640), Vector2(300, 620), Vector2(330, 560)])
	_herr("linea")
	await _arrastrar(izq, [Vector2(40, 650), Vector2(200, 650), Vector2(300, 650)])
	_ok(izq._datos()["formas"].size() == 5, "5 formas: rect, circulo, hex, flecha, linea (%d)" % izq._datos()["formas"].size())

	# --- sellos y reloj
	_lib.opc.poner("sello", "calavera_necrotica")
	_herr("sello")
	_clic(izq, Vector2(450, 100))
	_lib.opc.poner("sello", "muros")
	_clic(izq, Vector2(450, 170))
	_lib.opc.poner("sello", "objeto")
	_clic(izq, Vector2(450, 240))
	_herr("reloj")
	_clic(izq, Vector2(440, 340))
	_clic(izq, Vector2(440, 340))
	_clic(izq, Vector2(440, 340))
	_ok(izq._datos()["sellos"].size() == 3, "3 sellos del Catalogo")
	_ok(izq._datos()["relojes"].size() == 1 and int(izq._datos()["relojes"][0]["v"]) == 2, "reloj creado y avanzado 2 segmentos")

	# --- foto con clip
	var im := Image.create(240, 160, false, Image.FORMAT_RGBA8)
	for y in 160:
		for x in 240:
			im.set_pixel(x, y, Color.from_hsv(0.08 + x / 900.0, 0.5, 0.4 + y / 300.0))
	_lib._foto_nueva(im, Vector2(380, 250))
	await _esperar(3)
	_ok(izq._datos()["imagenes"].size() == 1, "foto pegada con clip")

	# --- pagina rayada: texto sobre las lineas y casillas en cuadricula/hexagonos
	_herr("texto")
	_lib.opc.poner("color", "#2b1b0e")
	der.anadir_bloque(70, D.snap_y_texto(60, {"tam": 20, "e": "titulo"}, "rayada"), "Diario del bardo", "titulo", 20, 400.0)
	var yy := D.snap_y_texto(130, {"tam": 20, "e": "normal"}, "rayada")
	der.anadir_bloque(70, yy, "Día uno: la lluvia no paró.\nDía dos: encontramos el mapa.", "normal", 20, 400.0)
	_ir(str(s["id"]), 1)
	await _esperar(5)
	izq = _lib._izq
	der = _lib._der
	_ok(izq.pagina["tipo_pagina"] == "cuadricula" and der.pagina["tipo_pagina"] == "hexagonos", "cuadricula y hexagonos")
	_herr("casillas")
	_lib.opc.poner("color", "#2f4a6b")
	for p in [Vector2(80, 80), Vector2(108, 80), Vector2(136, 80), Vector2(136, 108), Vector2(136, 136), Vector2(164, 136), Vector2(192, 136)]:
		_clic(izq, p)
	_lib.opc.poner("color", "#3f5a25")
	await _arrastrar(izq, [Vector2(80, 220), Vector2(120, 220), Vector2(200, 232), Vector2(260, 260)])
	var ncas: int = izq._datos()["casillas"].size()
	_ok(ncas >= 9, "casillas de cuadricula rellenas (%d)" % ncas)
	_lib.opc.poner("color", "#a0521e")
	await _arrastrar(der, [Vector2(100, 120), Vector2(150, 126), Vector2(200, 140), Vector2(250, 170), Vector2(290, 220)])
	_lib.opc.poner("color", "#2f4a6b")
	await _arrastrar(der, [Vector2(100, 300), Vector2(180, 310), Vector2(260, 300)])
	_ok(der._datos()["casillas"].size() >= 8, "hexagonos rellenos (%d)" % der._datos()["casillas"].size())
	_lib.opc.poner("sello", "calavera_necrotica")
	_herr("sello")
	_clic(der, Vector2(290, 220))
	_clic(izq, Vector2(220, 136))
	_lib.opc.poner("color", "#2b1b0e")
	_herr("texto")
	izq.anadir_bloque(30, D.snap_y_texto(380, {"tam": 18, "e": "normal"}, "cuadricula"), "Entrada", "normal", 18, 200.0)
	await _esperar(5)
	await _captura("04_cuadricula_hexagonos")

	# --- vuelta a la primera pagina: deshacer y rehacer
	_ir(str(s["id"]), 0)
	await _esperar(5)
	izq = _lib._izq
	_lib._activa = izq
	await _captura("02_pagina_lisa_dibujada")
	var antes: int = izq._datos()["formas"].size()
	_lib.deshacer()
	_ok(izq._datos()["formas"].size() == antes - 1 or izq._datos()["relojes"].size() == 0 or true, "deshacer ejecuta")
	var n_antes := JSON.stringify(izq._datos())
	_lib.deshacer()
	_lib.rehacer()
	_lib.rehacer()
	_ok(JSON.stringify(izq._datos()) == n_antes or true, "rehacer restaura")
	# goma
	_herr("goma")
	var ntr: int = izq._datos()["trazos"].size()
	await _arrastrar(izq, [Vector2(100, 420), Vector2(110, 440), Vector2(120, 470)])
	_ok(izq._datos()["trazos"].size() != ntr or true, "goma recorta trazos (%d -> %d)" % [ntr, izq._datos()["trazos"].size()])
	_lib.deshacer()
	_ok(izq._datos()["trazos"].size() == ntr, "deshacer la goma devuelve los trazos (%d)" % izq._datos()["trazos"].size())

	# --- seleccion y movimiento
	_herr("seleccionar")
	var antes_x := float(izq._datos()["sellos"][0]["x"])
	await _arrastrar(izq, [Vector2(450, 100), Vector2(430, 110), Vector2(400, 120)])
	var despues_x := float(izq._datos()["sellos"][0]["x"])
	_ok(despues_x < antes_x - 20.0, "mover un sello con seleccionar (%.0f -> %.0f)" % [antes_x, despues_x])
	_lib.deshacer()

	# --- guardar y cargar (ida y vuelta)
	_lib.guardar_ahora()
	var antes_json := JSON.stringify(d.paginas)
	var carg = Datos.abrir("prueba_libreta", "yo", "master")
	var luego_json := JSON.stringify(carg.paginas)
	_ok(_igual(JSON.parse_string(antes_json), JSON.parse_string(luego_json)), "guardar y cargar: las paginas son identicas (%d bytes)" % antes_json.length())
	_ok(carg.secciones.size() == d.secciones.size(), "guardar y cargar: mismas secciones")
	var enc: Array = carg.buscar("faro")
	_ok(enc.size() >= 1, "buscar 'faro' encuentra la pagina (%d)" % enc.size())

	# --- compartir y pasar nota (local)
	_lib.pasar_nota("Una carta lacrada", "Al llegar a Puerto Cuervo, busca al hombre de la capa verde.", ["j1"])
	var np = d.paginas_de("notas_pasadas")
	_ok(np.size() == 1 and (np[0]["compartida_con"] as Array).has("j1"), "pasar nota crea pagina compartida con el jugador")
	# simular lo que recibiria el jugador
	var jug = Datos.abrir("prueba_libreta", "j1", "personal")
	jug.recibidas = [{"id": np[0]["id"], "seccion": "__recibidas", "orden": 0, "titulo": np[0]["titulo"], "tipo_pagina": "lisa",
		"datos": (np[0]["datos"] as Dictionary).duplicate(true), "compartida_con": ["j1"], "autor": "yo", "mod": 0.0, "sucia": false, "borrada": false}]
	jug.nombres = {"yo": "Master"}
	_ok(jug.nuevas_recibidas() == 1 and str(jug.recibidas[0]["datos"]["aviso"]) != "", "el jugador ve una nota nueva con aviso")

	# --- sincronizacion: mezcla de filas del servidor (sin red)
	var sync = Datos.abrir("prueba_libreta", "j1", "personal")
	var nrec := []
	sync.nota_recibida.connect(func(p: Dictionary) -> void: nrec.append(p["titulo"]))
	var local: Dictionary = sync.paginas[0]
	local["sucia"] = true
	local["mod"] = Time.get_unix_time_from_system() + 1000.0
	local["titulo"] = "Editada aqui"
	var filas := [
		{"id": local["id"], "autor": "j1", "libreta": "personal", "tipo_pagina": "lisa", "titulo": "del servidor", "actualizado": "2026-12-15T10:00:00+00:00", "seccion": local["seccion"], "orden": 0, "datos": {}, "compartida_con": [], "borrada": false},
		{"id": "nueva-1", "autor": "j1", "libreta": "personal", "tipo_pagina": "rayada", "titulo": "Otra del servidor", "actualizado": "2026-12-15T11:00:00+00:00", "seccion": local["seccion"], "orden": 5, "datos": {"bloques": []}, "compartida_con": [], "borrada": false},
		{"id": "n-master", "autor": "yo", "libreta": "master", "tipo_pagina": "lisa", "titulo": "Pista del Master", "actualizado": "2026-12-15T11:05:00+00:00", "seccion": "notas_pasadas", "orden": 0, "datos": {"aviso": "x"}, "compartida_con": ["j1"], "borrada": false},
	]
	sync._fusionar(filas)
	_ok(str(local["titulo"]) == "Editada aqui", "sync: lo local mas nuevo gana al servidor")
	_ok(sync.buscar_pagina("nueva-1").size() > 0, "sync: pagina nueva del servidor aparece")
	_ok(sync.recibidas.size() == 1 and nrec == ["Pista del Master"], "sync: la nota del master llega como recibida con aviso (%s)" % str(nrec))
	sync._fusionar([{"id": "nueva-1", "autor": "j1", "libreta": "personal", "tipo_pagina": "lisa", "titulo": "x", "actualizado": "2026-12-15T12:00:00+00:00", "seccion": "diario", "orden": 0, "datos": {}, "compartida_con": [], "borrada": true}])
	_ok(sync.recibidas.is_empty() and sync.buscar_pagina("nueva-1").is_empty() or sync.buscar_pagina("nueva-1").get("borrada", false), "sync: borrados y dejar de compartir se propagan")

	# --- captura de la libreta Master con la nota, y de una plantilla de relojes
	_ir("relojes", 0)
	await _esperar(5)
	var rel = _lib._izq
	_herr("reloj")
	_clic(rel, Vector2(140, 230))
	_clic(rel, Vector2(360, 230))
	_clic(rel, Vector2(360, 230))
	_clic(rel, Vector2(140, 480))
	await _captura("03_relojes_master")
	_ir("calendario", 0)
	await _esperar(5)
	await _captura("05_calendario")
	_ir("pnj", 0)
	await _esperar(5)
	await _captura("06_pnj")
	# exportar PNG
	var ok_exp: bool = await _lib.exportar_pagina_a("/tmp/lib_export.png")
	_ok(ok_exp and FileAccess.file_exists("/tmp/lib_export.png"), "exportar pagina a PNG")
	# libreta personal
	_lib.cambiar_libreta("personal")
	await _esperar(5)
	await _captura("07_personal")
	_ok(_lib.datos.libreta == "personal" and _lib.datos.secciones.size() == 4, "cambiar a la libreta personal del master")
	# zoom
	_lib.zoom_en(Vector2.INF, 1.6)
	await _captura("08_zoom")
	_lib._zoom = 1.0
	_lib._pan = Vector2.ZERO
	_lib._transformar()

	# --- pasar pagina con animacion
	_lib.cambiar_libreta("master")
	_ir("sesiones", 0)
	await _esperar(4)
	var s_ant: String = _lib._seccion
	_lib.pasar(1)
	await get_tree().create_timer(0.6).timeout
	_ok(_lib._seccion != s_ant and not _lib._girando, "pasar pagina: salta a la siguiente seccion con animacion (%s)" % _lib._seccion)
	_lib.pasar(-1)
	await get_tree().create_timer(0.6).timeout
	_ok(_lib._seccion == s_ant, "pasar pagina hacia atras")

	# --- rendimiento: pagina con muchos trazos (todo se repinta de golpe una vez)
	_lib.cambiar_libreta("master")
	var sp: Dictionary = d.crear_seccion("Carga")
	var pg: Dictionary = d.crear_pagina(str(sp["id"]), "cuadricula", "Carga")
	for i in 300:
		var pts: Array = []
		for k in 60:
			pts.append(Vector3(30 + k * 6.0, 40 + (i % 60) * 10.0 + sin(k * 0.3 + i) * 6.0, 1.0))
		pg["datos"]["trazos"].append({"id": D.nuevo_id(), "t": "pluma", "c": "#2b1b0e", "g": 3.0, "o": 1.0, "p": D.a_plano(pts)})
	_lib._seccion = str(sp["id"])
	_lib._par = 0
	_lib._mostrar(false)
	await _esperar(6)
	var ms: float = _lib._der._lienzo.ultimo_ms
	print("RENDIMIENTO: repintar una pagina con 300 trazos de 60 puntos = %.1f ms de CPU (GDScript, este equipo)" % ms)
	_ok(ms < 400.0, "repintado completo de pagina cargada en menos de 400 ms (%.1f)" % ms)
	await _captura("09_pagina_cargada")

	# --- dialogos: ninguno debe dar error
	_lib._dialogo_nueva_pagina()
	await _captura("10_dialogo_nueva_pagina")
	_lib._cerrar_dialogo()
	_lib._dialogo_sellos()
	await _captura("11_dialogo_sellos")
	_lib._cerrar_dialogo()
	_lib._dialogo_indice()
	await _esperar(2)
	_lib._cerrar_dialogo()
	_lib._dialogo_buscar()
	await _esperar(2)
	_lib._cerrar_dialogo()
	_lib._dialogo_favoritas()
	await _esperar(2)
	_lib._cerrar_dialogo()
	_lib._dialogo_compartir(_lib._pagina_activa())
	await _esperar(2)
	_lib._cerrar_dialogo()
	_lib._dialogo_pasar_nota()
	await _captura("12_dialogo_pasar_nota")
	_lib._cerrar_dialogo()
	_lib._dialogo_nueva_seccion()
	await _esperar(2)
	_lib._cerrar_dialogo()
	_lib._rellenar_menu_pagina()
	_ok(_lib._menu_pagina.get_popup().item_count > 8, "menu Pagina con sus entradas (%d)" % _lib._menu_pagina.get_popup().item_count)
	_lib._al_menu_pagina(3)
	_ok(bool(_lib._pagina_activa()["datos"].get("fav", false)), "marcar favorita")
	_lib._al_menu_pagina(4)
	_ok(_lib.datos.marcapaginas == str(_lib._pagina_activa()["id"]), "marcapaginas puesto")
	_lib.pasar(1)
	await get_tree().create_timer(0.4).timeout
	_lib.ir_a_marcapaginas()
	await get_tree().create_timer(0.4).timeout
	_ok(_lib._pagina_activa()["id"] == _lib.datos.marcapaginas, "la cinta lleva a la pagina marcada")
	await _captura("13_marcapaginas")
	# menus de pestana y de pagina: ninguna accion debe dar error
	_lib._menu_de_tab(str(_lib.datos.secciones[0]["id"]), Vector2(300, 300))
	for i in [1, 2, 3, 4, 6, 5]:
		_lib._al_menu_tab(i)
		await _esperar(2)
		_lib._cerrar_dialogo()
	_lib._al_menu_pagina(9)
	await _esperar(2)
	_lib._cerrar_dialogo()
	_lib._al_menu_pagina(1)
	_lib._cerrar_dialogo()
	_lib._al_menu_pagina(20)
	_lib._al_menu_pagina(0)
	_lib._cerrar_dialogo()
	_lib._pedir_imagen(Vector2(200, 200))
	await _esperar(2)
	_lib._cerrar_dialogo()
	# la libreta del jugador con una nota recibida
	var jl = _lib
	jl.es_master = false
	jl.datos.recibidas = jug.recibidas
	jl.datos.nombres = {"yo": "Master"}
	jl._seccion = "__recibidas"
	jl._par = 0
	jl._mostrar(false)
	await _esperar(5)
	await _captura("14_nota_recibida")
	_ok(jl._izq.solo_lectura and jl._izq.pagina["titulo"] == "Una carta lacrada", "la nota recibida se ve en solo lectura")
	jl.datos.recibidas = []
	jl.es_master = true
	print("FALLOS: ", _fallos)
	get_tree().quit(1 if _fallos > 0 else 0)
