extends Node3D
## Prueba de lectura de dados: tira cada tipo 30 veces (tandas de 15, o de 10 d100 de dos piezas) y comprueba que los valores estén en rango;
## además tira uno solo de cada tipo y guarda una captura (/tmp/dado_<tipo>_<material>.png) para comparar el número
## leído con la cara de arriba. Con xvfb: godot --path juego escenas/prueba_tiradas.tscn -- [--tipos=d6,d20] [--una-pieza]
## Salida por consola: "OK tipo ..." o "FALLO ...".

const MESA := preload("res://scripts/mesa/mesa.gd")
const Lanzador := preload("res://scripts/dados/lanzador.gd")

# tipo -> [caras de la fórmula, d6 de puntos, d100 de una pieza]
const CASOS := {
	"moneda": [2, false, false], "d3": [3, false, false], "d4": [4, false, false], "d6": [6, false, false],
	"d6puntos": [6, true, false], "d8": [8, false, false], "d10": [10, false, false], "d12": [12, false, false],
	"d20": [20, false, false], "d100": [100, false, false], "d100esfera": [100, false, true],
}

var mesa: MESA = MESA.new()
var lanzador: Lanzador = Lanzador.new()
var ultima: Dictionary = {}
var fallos := 0


func _ready() -> void:
	Sonido.volumen = 0.0
	add_child(mesa)
	mesa.configurar(24, 16, load("res://arte/fondo_taberna.webp") as Texture2D)
	lanzador.mostrar_bandeja = false
	mesa.add_child(lanzador)
	lanzador.quien = "Prueba"
	lanzador.tirada_hecha.connect(func(d: Dictionary) -> void: ultima = d)
	_guion.call_deferred()


func _tirar(formula: String) -> Dictionary:
	ultima = {}
	if not lanzador.tirar_formula(formula, "Prueba"):
		return {}
	var t0 := Time.get_ticks_msec()
	while ultima.is_empty() and Time.get_ticks_msec() - t0 < 60000:
		await get_tree().process_frame
	return ultima


func _guion() -> void:
	var tipos: Array = CASOS.keys()
	var filtro := ""
	var una_pieza_global := "--una-pieza" in OS.get_cmdline_user_args()
	var cien := "--cien" in OS.get_cmdline_user_args()   ## 100 tiradas por tipo
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tipos="):
			filtro = a.trim_prefix("--tipos=")
	if filtro != "":
		tipos = filtro.split(",")
	mesa.camara.zoom = 6.0
	mesa.camara.objetivo = Vector3(12, 0, 8)
	if "--varios" in OS.get_cmdline_user_args():
		for f: String in ["1d4+1d6+1d8+1d10+1d12+1d20", "1d100", "8d6+4"]:
			ultima = {}
			await _tirar(f)
			await get_tree().create_timer(0.5).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("/tmp/varios_%s.png" % f.replace("+", "_"))
			print("varios ", f, " ", ultima.get("resultados"))
		get_tree().quit()
		return
	if "--caida" in OS.get_cmdline_user_args():
		# dados cayendo de cada material: /tmp/caida_<material>.png
		for m in 4:
			lanzador.material_actual = m
			lanzador.tirar_formula("2d20+1d6+1d8", "Prueba")
			await get_tree().create_timer(0.62).timeout
			lanzador._capa.visible = false
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("/tmp/caida_%s.png" % lanzador.Dado.MATERIALES[m])
			lanzador._capa.visible = true
			ultima = {}
			while ultima.is_empty():
				await get_tree().process_frame
			await get_tree().create_timer(0.3).timeout
		get_tree().quit()
		return
	var i := 0
	for tipo in tipos:
		var caso: Array = CASOS[tipo]
		var c: int = caso[0]
		lanzador.d6_puntos = caso[1]
		lanzador.d100_una_pieza = caso[2] or (una_pieza_global and tipo == "d100esfera")
		lanzador.material_actual = i % 4
		i += 1
		var vistos := {}
		var raros := 0
		var dos_piezas := c == 100 and not lanzador.d100_una_pieza
		var por_tanda := 10 if dos_piezas else 15      # máximo 20 cuerpos a la vez
		for tanda in ((10 if dos_piezas else 7) if cien else (3 if dos_piezas else 2)):
			var d := await _tirar("%dd%d" % [por_tanda, c])
			if d.is_empty():
				print("FALLO ", tipo, ": la tirada no termina")
				fallos += 1
				continue
			for v in d["resultados"]:
				vistos[int(v)] = true
				if int(v) < 1 or int(v) > c:
					raros += 1
		var d1 := await _tirar("1d%d" % c)
		await get_tree().create_timer(0.35).timeout
		lanzador._capa.visible = false      # sin el número grande del aviso, para ver el dado
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var mat: String = lanzador.Dado.MATERIALES[lanzador.material_actual]
		var ruta := "/tmp/dado_%s_%s.png" % [tipo, mat]
		get_viewport().get_texture().get_image().save_png(ruta)
		lanzador._capa.visible = true
		var estado := "OK" if raros == 0 and not d1.is_empty() else "FALLO"
		if estado == "FALLO":
			fallos += 1
		print("%s %s: tiradas hechas, %d valores distintos, fuera de rango %d, captura %s con valor %s" % [estado, tipo, vistos.size(), raros, ruta, str(d1.get("resultados", []))])
		await get_tree().create_timer(0.2).timeout
	print("FIN fallos=", fallos)
	get_tree().quit()
