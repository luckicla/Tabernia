extends Node3D
## Recorre los preajustes de cielo de ambiente.gd sobre un mundo pequeño y guarda una captura de cada uno.
## Argumentos tras "--": --captura (guarda /tmp/cielo_<id>.png y sale), --alta (calidad alta), --baja (calidad baja).

const MundoScript := preload("res://scripts/mundo/mundo.gd")
const AmbienteScript := preload("res://scripts/mundo/ambiente.gd")

var mundo: MundoScript = MundoScript.new()
var cam: Camera3D = Camera3D.new()
var datos: Dictionary = {}
var _captura: bool = false


func _ready() -> void:
	_captura = "--captura" in OS.get_cmdline_user_args()
	add_child(mundo)
	cam.fov = 62.0
	cam.far = 400.0
	add_child(cam)
	cam.current = true
	datos = _mundo_ejemplo()
	if "--alta" in OS.get_cmdline_user_args():
		mundo.calidad_alta = true
	var amb: Node = mundo.get_node("Ambiente")
	if "--alta" in OS.get_cmdline_user_args():
		amb.calidad_forzada = "alta"
	elif "--baja" in OS.get_cmdline_user_args():
		amb.calidad_forzada = "baja"
	mundo.construir(datos, 40, 30)
	cam.look_at_from_position(Vector3(17.0, 2.0, 25.0), Vector3(22.0, 6.5, 6.0))
	if _captura:
		_secuencia()


func _mundo_ejemplo() -> Dictionary:
	var m := {"suelos": {}, "muros": [], "huecos": [], "objetos": [], "imagenes": [], "luces": [], "caminos": [],
		"ambiente": {"hora": 12.0, "cielo": "", "niebla": 0.0, "interior": false}}
	for y in 30:
		for x in 40:
			m["suelos"]["%d,%d" % [x, y]] = "suelo_hierba" if (x < 14 or x > 26 or y < 12) else "suelo_piedra"
	for s: Array in [[14, 8, 26, 8], [26, 8, 26, 14], [14, 14, 26, 14], [14, 8, 14, 14]]:
		m["muros"].append({"a": [s[0], s[1]], "b": [s[2], s[3]], "mat": "muro_ladrillo", "alto": 3.0, "grosor": 0.4})
	m["huecos"].append({"muro": 2, "t": 0.5, "tipo": "puerta", "ancho": 1.4, "abierta": false})
	m["huecos"].append({"muro": 0, "t": 0.3, "tipo": "ventana", "ancho": 1.2, "abierta": false})
	m["luces"].append({"uid": "l1", "pos": [17.0, 1.6, 15.5], "color": "#ffb070", "energia": 2.0, "radio": 7.0, "parpadeo": false})
	m["luces"].append({"uid": "l2", "pos": [23.0, 1.6, 15.5], "color": "#ffb070", "energia": 2.0, "radio": 7.0, "parpadeo": false})
	return m


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _foto(nombre: String) -> void:
	await _frames(4)
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		img.save_png("/tmp/cielo_%s.png" % nombre)
		print("captura ", nombre)


func poner_preajuste(id: String) -> void:
	AmbienteScript.volcar_preajuste(datos["ambiente"] as Dictionary, id)
	mundo.actualizar_parte("ambiente")


func _secuencia() -> void:
	await _frames(5)
	for id: String in AmbienteScript.ORDEN_PREAJUSTES:
		poner_preajuste(id)
		await _frames(3)
		await _foto(id)
		if id == "tormenta":
			(mundo.get_node("Ambiente") as Node).call("relampago")
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			if img != null and not img.is_empty():
				img.save_png("/tmp/cielo_tormenta_rayo.png")
	# comprobaciones de datos
	var a := datos["ambiente"] as Dictionary
	print("claves nuevas en ambiente: ", AmbienteScript.es_personalizado(a))
	AmbienteScript.quitar_personalizado(a)
	mundo.actualizar_parte("ambiente")
	print("tras restablecer: ", AmbienteScript.es_personalizado(a))
	await _frames(2)
	get_tree().quit()
