extends RefCounted
## Generador de mundos con semilla (continentes, islas, valles, zonas montañosas y archipiélagos) de hasta 2048x2048.
## La geografía general (cordilleras continuas, valles, mesetas, costas con playa, ríos que nacen en las montañas y bajan
## siempre al mar, aldeas en llanos junto a ríos o costa y caminos que las unen evitando pendientes) sale de
## geografia.gd, un algoritmo portable que el launcher repite en JavaScript para la vista previa 2D. Aquí se le añade el
## detalle fino, el cauce y el valle de cada río, el aplanado de las aldeas, el nivelado de los caminos (con puentes en
## los cruces de ríos) y los datos del bosque (los árboles se generan por chunk al cargarlos).
## Uso: var res = GEN.generar(1234, {"ancho":128, "tipo":"continente"})
##   o en hilo: var g = GEN.new(); g.progreso.connect(...); g.terminado.connect(...); g.generar_async(1234, {...})
##   vista previa: var img: Image = GEN.vista_previa(1234, {"ancho":512, "tipo":"isla"}, 256)
## res = {"semilla","nombre","tipo","terreno":{...},"caminos":[...],"lugares":[...],"bosque":{...}}
## y GEN.construir_todo(padre, res) crea terreno + caminos + bosque como nodos.

const TERRENO := preload("res://scripts/mundo/terreno.gd")
const CAMINOS := preload("res://scripts/mundo/caminos.gd")
const VEG := preload("res://scripts/mundo/vegetacion.gd")
const GEO := preload("res://scripts/mundo/geografia.gd")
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

## Progreso de la generación (fracción 0..1 y qué está haciendo). Con generar_async se emite en el hilo principal.
signal progreso(fraccion: float, texto: String)
## Fin de generar_async: el resultado, o {} si se canceló.
signal terminado(res: Dictionary)

const TAM_MAX := 2048

var rng := RandomNumberGenerator.new()
var semilla: int = 1
var W: int = 128
var H: int = 128
var VW: int = 129
var VH: int = 129
var tipo: String = "continente"
var alt_max: float = 26.0
var yf := PackedFloat32Array()        ## alturas a tamaño completo
var rio_f := PackedByteArray()
var geo: RefCounted = null
var lugares: Array = []
var caminos: Array = []
var rios_datos: Array = []
var estilo_nombres: String = "fantasia"
var op: Dictionary = {}
var _rios_mundo: Array = []           ## [{"pts": PackedVector3Array (x, z, ancho), "ys": PackedFloat32Array}]
var _a_aplanar: Array = []
var _a_nivelar: Array = []
var _cancel: bool = false
var _en_hilo: bool = false
var _tarea: int = -1
var _esperada: bool = true
var _res_hilo: Dictionary = {}
var _t_ini: int = 0
var _tiempos: Dictionary = {}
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
	_prog(0.02, "Geografía")
	geo = GEO.new(semilla, op)
	W = geo.W
	H = geo.H
	VW = W + 1
	VH = H + 1
	tipo = geo.tipo
	alt_max = geo.alt_max
	var estilos := NM.keys()
	estilo_nombres = str(op.get("nombres", "auto"))
	if not NM.has(estilo_nombres):
		estilo_nombres = estilos[rng.randi() % estilos.size()]
	_a_aplanar = []
	_a_nivelar = []
	geo.calcular(true)
	if _cancel:
		return {}
	_marca("geografia")
	_prog(0.4, "Lugares")
	_lugares()
	_marca("lugares")
	_prog(0.46, "Relieve")
	_ampliar()
	if _cancel:
		return {}
	_marca("relieve")
	_prog(0.66, "Ríos")
	_preparar_rios()
	_prog(0.7, "Caminos")
	_preparar_caminos()
	if _cancel:
		return {}
	_marca("caminos")
	_prog(0.76, "Ríos, aldeas y caminos sobre el terreno")
	_aplicar_terreno()
	if _cancel:
		return {}
	_marca("terreno")
	_prog(0.88, "Vegetación")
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
		"semilla": semilla, "nombre": _nombre_mundo(), "tipo": tipo, "tamano": [W, H], "escala_calculo": 1,
		"terreno": terreno, "caminos": caminos, "lugares": lugares, "bosque": bosque, "tiempos": _tiempos,
	}


func _nombre_mundo() -> String:
	var par: Array = NM[estilo_nombres]
	var base := _cap(str(par[0][rng.randi() % par[0].size()]) + str(par[1][rng.randi() % par[1].size()]))
	if tipo == "archipielago":
		return ["Archipiélago de ", "Islas de ", "Mares de ", "Costas de "][rng.randi() % 4] + base
	return ["Reino de ", "Tierras de ", "Marcas de ", "Costa de "][rng.randi() % 4] + base


func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)


func _alt_f(x: float, z: float) -> float:
	x = clampf(x, 0.0, float(W))
	z = clampf(z, 0.0, float(H))
	var ix := mini(int(x), W - 1)
	var iz := mini(int(z), H - 1)
	var fx := x - ix
	var fz := z - iz
	var k := iz * VW + ix
	return lerpf(lerpf(yf[k], yf[k + 1], fx), lerpf(yf[k + VW], yf[k + VW + 1], fx), fz)


# ----------------------------------------------------------------------------------------------
# Lugares (posiciones de la geografía portable; aquí se les pone nombre y gancho)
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


func _lugares() -> void:
	lugares = []
	for p in geo.lugares:
		var t: String = p["tipo"]
		lugares.append({
			"id": p["id"], "tipo": t, "etiqueta": TL[t], "nombre": _nombre_lugar(t),
			"pos": [snappedf(p["x"], 0.1), snappedf(p["z"], 0.1)], "altura": 0.0,
			"peligro": rng.randi_range(7, 10) if t == "dragon" else rng.randi_range(1, 4 if (t == "city" or t == "town") else 9),
			"nota": _gancho(t),
		})
		if t == "city" or t == "town" or t == "castle":
			_a_aplanar.append({"pos": Vector2(p["x"], p["z"]), "r": {"city": 5.5, "town": 3.8, "castle": 4.2}[t]})


# ----------------------------------------------------------------------------------------------
# Del relieve macro al terreno completo
# ----------------------------------------------------------------------------------------------

## Reescala el relieve macro (bicúbico, nativo) y le añade detalle fino que se desvanece en la costa.
func _ampliar() -> void:
	var nm: int = geo.nxm * geo.nzm
	var base := PackedFloat32Array()
	base.resize(nm)
	for k in nm:
		base[k] = geo.y[k]
	var img := Image.create_from_data(geo.nxm, geo.nzm, false, Image.FORMAT_RF, base.to_byte_array())
	img.resize(VW, VH, Image.INTERPOLATE_CUBIC)
	yf = img.get_data().to_float32_array()
	img = null
	_prog(0.56, "Detalle fino")
	var r := FastNoiseLite.new()
	r.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	r.seed = semilla + 311
	r.frequency = 0.045
	r.fractal_type = FastNoiseLite.FRACTAL_FBM
	r.fractal_octaves = 3
	var ruido := r.get_image(VW, VH, false, false, true).get_data()
	var amp := (0.2 + 0.0035 * alt_max) * 2.0 / 255.0
	for k in VW * VH:
		var v := yf[k]
		if v > 0.0:
			yf[k] = v + (ruido[k] - 127.5) * amp * smoothstep(0.3, 2.5, v)


func _chaikin(p: PackedVector3Array, veces: int) -> PackedVector3Array:
	for _i in veces:
		if p.size() < 3:
			break
		var res := PackedVector3Array([p[0]])
		for j in p.size() - 1:
			res.append(p[j] * 0.75 + p[j + 1] * 0.25)
			res.append(p[j] * 0.25 + p[j + 1] * 0.75)
		res.append(p[p.size() - 1])
		p = res
	return p


## Ríos de la geografía a polilíneas de mundo suaves, con su altura de superficie siempre en descenso hasta el mar.
func _preparar_rios() -> void:
	_rios_mundo = []
	rios_datos = []
	var ancho_k: float = geo.ancho_mundo()
	for r in geo.rutas:
		var cel: PackedInt32Array = r["c"]
		var ws: PackedFloat64Array = r["ws"]
		var pts := PackedVector3Array()
		for i in cel.size():
			var q: Vector2 = geo.a_mundo(cel[i] % geo.nxm, cel[i] / geo.nxm)
			pts.append(Vector3(q.x, q.y, ws[i] * ancho_k))
		pts = _chaikin(pts, 2)
		var n := pts.size()
		# altura del terreno a lo largo del río, suavizada, y luego "corriente": nunca sube
		var hs := PackedFloat32Array()
		for p in pts:
			hs.append(_alt_f(p.x, p.y))
		var suave := hs.duplicate()
		var vent := 6
		for i in n:
			var s := 0.0
			var c := 0
			for o in range(-vent, vent + 1):
				var j := i + o
				if j >= 0 and j < n:
					s += hs[j]
					c += 1
			suave[i] = s / c
		var corriente := 1e9
		var ys := PackedFloat32Array()
		ys.resize(n)
		for i in n:
			corriente = minf(corriente, suave[i] - 0.3)
			ys[i] = maxf(corriente, 0.05)
		_rios_mundo.append({"pts": pts, "ys": ys})
		var puntos: Array = []
		var alturas: Array = []
		var anchos: Array = []
		var paso := maxi(1, int(round(1.6 / maxf(float(geo.celda.x) * 0.25, 0.05))))
		for i in range(0, n, paso):
			puntos.append([snappedf(pts[i].x, 0.01), snappedf(pts[i].y, 0.01)])
			alturas.append(snappedf(ys[i], 0.01))
			anchos.append(snappedf(pts[i].z, 0.01))
		if (n - 1) % paso != 0:
			puntos.append([snappedf(pts[n - 1].x, 0.01), snappedf(pts[n - 1].y, 0.01)])
			alturas.append(snappedf(ys[n - 1], 0.01))
			anchos.append(snappedf(pts[n - 1].z, 0.01))
		rios_datos.append({"puntos": puntos, "alturas": alturas, "anchos": anchos})


func _preparar_caminos() -> void:
	caminos = []
	_a_nivelar = []
	var mat := _mat_camino
	for v in geo.vias:
		var pts3 := PackedVector3Array()
		for q in v["pts"]:
			pts3.append(Vector3(q.x, q.y, 0.0))
		pts3 = _chaikin(pts3, 2)
		var ancho := 2.2 if bool(v["ciudad"]) else 1.8
		var pts := PackedVector2Array()
		for q in pts3:
			pts.append(Vector2(q.x, q.y))
		_a_nivelar.append({"pts": pts, "ancho": ancho})
		var lista: Array = []
		for q in pts:
			lista.append([snappedf(q.x, 0.01), snappedf(q.y, 0.01)])
		caminos.append({"puntos": lista, "mat": mat, "ancho": ancho, "desde": v["desde"], "hasta": v["hasta"]})


## Carva los ríos (cauce más valle suave), aplana los asentamientos, nivela los caminos y busca los puentes.
func _aplicar_terreno() -> void:
	rio_f = PackedByteArray()
	rio_f.resize(VW * VH)
	for rm in _rios_mundo:
		_carvar_ruta(rm["pts"], rm["ys"])
	for rd in rios_datos:
		for i in rd["puntos"].size():
			_marcar(rio_f, rd["puntos"][i][0], rd["puntos"][i][1], rd["anchos"][i] * 0.5 + 0.8)
	for q in _a_aplanar:
		_aplanar_lugar(q["pos"], float(q["r"]))
	for c in _a_nivelar:
		_nivelar(c["pts"], float(c["ancho"]))
	for p in lugares:
		p["altura"] = snappedf(_alt_f(p["pos"][0], p["pos"][1]), 0.01)
	for i in caminos.size():
		_puentes(caminos[i], _a_nivelar[i]["pts"])


func _marcar(mascara: PackedByteArray, cx: float, cz: float, r: float) -> void:
	for iz in range(maxi(0, floori(cz - r)), mini(H, ceili(cz + r)) + 1):
		for ix in range(maxi(0, floori(cx - r)), mini(W, ceili(cx + r)) + 1):
			if Vector2(ix - cx, iz - cz).length() <= r:
				mascara[iz * VW + ix] = 1


func _carvar_ruta(pts: PackedVector3Array, ys: PackedFloat32Array) -> void:
	var acum := 0.0
	var primero := true
	for i in pts.size():
		var p := pts[i]
		var r := p.z * 0.5 + 3.0 + minf(22.0, 8.0 + p.z * 1.5)
		if not primero:
			acum += Vector2(p.x - pts[i - 1].x, p.y - pts[i - 1].y).length()
			if acum < r * 0.3 and i < pts.size() - 1:
				continue
		acum = 0.0
		primero = false
		_carvar(p.x, p.y, ys[i], p.z)


func _carvar(cx: float, cz: float, superficie: float, ancho_rio: float) -> void:
	var cauce := superficie - 0.6 - 0.04 * ancho_rio
	var mitad := ancho_rio * 0.5
	var r := mitad + 3.0 + minf(22.0, 8.0 + ancho_rio * 1.5)
	for iz in range(maxi(0, floori(cz - r)), mini(H, ceili(cz + r)) + 1):
		for ix in range(maxi(0, floori(cx - r)), mini(W, ceili(cx + r)) + 1):
			var d := Vector2(ix - cx, iz - cz).length()
			if d > r:
				continue
			var k := iz * VW + ix
			var objetivo := cauce + maxf(0.0, d - mitad) * 0.45
			var peso := 1.0 - smoothstep(r * 0.5, r, d)
			yf[k] = minf(yf[k], lerpf(yf[k], objetivo, peso))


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


## Puentes: tramos del camino que cruzan el agua de un río. Se guardan en camino["puentes"] como
## {"a":[x,z], "b":[x,z], "ya", "yb", "ancho"} (extremos en las orillas, alturas del tablero).
func _puentes(camino: Dictionary, pts: PackedVector2Array) -> void:
	var puentes: Array = []
	var n := pts.size()
	var i := 0
	while i < n:
		var en_agua := rio_f[clampi(roundi(pts[i].y), 0, H) * VW + clampi(roundi(pts[i].x), 0, W)] == 1
		if not en_agua:
			i += 1
			continue
		var i0 := maxi(i - 1, 0)
		var j := i
		while j < n and rio_f[clampi(roundi(pts[j].y), 0, H) * VW + clampi(roundi(pts[j].x), 0, W)] == 1:
			j += 1
		var i1 := mini(j, n - 1)
		var a := pts[i0]
		var b := pts[i1]
		if a.distance_to(b) > 2.0:
			var ya := _alt_f(a.x, a.y)
			var yb := _alt_f(b.x, b.y)
			var deck := maxf(ya, yb) + 0.25
			puentes.append({"a": [snappedf(a.x, 0.01), snappedf(a.y, 0.01)], "b": [snappedf(b.x, 0.01), snappedf(b.y, 0.01)],
				"ya": snappedf(deck, 0.01), "yb": snappedf(deck, 0.01), "ancho": float(camino["ancho"])})
		i = j + 1
	if not puentes.is_empty():
		camino["puentes"] = puentes


# ----------------------------------------------------------------------------------------------
# Bosque (parámetros: los árboles se generan por chunk al cargarlos) y construcción
# ----------------------------------------------------------------------------------------------

func _bosque(densidad: float) -> Dictionary:
	if densidad <= 0.0:
		return {}
	return {"v": 2, "semilla": semilla, "si": geo.si, "ancho": W, "alto": H, "umbral": snappedf(geo.umbral_bosque, 0.0001),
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
# Vista previa 2D (misma geografía que el mundo; sin el detalle fino ni la erosión local)
# ----------------------------------------------------------------------------------------------

static func _linea(img: Image, a: Vector2, b: Vector2, col: Color, radio: float) -> void:
	var largo := a.distance_to(b)
	var pasos := maxi(1, int(ceil(largo)))
	for i in pasos + 1:
		var p := a.lerp(b, float(i) / pasos)
		_punto(img, p, col, radio)


static func _punto(img: Image, p: Vector2, col: Color, radio: float) -> void:
	var r := maxf(radio, 0.5)
	for iy in range(maxi(0, floori(p.y - r)), mini(img.get_height() - 1, ceili(p.y + r)) + 1):
		for ix in range(maxi(0, floori(p.x - r)), mini(img.get_width() - 1, ceili(p.x + r)) + 1):
			var d := Vector2(ix + 0.5 - p.x, iy + 0.5 - p.y).length()
			if d <= r:
				var base := img.get_pixel(ix, iy)
				var a := clampf(r + 0.5 - d, 0.0, 1.0) * col.a
				img.set_pixel(ix, iy, base.lerp(Color(col.r, col.g, col.b, 1.0), a))


## Mapa 2D coloreado del mundo que generaría esta semilla con estas opciones ({"ancho","alto","tipo","rios",...}):
## relieve sombreado, agua, bosques, ríos, caminos y aldeas. El lado largo mide tam_px píxeles. Unos 0,6 s a 256 px.
static func vista_previa(semilla_: int, opciones: Dictionary = {}, tam_px: int = 256) -> Image:
	var g = GEO.new(semilla_, opciones)
	g.calcular(true)
	var nx: int = g.nxm
	var nz: int = g.nzm
	var ymax := 1.0
	for v in g.y:
		ymax = maxf(ymax, v)
	var nieve := ymax * 0.74
	var linea_arb: float = g.alt_max * 0.62
	var base := Image.create(nx, nz, false, Image.FORMAT_RGB8)
	var umbral: float = g.umbral_bosque
	var hume := PackedFloat32Array()
	hume.resize((nx / 2 + 1) * (nz / 2 + 1))
	for j in range(0, nz, 2):
		for i in range(0, nx, 2):
			var wm: Vector2 = g.a_mundo(i, j)
			hume[(j / 2) * (nx / 2 + 1) + i / 2] = GEO.humedad(g.si, g.W, g.H, wm.x, wm.y)
	for j in nz:
		for i in nx:
			var k := j * nx + i
			var e: float = g.y[k]
			var col: Color
			if e <= 0.0:
				col = Color(0.30, 0.62, 0.68).lerp(Color(0.07, 0.20, 0.38), clampf(-e / 3.0, 0.0, 1.0))
			else:
				var gx: float = (g.y[mini(i + 1, nx - 1) + j * nx] - g.y[maxi(i - 1, 0) + j * nx]) / (2.0 * g.celda.x)
				var gz: float = (g.y[i + mini(j + 1, nz - 1) * nx] - g.y[i + maxi(j - 1, 0) * nx]) / (2.0 * g.celda.y)
				var pend := sqrt(gx * gx + gz * gz)
				col = Color(0.84, 0.77, 0.54)
				var pasto := smoothstep(1.0, 2.0, e)
				var verde := Color(0.42, 0.58, 0.27).lerp(Color(0.55, 0.55, 0.32), clampf(e / maxf(g.alt_max * 0.4, 1.0), 0.0, 1.0))
				col = col.lerp(verde, pasto)
				var bosque := smoothstep(umbral - 0.04, umbral + 0.1, hume[(j / 2) * (nx / 2 + 1) + i / 2])
				bosque *= (1.0 - smoothstep(0.3, 0.5, pend)) * smoothstep(1.4, 2.4, e) * (1.0 - smoothstep(linea_arb * 0.6, linea_arb, e))
				col = col.lerp(Color(0.16, 0.38, 0.19), bosque * 0.85)
				col = col.lerp(Color(0.52, 0.49, 0.46), smoothstep(0.35, 0.7, pend) + smoothstep(g.alt_max * 0.5, g.alt_max * 0.75, e) * 0.5)
				col = col.lerp(Color(0.95, 0.97, 1.0), smoothstep(nieve - 2.0, nieve + 2.0, e) * (1.0 - smoothstep(0.5, 0.9, pend)))
				# sombreado con luz del noroeste
				var luz := clampf(0.5 - (gx * 0.7 + gz * 0.7) * 3.2, 0.0, 1.0)
				col = Color(col.r, col.g, col.b).lerp(Color.BLACK, clampf(0.32 - luz * 0.5, 0.0, 0.4)) if luz < 0.64 else col.lerp(Color.WHITE, clampf((luz - 0.64) * 0.7, 0.0, 0.25))
			base.set_pixel(i, j, col)
	var tx := tam_px
	var tz := maxi(16, roundi(float(tam_px) * g.H / g.W))
	if g.H > g.W:
		tz = tam_px
		tx = maxi(16, roundi(float(tam_px) * g.W / g.H))
	base.resize(tx, tz, Image.INTERPOLATE_CUBIC)
	var img := base
	var sx: float = float(tx) / (g.W + 1)
	var sz: float = float(tz) / (g.H + 1)
	var kr := float(tam_px) / 256.0
	var ancho_k: float = g.ancho_mundo()
	for r in g.rutas:
		var cel: PackedInt32Array = r["c"]
		var ws: PackedFloat64Array = r["ws"]
		var pts := PackedVector3Array()
		for i in cel.size():
			var q: Vector2 = g.a_mundo(cel[i] % nx, cel[i] / nx)
			pts.append(Vector3((q.x + 0.5) * sx, (q.y + 0.5) * sz, ws[i]))
		pts = _chaikin_estatica(pts, 2)
		for i in pts.size() - 1:
			_linea(img, Vector2(pts[i].x, pts[i].y), Vector2(pts[i + 1].x, pts[i + 1].y), Color(0.16, 0.42, 0.78, 0.95), (0.45 + pts[i].z * 0.18) * kr)
	for v in g.vias:
		var pts := PackedVector3Array()
		for q in v["pts"]:
			pts.append(Vector3((q.x + 0.5) * sx, (q.y + 0.5) * sz, 0.0))
		pts = _chaikin_estatica(pts, 2)
		for i in pts.size() - 1:
			_linea(img, Vector2(pts[i].x, pts[i].y), Vector2(pts[i + 1].x, pts[i + 1].y), Color(0.45, 0.30, 0.16, 0.9), 0.5 * kr)
	for p in g.lugares:
		var c := Vector2((p["x"] + 0.5) * sx, (p["z"] + 0.5) * sz)
		match p["tipo"]:
			"city":
				_punto(img, c, Color(1, 1, 1, 1), 3.6 * kr)
				_punto(img, c, Color(0.62, 0.12, 0.14, 1), 2.6 * kr)
			"town":
				_punto(img, c, Color(1, 1, 1, 1), 2.8 * kr)
				_punto(img, c, Color(0.75, 0.2, 0.16, 1), 1.9 * kr)
			"castle":
				_punto(img, c, Color(1, 1, 1, 1), 3.0 * kr)
				_punto(img, c, Color(0.25, 0.2, 0.3, 1), 2.1 * kr)
			"dragon", "dungeon", "ruin":
				_punto(img, c, Color(0.1, 0.05, 0.05, 0.9), 1.3 * kr)
			_:
				_punto(img, c, Color(0.95, 0.8, 0.2, 0.9), 1.0 * kr)
	return img


static func _chaikin_estatica(p: PackedVector3Array, veces: int) -> PackedVector3Array:
	for _i in veces:
		if p.size() < 3:
			break
		var res := PackedVector3Array([p[0]])
		for j in p.size() - 1:
			res.append(p[j] * 0.75 + p[j + 1] * 0.25)
			res.append(p[j] * 0.25 + p[j + 1] * 0.75)
		res.append(p[p.size() - 1])
		p = res
	return p
