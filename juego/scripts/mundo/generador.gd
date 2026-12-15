extends RefCounted
## Generador de mundos con semilla, portado y ampliado desde el Atlas de Aventuras (luckicla/MapGenerator).
## Del Atlas se conserva: ruido fractal (fbm) + crestas, máscara continente/isla, nivel del mar por cuantil,
## lugares con puntuación (agua cerca, montañas, bosques), nombres por estilo y ganchos de aventura, caminos entre aldeas.
## Novedades: relieve 3D real con erosión, hidrología (ríos que bajan al mar o al lago), caminos con A* que evitan
## pendientes, bosques como datos para MultiMesh.
##
## Tipos: continente, isla, valle, montanoso y archipielago (isla central grande y 3-6 continentes o islas alrededor).
## Tamaños hasta 2048x2048: por encima de ~384 el cálculo va a menor resolución y se reescala (ver RES_CALCULO).
## Uso: var res = GEN.generar(1234, {"ancho":128, "tipo":"continente"})
##   o en hilo: var g = GEN.new(); g.progreso.connect(...); g.terminado.connect(...); g.generar_async(1234, {...})
## res = {"semilla","nombre","tipo","terreno":{...},"caminos":[...],"lugares":[...],"bosque":{...}}
## y GEN.construir_todo(padre, res) crea terreno + caminos + bosque como nodos.

const TERRENO := preload("res://scripts/mundo/terreno.gd")
const CAMINOS := preload("res://scripts/mundo/caminos.gd")
const VEG := preload("res://scripts/mundo/vegetacion.gd")
const ESC_M := 0.6667   ## modelos en metros -> casillas (1 casilla = 1,5 m)

const NM := {
	"fantasia": [["Ael", "Bel", "Bran", "Dun", "Eld", "Fal", "Gal", "Grim", "Kael", "Mor", "Nor", "Rav", "Thal", "Val"],
		["dor", "fall", "gard", "haven", "mere", "moor", "reach", "spire", "watch", "wick", "wyn", "oria"]],
	"elfico": [["Ael", "Ari", "Cele", "Eli", "Fael", "Ithil", "Loth", "Mira", "Nim", "Syla", "Tira", "Vana"],
		["anor", "ara", "driel", "loth", "lume", "riel", "thalas", "wen", "wyn"]],
	"nordico": [["Bjorn", "Draug", "Eik", "Frost", "Gald", "Hrafn", "Jarn", "Kald", "Runa", "Skal", "Storm", "Ulf"],
		["berg", "dal", "fjord", "gard", "heim", "holm", "mark", "vik", "skar", "fell"]],
	"arabe": [["Akh", "Amar", "Az", "Bah", "Dar", "Far", "Jaz", "Khar", "Nad", "Qas", "Rah", "Zul"],
		["abad", "akh", "al", "esh", "hara", "im", "ir", "qad", "sara"]],
	"celta": [["Aver", "Bran", "Caer", "Celyn", "Dun", "Eira", "Glen", "Llan", "Morna", "Pen", "Rhos", "Taran"],
		["bryn", "combe", "dun", "mere", "more", "rath", "wick", "wen", "wych", "yr"]],
}
const TL := {"city": "Ciudad", "town": "Pueblo", "castle": "Castillo", "ruin": "Ruinas", "dungeon": "Mazmorra",
	"dragon": "Guarida de monstruo", "treasure": "Tesoro", "landmark": "Lugar singular"}
const HK := {
	"s": ["Alguien roba provisiones y el alcalde culpa a los forasteros.", "Una familia noble oculta un pacto con una facción rival.",
		"Los vecinos hablan de luces extrañas junto al cementerio.", "Se busca escolta para una caravana por territorio peligroso.",
		"Un posadero guarda un mapa que no sabe leer."],
	"d": ["Una cripta sellada: algo golpea desde dentro cada luna nueva.", "Un culto usa estas galerías para sus rituales.",
		"Trampas antiguas protegen una reliquia de la que nadie habla.", "Goblins y kobolds se disputan la entrada."],
	"g": ["Una criatura ancestral duerme sobre un tesoro. Las huellas sugieren que no está sola.", "Los pastores desaparecen cada vez que cae la niebla."],
	"t": ["Un cofre enterrado bajo una piedra marcada con un símbolo.", "Una bolsa con monedas y una carta que compromete a un noble."],
	"l": ["Los viajeros dejan ofrendas aquí antes de seguir camino.", "Un lugar donde los mapas no coinciden con el terreno."],
}
const PALABRAS_ARBOL := ["tree", "arbol", "árbol", "pine", "pino", "spruce", "fir", "birch", "oak", "abeto", "roble", "conifer", "poplar", "willow", "maple", "beech"]
const PALABRAS_ROCA := ["rock", "roca", "boulder", "stone", "piedra", "cliff"]

## Montículo binario (cola de prioridad mínima).
class Monton:
	var k := PackedFloat32Array()
	var v := PackedInt32Array()
	var n: int = 0
	var ultima: float = 0.0

	func vacio() -> bool:
		return n == 0

	func meter(clave: float, id: int) -> void:
		if n >= k.size():
			k.resize(maxi(64, n * 2))
			v.resize(maxi(64, n * 2))
		var i := n
		n += 1
		while i > 0:
			var p := (i - 1) >> 1
			if k[p] <= clave:
				break
			k[i] = k[p]
			v[i] = v[p]
			i = p
		k[i] = clave
		v[i] = id

	func sacar() -> int:
		var arriba := v[0]
		ultima = k[0]
		n -= 1
		if n > 0:
			var clave := k[n]
			var id := v[n]
			var i := 0
			while true:
				var c := 2 * i + 1
				if c >= n:
					break
				if c + 1 < n and k[c + 1] < k[c]:
					c += 1
				if k[c] >= clave:
					break
				k[i] = k[c]
				v[i] = v[c]
				i = c
			k[i] = clave
			v[i] = id
		return arriba



## Progreso de la generación (fracción 0..1 y qué está haciendo). Con generar_async se emite en el hilo principal.
signal progreso(fraccion: float, texto: String)
## Fin de generar_async: el resultado, o {} si se canceló.
signal terminado(res: Dictionary)

## Tamaño máximo de un lado (casillas) y lado máximo de la rejilla de cálculo: por encima se calcula a menor
## resolución (relieve, erosión, hidrología, lugares y caminos) y se reescala con detalle fino añadido.
const TAM_MAX := 2048
const RES_CALCULO := 384

var rng := RandomNumberGenerator.new()
var semilla: int = 1
## Tamaño completo (casillas) y su rejilla de vértices.
var W: int = 128
var H: int = 128
var VW: int = 129
var VH: int = 129
## Rejilla de cálculo (menor en mundos grandes): w x h celdas, vw x vh vértices, f casillas por celda.
var f: int = 1
var w: int = 128
var h: int = 128
var vw: int = 129
var vh: int = 129
var tipo: String = "continente"
var alt_max: float = 26.0
var y := PackedFloat32Array()         ## alturas de la rejilla de cálculo
var yf := PackedFloat32Array()        ## alturas a tamaño completo
var filled := PackedFloat32Array()
var dirs := PackedInt32Array()
var orden := PackedInt32Array()
var acc := PackedFloat32Array()
var rio_mask := PackedByteArray()     ## rejilla de cálculo
var rio_f := PackedByteArray()        ## tamaño completo
var comp := PackedInt32Array()        ## componente de tierra de cada celda de cálculo
var rios_datos: Array = []
var lugares: Array = []
var caminos: Array = []
var estilo_nombres: String = "fantasia"
var op: Dictionary = {}
var _n_hum: FastNoiseLite
var _a_carvar: Array = []
var _a_aplanar: Array = []
var _a_nivelar: Array = []
var _cancel: bool = false
var _en_hilo: bool = false
var _tarea: int = -1
var _esperada: bool = true
var _res_hilo: Dictionary = {}
var _t_ini: int = 0
var _tiempos: Dictionary = {}
var _blobs: Array = []
var _mat_camino: String = ""


static func generar(semilla_: int, opciones: Dictionary = {}) -> Dictionary:
	var g = new()
	return g._generar(semilla_, opciones)


## Genera en un hilo de fondo: el juego no se congela. Conectar progreso(fraccion, texto) y terminado(res).
## Mantener una referencia al generador hasta que acabe. cancelar() lo para (terminado llega con {}).
func generar_async(semilla_: int, opciones: Dictionary = {}) -> void:
	_cancel = false
	_mat_camino = _material_camino()   # Recursos solo se toca desde el hilo principal
	_en_hilo = true
	_tarea = WorkerThreadPool.add_task(_hilo.bind(semilla_, opciones), false, "generador_mundo")
	_esperada = false
	# si el juego se cierra a mitad, se cancela y se espera al hilo (si no, el motor se cae al salir)
	var arbol := Engine.get_main_loop() as SceneTree
	if arbol != null and not arbol.root.tree_exiting.is_connected(_al_salir):
		arbol.root.tree_exiting.connect(_al_salir)


func cancelar() -> void:
	_cancel = true


func _hilo(semilla_: int, opciones: Dictionary) -> void:
	_res_hilo = _generar(semilla_, opciones)
	call_deferred("_fin_hilo")


func _al_salir() -> void:
	_cancel = true
	if _tarea >= 0 and not _esperada:
		_esperada = true
		WorkerThreadPool.wait_for_task_completion(_tarea)


func _fin_hilo() -> void:
	if not _esperada:
		_esperada = true
		WorkerThreadPool.wait_for_task_completion(_tarea)
	_en_hilo = false
	terminado.emit(_res_hilo)


func _prog(fr: float, texto: String) -> void:
	if _en_hilo:
		call_deferred("emit_signal", "progreso", fr, texto)
	else:
		progreso.emit(fr, texto)


func _marca(nombre: String) -> void:
	_tiempos[nombre] = Time.get_ticks_msec() - _t_ini


func _generar(semilla_: int, opciones: Dictionary) -> Dictionary:
	if not _en_hilo:
		_mat_camino = _material_camino()
	_t_ini = Time.get_ticks_msec()
	semilla = semilla_
	op = opciones
	rng.seed = semilla
	W = clampi(snappedi(int(op.get("ancho", 128)), 8), 32, TAM_MAX)
	H = clampi(snappedi(int(op.get("alto", W)), 8), 32, TAM_MAX)
	VW = W + 1
	VH = H + 1
	f = 1
	while maxi(W, H) / f > RES_CALCULO:
		f *= 2
	vw = ceili(float(VW) / f)
	vh = ceili(float(VH) / f)
	w = vw - 1
	h = vh - 1
	tipo = str(op.get("tipo", "continente")).to_lower().replace("ñ", "n").replace("á", "a").replace("í", "i")
	if not ["continente", "isla", "valle", "montanoso", "archipielago"].has(tipo):
		tipo = "continente"
	var factor := {"continente": 0.15, "isla": 0.13, "valle": 0.17, "montanoso": 0.22, "archipielago": 0.07}[tipo] as float
	alt_max = maxf(W, H) * factor * float(op.get("altura", 1.0))
	if maxf(W, H) > 320.0:
		alt_max = minf(alt_max, 100.0 * float(op.get("altura", 1.0)))
	var estilos := NM.keys()
	estilo_nombres = str(op.get("nombres", "auto"))
	if not NM.has(estilo_nombres):
		estilo_nombres = estilos[rng.randi() % estilos.size()]
	_n_hum = _ruido(semilla + 99, 4)
	_a_carvar = []
	_a_aplanar = []
	_a_nivelar = []
	_prog(0.02, "Relieve")
	_alturas()
	if _cancel:
		return {}
	_suavizar(2 if f <= 2 else 1)
	_marca("relieve")
	_prog(0.12, "Erosión")
	_erosion(clampf(float(op.get("erosion", 0.6)), 0.0, 1.0))
	if _cancel:
		return {}
	_marca("erosion")
	_prog(0.34, "Hidrología")
	_hidrologia()
	if _cancel:
		return {}
	_marca("hidrologia")
	_prog(0.42, "Ríos")
	_rios(clampf(float(op.get("rios", 0.5)), 0.0, 1.0))
	_prog(0.48, "Lugares")
	_lugares(clampf(float(op.get("aldeas", 0.5)), 0.0, 1.0), clampf(float(op.get("aventuras", 0.5)), 0.0, 1.0))
	if _cancel:
		return {}
	_marca("lugares")
	_prog(0.54, "Caminos")
	_componentes()
	_caminos()
	if _cancel:
		return {}
	_marca("caminos")
	_prog(0.66, "Ampliando el relieve")
	_ampliar()
	if _cancel:
		return {}
	_marca("ampliar")
	_prog(0.78, "Ríos, aldeas y caminos sobre el terreno")
	_aplicar_terreno()
	if _cancel:
		return {}
	_marca("terreno")
	_prog(0.86, "Vegetación")
	var bosque := _bosque(clampf(float(op.get("bosque", 0.5)), 0.0, 1.0))
	_prog(0.9, "Guardando datos")
	var terreno := {
		"activo": true, "res": 1, "fmt": 2, "ancho": W, "alto": H,
		"capas": "", "agua": 0.0, "nieve": snappedf(_max_y() * 0.74, 0.1), "rios": rios_datos,
	}
	terreno.merge(TERRENO.comprimir_alturas(yf))
	_marca("serializar")
	_prog(1.0, "Listo")
	_tiempos["total"] = Time.get_ticks_msec() - _t_ini
	return {
		"semilla": semilla, "nombre": _nombre_mundo(), "tipo": tipo, "tamano": [W, H], "escala_calculo": f,
		"terreno": terreno, "caminos": caminos, "lugares": lugares, "bosque": bosque, "tiempos": _tiempos,
	}


func _ruido(s: int, octavas: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = s
	n.frequency = 1.0
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octavas
	return n


func _nombre_mundo() -> String:
	var par: Array = NM[estilo_nombres]
	var base := _cap(str(par[0][rng.randi() % par[0].size()]) + str(par[1][rng.randi() % par[1].size()]))
	if tipo == "archipielago":
		return ["Archipiélago de ", "Islas de ", "Mares de ", "Costas de "][rng.randi() % 4] + base
	return ["Reino de ", "Tierras de ", "Marcas de ", "Costa de "][rng.randi() % 4] + base


func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)


# ----------------------------------------------------------------------------------------------
# Relieve (en la rejilla de cálculo)
# ----------------------------------------------------------------------------------------------

## Coordenada de mundo (casillas) del vértice i de la rejilla de cálculo. Con f = 1 es la identidad.
func _mx(i: float) -> float:
	return (i + 0.5) * f - 0.5


func _idx(ix: int, iz: int) -> int:
	return iz * vw + ix


func _alt(x: float, z: float) -> float:
	x = clampf(x, 0.0, float(w))
	z = clampf(z, 0.0, float(h))
	var ix := mini(int(x), w - 1)
	var iz := mini(int(z), h - 1)
	var fx := x - ix
	var fz := z - iz
	var k := iz * vw + ix
	return lerpf(lerpf(y[k], y[k + 1], fx), lerpf(y[k + vw], y[k + vw + 1], fx), fz)


## Pendiente por casilla de mundo (no por celda de cálculo).
func _pend(x: float, z: float) -> float:
	var gx := _alt(x + 1.0, z) - _alt(x - 1.0, z)
	var gz := _alt(x, z + 1.0) - _alt(x, z - 1.0)
	return sqrt(gx * gx + gz * gz) * 0.5 / f


func _alt_f(x: float, z: float) -> float:
	x = clampf(x, 0.0, float(W))
	z = clampf(z, 0.0, float(H))
	var ix := mini(int(x), W - 1)
	var iz := mini(int(z), H - 1)
	var fx := x - ix
	var fz := z - iz
	var k := iz * VW + ix
	return lerpf(lerpf(yf[k], yf[k + 1], fx), lerpf(yf[k + VW], yf[k + VW + 1], fx), fz)


## Islas del archipiélago: una central grande y de 3 a 6 continentes o islas alrededor, con mar entre ellos.
## Coordenadas en unidades del lado menor del mundo, con el origen en el centro.
func _crear_blobs() -> void:
	_blobs = []
	var r0 := rng.randf_range(0.18, 0.22)
	var c0 := Vector2(rng.randf_range(-0.03, 0.03), rng.randf_range(-0.03, 0.03))
	_blobs.append({"c": c0, "rx": r0 * rng.randf_range(1.0, 1.15), "rz": r0, "rot": rng.randf() * PI})
	var n := 3 + rng.randi() % 4
	var a0 := rng.randf() * TAU
	var grandes := 0
	var mn := float(mini(W, H))
	var semi := Vector2(0.5 * W / mn, 0.5 * H / mn)
	for i in n:
		var ang := a0 + (i + 0.5 + rng.randf_range(-0.3, 0.3)) * TAU / n
		var r := rng.randf_range(0.075, 0.12)
		if r > 0.105:
			grandes += 1
			if grandes > 2:
				r = 0.085
		var dir := Vector2(cos(ang), sin(ang))
		var d := r0 + r + rng.randf_range(0.055, 0.1)
		# que quepa dentro del mapa en esa dirección
		var tope := minf(semi.x / maxf(absf(dir.x), 0.001), semi.y / maxf(absf(dir.y), 0.001)) - r * 1.35 - 0.03
		d = minf(d, tope)
		if d < r0 + r * 0.9:
			r = maxf(0.05, (d - r0) / 1.1)
		_blobs.append({"c": c0 + dir * d, "rx": r * rng.randf_range(1.0, 1.3), "rz": r, "rot": rng.randf() * PI})


func _mascara_blobs(px: float, pz: float) -> float:
	var m := -2.0
	for b in _blobs:
		var c: Vector2 = b["c"]
		var dx := px - c.x
		var dz := pz - c.y
		var cr := cos(float(b["rot"]))
		var sr := sin(float(b["rot"]))
		var ux := (dx * cr + dz * sr) / float(b["rx"])
		var uz := (-dx * sr + dz * cr) / float(b["rz"])
		m = maxf(m, 1.0 - sqrt(ux * ux + uz * uz))
	return m


func _alturas() -> void:
	var n_b := _ruido(semilla, 5)
	var n_r := _ruido(semilla + 50, 4)
	var n_d := _ruido(semilla + 71, 3)
	var n_w := _ruido(semilla + 13, 2)
	var sx := float(W) / float(H)
	var mn := float(mini(W, H))
	var m := clampf(float(op.get("montanas", {"continente": 0.5, "isla": 0.5, "valle": 0.6, "montanoso": 1.0, "archipielago": 0.55}[tipo])), 0.0, 1.0)
	var hh := PackedFloat32Array()
	var det := PackedFloat32Array()
	hh.resize(vw * vh)
	det.resize(vw * vh)
	var fr := 2.4 if tipo == "isla" else 1.5
	# mundos grandes: más detalle en el relieve (las formas no crecen con el mapa)
	var k_esc := clampf(float(maxi(W, H)) / 384.0, 1.0, 5.0) if tipo == "archipielago" else 1.0
	var warp := 0.075 if tipo == "archipielago" else 0.045
	if tipo == "archipielago":
		_crear_blobs()
	var borde_w := maxf(8.0, 0.02 * maxf(W, H))
	for j in vh:
		var zw := _mx(j)
		var nz := zw / H
		for i in vw:
			var xw := _mx(i)
			var nx := xw / W
			var wx := nx + warp * n_w.get_noise_2d(nx * 3.0, nz * 3.0)
			var wz := nz + warp * n_w.get_noise_2d(nx * 3.0 + 31.7, nz * 3.0 + 11.3)
			var base := 0.5 + 0.5 * n_b.get_noise_2d(wx * 2.2 * sx * fr * k_esc, wz * 2.2 * fr * k_esc)
			var cresta := 1.0 - absf(n_r.get_noise_2d(wx * 5.0 * sx * k_esc, wz * 5.0 * k_esc))
			var d := Vector2((nx - 0.5) * 2.0, (nz - 0.5) * 2.0).length()
			var v := 0.0
			match tipo:
				"continente":
					v = base * 0.7 + cresta * 0.18 * (0.4 + m * 1.5) + (1.0 - pow(d, 2.3) * 0.95) * 0.5
				"isla":
					v = base * 0.7 + cresta * 0.18 * (0.4 + m * 1.5) + (1.0 - pow(d, 1.5) * 0.8) * 0.22
				"valle":
					var anillo := smoothstep(0.18, 0.85, d)
					v = base * 0.3 + cresta * (0.15 + m * 0.4) * (0.2 + anillo) + anillo * 0.8
				"archipielago":
					var ms := clampf(_mascara_blobs((wx - 0.5) * W / mn, (wz - 0.5) * H / mn), -0.35, 1.0)
					var tf := smoothstep(0.0, 0.7, ms)
					v = base * 0.5 * (0.35 + tf) + ms * 0.6 + cresta * (0.1 + m * 0.45) * tf * tf + tf * 0.1
				_:
					v = base * 0.5 + cresta * (0.3 + m * 0.35) + 0.2
			var k := j * vw + i
			if tipo == "continente" or tipo == "isla" or tipo == "archipielago":
				var borde := minf(minf(xw, zw), minf(W - xw, H - zw))
				if borde < borde_w:
					v -= (1.0 - borde / borde_w) * 0.4
			hh[k] = v
			det[k] = 1.0 - absf(n_d.get_noise_2d(wx * 7.0 * sx * k_esc, wz * 7.0 * k_esc))
	var tierra := float(op.get("tierra", {"continente": 0.58, "isla": 0.36, "valle": 0.87, "montanoso": 0.92, "archipielago": 0.34}[tipo]))
	var orden_h := hh.duplicate()
	orden_h.sort()
	var mar := orden_h[clampi(int((1.0 - tierra) * (orden_h.size() - 1)), 0, orden_h.size() - 1)]
	var hmax := orden_h[orden_h.size() - 1]
	y.resize(vw * vh)
	for k in hh.size():
		var t := hh[k] - mar
		if t >= 0.0:
			var u := t / maxf(hmax - mar, 0.0001)
			y[k] = 0.9 * smoothstep(0.0, 0.04, u) + alt_max * pow(u, 1.35) * (0.8 + 0.3 * det[k] * det[k])
		else:
			y[k] = t * 18.0 - minf(-t * 60.0, 1.0) * 0.7


func _suavizar(veces: int) -> void:
	for _i in veces:
		var c := y.duplicate()
		for j in range(1, vh - 1):
			for i in range(1, vw - 1):
				var k := j * vw + i
				y[k] = c[k] * 0.5 + (c[k - 1] + c[k + 1] + c[k - vw] + c[k + vw]) * 0.125


func _erosion(intensidad: float) -> void:
	if intensidad <= 0.0:
		return
	# se erosiona "como si f = 1": las alturas se dividen entre f para que las pendientes por celda sean las de siempre
	if f > 1:
		for k in y.size():
			y[k] /= f
	var gotas := mini(int(w * h * 1.4 * intensidad), 140000)
	var inercia := 0.05
	var capacidad := 4.0
	var deposito := 0.3
	var erosiona := 0.25
	var evap := 0.02
	var grav := 4.0
	for _g in gotas:
		if (_g & 2047) == 0:
			if _cancel:
				return
			_prog(0.12 + 0.22 * float(_g) / maxf(gotas, 1), "Erosión")
		var px := rng.randf_range(2.0, w - 3.0)
		var pz := rng.randf_range(2.0, h - 3.0)
		var dx := 0.0
		var dz := 0.0
		var vel := 1.0
		var agua := 1.0
		var sed := 0.0
		for _s in 30:
			var ix := int(px)
			var iz := int(pz)
			var fx := px - ix
			var fz := pz - iz
			var k := iz * vw + ix
			var h00 := y[k]
			var h10 := y[k + 1]
			var h01 := y[k + vw]
			var h11 := y[k + vw + 1]
			var gx := (h10 - h00) * (1.0 - fz) + (h11 - h01) * fz
			var gz := (h01 - h00) * (1.0 - fx) + (h11 - h10) * fx
			dx = dx * inercia - gx * (1.0 - inercia)
			dz = dz * inercia - gz * (1.0 - inercia)
			var l := sqrt(dx * dx + dz * dz)
			if l < 0.00001:
				break
			dx /= l
			dz /= l
			var h_ant := h00 * (1.0 - fx) * (1.0 - fz) + h10 * fx * (1.0 - fz) + h01 * (1.0 - fx) * fz + h11 * fx * fz
			var nx := px + dx
			var nz := pz + dz
			if nx < 2.0 or nx >= w - 2.0 or nz < 2.0 or nz >= h - 2.0:
				break
			var h_nuevo := _alt(nx, nz)
			var dh := h_nuevo - h_ant
			var cap := maxf(-dh, 0.01) * vel * agua * capacidad
			if sed > cap or dh > 0.0:
				var dep := minf(dh, sed) if dh > 0.0 else (sed - cap) * deposito
				sed -= dep
				y[k] += dep * (1.0 - fx) * (1.0 - fz)
				y[k + 1] += dep * fx * (1.0 - fz)
				y[k + vw] += dep * (1.0 - fx) * fz
				y[k + vw + 1] += dep * fx * fz
			else:
				var er := minf((cap - sed) * erosiona, -dh)
				# se reparte por un vecindario de 3x3 para no cavar pozos
				var cx := int(px + 0.5)
				var cz := int(pz + 0.5)
				var tot := 0.0
				var pesos: Array[float] = []
				for oz in range(-1, 2):
					for ox in range(-1, 2):
						var pw := maxf(0.0, 1.6 - Vector2(cx + ox - px, cz + oz - pz).length())
						pesos.append(pw)
						tot += pw
				if tot > 0.0:
					var q := 0
					for oz in range(-1, 2):
						for ox in range(-1, 2):
							y[(cz + oz) * vw + cx + ox] -= er * pesos[q] / tot
							q += 1
				sed += er
			vel = sqrt(maxf(vel * vel - dh * grav, 0.0))
			agua *= 1.0 - evap
			px = nx
			pz = nz
	# erosión térmica: desmorona lo más vertical
	var talud := 1.7
	var suelo := 0.5 / f
	for _it in 3:
		for j in range(1, vh - 1):
			for i in range(1, vw - 1):
				var k := j * vw + i
				if y[k] < suelo:
					continue
				for o in [1, vw]:
					var dd := y[k] - y[k + o]
					if absf(dd) > talud:
						var mv := (absf(dd) - talud) * 0.25
						if dd > 0.0:
							y[k] -= mv
							y[k + o] += mv
						else:
							y[k] += mv
							y[k + o] -= mv
	if f > 1:
		for k in y.size():
			y[k] *= f


# ----------------------------------------------------------------------------------------------
# Hidrología y ríos (rejilla de cálculo)
# ----------------------------------------------------------------------------------------------

func _hidrologia() -> void:
	var n := vw * vh
	filled = y.duplicate()
	dirs.resize(n)
	dirs.fill(-1)
	orden = PackedInt32Array()
	var vis := PackedByteArray()
	vis.resize(n)
	var mh := Monton.new()
	for j in vh:
		for i in vw:
			var k := j * vw + i
			if i == 0 or j == 0 or i == w or j == h or y[k] <= 0.0:
				vis[k] = 1
				mh.meter(y[k], k)
	var cuenta := 0
	while not mh.vacio():
		cuenta += 1
		if (cuenta & 16383) == 0 and _cancel:
			return
		var k := mh.sacar()
		orden.append(k)
		var ix := k % vw
		var iz := k / vw
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var nx := ix + dx
				var nz := iz + dz
				if nx < 0 or nx >= vw or nz < 0 or nz >= vh:
					continue
				var q := nz * vw + nx
				if vis[q] == 1:
					continue
				vis[q] = 1
				filled[q] = maxf(y[q], filled[k] + 0.002 / f)
				dirs[q] = k
				mh.meter(filled[q], q)
	acc.resize(n)
	acc.fill(1.0)
	for t in range(orden.size() - 1, -1, -1):
		var k := orden[t]
		if dirs[k] >= 0:
			acc[dirs[k]] += acc[k]


func _rios(cantidad: float) -> void:
	rio_mask.resize(vw * vh)
	rio_mask.fill(0)
	rios_datos = []
	if cantidad <= 0.0:
		return
	# umbral de cuenca relativo a la tierra firme (un continente ocupa ~58% del mapa)
	var tierra_n := 0
	for k in vw * vh:
		if y[k] > 0.4:
			tierra_n += 1
	var n_celdas := float(tierra_n) / 0.58
	var umbral := maxf(30.0, n_celdas * 0.011 / (0.3 + cantidad * 1.4))
	var en_rio := PackedByteArray()
	en_rio.resize(vw * vh)
	var tiene_arriba := PackedByteArray()
	tiene_arriba.resize(vw * vh)
	for k in vw * vh:
		if acc[k] >= umbral and y[k] > 0.4:
			en_rio[k] = 1
	for k in vw * vh:
		if en_rio[k] == 1 and dirs[k] >= 0:
			tiene_arriba[dirs[k]] = 1
	var cabezas: Array = []
	for k in vw * vh:
		if en_rio[k] == 1 and tiene_arriba[k] == 0:
			cabezas.append(k)
	var visitado := PackedByteArray()
	visitado.resize(vw * vh)
	var rutas: Array = []
	for cab in cabezas:
		var ruta := PackedInt32Array([cab])
		var c: int = cab
		visitado[c] = 1
		while true:
			var nx := dirs[c]
			if nx < 0:
				break
			ruta.append(nx)
			if visitado[nx] == 1 or y[nx] <= 0.0:
				break
			visitado[nx] = 1
			c = nx
		if ruta.size() >= 8:
			rutas.append(ruta)
	var ancho_k := sqrt(float(f))   ## en mundos grandes los ríos son más anchos (casillas)
	for ruta in rutas:
		var np: int = ruta.size()
		var xs := PackedFloat32Array()
		var zs := PackedFloat32Array()
		var ys := PackedFloat32Array()
		var ws := PackedFloat32Array()
		for k in ruta:
			xs.append(k % vw)
			zs.append(k / vw)
			ys.append(filled[k])
			ws.append(minf(4.2, 1.0 + sqrt(acc[k] / umbral) * 0.55) * ancho_k)
		for _p in 2:
			var xs2 := xs.duplicate()
			var zs2 := zs.duplicate()
			for i in range(1, np - 1):
				xs2[i] = (xs[i - 1] + xs[i] * 2.0 + xs[i + 1]) * 0.25
				zs2[i] = (zs[i - 1] + zs[i] * 2.0 + zs[i + 1]) * 0.25
			xs = xs2
			zs = zs2
		var corriente := 1e9
		for i in np:
			corriente = minf(corriente, ys[i])
			ys[i] = maxf(corriente, 0.05)
		# a coordenadas de mundo
		for i in np:
			_marcar(rio_mask, xs[i], zs[i], maxf(1.0, (ws[i] * 0.5 + 0.8) / f), vw, w, h)
			xs[i] = _mx(xs[i])
			zs[i] = _mx(zs[i])
		_a_carvar.append({"xs": xs, "zs": zs, "ys": ys, "ws": ws})
		var pts: Array = []
		var alts: Array = []
		var anchos: Array = []
		for i in range(0, np, 2):
			pts.append([snappedf(xs[i], 0.01), snappedf(zs[i], 0.01)])
			alts.append(snappedf(ys[i], 0.01))
			anchos.append(snappedf(ws[i], 0.01))
		var ult: int = np - 1
		if (np - 1) % 2 != 0:
			pts.append([snappedf(xs[ult], 0.01), snappedf(zs[ult], 0.01)])
			alts.append(snappedf(ys[ult], 0.01))
			anchos.append(snappedf(ws[ult], 0.01))
		rios_datos.append({"puntos": pts, "alturas": alts, "anchos": anchos})


## Marca un círculo en una máscara de vw_ columnas (celdas mw_ x mh_).
func _marcar(mascara: PackedByteArray, cx: float, cz: float, r: float, vw_: int, mw_: int, mh_: int) -> void:
	for iz in range(maxi(0, floori(cz - r)), mini(mh_, ceili(cz + r)) + 1):
		for ix in range(maxi(0, floori(cx - r)), mini(mw_, ceili(cx + r)) + 1):
			if Vector2(ix - cx, iz - cz).length() <= r:
				mascara[iz * vw_ + ix] = 1


# ----------------------------------------------------------------------------------------------
# Lugares (rejilla de cálculo; las posiciones pasan a mundo al final)
# ----------------------------------------------------------------------------------------------

func _pick(a: Array) -> Variant:
	return a[rng.randi() % a.size()]


func _nombre_lugar(t: String) -> String:
	var par: Array = NM[estilo_nombres]
	var base := _cap(str(_pick(par[0])) + str(_pick(par[1])))
	match t:
		"ruin":
			return "Ruinas de " + base
		"dungeon":
			return str(_pick(["Cripta de ", "Cavernas de ", "Mazmorra de "])) + base
		"castle":
			return str(_pick(["Castillo de ", "Fortaleza de "])) + base
		"dragon":
			return "Guarida de " + base
		"treasure":
			return "Tesoro de " + base
		"landmark":
			return str(_pick(["Piedras de ", "Faro de ", "Roble de "])) + base
	return base


func _gancho(t: String) -> String:
	var clave := {"city": "s", "town": "s", "castle": "s", "ruin": "d", "dungeon": "d", "dragon": "g", "treasure": "t", "landmark": "l"}[t] as String
	return str(_pick(HK[clave]))


func _cerca_agua(x: float, z: float) -> bool:
	for a in 8:
		var ang := a * TAU / 8.0
		for r in [3.0, 5.5]:
			var px: float = x + cos(ang) * r
			var pz: float = z + sin(ang) * r
			if _alt(px, pz) <= 0.0:
				return true
			var ix := clampi(roundi(px), 0, w)
			var iz := clampi(roundi(pz), 0, h)
			if rio_mask[iz * vw + ix] == 1:
				return true
	return false


func _hume(x: float, z: float) -> float:
	var sx := float(W) / float(H)
	return 0.5 + 0.5 * _n_hum.get_noise_2d(x / W * 4.0 * sx + 7.0, z / H * 4.0 + 7.0)


func _punto_lugar(t: String) -> Variant:
	var dmin := {"city": 0.11, "town": 0.055, "castle": 0.08}.get(t, 0.03) as float
	dmin *= maxf(w, h)
	var mejor: Variant = null
	var mejor_p := -9.0
	var mont := alt_max * 0.55
	for _i in 70:
		var x := rng.randf_range(5.0, w - 5.0)
		var z := rng.randf_range(5.0, h - 5.0)
		var e := _alt(x, z)
		if e < 0.9:
			continue
		var cerca := false
		for p in lugares:
			if Vector2(p["pos"][0] - x, p["pos"][1] - z).length() < dmin:
				cerca = true
				break
		if cerca:
			continue
		if rio_mask[roundi(z) * vw + roundi(x)] == 1:
			continue
		var pend := _pend(x, z)
		var monta := e > mont
		var wx := _mx(x)
		var wz := _mx(z)
		var bosque := _hume(wx, wz) > 0.62
		var p := rng.randf() * 0.5
		match t:
			"city", "town":
				if pend > 0.55:
					continue
				p += (1.0 if _cerca_agua(x, z) else 0.0) + (-2.0 if monta else 0.0) + (-0.5 if bosque else 0.0)
			"dragon":
				p += 2.0 if monta else (1.0 if e > mont * 0.6 else 0.0)
			"ruin", "dungeon":
				p += 1.0 if (monta or bosque) else 0.0
			"castle":
				if pend > 0.7:
					continue
				p += 0.6 if e > 4.0 else 0.0
		if p > mejor_p:
			mejor_p = p
			mejor = Vector2(x, z)
	return mejor


func _anadir_lugar(t: String) -> void:
	var pt: Variant = _punto_lugar(t)
	if pt == null:
		return
	var v := pt as Vector2
	lugares.append({
		"id": "p%d" % (lugares.size() + 1), "tipo": t, "etiqueta": TL[t], "nombre": _nombre_lugar(t),
		"pos": [snappedf(v.x, 0.1), snappedf(v.y, 0.1)], "altura": 0.0,
		"peligro": rng.randi_range(7, 10) if t == "dragon" else rng.randi_range(1, 4 if (t == "city" or t == "town") else 9),
		"nota": _gancho(t),
	})
	if t == "city" or t == "town" or t == "castle":
		_a_aplanar.append({"pos": v, "r": {"city": 5.5, "town": 3.8, "castle": 4.2}[t]})


func _lugares(aldeas: float, aventuras: float) -> void:
	lugares = []
	var escala := minf(float(W * H) / (128.0 * 128.0), 49.0)   # en mundos enormes no crece sin fin
	var civ := int(round((2.0 + aldeas * 8.0) * sqrt(escala)))
	var adv := int(round((2.0 + aventuras * 8.0) * sqrt(escala)))
	var espec := [["city", int(round(civ * 0.35))], ["town", civ * 2], ["castle", int(round(civ * 0.3))],
		["ruin", adv], ["dungeon", int(round(adv * 0.6))], ["dragon", int(round(adv * 0.3))],
		["treasure", adv], ["landmark", int(round(adv * 0.5))]]
	if aldeas <= 0.0:
		espec[0][1] = 0
		espec[1][1] = 0
		espec[2][1] = 0
	for e in espec:
		for _i in int(e[1]):
			if _cancel:
				return
			_anadir_lugar(e[0])


# ----------------------------------------------------------------------------------------------
# Caminos (A* en la rejilla de cálculo)
# ----------------------------------------------------------------------------------------------

## Etiqueta cada isla o continente: no se intenta un camino entre componentes distintos (el A* recorrería toda la isla en vano).
func _componentes() -> void:
	var n := vw * vh
	comp.resize(n)
	comp.fill(-1)
	var etiqueta := 0
	var pila := PackedInt32Array()
	for s in n:
		if comp[s] != -1 or y[s] < 0.3:
			continue
		comp[s] = etiqueta
		pila.append(s)
		while not pila.is_empty():
			var k: int = pila[pila.size() - 1]
			pila.resize(pila.size() - 1)
			var ix := k % vw
			var iz := k / vw
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					var nx := ix + dx
					var nz := iz + dz
					if nx < 1 or nx >= w or nz < 1 or nz >= h:
						continue
					var q := nz * vw + nx
					if comp[q] == -1 and y[q] >= 0.3:
						comp[q] = etiqueta
						pila.append(q)
		etiqueta += 1


func _astar(a: int, b: int) -> PackedInt32Array:
	var n := vw * vh
	var g := PackedFloat32Array()
	g.resize(n)
	g.fill(1e20)
	var vino := PackedInt32Array()
	vino.resize(n)
	vino.fill(-1)
	var mh := Monton.new()
	var bx := b % vw
	var bz := b / vw
	g[a] = 0.0
	mh.meter(0.0, a)
	var hecho := false
	var iter := 0
	while not mh.vacio():
		iter += 1
		if (iter & 8191) == 0 and _cancel:
			break
		var k := mh.sacar()
		if k == b:
			hecho = true
			break
		var ix := k % vw
		var iz := k / vw
		var gk := g[k]
		if mh.ultima > gk + Vector2(ix - bx, iz - bz).length() + 0.01:
			continue
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dz == 0:
					continue
				var nx := ix + dx
				var nz := iz + dz
				if nx < 1 or nx >= w or nz < 1 or nz >= h:
					continue
				var q := nz * vw + nx
				if y[q] < 0.3:
					continue
				var paso := 1.4142 if (dx != 0 and dz != 0) else 1.0
				var pend := absf(y[q] - y[k]) / paso / f
				var coste := paso * (1.0 + 12.0 * pend * pend + 0.6 * maxf(0.0, pend - 0.7) * 6.0)
				if rio_mask[q] == 1:
					coste += 5.0
				var ng := gk + coste
				if ng < g[q]:
					g[q] = ng
					vino[q] = k
					mh.meter(ng + Vector2(nx - bx, nz - bz).length(), q)
	var ruta := PackedInt32Array()
	if not hecho:
		return ruta
	var c := b
	while c != -1:
		ruta.append(c)
		c = vino[c]
	ruta.reverse()
	return ruta


func _chaikin(p: PackedVector2Array, veces: int) -> PackedVector2Array:
	for _i in veces:
		if p.size() < 3:
			break
		var r := PackedVector2Array([p[0]])
		for j in p.size() - 1:
			r.append(p[j] * 0.75 + p[j + 1] * 0.25)
			r.append(p[j] * 0.25 + p[j + 1] * 0.75)
		r.append(p[p.size() - 1])
		p = r
	return p


func _caminos() -> void:
	caminos = []
	var mat := _mat_camino
	var asent: Array = []
	for p in lugares:
		if p["tipo"] == "city" or p["tipo"] == "town" or p["tipo"] == "castle":
			asent.append(p)
	var maxd := maxf(w, h) * 0.4
	var hechos := {}
	for i in asent.size():
		if _cancel:
			return
		var a: Dictionary = asent[i]
		var previos: Array = asent.slice(0, i)
		previos.sort_custom(func(u, v) -> bool:
			return Vector2(u["pos"][0] - a["pos"][0], u["pos"][1] - a["pos"][1]).length() < Vector2(v["pos"][0] - a["pos"][0], v["pos"][1] - a["pos"][1]).length())
		var n := 0
		var tope := 2 if a["tipo"] == "city" else 1
		for b in previos:
			var dist := Vector2(a["pos"][0] - b["pos"][0], a["pos"][1] - b["pos"][1]).length()
			if n >= tope or dist > maxd:
				break
			var clave: String = str(a["id"]) + "-" + str(b["id"])
			if hechos.has(clave):
				continue
			var ia := roundi(a["pos"][1]) * vw + roundi(a["pos"][0])
			var ib := roundi(b["pos"][1]) * vw + roundi(b["pos"][0])
			if comp[ia] < 0 or comp[ia] != comp[ib]:
				continue   # otra isla: no hay camino por tierra
			var ruta := _astar(ia, ib)
			if ruta.size() < 3 or ruta.size() > dist * 2.6:
				continue
			hechos[clave] = true
			n += 1
			var pts := PackedVector2Array()
			pts.append(Vector2(_mx(a["pos"][0]), _mx(a["pos"][1])))
			for t in range(2, ruta.size() - 2, 2):
				pts.append(Vector2(_mx(ruta[t] % vw), _mx(ruta[t] / vw)))
			pts.append(Vector2(_mx(b["pos"][0]), _mx(b["pos"][1])))
			pts = _chaikin(pts, 2)
			var ancho := 2.2 if (a["tipo"] == "city" or b["tipo"] == "city") else 1.8
			_a_nivelar.append({"pts": pts, "ancho": ancho})
			var lista: Array = []
			for q in pts:
				lista.append([snappedf(q.x, 0.01), snappedf(q.y, 0.01)])
			caminos.append({"puntos": lista, "mat": mat, "ancho": ancho, "desde": a["id"], "hasta": b["id"]})
	# posiciones de los lugares a coordenadas de mundo
	for p in lugares:
		p["pos"] = [snappedf(_mx(p["pos"][0]), 0.1), snappedf(_mx(p["pos"][1]), 0.1)]
	for q in _a_aplanar:
		q["pos"] = Vector2(_mx(q["pos"].x), _mx(q["pos"].y))


func _material_camino() -> String:
	var rec := _recursos()
	if rec != null and rec.has_method("materiales"):
		var lista = rec.call("materiales", "camino")
		if lista is Array and not lista.is_empty():
			return str(lista[0].get("id", ""))
	return ""


static func _recursos() -> Node:
	var arbol := Engine.get_main_loop() as SceneTree
	return arbol.root.get_node_or_null("Recursos") if arbol else null


# ----------------------------------------------------------------------------------------------
# De la rejilla de cálculo al terreno completo, y trabajos locales a tamaño completo
# ----------------------------------------------------------------------------------------------

## Reescala el relieve (bicúbico, nativo) y le añade detalle fino. Con f = 1 no hay nada que reescalar.
func _ampliar() -> void:
	if f == 1:
		yf = y.duplicate()
		return
	var img := Image.create_from_data(vw, vh, false, Image.FORMAT_RF, y.to_byte_array())
	var nw := vw * f
	var nh := vh * f
	img.resize(nw, nh, Image.INTERPOLATE_CUBIC)
	var grande := img.get_data().to_float32_array()
	img = null
	yf = PackedFloat32Array()
	yf.resize(VW * VH)
	for j in VH:
		var fila := grande.slice(j * nw, j * nw + VW)
		for i in VW:
			yf[j * VW + i] = fila[i]
	_prog(0.72, "Detalle fino")
	# detalle: ruido fractal a tamaño completo (nativo, rápido) solo en tierra firme
	var r := FastNoiseLite.new()
	r.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	r.seed = semilla + 311
	r.frequency = 0.06
	r.fractal_type = FastNoiseLite.FRACTAL_FBM
	r.fractal_octaves = 4
	var ruido := r.get_image(VW, VH, false, false, true).get_data()
	var amp := (0.012 * alt_max + 0.25) * 2.0 / 255.0
	for k in VW * VH:
		var v := yf[k]
		if v > 0.2:
			yf[k] = v + (ruido[k] - 127.5) * amp * smoothstep(0.2, 2.5, v)


## Carva los ríos, aplana los asentamientos y nivela los caminos (a tamaño completo).
func _aplicar_terreno() -> void:
	rio_f = PackedByteArray()
	rio_f.resize(VW * VH)
	for rd in _a_carvar:
		var xs: PackedFloat32Array = rd["xs"]
		var zs: PackedFloat32Array = rd["zs"]
		var ys: PackedFloat32Array = rd["ys"]
		var ws: PackedFloat32Array = rd["ws"]
		for i in xs.size():
			_carvar(xs[i], zs[i], ys[i], ws[i])
	for r in rios_datos:
		for i in r["puntos"].size():
			_marcar(rio_f, r["puntos"][i][0], r["puntos"][i][1], r["anchos"][i] * 0.5 + 0.8, VW, W, H)
	for q in _a_aplanar:
		_aplanar_lugar(q["pos"], float(q["r"]))
	for c in _a_nivelar:
		_nivelar(c["pts"], float(c["ancho"]))
	for p in lugares:
		p["altura"] = snappedf(_alt_f(p["pos"][0], p["pos"][1]), 0.01)


func _carvar(cx: float, cz: float, superficie: float, ancho_rio: float) -> void:
	var cauce := superficie - 0.6 - 0.04 * ancho_rio
	var r := ancho_rio * 0.5 + 2.4
	for iz in range(maxi(0, floori(cz - r)), mini(H, ceili(cz + r)) + 1):
		for ix in range(maxi(0, floori(cx - r)), mini(W, ceili(cx + r)) + 1):
			var d := Vector2(ix - cx, iz - cz).length()
			if d > r:
				continue
			var peso := 1.0 - smoothstep(ancho_rio * 0.45, r, d)
			var k := iz * VW + ix
			yf[k] = minf(yf[k], lerpf(yf[k], cauce, peso))


func _aplanar_lugar(c: Vector2, r: float) -> void:
	var s := 0.0
	var q := 0
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			s += _alt_f(c.x + dx, c.y + dz)
			q += 1
	var objetivo := s / q
	var re := r + 3.0
	for iz in range(maxi(0, floori(c.y - re)), mini(H, ceili(c.y + re)) + 1):
		for ix in range(maxi(0, floori(c.x - re)), mini(W, ceili(c.x + re)) + 1):
			var d := Vector2(ix - c.x, iz - c.y).length()
			if d > re:
				continue
			var k := iz * VW + ix
			yf[k] = lerpf(yf[k], objetivo, 1.0 - smoothstep(r, re, d))


func _nivelar(p: PackedVector2Array, ancho: float) -> void:
	var n := p.size()
	var hs := PackedFloat32Array()
	for q in p:
		hs.append(_alt_f(q.x, q.y))
	var suave := hs.duplicate()
	for i in n:
		var s := 0.0
		var c := 0
		for o in range(-4, 5):
			var j := i + o
			if j >= 0 and j < n:
				s += hs[j]
				c += 1
		suave[i] = s / c
	var r := ancho * 0.5 + 2.2
	for i in n:
		var cx := p[i].x
		var cz := p[i].y
		for iz in range(maxi(0, floori(cz - r)), mini(H, ceili(cz + r)) + 1):
			for ix in range(maxi(0, floori(cx - r)), mini(W, ceili(cx + r)) + 1):
				var k := iz * VW + ix
				if rio_f[k] == 1:
					continue
				var d := Vector2(ix - cx, iz - cz).length()
				if d > r:
					continue
				var peso := (1.0 - smoothstep(ancho * 0.5, r, d)) * 0.55
				yf[k] = lerpf(yf[k], suave[i], peso)


# ----------------------------------------------------------------------------------------------
# Bosque (parámetros: los árboles se generan por chunk al cargarlos) y construcción
# ----------------------------------------------------------------------------------------------

func _bosque(densidad: float) -> Dictionary:
	if densidad <= 0.0:
		return {}
	# umbral de humedad por cuantil sobre tierra firme
	var hums := PackedFloat32Array()
	for k in range(0, vw * vh, 3):
		if y[k] > 0.9:
			hums.append(_hume(_mx(k % vw), _mx(k / vw)))
	if hums.is_empty():
		return {}
	hums.sort()
	var umbral := hums[clampi(int((1.0 - densidad * 0.75) * (hums.size() - 1)), 0, hums.size() - 1)]
	return {"v": 2, "semilla": semilla, "ancho": W, "alto": H, "umbral": snappedf(umbral, 0.0001),
		"linea": snappedf(alt_max * 0.62, 0.01), "paso": snappedf(lerpf(2.8, 1.35, densidad), 0.01), "densidad": densidad}


## Crea terreno, caminos y bosque como nodos hijos de "padre". Devuelve {"terreno","caminos","bosque"}.
## "bosque" es el nodo de vegetación (streaming por chunks con impostores).
static func construir_todo(padre: Node3D, res: Dictionary, calidad: int = 1) -> Dictionary:
	var t := TERRENO.new()
	t.name = "Terreno"
	padre.add_child(t)
	t.calidad = calidad
	t.cargar(res["terreno"])
	var c := CAMINOS.new()
	c.name = "Caminos"
	padre.add_child(c)
	c.distancia_max = t.radio_vista * TERRENO.NIEBLA_FIN if maxi(t.ancho, t.alto) > 400 else 0.0
	c.set_niebla(t.niebla_rango())
	c.construir(res.get("caminos", []), t)
	var b := construir_bosque(padre, res.get("bosque", {}), t, calidad, {"caminos": res.get("caminos", []), "lugares": res.get("lugares", [])})
	return {"terreno": t, "caminos": c, "bosque": b}


## Vegetación del mundo: devuelve el nodo (vacío si no hay Recursos, modelos o datos de bosque).
static func construir_bosque(padre: Node3D, bosque: Dictionary, terreno: Object, calidad: int = 1, extras: Dictionary = {}) -> Node3D:
	var v := VEG.new()
	v.name = "Bosque"
	padre.add_child(v)
	v.iniciar(bosque, terreno, calidad, extras)
	return v


func _max_y() -> float:
	var m := 1.0
	for v in yf:
		m = maxf(m, v)
	return m
