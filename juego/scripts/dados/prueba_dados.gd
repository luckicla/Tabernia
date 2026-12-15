extends Node3D
## Prueba de los dados sin servidor. Con "-- --captura" hace capturas en /tmp/dados_*.png y sale.
## Teclas: 1 d20, 2 2d6+3, 3 d100, 4 4d8, 5 todos los tipos; R reproduce la última tirada; Escape cierra.

const MESA := preload("res://scripts/mesa/mesa.gd")
const Lanzador := preload("res://scripts/dados/lanzador.gd")

var mesa: MESA = MESA.new()
var lanzador: Lanzador = Lanzador.new()
var ultima: Dictionary = {}
var captura := false


func _ready() -> void:
	add_child(mesa)
	mesa.configurar(24, 16, load("res://arte/fondo_taberna.webp") as Texture2D)
	mesa.add_child(lanzador)
	lanzador.quien = "Armen"
	lanzador.tirada_hecha.connect(func(d: Dictionary) -> void:
		ultima = d
		print("tirada ", d["formula"], " resultados ", d["resultados"], " total ", d["total"], " bytes ", (d["trayectoria"]["b64"] as String).length()))
	lanzador.resultado.connect(func(t: String) -> void: print("cronica ", t))
	captura = "--captura" in OS.get_cmdline_user_args()
	if captura:
		_guion.call_deferred()
	elif OS.get_cmdline_args().has("--quit-after") or DisplayServer.get_name() == "headless":
		_guion_corto.call_deferred()


func _guion_corto() -> void:
	Sonido.volumen = 0.0  # evita el aviso de recursos de audio al salir en headless
	print("formula mala: ", lanzador.tirar_formula("hola", "x"), " ", lanzador.tirar_formula("30d6", "x"))
	print("buena: ", lanzador.tirar_formula("2d6+3", "Armen", Color.GOLD))
	await get_tree().create_timer(0.5).timeout
	lanzador.coger(100)
	lanzador.mano_externa = true
	lanzador.soltar(Vector3(8, 0, 3))


func _foto(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/dados_%s.png" % nombre)


func _guion() -> void:
	await get_tree().create_timer(0.6).timeout
	lanzador.tirar_formula("d20", "Armen", Color("c9a56a"))
	for i in 3:
		await get_tree().create_timer(0.35).timeout
		await _foto("caida%d" % i)
	while ultima.is_empty():
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	await _foto("numero")
	var d1 := ultima
	await get_tree().create_timer(5.5).timeout
	# todos los tipos con la mano
	for c in [4, 6, 8, 10, 12, 20, 100]:
		lanzador.material_actual = {4: 1, 6: 2, 8: 3, 10: 1, 12: 2, 20: 3, 100: 0}[c]
		lanzador.tirar_formula("1d%d" % c, "Armen")
	ultima = {}
	await get_tree().create_timer(3.2).timeout
	await _foto("todos")
	mesa.camara.zoom = 9.0
	mesa.camara.objetivo = Vector3(12, 0, 8)
	await get_tree().create_timer(2.2).timeout
	await _foto("cerca")
	mesa.camara.zoom = 18.0
	# sosegar y reproducir
	await get_tree().create_timer(6.0).timeout
	lanzador.tirar_formula("2d6+3", "Armen")
	ultima = {}
	while ultima.is_empty():
		await get_tree().process_frame
	await get_tree().create_timer(0.4).timeout
	await _foto("suma")
	var dat := ultima
	await get_tree().create_timer(5.5).timeout
	lanzador.reproducir(dat)
	await get_tree().create_timer(1.0).timeout
	await _foto("repro_medio")
	await get_tree().create_timer(4.0).timeout
	await _foto("repro_fin")
	# mano
	await get_tree().create_timer(5.0).timeout
	lanzador.coger(20)
	lanzador.mano_externa = true
	await get_tree().create_timer(0.5).timeout
	await _foto("mano")
	lanzador.soltar(Vector3(10, 0, 5))
	await get_tree().create_timer(4.0).timeout
	await _foto("mano_suelta")
	get_tree().quit()
