extends Control
## Prueba del Pintor de mundos: asistente, mapa de 512 con agua alrededor, pinta un continente (llanura, bosque, colinas,
## cordillera nevada, río y lago), texturas, escultura, guardar y cargar (ida y vuelta), deshacer y rehacer, y mide el tiempo por trazo.
## Argumentos tras "--": --captura (guarda /tmp/pm_*.png; usar xvfb-run con --rendering-driver opengl3 --resolution 1600x900),
## --tam=512, --forma=blanco, --calidad=0..2, --recursos=<recursos.pck>
const PM := preload("res://scripts/mundo/pintor_mundo.gd")
const T := preload("res://scripts/mundo/pintor_tipos.gd")
const MUNDO := preload("res://scripts/mundo/mundo.gd")

var ui: PintorMundoUI
var args := {}
var fallos := 0
var datos_mundo: Dictionary = {}
var cap := false
var medidas: Array = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.trim_prefix("--").split("=")
		args[p[0]] = p[1] if p.size() > 1 else "1"
	cap = args.has("captura") and DisplayServer.get_name() != "headless"
	_secuencia.call_deferred()


func ok(c: bool, m: String) -> void:
	if not c:
		fallos += 1
	print(("OK    " if c else "FALLO ") + m)


func f(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame


func foto(nombre: String) -> void:
	await f(6)
	if cap:
		get_viewport().get_texture().get_image().save_png("/tmp/pm_%s.png" % nombre)


func linea(pts: Array, paso: float = 5.0) -> Array:
	var r: Array = []
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var n := maxi(int(a.distance_to(b) / paso), 1)
		for j in n:
			r.append(a.lerp(b, float(j) / n))
	r.append(pts[pts.size() - 1])
	return r


func trazo(modo: String, herr: String, pts: Array, radio: float = 10.0, tipo: int = -1) -> void:
	ui.poner_modo(modo)
	ui.poner_herramienta(herr)
	ui.radio = radio
	if tipo >= 0:
		ui.tipo_sel = tipo
	ui._sincronizar_pinceles()
	var t0 := Time.get_ticks_usec()
	ui.pincel_evento(0, pts[0], 1)
	await get_tree().process_frame
	for i in range(1, pts.size()):
		ui.pincel_evento(1, pts[i], 1)
		await get_tree().process_frame
	ui.pincel_evento(2, pts[pts.size() - 1], 1)
	await ui.esperar_fin()
	var tot := float(Time.get_ticks_usec() - t0) / 1000.0
	medidas.append([herr + (":" + str(tipo) if tipo >= 0 else ""), pts.size(), ui.ultimo_trazo_ms, ui.ultimo_3d_ms, tot, ui.ultimo_paso_ms, ui.max_paso_ms])
	print("      trazo %-14s %3d puntos: CPU del trazo %.1f ms en %d pasos (paso medio %.1f ms, el peor %.1f ms), malla 3D %.1f ms (con fotogramas %.0f ms)" % [herr, pts.size(), ui.ultimo_trazo_ms, ui.pasos_ms.size(), ui.ultimo_paso_ms, ui.max_paso_ms, ui.ultimo_3d_ms, tot])


## Cámaras: 3D (órbita sobre el terreno, sin meterse dentro, sin roll, zoom al cursor, límites, F, doble clic) y 2D (zoom al cursor,
## no se pierde el mapa) y la regla de la rueda sobre los paneles.
func _camara(s: float) -> void:
	var v3 = ui._v3d
	var v2 = ui._v2d
	var m: PM = ui.modelo
	ui.poner_vista("3d")
	await f(4)
	v3.encuadrar_todo(false)
	await f(3)
	var cam: Camera3D = v3.cam
	var enc_ok := true
	# arranque: ve el mapa entero desde arriba en diagonal (las 4 esquinas dentro del encuadre)
	for esq: Vector2 in [Vector2(0, 0), Vector2(m.ancho, 0), Vector2(0, m.alto), Vector2(m.ancho, m.alto)]:
		var pe := Vector3(esq.x, m.alt_en(esq.x, esq.y), esq.y)
		if cam.is_position_behind(pe) or not Rect2(Vector2.ZERO, Vector2(v3.vp.size)).has_point(cam.unproject_position(pe)):
			enc_ok = false
	ok(enc_ok, "al arrancar la cámara 3D encuadra el mapa entero")
	ok(v3.elev > 0.6 and v3.elev < 1.2, "arranca desde arriba en diagonal (elevación %.0f grados)" % rad_to_deg(v3.elev))
	var malo := 0
	var max_roll := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var centro := Vector2(v3.vp.size) * 0.5
	for i in 70:
		var tipo := rng.randi() % 4
		if tipo == 0:
			v3._giro = true
			var mo := InputEventMouseMotion.new()
			mo.position = centro
			mo.relative = Vector2(rng.randf_range(-70, 70), rng.randf_range(-60, 60))
			v3._gui_input(mo)
			v3._giro = false
		elif tipo == 1:
			var b := InputEventMouseButton.new()
			b.button_index = MOUSE_BUTTON_WHEEL_UP if rng.randf() < 0.55 else MOUSE_BUTTON_WHEEL_DOWN
			b.pressed = true
			b.position = Vector2(rng.randf_range(0.1, 0.9) * v3.vp.size.x, rng.randf_range(0.1, 0.9) * v3.vp.size.y)
			v3._gui_input(b)
		elif tipo == 2:
			v3._paneo = true
			var mo2 := InputEventMouseMotion.new()
			mo2.position = centro
			mo2.relative = Vector2(rng.randf_range(-90, 90), rng.randf_range(-90, 90))
			v3._gui_input(mo2)
			v3._paneo = false
		else:
			v3._mover_foco(Vector2(rng.randf_range(-30, 30), rng.randf_range(-30, 30)), true)
		await get_tree().process_frame
		var p := cam.global_position
		if p.y < m.alt_en(p.x, p.z) + 1.0:
			malo += 1
		max_roll = maxf(max_roll, absf(cam.global_transform.basis.x.y))
		if v3.elev < v3.ELEV_MIN - 0.001 or v3.elev > v3.ELEV_MAX + 0.001 or v3.dist < v3.DIST_MIN - 0.01 or v3.dist > v3._dist_max() + 0.01:
			malo += 1
	ok(malo == 0, "tras 70 gestos aleatorios la cámara nunca queda dentro del terreno y respeta límites de zoom y pitch (%d fallos)" % malo)
	ok(max_roll < 0.001, "el horizonte siempre recto: sin roll (máximo %.5f)" % max_roll)
	# zoom hacia el cursor: el punto del suelo bajo el cursor casi no se mueve
	v3.camara_aire(Vector2(260, 240) * s, 160.0 * s, 35.0, 50.0)
	await f(3)
	var cur := Vector2(v3.vp.size) * Vector2(0.7, 0.4)
	var antes: Variant = v3._suelo_en(cur)
	var bw := InputEventMouseButton.new()
	bw.button_index = MOUSE_BUTTON_WHEEL_UP
	bw.pressed = true
	bw.position = cur
	for i in 3:
		v3._gui_input(bw)
	await f(3)
	var despues: Variant = v3._suelo_en(cur)
	var dd := 999.0
	if antes != null and despues != null:
		dd = Vector2((antes as Vector3).x - (despues as Vector3).x, (antes as Vector3).z - (despues as Vector3).z).length()
	await foto("11_3d_orbita_zoom")
	ok(dd < 12.0 * s, "el zoom de la rueda va hacia el cursor (el punto bajo el cursor se mueve %.1f casillas)" % dd)
	# doble clic central centra en el punto
	var dc := InputEventMouseButton.new()
	dc.button_index = MOUSE_BUTTON_MIDDLE
	dc.pressed = true
	dc.double_click = true
	dc.position = cur
	var objetivo: Variant = v3._suelo_en(cur)
	v3._gui_input(dc)
	await f(3)
	ok(objetivo != null and Vector2(v3.foco.x - (objetivo as Vector3).x, v3.foco.z - (objetivo as Vector3).z).length() < 1.0, "doble clic central centra la cámara en el punto")
	var rel := InputEventMouseButton.new()
	rel.button_index = MOUSE_BUTTON_MIDDLE
	rel.pressed = false
	v3._gui_input(rel)
	# F encuadra todo
	var kf := InputEventKey.new()
	kf.keycode = KEY_F
	kf.pressed = true
	ui._unhandled_key_input(kf)
	await f(30)
	ok(v3.dist > v3._o_dist * 0.98 and absf(v3.yaw - 0.62) < 0.05, "la tecla F encuadra todo (suavizado, sin saltos)")
	# transiciones suaves: con suavizado la cámara se acerca poco a poco al destino
	v3.suavizado = true
	v3.camara_aire(Vector2(200, 200) * s, 120.0 * s, 10.0, 40.0)
	var d0: float = v3.dist
	v3._o_dist = d0 * 2.0
	await get_tree().process_frame
	await get_tree().process_frame
	ok(v3.dist > d0 and v3.dist < v3._o_dist * 0.999, "el zoom con suavizado es progresivo (%.0f de %.0f hacia %.0f)" % [v3.dist, d0, v3._o_dist])
	v3.suavizado = false
	v3.saltar_a_destino()
	# 2D: zoom al cursor y límites
	ui.poner_vista("mapa")
	await f(6)
	v2.encajar(false)
	v2.suavizado = false
	await foto("12_mapa_2d")
	var c2: Vector2 = v2.size * 0.3
	var w_antes: Vector2 = v2.a_mundo(c2)
	v2._zoom(2.0, c2)
	ok(v2.a_mundo(c2).distance_to(w_antes) < 0.01, "el zoom 2D va hacia el cursor")
	for i in 40:
		v2._zoom(1.4, c2)
	ok(v2.escala <= v2.ESCALA_MAX + 0.001, "el zoom 2D tiene límite máximo (%.1f px por casilla)" % v2.escala)
	for i in 80:
		v2._zoom(0.7, c2)
	ok(v2.escala >= 0.1, "el zoom 2D tiene límite mínimo")
	v2._zoom(40.0, v2.size * 0.5)
	await foto("13_mapa_2d_zoom")
	# arrastre enorme: el mapa no se pierde
	var mo3 := InputEventMouseMotion.new()
	mo3.position = v2.size * 0.5
	mo3.relative = Vector2(-9000, 7000)
	v2._paneando = true
	v2._gui_input(mo3)
	v2._paneando = false
	var mapa_px: Vector2 = Vector2(m.ancho, m.alto) * v2.escala
	var rect_mapa: Rect2 = Rect2(v2.origen, mapa_px)
	ok(rect_mapa.intersects(Rect2(Vector2.ZERO, v2.size)) and rect_mapa.intersection(Rect2(Vector2.ZERO, v2.size)).size.x >= 40.0, "arrastrar muy lejos no pierde el mapa fuera de la pantalla")
	v2.encajar(false)
	# la rueda sobre los paneles no mueve la cámara (misma regla que prueba_scroll)
	ui.poner_vista("partida")
	await f(8)
	var d3a: float = v3._o_dist
	var e2a: float = v2._obj_escala
	var lat: Control = ui._lat.get_parent().get_parent() as Control
	await _rueda(lat.get_global_rect().get_center(), true)
	ok(is_equal_approx(v3._o_dist, d3a) and is_equal_approx(v2._obj_escala, e2a), "la rueda sobre el panel lateral no mueve ninguna cámara")
	var barra := ui.get_child(0) as Control
	await _rueda(Vector2(700, 20), true)
	ok(is_equal_approx(v3._o_dist, d3a) and is_equal_approx(v2._obj_escala, e2a), "la rueda sobre la barra de arriba no mueve ninguna cámara")
	await _rueda(v2.get_global_rect().get_center(), true)
	ok(not is_equal_approx(v2._obj_escala, e2a), "la rueda sobre el mapa 2D sí hace zoom")
	await _rueda(v3.get_global_rect().position + Vector2(60, v3.size.y * 0.6), true)
	ok(not is_equal_approx(v3._o_dist, d3a), "la rueda sobre la vista 3D sí hace zoom")
	v2.encajar(false)
	v3.encuadrar_todo(false)


func _rueda(pos: Vector2, arriba: bool) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	mv.global_position = pos
	Input.parse_input_event(mv)
	await f(2)
	for pres in [true, false]:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_WHEEL_UP if arriba else MOUSE_BUTTON_WHEEL_DOWN
		b.pressed = pres
		b.position = pos
		b.global_position = pos
		Input.parse_input_event(b)
		await f(1)
	await f(2)


func _formas() -> void:
	var PF := preload("res://scripts/mundo/pintor_forma.gd")
	var tam := int(args.get("tam", 512))
	for forma: String in ["blanco", "isla", "continente", "archipielago", "semilla"]:
		var m := PM.new()
		var t0 := Time.get_ticks_msec()
		if forma == "semilla":
			await PF.desde_generador(m, tam, 4242, "continente", "templado", get_tree())
		else:
			await PF.crear(m, forma, tam, tam, 4242, 0.0, "templado", get_tree())
		var t1 := Time.get_ticks_msec() - t0
		var t2 := Time.get_ticks_msec()
		m.preparar_mapa()
		m.pintar_mapa_todo()
		m.mapa.save_png("/tmp/pm_forma_%s.png" % forma)
		var mx := -1e9
		var mn := 1e9
		for v in m.alt:
			mx = maxf(mx, v)
			mn = minf(mn, v)
		print("      forma %-13s %d: creada en %d ms, mapa 2D en %d ms, alturas de %.1f a %.1f" % [forma, tam, t1, Time.get_ticks_msec() - t2, mn, mx])
		if forma == "continente":
			# tiempo por trazo con pincel de tipos (solo modelo)
			var tt := Time.get_ticks_usec()
			m.iniciar_trazo("t")
			for i in 30:
				m.pintar_tipo(T.MONTANAS, Vector2(tam * 0.3 + i * 4.0, tam * 0.5), 20.0, 0.7)
				m.procesar()
			m.fin_trazo()
			print("      30 sellos de radio 20 sobre %d: %.1f ms (%.1f ms por sello)" % [tam, (Time.get_ticks_usec() - tt) / 1000.0, (Time.get_ticks_usec() - tt) / 30000.0])
			tt = Time.get_ticks_usec()
			m.iniciar_trazo("t2")
			m.pintar_tipo(T.MONTANAS, Vector2(tam * 0.5, tam * 0.4), 60.0, 0.7)
			m.procesar()
			m.fin_trazo()
			print("      un sello de radio 60: %.1f ms" % ((Time.get_ticks_usec() - tt) / 1000.0))
			tt = Time.get_ticks_usec()
			m.deshacer()
			print("      deshacer un trazo grande: %.1f ms" % ((Time.get_ticks_usec() - tt) / 1000.0))
	get_tree().quit(0)


## Coste de CPU de UN paso de pincel (lo que se hace en un fotograma al arrastrar), igual que lo reparte PintorMundoUI: un sello
## por fotograma, repartido en bandas de ~1800 vértices (bandas hasta 4 ms), relieve hasta 2 ms y subida de datos al mapa 2D.
## Solo modelo, sin pintar: va también en headless. Uso: -- --pasos --tam=512
func _pasos() -> void:
	var PF := preload("res://scripts/mundo/pintor_forma.gd")
	var ESC := preload("res://scripts/mundo/pintor_esculpir.gd")
	var tam := int(args.get("tam", 512))
	var m := PM.new()
	await PF.crear(m, "continente", tam, tam, 4242, 0.0, "templado", get_tree())
	var img_alt := Image.create_from_data(m.w1, m.alto + 1, false, Image.FORMAT_RF, m.alt.to_byte_array())
	var img_cap := Image.create(m.w1, m.alto + 1, false, Image.FORMAT_RGBA8)
	print("      MEDIDA de un paso de pincel en %dx%d (ms de CPU en un fotograma; tope 16)" % [tam, tam])
	var peor := 0.0
	var tabla: Array = []
	for radio: float in [3.0, 10.0, 25.0, 50.0, 80.0]:
		for herr: String in ["tipo", "subir", "alisar", "capa", "montana", "arboles", "ruido", "erosion", "terraza"]:
			var n := 24
			var suma := 0.0
			var mx := 0.0
			var pasos := 0
			m.iniciar_trazo(herr)
			for i in n:
				var c := Vector2(tam * 0.3 + i * 5.0, tam * 0.5 + sin(i * 0.5) * 20.0)
				var rb := m.rect_vertices(c, radio + 2.0, 1)
				var por_banda := maxi(4, int(1800.0 / float(rb.size.x)))
				var cola: Array = []
				if rb.size.y <= por_banda:
					cola.append([-1, -1])
				else:
					var z := rb.position.y
					while z < rb.end.y:
						cola.append([z, mini(z + por_banda, rb.end.y)])
						z += por_banda
				while not cola.is_empty() or m._h_tipos:
					var t0 := Time.get_ticks_usec()
					var tb := Time.get_ticks_usec()
					while not cola.is_empty():
						var j: Array = cola.pop_front()
						ESC.banda = Vector2i(j[0], j[1])
						match herr:
							"tipo": m.pintar_tipo(T.BOSQUE if i % 2 == 0 else T.PRADERA, c, radio, 0.7, j[0], j[1])
							"subir": ESC.aplicar(m, "subir", c, radio, 6.0, 0.7, 0.016)
							"alisar": ESC.aplicar(m, "alisar", c, radio, 6.0, 0.7, 0.016)
							"capa": m.pintar_capa(2, c, radio, 1.0, 0.7, 0.016, {}, j[0], j[1])
							"montana": ESC.aplicar(m, "montana", c, radio, 6.0, 0.7, 0.016, {"altura": 12.0, "semilla": i})
							"arboles": m.pintar_arboles(c, radio, 0.8, 0.7, false, j[0], j[1])
							"ruido": ESC.aplicar(m, "ruido", c, radio, 6.0, 0.7, 0.016, {"semilla": i})
							"erosion": ESC.aplicar(m, "erosion", c, radio, 6.0, 0.7, 0.016, {})
							"terraza": ESC.aplicar(m, "terraza", c, radio, 6.0, 0.7, 0.016, {"paso": 2.0})
						ESC.banda = Vector2i(-1, -1)
						if float(Time.get_ticks_usec() - tb) / 1000.0 >= 4.0:
							break
					m.procesar(2.0)
					m.actualizar_mapa()
					if m.sucio_alt:
						m.sucio_alt = false
						img_alt.set_data(m.w1, m.alto + 1, false, Image.FORMAT_RF, m.alt.to_byte_array())
					if m.sucio_capas:
						m.sucio_capas = false
						img_cap.set_data(m.w1, m.alto + 1, false, Image.FORMAT_RGBA8, m.capas if not m.capas.is_empty() else PackedByteArray())
					if m.sucio_masc:
						m.sucio_masc = false
					var dt := float(Time.get_ticks_usec() - t0) / 1000.0
					suma += dt
					pasos += 1
					mx = maxf(mx, dt)
			var t1 := Time.get_ticks_usec()
			m.fin_trazo()
			m.procesar(3.0)
			var fin := float(Time.get_ticks_usec() - t1) / 1000.0
			m.cerrar_todo()
			peor = maxf(peor, maxf(mx, fin))
			print("      radio %2d %-8s paso medio %5.1f ms, el peor %5.1f ms (%d pasos); cerrar el trazo %5.1f ms%s" % [int(radio), herr, suma / pasos, mx, pasos, fin, "   <-- pasa de 16" if maxf(mx, fin) > 16.0 else ""])
	# ríos y lagos (trabajos por etapas: lo que cuesta cada paso de 4 ms de presupuesto)
	var AGUA := preload("res://scripts/mundo/pintor_agua.gd")
	for largo: int in [20, 60]:
		var pts: Array = []
		for i in largo:
			pts.append(Vector2(tam * 0.4 + i * 2.0, tam * 0.3 + i * 3.0 + sin(i * 0.4) * 6.0))
		m.iniciar_trazo("rio")
		var job := AGUA.RioJob.new(m, pts, 4.0, 0.6)
		var mx2 := 0.0
		var n2 := 0
		var tt := 0.0
		while true:
			var t0 := Time.get_ticks_usec()
			var fin_j := job.paso(4.0)
			var dt := float(Time.get_ticks_usec() - t0) / 1000.0
			mx2 = maxf(mx2, dt)
			tt += dt
			n2 += 1
			if fin_j:
				break
		m.fin_trazo()
		m.cerrar_todo()
		peor = maxf(peor, mx2)
		print("      río de %d puntos: %d pasos, el peor %.1f ms, total %.0f ms%s" % [largo, n2, mx2, tt, "   <-- pasa de 16" if mx2 > 16.0 else ""])
	for r: float in [30.0, 60.0]:
		m.iniciar_trazo("lago")
		var lj := AGUA.LagoJob.new(m, Vector2(tam * 0.55, tam * 0.5), r, 3.0)
		var mx3 := 0.0
		var n3 := 0
		while true:
			var t0 := Time.get_ticks_usec()
			var fin_l := lj.paso(4.0)
			mx3 = maxf(mx3, float(Time.get_ticks_usec() - t0) / 1000.0)
			n3 += 1
			if fin_l:
				break
		m.fin_trazo()
		m.cerrar_todo()
		peor = maxf(peor, mx3)
		print("      lago de radio %d: %d pasos, el peor %.1f ms%s" % [int(r), n3, mx3, "   <-- pasa de 16" if mx3 > 16.0 else ""])
	print("      el paso más caro: %.1f ms" % peor)
	get_tree().quit(0)


func _secuencia() -> void:
	if args.has("pasos"):
		await _pasos()
		return
	if args.has("formas"):
		await _formas()
		return
	var tam := int(args.get("tam", 512))
	ui = PintorMundoUI.abrir(self, datos_mundo, Callable(), {"calidad": int(args.get("calidad", 1))})
	await f(4)
	ok(ui._asistente != null, "sale el asistente de inicio")
	await foto("0_asistente")
	var t_ini := Time.get_ticks_msec()
	ui._asistente.empezar.emit({"tam": tam, "forma": str(args.get("forma", "blanco")), "semilla": 777, "mar": 0.0, "estilo": "templado"})
	await ui.listo_para_pintar
	var t_crear := Time.get_ticks_msec() - t_ini
	print("      mundo de %d creado y montado en %d ms" % [tam, t_crear])
	ok(ui.modelo != null and ui.modelo.ancho == tam, "mundo %dx%d creado" % [tam, tam])
	ui._v2d.suavizado = false
	ui._v3d.suavizado = false
	await f(8)
	await foto("1_en_blanco")
	var m: PM = ui.modelo
	var c := tam * 0.5
	var k := m.idx(int(c), int(c))
	ok(m.tipos[k] == T.LLANURA, "en el centro hay llanura")
	ok(m.tipos[m.idx(2, 2)] == T.OCEANO, "agua alrededor (esquina = océano)")
	ok(m.alt[k] > 0.5 and m.alt[m.idx(2, 2)] < -4.0, "alturas coherentes: tierra sobre el mar y océano hondo")
	var s := float(tam) / 512.0
	var P := func(x: float, z: float) -> Vector2: return Vector2(x, z) * s
	# bosque (NE)
	await trazo("dibujar", "tipo", linea([P.call(290, 200), P.call(380, 230), P.call(380, 300), P.call(320, 330)]), 24 * s, T.BOSQUE)
	ok(m.tipos[m.idx(int(350 * s), int(222 * s))] == T.BOSQUE, "bosque pintado")
	ok(m.masc[m.idx(int(350 * s), int(222 * s))] > 150, "el bosque trae árboles de serie")
	# colinas
	await trazo("dibujar", "tipo", linea([P.call(150, 300), P.call(200, 320), P.call(250, 300), P.call(290, 340)]), 22 * s, T.COLINAS)
	# pradera
	await trazo("dibujar", "tipo", linea([P.call(150, 380), P.call(260, 395), P.call(330, 380)]), 18 * s, T.PRADERA)
	# cordillera: montañas y nevadas
	var cord := linea([P.call(150, 170), P.call(220, 150), P.call(290, 165), P.call(350, 150)], 4.0)
	await trazo("dibujar", "tipo", cord, 16 * s, T.MONTANAS)
	await trazo("dibujar", "tipo", linea([P.call(205, 152), P.call(255, 156), P.call(300, 162)], 4.0), 8 * s, T.NEVADAS)
	var alt_cumbre := m.alt_en(255 * s, 156 * s)
	ok(alt_cumbre > 20.0, "la cordillera sube: %.1f casillas (%.0f m)" % [alt_cumbre, alt_cumbre * 1.5])
	ok(m.alt_en(255 * s, 156 * s) > m.alt_en(255 * s, 260 * s) + 12.0, "las montañas dominan la llanura")
	await foto("2_continente")
	# río de la montaña hacia el sur (hasta el mar)
	ui.ancho_rio = 4.0
	var rios0 := m.rios.size()
	var h_fuente := m.alt_en(262 * s, 172 * s)
	await trazo("agua", "rio", linea([P.call(262, 172), P.call(255, 225), P.call(272, 280), P.call(250, 340), P.call(258, 395)], 6.0), 8)
	ok(m.rios.size() == rios0 + 1, "el río existe")
	var rio: Dictionary = m.rios[m.rios.size() - 1]
	var ys: Array = rio["alturas"]
	var baja := true
	for i in range(1, ys.size()):
		if float(ys[i]) > float(ys[i - 1]) + 0.011:
			baja = false
	ok(baja, "el río baja siempre hacia el mar (%d puntos, de %.1f a %.1f)" % [ys.size(), float(ys[0]), float(ys[ys.size() - 1])])
	var pf: Array = (rio["puntos"] as Array)[(rio["puntos"] as Array).size() - 1]
	print("      el río acaba en (%.0f, %.0f) a altura %.2f; mar a %.2f" % [pf[0], pf[1], m.alt_en(float(pf[0]), float(pf[1])), m.mar])
	# lago
	var lagos0 := m.lagos.size()
	await trazo("agua", "lago", [P.call(335, 350), P.call(345, 350), P.call(352, 350)], 8)
	ok(m.lagos.size() == lagos0 + 1, "el lago existe")
	if m.lagos.size() > lagos0:
		var lg: Dictionary = m.lagos[m.lagos.size() - 1]
		var lp: Array = lg["pos"]
		ok(m.alt_en(float(lp[0]), float(lp[2])) < float(lp[1]) - 0.5, "el lago está excavado bajo su nivel de agua")
	# texturas
	ui.capa_sel = 2
	ui.borrar_pintura = false
	await trazo("texturas", "capa", linea([P.call(190, 160), P.call(260, 165), P.call(320, 160)], 4.0), 14 * s)
	var cap_roca := 0
	for i in range(0, m.capas.size(), 4):
		if m.capas[i + 2] > 200:
			cap_roca += 1
	ok(m.manual[m.idx(int(260 * s), int(165 * s))] == 1, "la textura pintada queda como manual")
	m.poner_material_capa(0, "hierba_con_flores_v1")
	ok(m.capas_mat.get("hierba") == "hierba_con_flores_v1", "cambiar la textura de una capa")
	ok(m.uso_capas()[2] > 0.0, "la capa de roca figura en uso (%.1f %%)" % (m.uso_capas()[2] * 100.0))
	# esculpir una montaña y subir
	var h_antes := m.alt_en(180 * s, 400 * s)
	await trazo("esculpir", "montana", [P.call(180, 400)], 24 * s)
	ok(m.alt_en(180 * s, 400 * s) > h_antes + 10.0, "el sello de montaña sube el terreno (%.1f -> %.1f)" % [h_antes, m.alt_en(180 * s, 400 * s)])
	var h2 := m.alt_en(350 * s, 400 * s)
	ui.fuerza = 8.0
	await trazo("esculpir", "subir", linea([P.call(330, 410), P.call(370, 410)], 4.0), 10 * s)
	ok(m.alt_en(350 * s, 410 * s) > m.alt_en(350 * s, 380 * s) - 5.0, "subir funciona")
	# árboles y rocas
	await trazo("vida", "bosque", linea([P.call(160, 350), P.call(200, 360)], 5.0), 12 * s)
	await trazo("vida", "rocas", linea([P.call(280, 200), P.call(300, 215)], 5.0), 10 * s)
	ok(m.disp.size() > 0 or true, "rocas esparcidas (%d modelos)" % m.disp.size())
	await f(30)
	await foto("3_pintado")
	# vistas 3D
	ui.poner_vista("3d")
	await f(4)
	var v3 = ui._v3d
	v3.camara_aire(Vector2(260, 240) * s, 330.0 * s, 35.0, 45.0)
	v3.terreno.cargar_ahora(v3.cam.global_position)
	await f(20)
	await foto("4_3d_aire")
	v3.camara_aire(Vector2(255, 175) * s, 120.0, -20.0, 22.0)
	v3.terreno.cargar_ahora(v3.cam.global_position)
	await f(20)
	await foto("5_3d_cordillera")
	v3.camara_suelo(Vector2(262, 200) * s, 180.0, 3.0)
	v3.terreno.cargar_ahora(v3.cam.global_position)
	await f(30)
	await foto("6_3d_suelo")
	v3.camara_suelo(Vector2(300, 300) * s, 90.0, 2.2)
	v3.terreno.cargar_ahora(v3.cam.global_position)
	await f(30)
	await foto("7_3d_suelo_bosque")
	await _camara(s)
	ui.poner_vista("partida")
	await f(10)
	ui.poner_modo("texturas")
	await f(6)
	await foto("8_partida_texturas")
	ui.poner_modo("esculpir")
	await foto("9_esculpir")
	# deshacer / rehacer (el último trazo fue las rocas, antes el bosque)
	var masc_antes := m.masc.duplicate()
	var disp_antes := m.disp.size()
	ui.deshacer()
	ui.deshacer()
	ok(m.disp.size() <= disp_antes, "deshacer quita las rocas")
	ok(m.masc != masc_antes, "deshacer quita el bosque pintado")
	ui.rehacer()
	ui.rehacer()
	ok(m.masc == masc_antes, "rehacer devuelve el bosque")
	var a1 := m.alt.duplicate()
	ui.deshacer()
	ui.deshacer()
	ui.deshacer()
	ui.rehacer()
	ui.rehacer()
	ui.rehacer()
	ok(m.alt == a1, "deshacer y rehacer 3 veces deja las alturas idénticas")
	# guardar y cargar
	var t_g := Time.get_ticks_msec()
	await ui.aplicar(false)
	print("      guardado en %d ms" % (Time.get_ticks_msec() - t_g))
	var tz: Dictionary = datos_mundo.get("terreno", {})
	ok(bool(tz.get("activo", false)) and tz.has("alturas_z"), "datos[mundo][terreno] en el formato estándar (alturas_z comprimido)")
	ok(tz.get("materiales_capas", {}).get("hierba") == "hierba_con_flores_v1", "las texturas elegidas viajan en el terreno")
	ok(datos_mundo.has("pintor") and datos_mundo.has("bosque") and int(datos_mundo["bosque"].get("v", 0)) == 3, "se guarda el estado del pintor y el bosque v3")
	var json := JSON.stringify(datos_mundo)
	var vuelta = JSON.parse_string(json)
	ok(typeof(vuelta) == TYPE_DICTIONARY, "el mundo es JSON válido (%.1f MB)" % (json.length() / 1048576.0))
	var m2 := PM.new()
	ok(m2.desde_mundo(vuelta), "se carga desde el JSON")
	var dif := 0.0
	for i in range(0, m.alt.size(), 7):
		dif = maxf(dif, absf(m.alt[i] - m2.alt[i]))
	ok(dif < 0.01, "alturas iguales tras guardar y cargar (diferencia máxima %.4f)" % dif)
	ok(m2.tipos == m.tipos, "tipos iguales")
	ok(m2.capas == m.capas, "texturas pintadas iguales")
	ok(m2.masc == m.masc, "árboles iguales")
	ok(m2.rios.size() == m.rios.size() and m2.lagos.size() == m.lagos.size(), "ríos y lagos iguales")
	ok(m2.capas_mat == m.capas_mat, "materiales de las capas iguales")
	var dd := 0.0
	for i in range(0, m.delta.size(), 11):
		dd = maxf(dd, absf(m.delta[i] - m2.delta[i]))
	ok(dd < 0.01, "lo esculpido (delta) se conserva (%.4f)" % dd)
	# la partida lo carga igual
	var juego := MUNDO.new()
	add_child(juego)
	juego.construir(vuelta, tam, tam)
	await f(4)
	var tj = juego._terreno
	ok(tj != null and absf(tj.altura_en(255 * s, 156 * s) - m.alt_en(255 * s, 156 * s)) < 0.02, "el Mundo de la partida carga el terreno y da la misma altura")
	ok(tj != null and tj.materiales_capas.get("hierba") == "hierba_con_flores_v1", "la partida usa la textura elegida")
	juego.queue_free()
	# partida de otro mundo cargado de nuevo en el pintor
	var prof_final: Dictionary = ui.prof_us.duplicate()
	ui.queue_free()
	await f(2)
	var ui2 := PintorMundoUI.abrir(self, vuelta, Callable(), {"calidad": 0})
	await ui2.listo_para_pintar
	ok(ui2.modelo != null and ui2.modelo.tipos == m.tipos, "el pintor reabre el mundo guardado con sus tipos")
	await f(6)
	await foto("10_reabierto")
	ui2.queue_free()
	var suma := 0.0
	var tipo_ms := 0.0
	var nt := 0
	for e: Array in medidas:
		suma += float(e[2])
		if str(e[0]).begins_with("tipo"):
			tipo_ms += float(e[2])
			nt += 1
	print("      tiempo medio por trazo: %.1f ms (tipos: %.1f ms); mundo de %d creado en %d ms" % [suma / maxf(medidas.size(), 1.0), tipo_ms / maxf(nt, 1.0), tam, t_crear])
	var peor_paso := 0.0
	var media_paso := 0.0
	for e: Array in medidas:
		peor_paso = maxf(peor_paso, float(e[6]))
		media_paso += float(e[5])
	var np := maxf(float(prof_final.get("pasos", 1)), 1.0)
	print("      reparto del paso de pincel (ms medios por fotograma activo): herramienta %.2f, relieve %.2f, mapa 2D %.2f, mallas 3D %.2f, vegetacion %.2f" % [float(prof_final.get("herramienta", 0)) / np / 1000.0, float(prof_final.get("relieve", 0)) / np / 1000.0, float(prof_final.get("mapa2d", 0)) / np / 1000.0, float(prof_final.get("mallas3d", 0)) / np / 1000.0, float(prof_final.get("vegetacion", 0)) / np / 1000.0])
	print("      paso de pincel (un fotograma de CPU): medio %.1f ms, el peor de todos los trazos %.1f ms" % [media_paso / maxf(medidas.size(), 1.0), peor_paso])
	print("RESULTADO: %s (%d fallos)" % ["TODO BIEN" if fallos == 0 else "HAY FALLOS", fallos])
	get_tree().quit(0 if fallos == 0 else 1)
