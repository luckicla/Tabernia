extends Node3D
## Prueba de mundos enormes: genera un archipiélago de 1024 y otro de 2048 (en un hilo, con progreso), los construye
## con streaming, mueve la cámara en un recorrido automático y mide FPS, tirones (tiempo de fotograma) y memoria.
## Escribe /tmp/fps_<calidad>.txt. Con --captura guarda vistas aéreas y a ras de suelo en /tmp/mundo_<tam>_<calidad>_*.png
## Argumentos tras "--": --calidad=baja|media|alta (por defecto media), --tam=1024 (solo ese; por defecto 1024 y 2048),
## --segundos=20 (duración del recorrido), --captura, --semilla=N, --sin-recorrido (solo capturas)

const GEN := preload("res://scripts/mundo/generador.gd")

var args := {}
var calidad_txt := "media"
var calidad := 1
var segundos := 20.0
var captura := false
var semilla := 20261215
var cam: Camera3D
var sol: DirectionalLight3D
var env: Environment
var salida: Array[String] = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.trim_prefix("--").split("=")
		args[p[0]] = p[1] if p.size() > 1 else "1"
	calidad_txt = str(args.get("calidad", "media"))
	calidad = {"baja": 0, "media": 1, "alta": 2}.get(calidad_txt, 1)
	segundos = float(args.get("segundos", 20))
	captura = args.has("captura")
	semilla = int(args.get("semilla", 20261215))
	if captura:
		RenderingServer.set_debug_generate_wireframes(true)
	var aj := get_node_or_null("/root/Ajustes")
	if aj != null:
		aj.datos = {"graficos": {"calidad": calidad_txt, "vsync": false, "limite_fps": 0}}
		aj.call("aplicar")
	_escena()
	var tams: Array = [int(args["tam"])] if args.has("tam") else [1024, 2048]
	salida.append("calidad=%s  (software: %s)  nucleos=%d" % [calidad_txt, DisplayServer.get_name(), OS.get_processor_count()])
	for t in tams:
		await _mundo(t)
	var f := FileAccess.open("/tmp/fps_%s.txt" % calidad_txt, FileAccess.WRITE)
	f.store_string("\n".join(salida) + "\n")
	f.close()
	print("\n".join(salida))
	get_tree().quit()


func _escena() -> void:
	sol = DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-42, -35, 0)
	sol.light_energy = 1.25
	sol.light_color = Color(1.0, 0.95, 0.85)
	sol.shadow_enabled = calidad >= 2
	sol.directional_shadow_max_distance = 140.0
	add_child(sol)
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var cielo := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.32, 0.5, 0.8)
	mat.sky_horizon_color = Color(0.72, 0.8, 0.9)
	mat.ground_horizon_color = Color(0.72, 0.8, 0.9)
	mat.ground_bottom_color = Color(0.72, 0.8, 0.9)
	cielo.sky_material = mat
	env.sky = cielo
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.fog_light_color = Color(0.72, 0.8, 0.9)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.far = 4000.0
	add_child(cam)
	cam.position = Vector3(10, 400, 10)


func _frame() -> void:
	await get_tree().process_frame


func _mundo(tam: int) -> void:
	var etiqueta := "mundo=%d" % tam
	# 1) generación en hilo: se mide el peor fotograma mientras genera (no debe congelarse)
	var g := GEN.new()
	var ultimo := {"txt": "", "fr": 0.0}
	g.progreso.connect(func(fr: float, txt: String) -> void:
		ultimo["fr"] = fr
		if txt != ultimo["txt"]:
			ultimo["txt"] = txt
			print("  [%d] %3d%% %s" % [tam, int(fr * 100.0), txt]))
	var res_box := {"res": null}
	g.terminado.connect(func(r: Dictionary) -> void: res_box["res"] = r)
	var t0 := Time.get_ticks_msec()
	g.generar_async(semilla, {"ancho": tam, "tipo": "archipielago", "bosque": 0.6, "aldeas": 0.5, "aventuras": 0.5, "rios": 0.6, "erosion": 0.6})
	var frames_gen := 0
	var max_gen := 0.0
	var t_prev := Time.get_ticks_usec()
	while res_box["res"] == null:
		await _frame()
		var ahora := Time.get_ticks_usec()
		max_gen = maxf(max_gen, (ahora - t_prev) / 1000.0)
		t_prev = ahora
		frames_gen += 1
	var gen_ms := Time.get_ticks_msec() - t0
	var res: Dictionary = res_box["res"]
	print("  generado en ", gen_ms, " ms; fotogramas durante la generación: ", frames_gen, ", el peor de ", snappedf(max_gen, 0.1), " ms; ", res["tiempos"])
	# 2) construcción
	var t1 := Time.get_ticks_msec()
	var mem0 := OS.get_static_memory_usage()
	var nodos: Dictionary = GEN.construir_todo(self, res, calidad)
	var terreno: Node3D = nodos["terreno"]
	var veg: Node3D = nodos["bosque"]
	terreno.aplicar_niebla(env)
	var build_ms := Time.get_ticks_msec() - t1
	print("  construido (hilo principal) en ", build_ms, " ms")
	while veg.has_method("disponible") and veg.disponible() and not veg.activo():
		await _frame()
	var centro := _punto_central(terreno, tam)
	# 3) carga inicial alrededor del punto de partida
	var t2 := Time.get_ticks_msec()
	_poner_camara(Vector3(centro.x, terreno.altura_en(centro.x, centro.y) + 30.0, centro.y + 60.0), centro)
	await _esperar_carga(terreno, veg, 240.0)
	var carga_ms := Time.get_ticks_msec() - t2
	print("  carga inicial ", carga_ms, " ms: ", terreno.stats(), " ", veg.stats() if veg.has_method("stats") else {})
	if captura:
		await _capturas(terreno, veg, res, tam, centro)
	# 4) recorrido automático
	var linea := "%s  gen_ms=%d gen_fotograma_max_ms=%.0f (%d fotogramas)  construir_ms=%d  carga_inicial_ms=%d" % [etiqueta, gen_ms, max_gen, frames_gen, build_ms, carga_ms]
	salida.append(linea)
	if not args.has("sin-recorrido"):
		salida.append(await _recorrido(terreno, veg, tam, centro))
	salida.append("  memoria_estatica_mb=%.0f (antes de construir %.0f)  datos_terreno_b64_mb=%.2f" % [
		OS.get_static_memory_usage() / 1048576.0, mem0 / 1048576.0, str(res["terreno"]["alturas_z"]).length() / 1048576.0])
	# 5) limpieza
	for n in nodos.values():
		(n as Node).queue_free()
	for _i in 5:
		await _frame()


## Un punto de tierra cerca del centro (la isla grande).
func _punto_central(terreno: Node3D, tam: int) -> Vector2:
	var c := Vector2(tam * 0.5, tam * 0.5)
	for r in range(0, int(tam * 0.3), 4):
		for a in 12:
			var p := c + Vector2(cos(a * TAU / 12.0), sin(a * TAU / 12.0)) * r
			if terreno.altura_en(p.x, p.y) > 4.0:
				return p
	return c


func _poner_camara(pos: Vector3, mira: Vector2) -> void:
	cam.global_position = pos
	cam.look_at(Vector3(mira.x, pos.y - 18.0, mira.y))


func _esperar_carga(terreno: Node3D, veg: Node3D, max_s: float) -> void:
	# primero de golpe (sin hilos), para no depender de lo lento que vaya el render por software
	terreno.cargar_ahora()
	if veg != null and veg.has_method("cargar_ahora"):
		veg.cargar_ahora()
	var t0 := Time.get_ticks_msec()
	var estable := 0
	while Time.get_ticks_msec() - t0 < int(max_s * 1000.0):
		await _frame()
		var ok: bool = terreno.listo() and (veg == null or not veg.has_method("esta_listo") or veg.esta_listo())
		estable = estable + 1 if ok else 0
		if estable >= 4:
			return
	print("  (aviso) la carga no terminó en ", max_s, " s: ", terreno.stats())


func _guardar(ruta: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ruta)
	print("  captura ", ruta)


func _capturas(terreno: Node3D, veg: Node3D, res: Dictionary, tam: int, centro: Vector2) -> void:
	var base := "/tmp/mundo_%d_%s" % [tam, calidad_txt]
	# aérea: sobre la isla grande, mirando hacia ella
	var y0: float = terreno.altura_en(centro.x, centro.y)
	cam.global_position = Vector3(centro.x + 40.0, y0 + 150.0, centro.y + 300.0)
	cam.look_at(Vector3(centro.x, y0, centro.y))
	await _esperar_carga(terreno, veg, 240.0)
	await _guardar(base + "_aire.png")
	# alta y lejana: se ve el borde de niebla y los continentes
	cam.global_position = Vector3(centro.x, y0 + 230.0, centro.y + 330.0)
	cam.look_at(Vector3(centro.x, y0 - 30.0, centro.y - 60.0))
	await _esperar_carga(terreno, veg, 240.0)
	await _guardar(base + "_lejos.png")
	# a ras de suelo: junto a un asentamiento si lo hay
	var objetivo := centro
	for p in res["lugares"]:
		if p["tipo"] == "town" or p["tipo"] == "city":
			var q := Vector2(p["pos"][0], p["pos"][1])
			if q.distance_to(centro) < tam * 0.3 and terreno.altura_en(q.x, q.y) > 2.0:
				objetivo = q
				break
	var yo: float = terreno.altura_en(objetivo.x, objetivo.y)
	var pos := Vector3(objetivo.x - 22.0, 0, objetivo.y + 26.0)
	pos.y = terreno.altura_en(pos.x, pos.z) + 2.2
	cam.global_position = pos
	cam.look_at(Vector3(objetivo.x + 20.0, yo + 5.0, objetivo.y - 30.0))
	await _esperar_carga(terreno, veg, 240.0)
	await _guardar(base + "_suelo.png")
	# malla en alambre: se ven los 4 LOD y que las uniones no dejan huecos
	var pm := Vector3(centro.x + 30.0, y0 + 60.0, centro.y + 100.0)
	cam.global_position = pm
	cam.look_at(Vector3(centro.x + 30.0, y0 - 5.0, centro.y - 60.0))
	await _esperar_carga(terreno, veg, 240.0)
	get_viewport().debug_draw = Viewport.DEBUG_DRAW_WIREFRAME
	await _frame()
	await _guardar(base + "_malla.png")
	get_viewport().debug_draw = Viewport.DEBUG_DRAW_DISABLED
	await _frame()
	# dentro del bosque: el chunk con más árboles cerca del centro
	if veg != null and veg.has_method("_generar_items"):
		var mejor := Vector2i(-1, -1)
		var mejor_n := 0
		for cz in range(int(centro.y / 32) - 6, int(centro.y / 32) + 7):
			for cx in range(int(centro.x / 32) - 6, int(centro.x / 32) + 7):
				var n: int = veg._generar_items(cx, cz, 1).size()
				if n > mejor_n and terreno.altura_en(cx * 32 + 16, cz * 32 + 16) > 2.0:
					mejor_n = n
					mejor = Vector2i(cx, cz)
		if mejor.x >= 0:
			var pf := Vector2(mejor.x * 32 + 16, mejor.y * 32 + 16)
			var pc := Vector3(pf.x, terreno.altura_en(pf.x, pf.y) + 2.0, pf.y + 14.0)
			cam.global_position = pc
			cam.look_at(Vector3(pf.x + 10.0, pc.y + 1.5, pf.y - 40.0))
			await _esperar_carga(terreno, veg, 240.0)
			await _guardar(base + "_bosque.png")
	# costa a ras de agua, mirando al mar
	var costa := centro
	for r in range(0, int(tam * 0.45), 3):
		var p := centro + Vector2(0, r)
		if terreno.altura_en(p.x, p.y) < 0.6:
			costa = p
			break
	cam.global_position = Vector3(costa.x, maxf(terreno.altura_en(costa.x, costa.y), 0.0) + 5.0, costa.y - 6.0)
	cam.look_at(Vector3(costa.x, 2.0, costa.y + 120.0))
	await _esperar_carga(terreno, veg, 240.0)
	await _guardar(base + "_costa.png")


## Espiral desde el centro hacia fuera a unos 75 casillas por segundo, subiendo y bajando.
func _recorrido(terreno: Node3D, veg: Node3D, tam: int, centro: Vector2) -> String:
	var tiempos := PackedFloat32Array()
	var draw := 0.0
	var prims := 0.0
	var n_med := 0
	var mem_pico := 0.0
	var t0 := Time.get_ticks_usec()
	var t_prev := t0
	var duracion := int(segundos * 1000000.0)
	var ang0 := 0.3
	var max_chunks := 0
	var max_cons := 0
	var cons0: int = terreno.total_construidos
	terreno.reiniciar_medidas()
	if veg.has_method("reiniciar_medidas"):
		veg.reiniciar_medidas()
	while Time.get_ticks_usec() - t0 < duracion:
		await _frame()
		var ahora := Time.get_ticks_usec()
		tiempos.append((ahora - t_prev) / 1000.0)
		t_prev = ahora
		var s := float(ahora - t0) / float(duracion)
		var ang := ang0 + s * TAU * 0.6
		var r := lerpf(tam * 0.02, tam * 0.34, s)
		var p := Vector2(tam * 0.5, tam * 0.5) + Vector2(cos(ang), sin(ang)) * r
		p = Vector2(clampf(p.x, 8.0, tam - 8.0), clampf(p.y, 8.0, tam - 8.0))
		var suelo: float = maxf(terreno.altura_en(p.x, p.y), 0.0)
		var alt := suelo + 9.0 + 28.0 * (0.5 + 0.5 * sin(s * 17.0))
		var dir := Vector2(-sin(ang), cos(ang))
		cam.global_position = Vector3(p.x, alt, p.y)
		cam.look_at(Vector3(p.x + dir.x * 40.0, alt - 9.0, p.y + dir.y * 40.0))
		draw += float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		prims += float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		n_med += 1
		mem_pico = maxf(mem_pico, OS.get_static_memory_usage())
		max_chunks = maxi(max_chunks, terreno.stats()["cargados"])
	var total_s := float(Time.get_ticks_usec() - t0) / 1000000.0
	var orden := tiempos.duplicate()
	orden.sort()
	var peor := orden[orden.size() - 1] if orden.size() > 0 else 0.0
	var p99 := orden[mini(int(orden.size() * 0.99), orden.size() - 1)] if orden.size() > 0 else 0.0
	var mediana := orden[orden.size() / 2] if orden.size() > 0 else 0.0
	var media := 0.0
	for v in tiempos:
		media += v
	media /= maxf(tiempos.size(), 1)
	var st: Dictionary = terreno.stats()
	var sv: Dictionary = veg.stats() if veg.has_method("stats") else {}
	var cpu := "  cpu_hilo_principal_ms(terreno: medio %.2f, max %.1f, revisar max %.1f, aplicar max %.1f; vegetacion: medio %.2f, max %.1f)" % [
		terreno.ms_process_medio(), terreno.ms_process_max, terreno.ms_revisar_max, terreno.ms_aplicar_max,
		veg.ms_process_medio() if veg.has_method("ms_process_medio") else 0.0, veg.ms_process_max if "ms_process_max" in veg else 0.0]
	return cpu + "\n" + ("  recorrido %.0f s: fotogramas=%d fps_medio=%.1f fps_min=%.1f (1/peor) fotograma_medio_ms=%.0f mediana_ms=%.0f p99_ms=%.0f max_ms=%.0f  " +
		"memoria_pico_mb=%.0f  draw_calls_medios=%.0f  triangulos_medios=%.0f  chunks_terreno=%d  mallas_construidas=%d  pool=%d  veg=%s") % [
		total_s, tiempos.size(), tiempos.size() / maxf(total_s, 0.001), 1000.0 / maxf(peor, 0.001), media, mediana, p99, peor,
		mem_pico / 1048576.0, draw / maxf(n_med, 1), prims / maxf(n_med, 1), max_chunks, st["construidos"] - cons0, st["pool"], str(sv)]
