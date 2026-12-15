extends Node3D
## Prueba automática de los dados: tira muchas veces cada tipo y comprueba que el número anunciado es el que enseña el dado.
## Comprobaciones por tirada: el valor anunciado es el de la cara plana de arriba (abajo en el d4) con el dado ya quieto; un segundo
## después el dado sigue enseñando lo mismo; y quien la ve repetida por la red lee exactamente lo mismo.
## Que cada cara lleve el número de la tabla se mira con prueba_caras.tscn.
##   godot --headless --fixed-fps 60 --path juego res://escenas/prueba_dados_auto.tscn -- [--tipos=d6,d20] [--n=200] [--material=0]

const Mesa := preload("res://scripts/mesa/mesa.gd")
const Lanzador := preload("res://scripts/dados/lanzador.gd")
const CASOS := {"moneda": 2, "d3": 3, "d4": 4, "d6": 6, "d6puntos": 6, "d8": 8, "d10": 10, "d12": 12, "d20": 20, "d100": 100, "d100esfera": 100}

var mesa := Mesa.new()
var lanzador := Lanzador.new()
var _datos := {}


func _ready() -> void:
	Sonido.volumen = 0.0
	add_child(mesa)
	mesa.configurar(24, 16, null)
	lanzador.mostrar_bandeja = false
	mesa.add_child(lanzador)
	lanzador.tirada_hecha.connect(func(d: Dictionary) -> void: _datos = d)
	_guion.call_deferred()


func _leer(t) -> Array:
	return lanzador._calcular_resultados(t)


func _guion() -> void:
	var n := 200
	var tipos: Array = CASOS.keys()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--n="):
			n = int(a.trim_prefix("--n="))
		elif a.begins_with("--tipos="):
			tipos = a.trim_prefix("--tipos=").split(",")
		elif a.begins_with("--material="):
			lanzador.material_actual = int(a.trim_prefix("--material="))
	var fallos_tot := 0
	for tipo: String in tipos:
		lanzador.d6_puntos = tipo == "d6puntos"
		lanzador.d100_una_pieza = tipo == "d100esfera"
		var c: int = CASOS[tipo]
		var hechas := 0
		var fallos := 0
		var ladeados := 0
		var cuenta := {}
		while hechas < n:
			_datos = {}
			var k := mini(8, n - hechas)
			if not lanzador.tirar_formula("%dd%d" % [k, c], "Prueba"):
				print("FALLO: no acepta la fórmula")
				fallos += 1
				break
			var t = lanzador._tiradas[-1]
			while _datos.is_empty():
				await get_tree().physics_frame
			for d in t.dados:
				if d.planitud() < 0.985:
					ladeados += 1
			var dicho: Array = t.resultados.duplicate()
			for v in dicho:
				cuenta[int(v)] = int(cuenta.get(int(v), 0)) + 1
				if int(v) < 1 or int(v) > c:
					fallos += 1
			for i in 60:
				await get_tree().physics_frame
			if _leer(t) != dicho:
				fallos += 1
				print("  se movió: dijo %s, enseña %s" % [dicho, _leer(t)])
			# el otro jugador: misma tirada reproducida desde los datos de red
			lanzador.reproducir(JSON.parse_string(JSON.stringify(_datos)))
			var r = lanzador._tiradas[-1]
			lanzador._poner_frame(r, 1e6)
			if _leer(r) != dicho:
				fallos += 1
				print("  en red: dijo %s, ve %s" % [dicho, _leer(r)])
			for x in lanzador._tiradas.duplicate():
				lanzador._descartar(x)
			hechas += k
		fallos += ladeados
		fallos_tot += fallos
		print("%s %s: %d tiradas, %d fallos (%d ladeados), salen %d valores de %d" % ["OK" if fallos == 0 else "FALLO", tipo, hechas, fallos, ladeados, cuenta.size(), c])
	print("FIN fallos=", fallos_tot)
	get_tree().quit(1 if fallos_tot > 0 else 0)
