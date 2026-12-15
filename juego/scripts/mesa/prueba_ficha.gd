extends Node3D
## Captura de fichas con peana (/tmp/ficha_*.png). Con xvfb: godot --path juego escenas/prueba_ficha.tscn
const MESA := preload("res://scripts/mesa/mesa.gd")
var mesa: MESA = MESA.new()


func _ready() -> void:
	add_child(mesa)
	var fondo := load("res://arte/fondo_taberna.webp") as Texture2D
	mesa.configurar(24, 16, fondo)
	mesa.es_master = true
	mesa.mi_ficha = "a"
	mesa.poner_ficha("a", {"x": 11, "y": 8, "tipo": "pj", "nombre": "Aldric", "color": "#c9a56a", "pg": 12, "pg_max": 12, "tam": 1})
	mesa.poner_ficha("b", {"x": 12, "y": 8, "tipo": "pj", "nombre": "Brisa", "color": "#4a8f5a", "pg": 5, "pg_max": 9, "tam": 1})
	mesa.poner_ficha("c", {"x": 13, "y": 8, "tipo": "pnj", "nombre": "Cora", "color": "#3a6fa0", "tam": 1})
	mesa.textura_ficha("a", load("res://arte/interfaz/logo.webp") as Texture2D if ResourceLoader.exists("res://arte/interfaz/logo.webp") else fondo)
	mesa.textura_ficha("b", fondo)
	_guion.call_deferred()


func _foto(n: String) -> void:
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/ficha_%s.png" % n)


func _guion() -> void:
	mesa.modo_camara("cenital")
	mesa.camara.zoom = 5.0
	mesa.camara.objetivo = Vector3(12.5, 0, 8.5)
	await get_tree().create_timer(0.8).timeout
	await _foto("cenital")
	mesa.modo_camara("libre")
	await get_tree().create_timer(0.8).timeout
	mesa.camara.zoom = 4.5
	mesa.camara.objetivo = Vector3(12.5, 0, 8.5)
	await get_tree().create_timer(1.0).timeout
	await _foto("libre")
	get_tree().quit()
