extends RefCounted
## Generador de mundos con semilla, portado y ampliado desde el Atlas de Aventuras (luckicla/MapGenerator).
## Del Atlas se conserva: ruido fractal (fbm) + crestas, máscara continente/isla, nivel del mar por cuantil,
## lugares con puntuación (agua cerca, montañas, bosques), nombres por estilo y ganchos de aventura, caminos entre aldeas.
## Novedades: relieve 3D real con erosión, hidrología (ríos que bajan al mar o al lago), caminos con A* que evitan
## pendientes, bosques como datos para MultiMesh.
##
## Uso: var res = GEN.generar(1234, {"ancho":128, "tipo":"continente"})
## res = {"semilla","nombre","tipo","terreno":{...},"caminos":[...],"lugares":[...],"bosque":{...}}
## y GEN.construir_todo(padre, res) crea terreno + caminos + bosque como nodos.

const TERRENO := preload("res://scripts/mundo/terreno.gd")
const CAMINOS := preload("res://scripts/mundo/caminos.gd")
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


var rng := RandomNumberGenerator.new()
var semilla: int = 1
var w: int = 128
var h: int = 128
var vw: int = 129
var vh: int = 129
var tipo: String = "continente"
var alt_max: float = 26.0
var y := PackedFloat32Array()
var filled := PackedFloat32Array()
var dirs := PackedInt32Array()
var orden := PackedInt32Array()
var acc := PackedFloat32Array()
var rio_mask := PackedByteArray()
var ocupado := PackedByteArray()
var rios_datos: Array = []
var lugares: Array = []
var caminos: Array = []
var estilo_nombres: String = "fantasia"
var op: Dictionary = {}
var _n_hum: FastNoiseLite


static func generar(semilla_: int, opciones: Dictionary = {}) -> Dictionary:
	var g = new()
	return g._generar(semilla_, opciones)


func _generar(semilla_: int, opciones: Dictionary) -> Dictionary:
	semilla = semilla_
	op = opciones
	rng.seed = semilla
	w = clampi(snappedi(int(op.get("ancho", 128)), 8), 32, 320)
	h = clampi(snappedi(int(op.get("alto", w)), 8), 32, 320)
	vw = w + 1
	vh = h + 1
	tipo = str(op.get("tipo", "continente")).to_lower().replace("ñ", "n").replace("á", "a")
	if not ["continente", "isla", "valle", "montanoso"].has(tipo):
		tipo = "continente"
	var factor := {"continente": 0.15, "isla": 0.13, "valle": 0.17, "montanoso": 0.22}[tipo] as float
	alt_max = maxf(w, h) * factor * float(op.get("altura", 1.0))
	var estilos := NM.keys()
	estilo_nombres = str(op.get("nombres", "auto"))
	if not NM.has(estilo_nombres):
		estilo_nombres = estilos[rng.randi() % estilos.size()]
	_n_hum = _ruido(semilla + 99, 4)
	_alturas()
	_suavizar(2)
	_erosion(clampf(float(op.get("erosion", 0.6)), 0.0, 1.0))
	_hidrologia()
	_rios(clampf(float(op.get("rios", 0.5)), 0.0, 1.0))
	_lugares(clampf(float(op.get("aldeas", 0.5)), 0.0, 1.0), clampf(float(op.get("aventuras", 0.5)), 0.0, 1.0))
	_caminos()
	var bosque := _bosque(clampf(float(op.get("bosque", 0.5)), 0.0, 1.0))
	var terreno := {
		"activo": true, "res": 1, "ancho": w, "alto": h,
		"alturas": Marshalls.raw_to_base64(y.to_byte_array()),
		"capas": "", "agua": 0.0, "nieve": snappedf(_max_y() * 0.74, 0.1), "rios": rios_datos,
	}
	return {
		"semilla": semilla, "nombre": _nombre_mundo(), "tipo": tipo, "tamano": [w, h],
		"terreno": terreno, "caminos": caminos, "lugares": lugares, "bosque": bosque,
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
	return ["Reino de ", "Tierras de ", "Marcas de ", "Costa de "][rng.randi() % 4] + base


func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)


# ----------------------------------------------------------------------------------------------
# Relieve
# ----------------------------------------------------------------------------------------------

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


func _pend(x: float, z: float) -> float:
	var gx := _alt(x + 1.0, z) - _alt(x - 1.0, z)
	var gz := _alt(x, z + 1.0) - _alt(x, z - 1.0)
	return sqrt(gx * gx + gz * gz) * 0.5


func _alturas() -> void:
	var n_b := _ruido(semilla, 5)
	var n_r := _ruido(semilla + 50, 4)
	var n_d := _ruido(semilla + 71, 3)
	var n_w := _ruido(semilla + 13, 2)
	var sx := float(w) / float(h)
	var m := clampf(float(op.get("montanas", {"continente": 0.5, "isla": 0.5, "valle": 0.6, "montanoso": 1.0}[tipo])), 0.0, 1.0)
	var hh := PackedFloat32Array()
	var det := PackedFloat32Array()
	hh.resize(vw * vh)
	det.resize(vw * vh)
	var f := 2.4 if tipo == "isla" else 1.5
	for j in vh:
		var nz := float(j) / h
		for i in vw:
			var nx := float(i) / w
			var wx := nx + 0.045 * n_w.get_noise_2d(nx * 3.0, nz * 3.0)
			var wz := nz + 0.045 * n_w.get_noise_2d(nx * 3.0 + 31.7, nz * 3.0 + 11.3)
			var base := 0.5 + 0.5 * n_b.get_noise_2d(wx * 2.2 * sx * f, wz * 2.2 * f)
			var cresta := 1.0 - absf(n_r.get_noise_2d(wx * 5.0 * sx, wz * 5.0))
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
				_:
					v = base * 0.5 + cresta * (0.3 + m * 0.35) + 0.2
			var k := j * vw + i
			if tipo == "continente" or tipo == "isla":
				var borde := minf(minf(i, j), minf(w - i, h - j))
				if borde < 8.0:
					v -= (1.0 - borde / 8.0) * 0.4
			hh[k] = v
			det[k] = 1.0 - absf(n_d.get_noise_2d(wx * 7.0 * sx, wz * 7.0))
	var tierra := float(op.get("tierra", {"continente": 0.58, "isla": 0.36, "valle": 0.87, "montanoso": 0.92}[tipo]))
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
	var gotas := int(w * h * 1.4 * intensidad)
	var inercia := 0.05
	var capacidad := 4.0
	var deposito := 0.3
	var erosiona := 0.25
	var evap := 0.02
	var grav := 4.0
	for _g in gotas:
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
	for _it in 3:
		for j in range(1, vh - 1):
			for i in range(1, vw - 1):
				var k := j * vw + i
				if y[k] < 0.5:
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


# ----------------------------------------------------------------------------------------------
# Hidrología y ríos
# ----------------------------------------------------------------------------------------------

func _vecinos8(k: int) -> PackedInt32Array:
	var r := PackedInt32Array()
	var ix := k % vw
	var iz := k / vw
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dz == 0:
				continue
			var nx := ix + dx
			var nz := iz + dz
			if nx >= 0 and nx < vw and nz >= 0 and nz < vh:
				r.append(nz * vw + nx)
	return r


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
	while not mh.vacio():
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
				filled[q] = maxf(y[q], filled[k] + 0.002)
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
	var n_celdas := float(w * h)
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
			ws.append(minf(4.2, 1.0 + sqrt(acc[k] / umbral) * 0.55))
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
		# se carva el cauce
		for i in np:
			_carvar(xs[i], zs[i], ys[i], ws[i])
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
	# tras carvar, se marcan las casillas de río
	for r in rios_datos:
		for i in r["puntos"].size():
			_marcar(rio_mask, r["puntos"][i][0], r["puntos"][i][1], r["anchos"][i] * 0.5 + 0.8)


func _carvar(cx: float, cz: float, superficie: float, ancho_rio: float) -> void:
	var cauce := superficie - 0.6 - 0.04 * ancho_rio
	var r := ancho_rio * 0.5 + 2.4
	for iz in range(maxi(0, floori(cz - r)), mini(h, ceili(cz + r)) + 1):
		for ix in range(maxi(0, floori(cx - r)), mini(w, ceili(cx + r)) + 1):
			var d := Vector2(ix - cx, iz - cz).length()
			if d > r:
				continue
			var peso := 1.0 - smoothstep(ancho_rio * 0.45, r, d)
			var k := iz * vw + ix
			y[k] = minf(y[k], lerpf(y[k], cauce, peso))


func _marcar(mascara: PackedByteArray, cx: float, cz: float, r: float) -> void:
	for iz in range(maxi(0, floori(cz - r)), mini(h, ceili(cz + r)) + 1):
		for ix in range(maxi(0, floori(cx - r)), mini(w, ceili(cx + r)) + 1):
			if Vector2(ix - cx, iz - cz).length() <= r:
				mascara[iz * vw + ix] = 1


# ----------------------------------------------------------------------------------------------
# Lugares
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
	var sx := float(w) / float(h)
	return 0.5 + 0.5 * _n_hum.get_noise_2d(x / w * 4.0 * sx + 7.0, z / h * 4.0 + 7.0)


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
		var bosque := _hume(x, z) > 0.62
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
		"pos": [snappedf(v.x, 0.1), snappedf(v.y, 0.1)], "altura": snappedf(_alt(v.x, v.y), 0.01),
		"peligro": rng.randi_range(7, 10) if t == "dragon" else rng.randi_range(1, 4 if (t == "city" or t == "town") else 9),
		"nota": _gancho(t),
	})
	if t == "city" or t == "town" or t == "castle":
		_aplanar_lugar(v, {"city": 5.5, "town": 3.8, "castle": 4.2}[t])


func _aplanar_lugar(c: Vector2, r: float) -> void:
	var s := 0.0
	var q := 0
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			s += _alt(c.x + dx, c.y + dz)
			q += 1
	var objetivo := s / q
	var re := r + 3.0
	for iz in range(maxi(0, floori(c.y - re)), mini(h, ceili(c.y + re)) + 1):
		for ix in range(maxi(0, floori(c.x - re)), mini(w, ceili(c.x + re)) + 1):
			var d := Vector2(ix - c.x, iz - c.y).length()
			if d > re:
				continue
			var k := iz * vw + ix
			y[k] = lerpf(y[k], objetivo, 1.0 - smoothstep(r, re, d))


func _lugares(aldeas: float, aventuras: float) -> void:
	lugares = []
	var escala := (float(w * h)) / (128.0 * 128.0)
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
			_anadir_lugar(e[0])


# ----------------------------------------------------------------------------------------------
# Caminos (A*)
# ----------------------------------------------------------------------------------------------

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
	while not mh.vacio():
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
				var pend := absf(y[q] - y[k]) / paso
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


func _nivelar(p: PackedVector2Array, ancho: float) -> void:
	var n := p.size()
	var hs := PackedFloat32Array()
	for q in p:
		hs.append(_alt(q.x, q.y))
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
		for iz in range(maxi(0, floori(cz - r)), mini(h, ceili(cz + r)) + 1):
			for ix in range(maxi(0, floori(cx - r)), mini(w, ceili(cx + r)) + 1):
				var k := iz * vw + ix
				if rio_mask[k] == 1:
					continue
				var d := Vector2(ix - cx, iz - cz).length()
				if d > r:
					continue
				var peso := (1.0 - smoothstep(ancho * 0.5, r, d)) * 0.55
				y[k] = lerpf(y[k], suave[i], peso)


func _caminos() -> void:
	caminos = []
	var mat := _material_camino()
	var asent: Array = []
	for p in lugares:
		if p["tipo"] == "city" or p["tipo"] == "town" or p["tipo"] == "castle":
			asent.append(p)
	var maxd := maxf(w, h) * 0.4
	var hechos := {}
	for i in asent.size():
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
			var ruta := _astar(ia, ib)
			if ruta.size() < 3 or ruta.size() > dist * 2.6:
				continue
			hechos[clave] = true
			n += 1
			var pts := PackedVector2Array()
			pts.append(Vector2(a["pos"][0], a["pos"][1]))
			for t in range(2, ruta.size() - 2, 2):
				pts.append(Vector2(ruta[t] % vw, ruta[t] / vw))
			pts.append(Vector2(b["pos"][0], b["pos"][1]))
			pts = _chaikin(pts, 2)
			var ancho := 2.2 if (a["tipo"] == "city" or b["tipo"] == "city") else 1.8
			_nivelar(pts, ancho)
			var lista: Array = []
			for q in pts:
				lista.append([snappedf(q.x, 0.01), snappedf(q.y, 0.01)])
			caminos.append({"puntos": lista, "mat": mat, "ancho": ancho, "desde": a["id"], "hasta": b["id"]})
	# la nivelación cambió el terreno bajo los lugares: se refresca su altura
	for p in lugares:
		p["altura"] = snappedf(_alt(p["pos"][0], p["pos"][1]), 0.01)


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
# Bosque (datos) y construcción con MultiMesh
# ----------------------------------------------------------------------------------------------

func _bosque(densidad: float) -> Dictionary:
	if densidad <= 0.0:
		return {}
	ocupado.resize(vw * vh)
	ocupado.fill(0)
	for p in lugares:
		var r := {"city": 6.5, "town": 4.5, "castle": 4.5}.get(p["tipo"], 2.5) as float
		_marcar(ocupado, p["pos"][0], p["pos"][1], r)
	for c in caminos:
		for q in c["puntos"]:
			_marcar(ocupado, q[0], q[1], c["ancho"] * 0.5 + 1.0)
	for r in rios_datos:
		for i in r["puntos"].size():
			_marcar(ocupado, r["puntos"][i][0], r["puntos"][i][1], r["anchos"][i] * 0.5 + 1.3)
	# umbral de humedad por cuantil sobre tierra firme
	var hums := PackedFloat32Array()
	for k in range(0, vw * vh, 3):
		if y[k] > 0.9:
			hums.append(_hume(k % vw, k / vw))
	if hums.is_empty():
		return {}
	hums.sort()
	var umbral := hums[clampi(int((1.0 - densidad * 0.75) * (hums.size() - 1)), 0, hums.size() - 1)]
	var paso := lerpf(2.8, 1.35, densidad)
	var linea := alt_max * 0.62
	var datos := PackedFloat32Array()
	var tope := int(16000.0 * float(w * h) / (128.0 * 128.0))
	var z := 1.5
	var arboles := 0
	while z < h - 1.5:
		var x := 1.5
		while x < w - 1.5:
			var px := x + rng.randf() * paso
			var pz := z + rng.randf() * paso
			x += paso
			if px >= w - 1 or pz >= h - 1 or arboles >= tope:
				continue
			var ya := _alt(px, pz)
			if ya < 0.9 or ya > linea:
				continue
			if ocupado[roundi(pz) * vw + roundi(px)] == 1 or _pend(px, pz) > 0.6:
				continue
			var p := smoothstep(umbral - 0.04, umbral + 0.1, _hume(px, pz)) * (1.0 - smoothstep(linea * 0.6, linea, ya))
			if rng.randf() > p:
				continue
			datos.append_array([snappedf(px, 0.01), snappedf(pz, 0.01), snappedf(rng.randf() * TAU, 0.01),
				snappedf(rng.randf_range(0.75, 1.35), 0.01), snappedf(rng.randf(), 0.001), 0.0])
			arboles += 1
		z += paso
	var rocas := int(arboles * 0.14) + 20
	for _i in rocas * 6:
		if rocas <= 0:
			break
		var px := rng.randf_range(2.0, w - 2.0)
		var pz := rng.randf_range(2.0, h - 2.0)
		var ya := _alt(px, pz)
		if ya < 0.7 or ocupado[roundi(pz) * vw + roundi(px)] == 1:
			continue
		if _pend(px, pz) > 0.4 or ya > linea * 0.9 or rng.randf() < 0.06:
			datos.append_array([snappedf(px, 0.01), snappedf(pz, 0.01), snappedf(rng.randf() * TAU, 0.01),
				snappedf(rng.randf_range(0.6, 1.6), 0.01), snappedf(rng.randf(), 0.001), 1.0])
			rocas -= 1
	return {"v": 1, "arboles": arboles, "datos": Marshalls.raw_to_base64(datos.to_byte_array())}


## Crea terreno, caminos y bosque como nodos hijos de "padre". Devuelve {"terreno","caminos","bosque"}.
static func construir_todo(padre: Node3D, res: Dictionary, calidad: int = 1) -> Dictionary:
	var t := TERRENO.new()
	t.name = "Terreno"
	padre.add_child(t)
	t.calidad = calidad
	t.cargar(res["terreno"])
	var c := CAMINOS.new()
	c.name = "Caminos"
	padre.add_child(c)
	c.construir(res.get("caminos", []), t)
	var b := construir_bosque(padre, res.get("bosque", {}), t, calidad)
	return {"terreno": t, "caminos": c, "bosque": b}


static func _clasificar(lista: Array, palabras: Array) -> Array:
	var r: Array = []
	for e in lista:
		var txt := (str(e.get("id", "")) + " " + str(e.get("nombre", ""))).to_lower()
		for p in palabras:
			if txt.contains(p):
				r.append(str(e.get("id", "")))
				break
	return r


static func _partes(escena: PackedScene) -> Array:
	var inst := escena.instantiate()
	var partes: Array = []
	_recoger(inst, Transform3D.IDENTITY, partes)
	inst.free()
	return partes


static func _recoger(n: Node, xf: Transform3D, partes: Array) -> void:
	var local := xf
	if n is Node3D:
		local = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and partes.size() < 8:
		partes.append({"malla": (n as MeshInstance3D).mesh, "xf": local})
	for h in n.get_children():
		_recoger(h, local, partes)


## Bosque y rocas con MultiMesh por chunk y modelo (modelos de la categoría "naturaleza" de Recursos).
## Sin Recursos o sin modelos devuelve un nodo vacío.
static func construir_bosque(padre: Node3D, bosque: Dictionary, terreno: Object, calidad: int = 1) -> Node3D:
	var raiz := Node3D.new()
	raiz.name = "Bosque"
	padre.add_child(raiz)
	var rec := _recursos()
	if rec == null or bosque.is_empty() or not rec.has_method("modelos") or not rec.has_method("modelo"):
		return raiz
	var lista = rec.call("modelos", "naturaleza")
	if not (lista is Array) or lista.is_empty():
		return raiz
	var ids := [_clasificar(lista, PALABRAS_ARBOL), _clasificar(lista, PALABRAS_ROCA)]
	var partes_de: Dictionary = {}
	for tipo_i in 2:
		var filtrados: Array = []
		for id in ids[tipo_i]:
			var escena = rec.call("modelo", id)
			if escena is PackedScene:
				var pt := _partes(escena)
				if not pt.is_empty():
					partes_de[id] = pt
					filtrados.append(id)
		ids[tipo_i] = filtrados
	var datos := Marshalls.base64_to_raw(str(bosque.get("datos", ""))).to_float32_array()
	var cubos: Dictionary = {}
	for i in range(0, datos.size() - 5, 6):
		var kind := int(datos[i + 5])
		var disponibles: Array = ids[kind]
		if disponibles.is_empty():
			continue
		var id: String = disponibles[mini(int(datos[i + 4] * disponibles.size()), disponibles.size() - 1)]
		var x := datos[i]
		var z := datos[i + 1]
		var base := Basis(Vector3.UP, datos[i + 2]).scaled(Vector3.ONE * datos[i + 3] * ESC_M)
		var pos := Vector3(x, terreno.altura_en(x, z) - 0.06, z)
		var clave := Vector3i(int(x) / 32, int(z) / 32, 0)
		var sub := id
		var k := str(clave) + sub
		if not cubos.has(k):
			cubos[k] = {"id": id, "xf": []}
		cubos[k]["xf"].append(Transform3D(base, pos))
	var alcance := [70.0, 120.0, 190.0][clampi(calidad, 0, 2)] as float
	for k in cubos:
		var cubo: Dictionary = cubos[k]
		var xfs: Array = cubo["xf"]
		for parte in partes_de[cubo["id"]]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = parte["malla"]
			mm.instance_count = xfs.size()
			for j in xfs.size():
				mm.set_instance_transform(j, (xfs[j] as Transform3D) * (parte["xf"] as Transform3D))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.visibility_range_end = alcance
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if calidad >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			raiz.add_child(mi)
	return raiz


func _max_y() -> float:
	var m := 1.0
	for v in y:
		m = maxf(m, v)
	return m
