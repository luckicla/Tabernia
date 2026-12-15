extends Node3D
## Genera un mundo con semilla fija y deja una cámara libre.
## WASD mover, Q/E bajar/subir, Mays rápido, botón derecho + ratón para mirar, rueda = velocidad.
## Pincel: clic izquierdo (Ctrl = invertir). 1 subir, 2 bajar, 3 alisar, 4 aplanar, 5 pintar (Z X C V = capa).
## Argumentos tras "--": --captura (guarda 2 capturas en /tmp y sale), --semilla=N, --tipo=isla, --tam=128, --calidad=0..2

const GEN := preload("res://scripts/mundo/generador.gd")

var terreno: Node3D
var cam: Camera3D
var velocidad := 14.0
var mirando := false
var yaw := 0.0
var pitch := -0.4
var modo := "subir"
var capa := 0
var pintando := false
var captura := false
var cuadro := 0
var args := {}
var lugar_ref: Array = [64, 64]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.trim_prefix("--").split("=")
		args[p[0]] = p[1] if p.size() > 1 else "1"
	captura = args.has("captura")
	var calidad := int(args.get("calidad", 1))
	_ambiente(calidad)
	var t0 := Time.get_ticks_msec()
	var res: Dictionary = GEN.generar(int(args.get("semilla", 20261215)), {
		"ancho": int(args.get("tam", 128)), "tipo": str(args.get("tipo", "continente")),
		"bosque": 0.6, "aldeas": 0.6, "aventuras": 0.5, "rios": 0.5, "erosion": 0.6})
	var t1 := Time.get_ticks_msec()
	var nodos: Dictionary = GEN.construir_todo(self, res, calidad)
	terreno = nodos["terreno"]
	print("generado en ", t1 - t0, " ms; construido en ", Time.get_ticks_msec() - t1, " ms; ",
		res["lugares"].size(), " lugares, ", res["caminos"].size(), " caminos, ", res["terreno"]["rios"].size(), " rios")
	for p in res["lugares"]:
		print("  ", p["etiqueta"], ": ", p["nombre"], " ", p["pos"])
	# prueba de ida y vuelta de la serialización
	var d: Dictionary = terreno.a_dict()
	var t2 = ClassDB.instantiate("Node3D")
	t2.set_script(terreno.get_script())
	t2.cargar(d)
	print("ida y vuelta (u16 comprimido, tolerancia 0,01): ", absf(t2.altura_en(30.3, 40.7) - terreno.altura_en(30.3, 40.7)) < 0.01,
		"  tamaño base64 de alturas: ", str(d["alturas_z"]).length(), " (float32 plano: ", (terreno.alturas.size() * 4 * 4 / 3), ")")
	# formato viejo: float32 en base64 y capas en base64 (compatibilidad hacia atrás)
	var viejo := {"activo": true, "res": 1, "ancho": terreno.ancho, "alto": terreno.alto,
		"alturas": Marshalls.raw_to_base64(terreno.alturas.to_byte_array()), "capas": "", "agua": 0.0, "rios": []}
	var t3 = ClassDB.instantiate("Node3D")
	t3.set_script(terreno.get_script())
	t3.cargar(viejo)
	print("lee el formato viejo: ", t3.altura_en(30.3, 40.7) == terreno.altura_en(30.3, 40.7))
	t3.free()
	t2.free()
	for p in res["lugares"]:
		if p["tipo"] == "city":
			lugar_ref = p["pos"]
			break
	cam = Camera3D.new()
	cam.far = 900.0
	cam.fov = 70.0
	add_child(cam)
	var w := float(res["tamano"][0])
	var h := float(res["tamano"][1])
	_poner_camara(Vector3(w * 0.5, 55.0, h * 1.05), -0.55, 0.0)
	_prueba_uniones()
	terreno.cargar_ahora()


## Comprueba que la arista compartida entre un chunk fino y su vecino grosero coincide (sin grietas).
func _prueba_uniones() -> void:
	var peor := 0.0
	var comprobadas := 0
	for paso_vecino in [2, 4, 8]:
		for cz in range(1, 3):
			# chunk (1, cz) en LOD 0 con su arista +x pegada a un vecino (2, cz) de paso "paso_vecino"
			var cx := 1
			var x0: int = cx * terreno.TAM_CHUNK
			var z0: int = cz * terreno.TAM_CHUNK
			var n: int = terreno.TAM_CHUNK
			var fino: Array = terreno._datos_malla(x0, z0, n, n, 1, PackedInt32Array([1, paso_vecino, 1, 1]), terreno._topologia(n + 1, n + 1))
			var grueso: Array = terreno._datos_malla(x0 + n, z0, n, n, paso_vecino, PackedInt32Array([1, 1, 1, 1]), terreno._topologia(terreno._cortes(n, paso_vecino).size(), terreno._cortes(n, paso_vecino).size()))
			var vf: PackedVector3Array = fino[Mesh.ARRAY_VERTEX]
			var vg: PackedVector3Array = grueso[Mesh.ARRAY_VERTEX]
			var cg: int = terreno._cortes(n, paso_vecino).size()
			# arista +x del fino: vértices (a = n, b = 0..n); arista -x del grueso: (a = 0, b = 0..cg-1)
			var puntos_g: Array = []
			for b in cg:
				puntos_g.append(vg[b * cg])
			for b in n + 1:
				var pf := vf[b * (n + 1) + n]
				var j := mini(int(float(b) / paso_vecino), cg - 2)
				var a: Vector3 = puntos_g[j]
				var c: Vector3 = puntos_g[j + 1]
				var t := (pf.z - a.z) / (c.z - a.z)
				peor = maxf(peor, absf(lerpf(a.y, c.y, t) - pf.y))
				comprobadas += 1
	print("uniones entre LOD: ", comprobadas, " vértices de arista comprobados, diferencia máxima ", peor, " (", "sin grietas" if peor < 0.0001 else "GRIETA", ")")


func _ambiente(calidad: int) -> void:
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-42, -35, 0)
	sol.light_energy = 1.25
	sol.light_color = Color(1.0, 0.95, 0.85)
	sol.shadow_enabled = calidad >= 2
	add_child(sol)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var cielo := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.32, 0.5, 0.8)
	mat.sky_horizon_color = Color(0.7, 0.8, 0.9)
	mat.ground_horizon_color = Color(0.7, 0.8, 0.9)
	cielo.sky_material = mat
	env.sky = cielo
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.8, 0.9)
	env.fog_density = 0.0025
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _poner_camara(pos: Vector3, cabeceo: float, giro: float) -> void:
	cam.position = pos
	pitch = cabeceo
	yaw = giro
	cam.rotation = Vector3(pitch, yaw, 0)


func _process(dt: float) -> void:
	if captura:
		cuadro += 1
		var w := float(terreno.ancho)
		var h := float(terreno.alto)
		if cuadro == 5:
			_poner_camara(Vector3(w * 0.5, terreno.altura_en(w * 0.5, h * 1.0) + 62.0, h * 1.12), -0.62, 0.0)
		elif cuadro == 50:
			_guardar("/tmp/terreno_1.png")
			cam.look_at_from_position(Vector3(w * 0.12, 30.0, h * 0.95), Vector3(w * 0.5, 6.0, h * 0.5))
		elif cuadro == 95:
			_guardar("/tmp/terreno_2.png")
			var c: Vector2 = Vector2(lugar_ref[0], lugar_ref[1])
			cam.look_at_from_position(Vector3(c.x - 16.0, terreno.altura_en(c.x, c.y) + 13.0, c.y + 20.0), Vector3(c.x, terreno.altura_en(c.x, c.y), c.y))
		elif cuadro == 140:
			_guardar("/tmp/terreno_3.png")
			get_tree().quit()
		return
	var v := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): v.z -= 1
	if Input.is_key_pressed(KEY_S): v.z += 1
	if Input.is_key_pressed(KEY_A): v.x -= 1
	if Input.is_key_pressed(KEY_D): v.x += 1
	if Input.is_key_pressed(KEY_E): v.y += 1
	if Input.is_key_pressed(KEY_Q): v.y -= 1
	var rapido := 3.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0
	cam.position += cam.global_transform.basis * v * velocidad * rapido * dt
	if pintando:
		_pincelar(dt)


func _guardar(ruta: String) -> void:
	get_viewport().get_texture().get_image().save_png(ruta)
	print("captura ", ruta)


func _pincelar(dt: float) -> void:
	var pos := get_viewport().get_mouse_position()
	var o := cam.project_ray_origin(pos)
	var d := cam.project_ray_normal(pos)
	var p: Variant = terreno.rayo(o, d)
	if p == null:
		return
	var inv := Input.is_key_pressed(KEY_CTRL)
	var m := modo
	if inv and modo == "subir":
		m = "bajar"
	elif inv and modo == "bajar":
		m = "subir"
	terreno.pincel(m, p, 6.0, 6.0, capa, dt)


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			mirando = mb.pressed
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mirando else Input.MOUSE_MODE_VISIBLE
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			pintando = mb.pressed
			if mb.pressed:
				var p: Variant = terreno.rayo(cam.project_ray_origin(mb.position), cam.project_ray_normal(mb.position))
				if p != null:
					terreno.iniciar_trazo(p)
			else:
				terreno.fin_trazo()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			velocidad *= 1.2
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			velocidad /= 1.2
	elif ev is InputEventMouseMotion and mirando:
		var mm := ev as InputEventMouseMotion
		yaw -= mm.relative.x * 0.003
		pitch = clampf(pitch - mm.relative.y * 0.003, -1.5, 1.5)
		cam.rotation = Vector3(pitch, yaw, 0)
	elif ev is InputEventKey and (ev as InputEventKey).pressed:
		match (ev as InputEventKey).keycode:
			KEY_1: modo = "subir"
			KEY_2: modo = "bajar"
			KEY_3: modo = "alisar"
			KEY_4: modo = "aplanar"
			KEY_5: modo = "pintar"
			KEY_Z: capa = 0
			KEY_X: capa = 1
			KEY_C: capa = 2
			KEY_V: capa = 3
