extends RefCounted
## Geografía "portable" de un mundo generado: relieve a gran escala (cordilleras, valles, mesetas, costas con playa),
## hidrología (ríos que nacen en las montañas y bajan siempre al mar), aldeas en llanos junto a ríos o costa y caminos
## entre ellas. Se calcula sobre una rejilla macro de 128 celdas por el lado largo.
##
## IMPORTANTE: este algoritmo está duplicado a propósito en JavaScript (launcher/renderer/geografia.js) para la vista
## previa del asistente. Solo usa ruido de valor con hash entero, un PRNG mulberry32 y aritmética de doble precisión,
## y las mismas pasadas en el mismo orden, así que el resultado coincide (comprobado con herramientas/mundo/comparar.js).
## Si cambias algo aquí, cámbialo también en geografia.js y vuelve a pasar la comparación.
## El detalle fino (ruido de alta frecuencia, tallado del cauce, aplanado, nivelado de caminos) se añade después en
## generador.gd y no cambia la geografía general.

const MACRO := 128
const VIAS := 64
const FACTOR := {"continente": 0.15, "isla": 0.13, "valle": 0.17, "montanoso": 0.22, "archipielago": 0.07}
const TIERRA := {"continente": 0.58, "isla": 0.36, "valle": 0.87, "montanoso": 0.92, "archipielago": 0.34}
const MONTANAS := {"continente": 0.5, "isla": 0.5, "valle": 0.6, "montanoso": 1.0, "archipielago": 0.55}
const CORDILLERAS := {"continente": 2, "isla": 1, "valle": 0, "montanoso": 4, "archipielago": 2}
const TIPOS := ["continente", "isla", "valle", "montanoso", "archipielago"]
const ESPECIES := ["city", "town", "castle", "ruin", "dungeon", "dragon", "treasure", "landmark"]


## PRNG mulberry32 (idéntico en JavaScript).
class Rnd:
	var a: int = 0

	func _init(s: int) -> void:
		a = s & 0xFFFFFFFF

	func next() -> float:
		a = (a + 0x6D2B79F5) & 0xFFFFFFFF
		var t: int = ((a ^ (a >> 15)) * (1 | a)) & 0xFFFFFFFF
		t = ((t + (((t ^ (t >> 7)) * (61 | t)) & 0xFFFFFFFF)) ^ t) & 0xFFFFFFFF
		return float((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296.0


## Montículo binario de mínimos (claves de doble precisión; desempata por inserción, igual que en JavaScript).
class Monton:
	var k := PackedFloat64Array()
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


# ----------------------------------------------------------------------------------------------
# Ruido portable
# ----------------------------------------------------------------------------------------------

static func hs(ix: int, iz: int, s: int) -> float:
	var h: int = (ix * 374761393 + iz * 668265263 + s * 1274126177) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1103515245) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return float(h) / 4294967296.0


static func vn(x: float, z: float, s: int) -> float:
	var ix := floori(x)
	var iz := floori(z)
	var fx := x - ix
	var fz := z - iz
	var u := fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0)
	var v := fz * fz * fz * (fz * (fz * 6.0 - 15.0) + 10.0)
	var a := hs(ix, iz, s)
	var b := hs(ix + 1, iz, s)
	var c := hs(ix, iz + 1, s)
	var d := hs(ix + 1, iz + 1, s)
	return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v


static func fbm(x: float, z: float, s: int, oct: int) -> float:
	var suma := 0.0
	var amp := 1.0
	var tot := 0.0
	var fr := 1.0
	for o in oct:
		suma += amp * vn(x * fr + o * 17.31, z * fr + o * 9.17, s + o * 131)
		tot += amp
		amp *= 0.5
		fr *= 2.03
	return suma / tot


static func semilla_reducida(semilla: int) -> int:
	return posmod(semilla, 1073741789)


static func normalizar_tipo(t: String) -> String:
	t = t.to_lower().replace("ñ", "n").replace("á", "a").replace("í", "i")
	return t if TIPOS.has(t) else "continente"


## Humedad (0..1) en un punto de mundo (casillas): la misma función en la generación, la vegetación y la vista previa.
static func humedad(si: int, ancho: int, alto: int, x: float, z: float) -> float:
	var mn := float(mini(ancho, alto))
	var ax := (x + 0.5) / (ancho + 1) * ancho / mn
	var az := (z + 0.5) / (alto + 1) * alto / mn
	return fbm(ax * 2.2 + 7.0, az * 2.2 + 7.0, si + 99, 4)


# ----------------------------------------------------------------------------------------------
# Estado
# ----------------------------------------------------------------------------------------------

var W: int = 128
var H: int = 128
var tipo: String = "continente"
var si: int = 1
var op: Dictionary = {}
var alt_max: float = 20.0
var nxm: int = 128
var nzm: int = 128
var celda := Vector2(1.0, 1.0)      ## casillas del mundo por celda macro
var y := PackedFloat64Array()
var lmar: float = 0.0               ## nivel del mar en la escala de L
var u_t := PackedFloat64Array()     ## fracción de "tierra adentro" (0 en la costa, 1 en lo más alto)
var wxs := PackedFloat64Array()
var wzs := PackedFloat64Array()
var ele := PackedFloat64Array()     ## L: lo "tierra" que es cada celda
var cres := PackedFloat64Array()    ## intensidad de cordillera
var dirs := PackedInt32Array()
var filled := PackedFloat64Array()
var acc := PackedFloat64Array()
var orden := PackedInt32Array()
var rio_m := PackedByteArray()
var rutas: Array = []               ## [{"c": PackedInt32Array (cabecera -> desembocadura), "ws": PackedFloat64Array}]
var umbral_rio: float = 100.0
var lugares: Array = []             ## [{"id","tipo","x","z"}] x, z en casillas de mundo
var vias: Array = []                ## [{"desde","hasta","pts": PackedVector2Array}] en casillas de mundo
var cordilleras: Array = []
var umbral_bosque: float = 0.5
var _nv := 0                         ## columnas de la rejilla de caminos
var _mv := 0
var _vh := PackedFloat64Array()
var _vrio := PackedByteArray()
var _vagua := PackedByteArray()
var _vcomp := PackedInt32Array()
var _vcam := PackedByteArray()


func _init(semilla: int, opciones: Dictionary) -> void:
	op = opciones
	si = semilla_reducida(semilla)
	W = clampi(snappedi(int(op.get("ancho", 128)), 8), 32, 2048)
	H = clampi(snappedi(int(op.get("alto", W)), 8), 32, 2048)
	tipo = normalizar_tipo(str(op.get("tipo", "continente")))
	alt_max = float(maxi(W, H)) * float(FACTOR[tipo]) * float(op.get("altura", 1.0))
	if maxi(W, H) > 320:
		alt_max = minf(alt_max, 100.0 * float(op.get("altura", 1.0)))
	if W >= H:
		nxm = MACRO
		nzm = maxi(16, roundi(float(MACRO) * H / W))
	else:
		nzm = MACRO
		nxm = maxi(16, roundi(float(MACRO) * W / H))
	celda = Vector2(float(W + 1) / nxm, float(H + 1) / nzm)


## Posición de mundo (casillas) de una coordenada de celda macro (índices continuos, 0 = centro de la primera).
func a_mundo(cx: float, cz: float) -> Vector2:
	return Vector2((cx + 0.5) * celda.x - 0.5, (cz + 0.5) * celda.y - 0.5)


func calcular(con_vias: bool = true) -> void:
	_relieve()
	_hidrologia()
	_rios(clampf(float(op.get("rios", 0.5)), 0.0, 1.0))
	_lugares(clampf(float(op.get("aldeas", 0.5)), 0.0, 1.0), clampf(float(op.get("aventuras", 0.5)), 0.0, 1.0))
	if con_vias:
		_vias()
	_bosque_umbral(clampf(float(op.get("bosque", 0.5)), 0.0, 1.0))


# ----------------------------------------------------------------------------------------------
# Relieve
# ----------------------------------------------------------------------------------------------

func _crear_blobs(rnd: Rnd, ex: float, ez: float) -> Array:
	var blobs: Array = []
	var r0 := 0.18 + rnd.next() * 0.04
	var c0x := (rnd.next() - 0.5) * 0.06
	var c0z := (rnd.next() - 0.5) * 0.06
	var rx0 := r0 * (1.0 + rnd.next() * 0.15)
	blobs.append([c0x, c0z, rx0, r0, rnd.next() * PI])
	var n := 3 + int(rnd.next() * 4.0)
	var a0 := rnd.next() * TAU
	var grandes := 0
	var semix := 0.5 * ex
	var semiz := 0.5 * ez
	for i in n:
		var ang := a0 + (i + 0.5 + (rnd.next() - 0.5) * 0.6) * TAU / n
		var r := 0.075 + rnd.next() * 0.045
		if r > 0.105:
			grandes += 1
			if grandes > 2:
				r = 0.085
		var dx := cos(ang)
		var dz := sin(ang)
		var d := r0 + r + 0.055 + rnd.next() * 0.045
		var tope := minf(semix / maxf(absf(dx), 0.001), semiz / maxf(absf(dz), 0.001)) - r * 1.35 - 0.03
		d = minf(d, tope)
		if d < r0 + r * 0.9:
			r = maxf(0.05, (d - r0) / 1.1)
		var fx := 1.0 + rnd.next() * 0.3
		blobs.append([c0x + dx * d, c0z + dz * d, r * fx, r, rnd.next() * PI])
	return blobs


static func _mascara_blobs(blobs: Array, px: float, pz: float) -> float:
	var m := -2.0
	for b in blobs:
		var dx := px - float(b[0])
		var dz := pz - float(b[1])
		var cr := cos(float(b[4]))
		var sr := sin(float(b[4]))
		var ux := (dx * cr + dz * sr) / float(b[2])
		var uz := (-dx * sr + dz * cr) / float(b[3])
		m = maxf(m, 1.0 - sqrt(ux * ux + uz * uz))
	return m


func _relieve() -> void:
	var n := nxm * nzm
	var mn := float(mini(W, H))
	var ex := W / mn
	var ez := H / mn
	var s := si
	var rnd := Rnd.new(si + 12345)
	var blobs: Array = []
	if tipo == "archipielago":
		blobs = _crear_blobs(rnd, ex, ez)
	ele.resize(n)
	wxs.resize(n)
	wzs.resize(n)
	var base_a := PackedFloat64Array()
	base_a.resize(n)
	for j in nzm:
		var nz := (j + 0.5) / nzm
		var az := nz * ez
		for i in nxm:
			var nx := (i + 0.5) / nxm
			var ax := nx * ex
			var wa := fbm(ax * 1.4, az * 1.4, s + 1, 2) - 0.5
			var wb := fbm(ax * 1.4 + 31.7, az * 1.4 + 11.3, s + 2, 2) - 0.5
			var wx := ax + 0.45 * wa
			var wz := az + 0.45 * wb
			var base := fbm(wx * 2.0, wz * 2.0, s + 3, 5)
			var dx := (nx - 0.5) * 2.0
			var dz := (nz - 0.5) * 2.0
			var d := sqrt(dx * dx + dz * dz)
			var l := 0.0
			match tipo:
				"continente":
					l = 0.5 * (1.0 - 0.95 * pow(d, 2.3)) + 1.1 * (base - 0.5)
				"isla":
					l = 0.6 * (1.0 - 0.85 * pow(d, 1.4)) + (base - 0.5)
				"valle":
					l = 0.35 * (base - 0.5) + 0.8 * smoothstep(0.18, 0.85, d)
				"archipielago":
					var ms := clampf(_mascara_blobs(blobs, wx - 0.5 * ex, wz - 0.5 * ez), -0.35, 1.0)
					var tf := smoothstep(0.0, 0.7, ms)
					l = base * 0.5 * (0.35 + tf) + ms * 0.6 + tf * 0.1
				_:
					l = 0.9 * (base - 0.5)
			if tipo == "continente" or tipo == "isla" or tipo == "archipielago":
				var borde := minf(minf(nx, nz), minf(1.0 - nx, 1.0 - nz))
				if borde < 0.04:
					l -= (1.0 - borde / 0.04) * 0.4
			var k := j * nxm + i
			ele[k] = l
			wxs[k] = wx
			wzs[k] = wz
			base_a[k] = base
	var orden_l := ele.duplicate()
	orden_l.sort()
	var tierra := float(op.get("tierra", TIERRA[tipo]))
	lmar = orden_l[clampi(int((1.0 - tierra) * (n - 1)), 0, n - 1)]
	var lmax: float = orden_l[n - 1]
	u_t.resize(n)
	for k in n:
		u_t[k] = (ele[k] - lmar) / maxf(lmax - lmar, 0.0001)
	# cordilleras: polilíneas continuas sobre tierra firme
	var cuantas := int(op.get("cordilleras", CORDILLERAS[tipo]))
	cordilleras = _crear_cordilleras(rnd, ex, ez, cuantas)
	cres.resize(n)
	cres.fill(0.0)
	for c in cordilleras:
		_rasterizar_cordillera(c, ex, ez)
	var m := clampf(float(op.get("montanas", MONTANAS[tipo])), 0.0, 1.0)
	var fm := (0.45 + m * 0.9) / 0.9
	y.resize(n)
	for j in nzm:
		var nz := (j + 0.5) / nzm
		var az := nz * ez
		for i in nxm:
			var k := j * nxm + i
			var nx := (i + 0.5) / nxm
			var ax := nx * ex
			var uu := u_t[k]
			if uu < 0.0:
				var t := maxf(ele[k] - lmar, -1.0)
				y[k] = -3.2 * (1.0 - exp(5.0 * t))
				continue
			var wx := wxs[k]
			var wz := wzs[k]
			var cr := cres[k]
			if tipo == "valle":
				var dx := (nx - 0.5) * 2.0
				var dz := (nz - 0.5) * 2.0
				cr = maxf(cr, smoothstep(0.32, 0.78, sqrt(dx * dx + dz * dz)))
			elif tipo == "montanoso":
				cr = maxf(cr, 0.55 * smoothstep(0.5, 0.75, base_a[k]))
			cr = minf(cr * fm, 1.3)
			var rg := 0.6 + 0.4 * (1.0 - absf(2.0 * fbm(wx * 4.5, wz * 4.5, s + 4, 3) - 1.0))
			var hu := pow(uu, 1.25)
			var colinas := 1.0 - absf(2.0 * fbm(wx * 7.0, wz * 7.0, s + 6, 2) - 1.0)
			var hn := 0.34 * hu + 0.66 * cr * rg * smoothstep(0.03, 0.35, uu) + 0.10 * hu * colinas
			# mesetas: terrazas planas con escalón
			var pm := smoothstep(0.60, 0.72, fbm(ax * 1.2 + 9.0, az * 1.2 + 4.0, s + 5, 3)) * smoothstep(0.08, 0.2, uu) * (1.0 - smoothstep(0.35, 0.6, cr))
			if pm > 0.0:
				var tt := hn / 0.1
				var fi := floorf(tt)
				var fr := tt - fi
				var ter := (fi + smoothstep(0.55, 0.85, fr)) * 0.1
				hn = lerpf(hn, ter, pm * 0.9)
			y[k] = 1.2 * smoothstep(0.0, 0.045, uu) + alt_max * pow(maxf(hn, 0.0), 1.25)
	# un paso de suavizado (1-2-1) para quitar los escalones de la rejilla
	var c := y.duplicate()
	for j in range(1, nzm - 1):
		for i in range(1, nxm - 1):
			var k := j * nxm + i
			y[k] = c[k] * 0.5 + (c[k - 1] + c[k + 1] + c[k - nxm] + c[k + nxm]) * 0.125


func _crear_cordilleras(rnd: Rnd, ex: float, ez: float, cuantas: int) -> Array:
	var res: Array = []
	for _c in cuantas:
		var px := 0.0
		var pz := 0.0
		var ok := false
		for _t in 80:
			var i := int(rnd.next() * nxm)
			var j := int(rnd.next() * nzm)
			if u_t[j * nxm + i] > 0.4:
				px = (i + 0.5) / nxm * ex
				pz = (j + 0.5) / nzm * ez
				ok = true
				break
		var ang := rnd.next() * TAU
		var paso := 0.06 + rnd.next() * 0.04
		var nn := 5 + int(rnd.next() * 4.0)
		var sigma := 0.05 + rnd.next() * 0.025
		var fuerza := 0.75 + rnd.next() * 0.25
		if not ok:
			continue
		var mitades: Array = []
		for sentido in 2:
			var a := ang + sentido * PI
			var qx := px
			var qz := pz
			var pts: Array = []
			for _k in nn:
				a += (rnd.next() - 0.5) * 0.9
				qx += cos(a) * paso
				qz += sin(a) * paso
				if qx < 0.03 or qz < 0.03 or qx > ex - 0.03 or qz > ez - 0.03:
					break
				var ii := clampi(int(qx / ex * nxm), 0, nxm - 1)
				var jj := clampi(int(qz / ez * nzm), 0, nzm - 1)
				if u_t[jj * nxm + ii] < 0.1:
					break
				pts.append([qx, qz])
			mitades.append(pts)
		var linea: Array = []
		var atras: Array = mitades[1]
		for q in range(atras.size() - 1, -1, -1):
			linea.append(atras[q])
		linea.append([px, pz])
		linea.append_array(mitades[0])
		if linea.size() >= 4:
			res.append({"pts": linea, "sigma": sigma, "f": fuerza})
	return res


func _rasterizar_cordillera(c: Dictionary, ex: float, ez: float) -> void:
	var pts: Array = c["pts"]
	var sigma: float = c["sigma"]
	var fuerza: float = c["f"]
	var nseg := pts.size() - 1
	var alcance := sigma * 2.6 * 1.9 + 0.12
	for sgi in nseg:
		var ax: float = pts[sgi][0]
		var az: float = pts[sgi][1]
		var bx: float = pts[sgi + 1][0]
		var bz: float = pts[sgi + 1][1]
		var i0 := maxi(0, int((minf(ax, bx) - alcance) / ex * nxm))
		var i1 := mini(nxm - 1, int((maxf(ax, bx) + alcance) / ex * nxm) + 1)
		var j0 := maxi(0, int((minf(az, bz) - alcance) / ez * nzm))
		var j1 := mini(nzm - 1, int((maxf(az, bz) + alcance) / ez * nzm) + 1)
		var vx := bx - ax
		var vz := bz - az
		var l2 := vx * vx + vz * vz
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var k := j * nxm + i
				var px := wxs[k]
				var pz := wzs[k]
				var t := 0.0
				if l2 > 0.000001:
					t = clampf(((px - ax) * vx + (pz - az) * vz) / l2, 0.0, 1.0)
				var dx := px - (ax + vx * t)
				var dz := pz - (az + vz * t)
				var d2 := dx * dx + dz * dz
				var s2 := sigma * sigma
				var tp := (sgi + t) / nseg
				var taper := smoothstep(0.0, 0.18, tp) * smoothstep(1.0, 0.82, tp)
				var v := fuerza * (0.4 + 0.6 * taper) * (exp(-d2 / s2) + 0.38 * exp(-d2 / (6.76 * s2)))
				if v > cres[k]:
					cres[k] = v


# ----------------------------------------------------------------------------------------------
# Hidrología y ríos
# ----------------------------------------------------------------------------------------------

func alt_en(x: float, z: float) -> float:
	x = clampf(x, 0.0, float(nxm - 1))
	z = clampf(z, 0.0, float(nzm - 1))
	var ix := mini(int(x), nxm - 2)
	var iz := mini(int(z), nzm - 2)
	var fx := x - ix
	var fz := z - iz
	var k := iz * nxm + ix
	return lerpf(lerpf(y[k], y[k + 1], fx), lerpf(y[k + nxm], y[k + nxm + 1], fx), fz)


## Pendiente (altura por casilla de mundo) en una coordenada de celda macro.
func pend_en(x: float, z: float) -> float:
	var gx := (alt_en(x + 1.0, z) - alt_en(x - 1.0, z)) / (2.0 * celda.x)
	var gz := (alt_en(x, z + 1.0) - alt_en(x, z - 1.0)) / (2.0 * celda.y)
	return sqrt(gx * gx + gz * gz)


func _hidrologia() -> void:
	var n := nxm * nzm
	filled = y.duplicate()
	dirs.resize(n)
	dirs.fill(-1)
	orden = PackedInt32Array()
	var vis := PackedByteArray()
	vis.resize(n)
	var mh := Monton.new()
	for j in nzm:
		for i in nxm:
			var k := j * nxm + i
			if i == 0 or j == 0 or i == nxm - 1 or j == nzm - 1 or y[k] <= 0.0:
				vis[k] = 1
				mh.meter(y[k], k)
	while not mh.vacio():
		var k := mh.sacar()
		orden.append(k)
		var ix := k % nxm
		var iz := k / nxm
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var nx := ix + dx
				var nz := iz + dz
				if nx < 0 or nx >= nxm or nz < 0 or nz >= nzm:
					continue
				var q := nz * nxm + nx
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
	var n := nxm * nzm
	rio_m.resize(n)
	rio_m.fill(0)
	rutas = []
	if cantidad <= 0.0:
		return
	var tierra_n := 0
	for k in n:
		if y[k] > 0.4:
			tierra_n += 1
	var n_celdas := float(tierra_n) / 0.58
	umbral_rio = maxf(10.0, n_celdas * 0.011 / (0.3 + cantidad * 1.4))
	var en_rio := PackedByteArray()
	en_rio.resize(n)
	var tiene_arriba := PackedByteArray()
	tiene_arriba.resize(n)
	for k in n:
		if acc[k] >= umbral_rio and y[k] > 0.4:
			en_rio[k] = 1
	for k in n:
		if en_rio[k] == 1 and dirs[k] >= 0:
			tiene_arriba[dirs[k]] = 1
	var cabezas: Array = []
	for k in n:
		if en_rio[k] == 1 and tiene_arriba[k] == 0:
			cabezas.append(k)
	# cada cabecera sube por su rama más caudalosa hasta la divisoria: los ríos nacen en lo alto
	var arriba_de: Array = []
	for cab in cabezas:
		var tramo: Array = []
		var c: int = cab
		while true:
			var mejor := -1
			var mejor_acc := 0.0
			var ix := c % nxm
			var iz := c / nxm
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					if dx == 0 and dz == 0:
						continue
					var nx := ix + dx
					var nz := iz + dz
					if nx < 0 or nx >= nxm or nz < 0 or nz >= nzm:
						continue
					var q := nz * nxm + nx
					if dirs[q] == c and acc[q] > mejor_acc:
						mejor_acc = acc[q]
						mejor = q
			if mejor < 0:
				break
			tramo.append(mejor)
			c = mejor
		arriba_de.append(tramo)
	var rutas_todas: Array = []
	var visitado := PackedByteArray()
	visitado.resize(n)
	for ci in cabezas.size():
		var cab: int = cabezas[ci]
		var ruta := PackedInt32Array()
		var tramo: Array = arriba_de[ci]
		for q in range(tramo.size() - 1, -1, -1):
			ruta.append(tramo[q])
		ruta.append(cab)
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
		if ruta.size() >= 6:
			rutas_todas.append(ruta)
	# solo los que nacen en las alturas (si ninguno, se relaja; si aún ninguno, se quedan todos)
	var elegidas: Array = []
	for frac in [0.2, 0.08, 0.0]:
		elegidas = []
		for ruta in rutas_todas:
			if y[ruta[0]] >= alt_max * frac:
				elegidas.append(ruta)
		if not elegidas.is_empty():
			break
	for ruta in elegidas:
		var ws := PackedFloat64Array()
		for k in ruta:
			ws.append(minf(4.2, 1.0 + sqrt(acc[k] / umbral_rio) * 0.55))
			rio_m[k] = 1
		rutas.append({"c": ruta, "ws": ws})


func ancho_mundo() -> float:
	return pow(maxf(1.0, float(maxi(W, H)) / 128.0), 0.4)


# ----------------------------------------------------------------------------------------------
# Lugares
# ----------------------------------------------------------------------------------------------

func _cerca_agua(x: float, z: float) -> bool:
	for a in 8:
		var ang := a * TAU / 8.0
		for r in [1.5, 3.0]:
			var px: float = x + cos(ang) * r
			var pz: float = z + sin(ang) * r
			if alt_en(px, pz) <= 0.0:
				return true
			var ix := clampi(roundi(px), 0, nxm - 1)
			var iz := clampi(roundi(pz), 0, nzm - 1)
			if rio_m[iz * nxm + ix] == 1:
				return true
	return false


func _punto_lugar(t: String, rnd: Rnd) -> Variant:
	var dmin: float = {"city": 0.11, "town": 0.055, "castle": 0.08}.get(t, 0.03)
	dmin *= maxf(nxm, nzm)
	var mejor: Variant = null
	var mejor_p := -9.0
	var mont := alt_max * 0.55
	for _i in 70:
		var x := 3.0 + rnd.next() * (nxm - 6.0)
		var z := 3.0 + rnd.next() * (nzm - 6.0)
		var azar := rnd.next() * 0.5
		var e := alt_en(x, z)
		if e < 0.9:
			continue
		var cerca := false
		for p in lugares:
			var ddx: float = p["cx"] - x
			var ddz: float = p["cz"] - z
			if sqrt(ddx * ddx + ddz * ddz) < dmin:
				cerca = true
				break
		if cerca:
			continue
		if rio_m[roundi(z) * nxm + roundi(x)] == 1:
			continue
		var pend := pend_en(x, z)
		var monta := e > mont
		var wm := a_mundo(x, z)
		var bosque := humedad(si, W, H, wm.x, wm.y) > 0.62
		var p := azar
		match t:
			"city", "town":
				# llanos suaves, bajos, junto a un río o la costa
				if pend > 0.16 or e > alt_max * 0.38 or e < 1.3:
					continue
				p += (1.2 if _cerca_agua(x, z) else 0.0) + (1.0 - pend / 0.16) * 0.8 + (0.4 if e < alt_max * 0.2 else 0.0) + (-0.5 if bosque else 0.0)
			"dragon":
				p += 2.0 if monta else (1.0 if e > mont * 0.6 else 0.0)
			"ruin", "dungeon":
				p += 1.0 if (monta or bosque) else 0.0
			"castle":
				if pend > 0.22 or e < 1.3:
					continue
				p += 0.6 if e > 4.0 else 0.0
				p += (1.0 - pend / 0.22) * 0.5
		if p > mejor_p:
			mejor_p = p
			mejor = Vector2(x, z)
	return mejor


func _lugares(aldeas: float, aventuras: float) -> void:
	lugares = []
	var rnd := Rnd.new(si + 777)
	var escala := pow(minf(float(W * H) / (128.0 * 128.0), 49.0), 0.35) * 1.0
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
			var pt: Variant = _punto_lugar(e[0], rnd)
			if pt == null:
				continue
			var v := pt as Vector2
			var wm := a_mundo(v.x, v.y)
			lugares.append({"id": "p%d" % (lugares.size() + 1), "tipo": e[0], "cx": v.x, "cz": v.y, "x": wm.x, "z": wm.y})


func _bosque_umbral(densidad: float) -> void:
	umbral_bosque = 0.5
	if densidad <= 0.0:
		return
	var hums := PackedFloat64Array()
	for k in range(0, nxm * nzm, 3):
		if y[k] > 0.9:
			var wm := a_mundo(k % nxm, k / nxm)
			hums.append(humedad(si, W, H, wm.x, wm.y))
	if hums.is_empty():
		return
	hums.sort()
	umbral_bosque = hums[clampi(int((1.0 - densidad * 0.75) * (hums.size() - 1)), 0, hums.size() - 1)]


# ----------------------------------------------------------------------------------------------
# Caminos: A* sobre una rejilla de la mitad de resolución (VIAS), con pendiente, ríos y reutilización
# ----------------------------------------------------------------------------------------------

func _preparar_vias() -> void:
	_nv = (nxm + 1) >> 1
	_mv = (nzm + 1) >> 1
	var n := _nv * _mv
	_vh.resize(n)
	_vrio.resize(n)
	_vagua.resize(n)
	_vcam.resize(n)
	_vcam.fill(0)
	for J in _mv:
		for I in _nv:
			var s := 0.0
			var c := 0
			var rio := 0
			var agua := 0
			for dj in 2:
				for di in 2:
					var i := mini(2 * I + di, nxm - 1)
					var j := mini(2 * J + dj, nzm - 1)
					var k := j * nxm + i
					s += y[k]
					c += 1
					if rio_m[k] == 1:
						rio = 1
					if y[k] < 0.5:
						agua += 1
			_vh[J * _nv + I] = s / c
			_vrio[J * _nv + I] = rio
			_vagua[J * _nv + I] = 1 if (agua >= 2 or s / c < 0.6) else 0
	# componentes de tierra (para no intentar caminos entre islas)
	_vcomp.resize(n)
	_vcomp.fill(-1)
	var etiqueta := 0
	var pila := PackedInt32Array()
	for sk in n:
		if _vcomp[sk] != -1 or _vagua[sk] == 1:
			continue
		_vcomp[sk] = etiqueta
		pila.append(sk)
		while not pila.is_empty():
			var k: int = pila[pila.size() - 1]
			pila.resize(pila.size() - 1)
			var ix := k % _nv
			var iz := k / _nv
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					var nx := ix + dx
					var nz := iz + dz
					if nx < 0 or nx >= _nv or nz < 0 or nz >= _mv:
						continue
					var q := nz * _nv + nx
					if _vcomp[q] == -1 and _vagua[q] == 0:
						_vcomp[q] = etiqueta
						pila.append(q)
		etiqueta += 1


func _astar(a: int, b: int) -> PackedInt32Array:
	var n := _nv * _mv
	var g := PackedFloat64Array()
	g.resize(n)
	g.fill(1e20)
	var vino := PackedInt32Array()
	vino.resize(n)
	vino.fill(-1)
	var mh := Monton.new()
	var bx := b % _nv
	var bz := b / _nv
	var cw := celda.x * 2.0
	var ch := celda.y * 2.0
	g[a] = 0.0
	mh.meter(0.0, a)
	var hecho := false
	while not mh.vacio():
		var k := mh.sacar()
		if k == b:
			hecho = true
			break
		var ix := k % _nv
		var iz := k / _nv
		var gk := g[k]
		if mh.ultima > gk + 0.5 * sqrt(float((ix - bx) * (ix - bx) + (iz - bz) * (iz - bz))) + 0.01:
			continue
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dz == 0:
					continue
				var nx := ix + dx
				var nz := iz + dz
				if nx < 0 or nx >= _nv or nz < 0 or nz >= _mv:
					continue
				var q := nz * _nv + nx
				if _vagua[q] == 1 and q != b:
					continue
				var paso := 1.4142 if (dx != 0 and dz != 0) else 1.0
				var dist_m := sqrt((dx * cw) * (dx * cw) + (dz * ch) * (dz * ch))
				var pend := absf(_vh[q] - _vh[k]) / dist_m
				var coste := paso * (1.0 + 40.0 * pend * pend + 200.0 * maxf(0.0, pend - 0.3))
				if _vrio[q] == 1:
					coste += 6.0
				if _vh[q] < 1.5:
					coste += 0.5 * paso
				if _vcam[q] == 1:
					coste *= 0.4
				var ng := gk + coste
				if ng < g[q]:
					g[q] = ng
					vino[q] = k
					mh.meter(ng + 0.5 * sqrt(float((nx - bx) * (nx - bx) + (nz - bz) * (nz - bz))), q)
	var ruta := PackedInt32Array()
	if not hecho:
		return ruta
	var c := b
	while c != -1:
		ruta.append(c)
		c = vino[c]
	ruta.reverse()
	return ruta


func _vias() -> void:
	vias = []
	_preparar_vias()
	var asent: Array = []
	for p in lugares:
		if p["tipo"] == "city" or p["tipo"] == "town" or p["tipo"] == "castle":
			asent.append(p)
	var maxd := maxf(nxm, nzm) * 0.5
	var hechos := {}
	for i in asent.size():
		var a: Dictionary = asent[i]
		var previos: Array = asent.slice(0, i)
		previos.sort_custom(func(p, q) -> bool:
			var d1: float = (p["cx"] - a["cx"]) * (p["cx"] - a["cx"]) + (p["cz"] - a["cz"]) * (p["cz"] - a["cz"])
			var d2: float = (q["cx"] - a["cx"]) * (q["cx"] - a["cx"]) + (q["cz"] - a["cz"]) * (q["cz"] - a["cz"])
			if d1 == d2:
				return str(p["id"]) < str(q["id"])
			return d1 < d2)
		var n := 0
		var tope := 2 if a["tipo"] == "city" else 1
		for b in previos:
			var dist := sqrt((a["cx"] - b["cx"]) * (a["cx"] - b["cx"]) + (a["cz"] - b["cz"]) * (a["cz"] - b["cz"]))
			if n >= tope or dist > maxd:
				break
			var clave: String = str(a["id"]) + "-" + str(b["id"])
			if hechos.has(clave):
				continue
			var ia := mini(int(a["cz"]) >> 1, _mv - 1) * _nv + mini(int(a["cx"]) >> 1, _nv - 1)
			var ib := mini(int(b["cz"]) >> 1, _mv - 1) * _nv + mini(int(b["cx"]) >> 1, _nv - 1)
			if _vcomp[ia] < 0 or _vcomp[ia] != _vcomp[ib]:
				continue
			var ruta := _astar(ia, ib)
			if ruta.size() < 2 or ruta.size() > dist * 0.5 * 2.6 + 4.0:
				continue
			hechos[clave] = true
			n += 1
			var pts := PackedVector2Array()
			pts.append(Vector2(a["x"], a["z"]))
			for t in range(1, ruta.size() - 1):
				var k: int = ruta[t]
				pts.append(a_mundo((k % _nv) * 2.0 + 0.5, (k / _nv) * 2.0 + 0.5))
				_vcam[k] = 1
			pts.append(Vector2(b["x"], b["z"]))
			_vcam[ruta[0]] = 1
			_vcam[ruta[ruta.size() - 1]] = 1
			vias.append({"desde": a["id"], "hasta": b["id"], "pts": pts, "ciudad": a["tipo"] == "city" or b["tipo"] == "city"})
