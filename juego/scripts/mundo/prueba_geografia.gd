extends Node3D
## Prueba de la geografía 3D de los mundos generados: genera un mundo, lo construye y hace capturas desde el aire y a
## ras de suelo (cenital, oblicua, aldea, puente, río, bosque, playa, montaña) y, con --caminar, hace caminar un cuerpo
## en tercera persona por caminos y bosque comprobando que no se hunde en el suelo ni atraviesa árboles.
## Argumentos tras "--": --tipo=continente --tam=512 --semilla=7 --calidad=media --salida=/tmp/geo --caminar
##   --recursos=<recursos.pck> (modelos de árboles), --sin-capturas
## Con xvfb: xvfb-run -a godot --path juego res://escenas/prueba_geografia.tscn --rendering-driver opengl3 --resolution 960x540 -- --captura ...

const GEN := preload("res://scripts/mundo/generador.gd")

var args := {}
var cam: Camera3D
var env: Environment
var sol: DirectionalLight3D
var res: Dictionary
var terreno: Node3D
var veg: Node3D
var caminos_n: Node3D
var W := 512
var salida := "/tmp/geo"
var fallos := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.trim_prefix("--").split("=")
		args[p[0]] = p[1] if p.size() > 1 else "1"
	var tipo := str(args.get("tipo", "continente"))
	W = int(args.get("tam", 512))
	salida = str(args.get("salida", "/tmp/geo"))
	var calidad := {"baja": 0, "media": 1, "alta": 2}.get(str(args.get("calidad", "media")), 1) as int
	var aj := get_node_or_null("/root/Ajustes")
	if aj != null:
		aj.datos = {"graficos": {"calidad": str(args.get("calidad", "media")), "vsync": false, "limite_fps": 0}}
		aj.call("aplicar")
	_escena()
	var t0 := Time.get_ticks_msec()
	res = GEN.generar(int(args.get("semilla", 7)), {"ancho": W, "tipo": tipo, "bosque": 0.6, "aldeas": 0.5, "rios": 0.6})
	print("generado en ", Time.get_ticks_msec() - t0, " ms: ", res["tiempos"], "  lugares=", res["lugares"].size(), " caminos=", res["caminos"].size(), " rios=", res["terreno"]["rios"].size())
	var nodos: Dictionary = GEN.construir_todo(self, res, calidad)
	terreno = nodos["terreno"]
	veg = nodos["bosque"]
	caminos_n = nodos["caminos"]
	while veg.has_method("disponible") and veg.disponible() and not veg.activo():
		await get_tree().process_frame
	_informe_geometria()
	if not args.has("sin-capturas"):
		await _capturas()
	if args.has("caminar"):
		await _caminar()
	print("PRUEBA GEOGRAFIA: ", "OK" if fallos == 0 else "%d FALLOS" % fallos)
	get_tree().quit(0 if fallos == 0 else 1)


func _escena() -> void:
	sol = DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-42, -35, 0)
	sol.light_energy = 1.25
	sol.light_color = Color(1.0, 0.95, 0.85)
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
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	cam = Camera3D.new()
	cam.fov = 65.0
	cam.far = 6000.0
	add_child(cam)


func _carga() -> void:
	terreno.cargar_ahora()
	if veg.has_method("cargar_ahora"):
		veg.cargar_ahora()
	for _i in 4:
		await get_tree().process_frame


func _foto(nombre: String, pos: Vector3, mira: Vector3, radio: float) -> void:
	terreno.poner_radio_vista(radio)
	terreno.aplicar_niebla(env)
	cam.global_position = pos
	cam.look_at(mira)
	await _carga()
	await RenderingServer.frame_post_draw
	var ruta := "%s_%s.png" % [salida, nombre]
	get_viewport().get_texture().get_image().save_png(ruta)
	print("  captura ", ruta)


func _suelo(x: float, z: float) -> float:
	return terreno.altura_en(x, z)


func _informe_geometria() -> void:
	# pendientes y alturas: lo que ve quien camina
	var muestras := 0
	var empinado := 0
	var m_pend := 0.0
	for z in range(4, W - 4, 3):
		for x in range(4, W - 4, 3):
			if terreno.altura_en(x, z) < 1.0:
				continue
			var gx: float = terreno.altura_en(x + 1, z) - terreno.altura_en(x - 1, z)
			var gz: float = terreno.altura_en(x, z + 1) - terreno.altura_en(x, z - 1)
			var pd := sqrt(gx * gx + gz * gz) * 0.5
			muestras += 1
			m_pend += pd
			if pd > 0.7:
				empinado += 1
	print("  pendiente media en tierra %.3f, celdas con pendiente > 0.7: %.1f %%" % [m_pend / maxf(muestras, 1), 100.0 * empinado / maxf(muestras, 1)])
	# aldeas: llanos (pendiente) y distancia al agua
	for p in res["lugares"]:
		if p["tipo"] != "town" and p["tipo"] != "city":
			continue
		var x: float = p["pos"][0]
		var z: float = p["pos"][1]
		var gx2: float = terreno.altura_en(x + 2, z) - terreno.altura_en(x - 2, z)
		var gz2: float = terreno.altura_en(x, z + 2) - terreno.altura_en(x, z - 2)
		var pd2 := sqrt(gx2 * gx2 + gz2 * gz2) * 0.25
		if pd2 > 0.25 or terreno.altura_en(x, z) < 1.0:
			print("  AVISO aldea %s en pendiente %.2f o altura %.2f" % [p["nombre"], pd2, terreno.altura_en(x, z)])
			fallos += 1
	# ríos: la superficie nunca sube hacia el mar
	for r in res["terreno"]["rios"]:
		var al: Array = r["alturas"]
		for i in range(1, al.size()):
			if float(al[i]) > float(al[i - 1]) + 0.011:
				print("  FALLO río sube de ", al[i - 1], " a ", al[i])
				fallos += 1
				break
	var puentes := 0
	for c in res["caminos"]:
		puentes += c.get("puentes", []).size()
	print("  puentes: ", puentes)


func _punto_en(pred: Callable, desde: Vector2, radio_max: float) -> Variant:
	for r in range(0, int(radio_max), 3):
		for a in 16:
			var p := desde + Vector2(cos(a * TAU / 16.0), sin(a * TAU / 16.0)) * r
			if p.x > 4 and p.y > 4 and p.x < W - 4 and p.y < W - 4 and pred.call(p):
				return p
	return null


func _capturas() -> void:
	var c := Vector2(W * 0.5, W * 0.5)
	var ymax := 0.0
	var pico := c
	for z in range(0, W, 4):
		for x in range(0, W, 4):
			var h: float = terreno.altura_en(x, z)
			if h > ymax:
				ymax = h
				pico = Vector2(x, z)
	var grande := W * 1.6
	# cenital: todo el mundo
	await _foto("cenital", Vector3(c.x, W * 1.05, c.y + 0.01), Vector3(c.x, 0, c.y), grande)
	# oblicua desde el sur
	await _foto("aire", Vector3(c.x, W * 0.55, W * 1.12), Vector3(c.x, 0, c.y - W * 0.05), grande)
	# aldea
	var aldea := Vector2(-1, -1)
	for p in res["lugares"]:
		if p["tipo"] == "town" or p["tipo"] == "city":
			aldea = Vector2(p["pos"][0], p["pos"][1])
			break
	if aldea.x >= 0:
		var y0 := _suelo(aldea.x, aldea.y)
		var pp := Vector3(aldea.x - 26, 0, aldea.y + 30)
		pp.y = _suelo(pp.x, pp.z) + 2.4
		await _foto("suelo_aldea", pp, Vector3(aldea.x, y0 + 2.0, aldea.y), 420.0)
		await _foto("aire_aldea", Vector3(aldea.x + 40, y0 + 70, aldea.y + 90), Vector3(aldea.x, y0, aldea.y), 420.0)
	# puente
	for cm in res["caminos"]:
		if cm.has("puentes"):
			var pu: Dictionary = cm["puentes"][0]
			var m := Vector2((pu["a"][0] + pu["b"][0]) * 0.5, (pu["a"][1] + pu["b"][1]) * 0.5)
			var ym := _suelo(m.x, m.y)
			await _foto("puente", Vector3(m.x - 14, ym + 5.0, m.y + 16), Vector3(m.x, ym, m.y), 420.0)
			break
	# río: en la mitad de un río, mirando río abajo
	for r in res["terreno"]["rios"]:
		var ps: Array = r["puntos"]
		if ps.size() > 12:
			var i := ps.size() / 2
			var a := Vector2(ps[i][0], ps[i][1])
			var b := Vector2(ps[mini(i + 4, ps.size() - 1)][0], ps[mini(i + 4, ps.size() - 1)][1])
			var dir := (b - a).normalized()
			var pc := a - dir * 20.0 + Vector2(-dir.y, dir.x) * 8.0
			var yc := _suelo(pc.x, pc.y) + 3.0
			await _foto("rio", Vector3(pc.x, yc, pc.y), Vector3(a.x + dir.x * 20, float(r["alturas"][i]), a.y + dir.y * 20), 420.0)
			break
	# bosque
	if veg.has_method("_generar_items"):
		var mejor := Vector2i(-1, -1)
		var mejor_n := 0
		for cz in range(1, W / 32 - 1):
			for cx in range(1, W / 32 - 1):
				var n: int = veg._generar_items(cx, cz, 1).size()
				if n > mejor_n and _suelo(cx * 32 + 16, cz * 32 + 16) > 2.0:
					mejor_n = n
					mejor = Vector2i(cx, cz)
		if mejor.x >= 0:
			var pf := Vector2(mejor.x * 32 + 16, mejor.y * 32 + 16)
			var pc := Vector3(pf.x, _suelo(pf.x, pf.y) + 2.2, pf.y + 16.0)
			await _foto("bosque", pc, Vector3(pf.x + 6, pc.y + 1.0, pf.y - 40.0), 420.0)
	# playa
	var playa: Variant = _punto_en(func(p: Vector2) -> bool:
		var h: float = _suelo(p.x, p.y)
		return h > 0.3 and h < 0.9 and _suelo(p.x + 12, p.y) < 0.1 and _suelo(p.x - 12, p.y) > 1.0, c, W * 0.5)
	if playa == null:
		playa = _punto_en(func(p: Vector2) -> bool:
			var h: float = _suelo(p.x, p.y)
			return h > 0.3 and h < 0.9, c, W * 0.5)
	if playa != null:
		var pv := playa as Vector2
		await _foto("playa", Vector3(pv.x, _suelo(pv.x, pv.y) + 2.6, pv.y), Vector3(pv.x + 40, 1.0, pv.y + 20), 420.0)
	# montaña
	var pm := Vector3(pico.x, 0, pico.y + 140.0)
	pm.y = _suelo(pm.x, pm.z) + 14.0
	await _foto("montana", pm, Vector3(pico.x, ymax * 0.7, pico.y), 600.0)


# ----------------------------------------------------------------------------------------------
# Caminar: cuerpo en tercera persona
# ----------------------------------------------------------------------------------------------

func _caminar() -> void:
	terreno.poner_radio_vista(300.0)
	terreno.aplicar_niebla(env)
	var cuerpo := CharacterBody3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.2
	var cs := CollisionShape3D.new()
	cs.shape = cap
	cs.position.y = 0.6
	cuerpo.add_child(cs)
	add_child(cuerpo)
	terreno.objetivo = cuerpo
	# recorrido 1: por el primer camino con puentes (o el primero que haya)
	var ruta: Array = []
	for cm in res["caminos"]:
		if cm.has("puentes") and cm["puntos"].size() > 10:
			ruta = cm["puntos"]
			break
	if ruta.is_empty() and not res["caminos"].is_empty():
		ruta = res["caminos"][0]["puntos"]
	if not ruta.is_empty():
		await _recorrido("camino", cuerpo, ruta, 1800)
	# recorrido 2: en línea recta a través del bosque más denso (los árboles lo cierran)
	if veg.has_method("_generar_items"):
		var mejor := Vector2i(-1, -1)
		var mejor_n := 0
		for cz in range(1, W / 32 - 2):
			for cx in range(1, W / 32 - 2):
				var n: int = veg._generar_items(cx, cz, 1).size()
				if n > mejor_n and _suelo(cx * 32 + 16, cz * 32 + 16) > 2.0:
					mejor_n = n
					mejor = Vector2i(cx, cz)
		if mejor.x >= 0:
			var a := [mejor.x * 32 + 4.0, mejor.y * 32 + 4.0]
			var b := [mejor.x * 32 + 60.0, mejor.y * 32 + 60.0]
			await _recorrido("bosque", cuerpo, [a, b], 900)
	cuerpo.queue_free()


func _recorrido(nombre: String, cuerpo: CharacterBody3D, ruta: Array, pasos_max: int) -> void:
	var p0 := Vector2(ruta[0][0], ruta[0][1])
	cuerpo.global_position = Vector3(p0.x, _suelo(p0.x, p0.y) + 0.6, p0.y)
	cuerpo.velocity = Vector3.ZERO
	terreno.cargar_ahora(cuerpo.global_position)
	if veg.has_method("cargar_ahora"):
		veg.cargar_ahora()
	for _i in 6:
		await get_tree().physics_frame
	var idx := 1
	var min_dh := 1e9
	var max_dh := -1e9
	var recorrido := 0.0
	var atascado := 0
	var cayendo_bajo_suelo := 0
	var dentro_arbol := 0
	var pasos := 0
	var puentes_cruzados := 0
	var foto_hecha := false
	while pasos < pasos_max and idx < ruta.size():
		await get_tree().physics_frame
		pasos += 1
		var pos := cuerpo.global_position
		var obj := Vector2(ruta[idx][0], ruta[idx][1])
		var al_obj := obj - Vector2(pos.x, pos.z)
		if al_obj.length() < 1.2:
			idx += 1
			continue
		var dir := al_obj.normalized()
		var vel_h := dir * 5.0
		cuerpo.velocity.x = vel_h.x
		cuerpo.velocity.z = vel_h.y
		cuerpo.velocity.y -= 24.0 / 60.0
		var antes := cuerpo.global_position
		cuerpo.move_and_slide()
		var mov := Vector2(cuerpo.global_position.x - antes.x, cuerpo.global_position.z - antes.z).length()
		recorrido += mov
		if mov < 0.02:
			atascado += 1
			if atascado == 20:
				print("    atascado en (%.1f, %.1f) altura suelo %.2f, objetivo %s, pendiente local %.2f" % [pos.x, pos.z, _suelo(pos.x, pos.z), str(obj), (terreno.normal_en(pos.x, pos.z) as Vector3).y])
		var h := _suelo(cuerpo.global_position.x, cuerpo.global_position.z)
		var dh := cuerpo.global_position.y - h
		min_dh = minf(min_dh, dh)
		max_dh = maxf(max_dh, dh)
		if dh < -0.35:
			cayendo_bajo_suelo += 1
		# tercera persona: la cámara detrás y encima, sin meterse bajo el terreno
		var atras := Vector3(dir.x, 0, dir.y) * -4.0
		var cp := cuerpo.global_position + atras + Vector3(0, 2.6, 0)
		cp.y = maxf(cp.y, _suelo(cp.x, cp.z) + 0.8)
		cam.global_position = cp
		cam.look_at(cuerpo.global_position + Vector3(0, 1.0, 0))
		# árboles: el centro del cuerpo no puede estar dentro del tronco
		if veg.has_method("colision_stats"):
			for k in veg._chunks:
				if absf(k.x * 32 + 16 - pos.x) > 48 or absf(k.y * 32 + 16 - pos.z) > 48:
					continue
				var it: PackedFloat32Array = veg._chunks[k].items
				for i in range(0, it.size() - 5, 6):
					if int(it[i + 5]) == 0 and Vector2(it[i] - pos.x, it[i + 1] - pos.z).length() < 0.25:
						dentro_arbol += 1
		if not foto_hecha and pasos == pasos_max / 2:
			foto_hecha = true
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s_caminar_%s.png" % [salida, nombre])
	var fin := idx >= ruta.size()
	var colis: Dictionary = veg.colision_stats() if veg.has_method("colision_stats") else {}
	print("  caminar[%s]: pasos=%d recorrido=%.0f casillas, puntos de ruta alcanzados %d/%d, sobre suelo min %.2f max %.2f, bajo suelo %d pasos, atascado %d pasos, dentro de arbol %d, colision terreno %s, vegetacion %s" % [
		nombre, pasos, recorrido, idx, ruta.size(), min_dh, max_dh, cayendo_bajo_suelo, atascado, dentro_arbol, str(terreno.colision_stats()), str(colis)])
	if cayendo_bajo_suelo > 0 or dentro_arbol > 0 or min_dh < -0.35:
		fallos += 1
		print("  FALLO: el cuerpo atraviesa el suelo o un arbol")
	if nombre == "camino" and recorrido < 20.0:
		fallos += 1
		print("  FALLO: no avanza por el camino")
	if max_dh > 3.0:
		fallos += 1
		print("  FALLO: el cuerpo flota")
