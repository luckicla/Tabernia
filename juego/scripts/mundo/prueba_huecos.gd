extends Node3D
## Prueba de huecos: un muro con cada tipo (puerta, doble, porton, reja, rastrillo, verja, secreta, arco, ventana, ventana grande)
## y comprueba que el modelo llena el hueco. Guarda capturas en /tmp/huecos_*.png y sale.
## Argumentos tras "--": --sin-modelos (usa el marco geometrico en todos), --quedarse (no sale).

const MundoScript := preload("res://scripts/mundo/mundo.gd")
var cam: Camera3D = Camera3D.new()
var mundo: Node3D


func _muro(m: Dictionary, z: float, tipos: Array, extra: Dictionary = {}) -> void:
	var idx: int = (m["muros"] as Array).size()
	m["muros"].append({"a": [0.0, z], "b": [14.0, z], "mat": "muro_ladrillo", "alto": 3.0, "grosor": 0.3})
	for k in tipos.size():
		var h := {"muro": idx, "t": (float(k) + 0.5) / float(tipos.size()), "tipo": tipos[k], "abierta": false}
		h.merge(extra.get(tipos[k], {}))
		m["huecos"].append(h)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var m := {"suelos": {}, "muros": [], "huecos": [], "objetos": [], "imagenes": [], "luces": [], "caminos": [],
		"ambiente": {"hora": 12.0, "cielo": "", "niebla": 0.0, "interior": false}}
	for y in range(-2, 22):
		for x in range(-1, 22):
			m["suelos"]["%d,%d" % [x, y]] = "suelo_piedra"
	_muro(m, 0.0, ["puerta", "puerta_doble", "porton", "reja", "rastrillo"])
	_muro(m, 8.0, ["verja", "secreta", "arco", "ventana", "ventana_grande"])
	# Medidas a mano: se reajusta el modelo (ancho x alto).
	_muro(m, 16.0, ["puerta", "puerta", "arco", "ventana", "porton"],
		{"puerta": {"ancho": 1.6, "alto": 2.6}, "arco": {"ancho": 3.0, "alto": 2.8}, "ventana": {"ancho": 1.4, "alto": 1.0, "zocalo": 1.2}, "porton": {"ancho": 2.2, "alto": 2.6}})
	m["huecos"][6]["ancho"] = 0.8
	m["huecos"][6]["alto"] = 1.9
	m["huecos"][6]["t"] = 0.4
	mundo = MundoScript.new()
	if "--sin-modelos" in args:
		for t: String in MundoScript.TIPOS_HUECO:
			mundo._id_hueco[t] = ""
	add_child(mundo)
	mundo.construir(m, 24, 24)
	cam.fov = 78
	cam.far = 200
	add_child(cam)
	cam.current = true
	_comprobar(m)
	if "--quedarse" in args:
		return
	await _secuencia()
	get_tree().quit()


func _comprobar(m: Dictionary) -> void:
	for i in (m["huecos"] as Array).size():
		var h: Dictionary = m["huecos"][i]
		var sp := MundoScript.spec_hueco(h)
		var p: Dictionary = mundo._puertas.get(i, {})
		print("hueco ", i, " ", h["tipo"], " ", sp["ancho"], "x", sp["alto"], " modelo=", mundo._id_hueco.get(h["tipo"], "?"), " puerta=", not p.is_empty(),
			" col=", p.get("col") != null and (p["col"] as StaticBody3D).collision_layer != 0)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _foto(nombre: String) -> void:
	await _frames(6)
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		img.save_png("/tmp/huecos_%s.png" % nombre)


func _mirar(desde: Vector3, a: Vector3) -> void:
	cam.position = desde
	cam.look_at(a, Vector3.UP)


func _secuencia() -> void:
	var sufijo := "_geo" if "--sin-modelos" in OS.get_cmdline_user_args() else ""
	_mirar(Vector3(7.0, 1.6, 7.0), Vector3(7.0, 1.4, 0.0))
	await _foto("muro1_frente" + sufijo)
	_mirar(Vector3(7.0, 1.6, 15.0), Vector3(7.0, 1.4, 8.0))
	await _foto("muro2_frente" + sufijo)
	_mirar(Vector3(7.0, 1.6, 23.0), Vector3(7.0, 1.4, 16.0))
	await _foto("muro3_medidas" + sufijo)
	# Abrir todas las puertas con alternar_puerta (como el clic del master).
	for i in (mundo.datos["huecos"] as Array).size():
		if mundo._puertas.has(i):
			mundo.alternar_puerta(i)
	await _frames(40)
	var abiertas := 0
	for i in mundo._puertas:
		var col: Variant = mundo._puertas[i]["col"]
		if col != null and (col as StaticBody3D).collision_layer == 0:
			abiertas += 1
	print("puertas abiertas con colision apagada: ", abiertas, " de ", mundo._puertas.size())
	_mirar(Vector3(12.0, 3.5, 6.0), Vector3(6.0, 1.0, 0.0))
	await _foto("muro1_abierto" + sufijo)
	_mirar(Vector3(12.0, 3.5, 14.0), Vector3(6.0, 1.0, 8.0))
	await _foto("muro2_abierto" + sufijo)
