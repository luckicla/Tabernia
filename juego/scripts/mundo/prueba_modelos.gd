extends Node3D
## Captura de una taberna con los modelos propios (antorchas, chimenea, barra, barriles...) en /tmp/modelos_*.png.
## Con xvfb: godot --path juego escenas/prueba_modelos.tscn
const MESA := preload("res://scripts/mesa/mesa.gd")
const MUNDO := preload("res://scripts/mundo/mundo.gd")
var mesa: MESA = MESA.new()
var mundo: MUNDO = MUNDO.new()


func _datos() -> Dictionary:
	var m := {"suelos": {}, "muros": [], "huecos": [], "objetos": [], "imagenes": [], "luces": [],
		"ambiente": {"hora": 22.0, "cielo": "", "niebla": 0.0, "interior": true}}
	for y in range(4, 12):
		for x in range(6, 18):
			m["suelos"]["%d,%d" % [x, y]] = "suelo_madera"
	for s: Array in [[6, 4, 18, 4], [18, 4, 18, 12], [6, 12, 18, 12], [6, 4, 6, 12]]:
		m["muros"].append({"a": [s[0], s[1]], "b": [s[2], s[3]], "mat": "muro_ladrillo", "alto": 3.0, "grosor": 0.3})
	var obj := func(modelo: String, x: float, z: float, rot: float = 0.0, y: float = 0.0) -> void:
		m["objetos"].append({"uid": "o%d" % m["objetos"].size(), "modelo": modelo, "pos": [x, y, z], "rot": rot, "esc": 1.0, "oculto": false})
	obj.call("chimenea", 12.0, 4.5, 0.0)
	obj.call("antorcha_pared", 8.5, 4.35, 0.0, 1.0)
	obj.call("antorcha_pared", 15.5, 4.35, 0.0, 1.0)
	obj.call("barra_taberna", 9.0, 11.2, 180.0)
	obj.call("barril_grifo", 11.4, 11.3, 180.0)
	obj.call("barril_grifo", 12.6, 11.3, 180.0)
	obj.call("candelabro", 14.5, 8.5)
	obj.call("brasero", 7.6, 8.0)
	obj.call("mesa_alquimia", 16.2, 6.5, 270.0)
	obj.call("estanteria_libros", 17.5, 10.0, 270.0)
	return m


func _ready() -> void:
	add_child(mesa)
	mesa.configurar(24, 16, null)
	mesa.es_master = true
	mundo.gestiona_ambiente = true
	mesa.add_child(mundo)
	mundo.construir(_datos(), 24, 16)
	_guion.call_deferred()


func _foto(n: String) -> void:
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/modelos_%s.png" % n)


func _guion() -> void:
	mesa.modo_camara("libre")
	await get_tree().create_timer(0.6).timeout
	mesa.camara.zoom = 11.0
	mesa.camara.objetivo = Vector3(12.0, 0.5, 8.0)
	await get_tree().create_timer(1.2).timeout
	await _foto("general")
	mesa.camara.zoom = 6.5
	mesa.camara.objetivo = Vector3(12.0, 0.6, 5.2)
	await get_tree().create_timer(1.0).timeout
	await _foto("chimenea")
	get_tree().quit()
