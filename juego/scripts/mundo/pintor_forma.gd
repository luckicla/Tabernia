extends RefCounted
## Formas de partida del Pintor de mundos: en blanco (llanura con agua alrededor), solo mar, isla, continente, archipiélago
## y "desde semilla" (el generador de mundos de siempre, con relieve ya hecho y sin tipos). Las formas con tipos se calculan en
## una rejilla pequeña (campos de tierra, montaña y humedad), se amplían con interpolación y se clasifican en tipos de terreno.

const PM := preload("res://scripts/mundo/pintor_mundo.gd")
const T := preload("res://scripts/mundo/pintor_tipos.gd")
const GEN := preload("res://scripts/mundo/generador.gd")
const GEO := preload("res://scripts/mundo/geografia.gd")

const FORMAS := ["blanco", "mar", "isla", "continente", "archipielago", "semilla"]
const NOMBRES := {"blanco": "En blanco", "mar": "Solo mar", "isla": "Isla", "continente": "Continente",
	"archipielago": "Archipiélago", "semilla": "Desde semilla"}
const AYUDA := {
	"blanco": "Una llanura lisa rodeada de agua. Tú dibujas todo lo demás.",
	"mar": "Todo océano. Pinta tú las tierras.",
	"isla": "Una isla grande con costas irregulares, bosques y una cordillera.",
	"continente": "Una masa de tierra enorme con bahías, montañas y bosques.",
	"archipielago": "Varias islas separadas por el mar.",
	"semilla": "El generador de mundos de siempre: relieve, ríos, aldeas y caminos ya hechos. Se puede retocar igual.",
}


static func _ruido(sem: int, freq: float, oct: int = 4) -> FastNoiseLite:
	var fn := FastNoiseLite.new()
	fn.seed = sem
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn.fractal_octaves = oct
	fn.frequency = freq
	return fn


## Campos en una rejilla nx x nz (0..1 de lado a lado): e = cuánto es tierra, mt = montañosidad, mo = humedad.
static func campos(forma: String, nx: int, nz: int, sem: int) -> Dictionary:
	var e := PackedFloat32Array()
	var mt := PackedFloat32Array()
	var mo := PackedFloat32Array()
	e.resize(nx * nz)
	mt.resize(nx * nz)
	mo.resize(nx * nz)
	var n1 := _ruido(sem, 3.0)
	var n2 := _ruido(sem + 11, 9.0, 3)
	var nr := _ruido(sem + 23, 3.8, 3)
	var nm := _ruido(sem + 37, 2.6, 3)
	var nz_zona := _ruido(sem + 51, 1.7, 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = sem
	var centros: Array = []
	if forma == "archipielago":
		centros.append(Vector3(0.5 + rng.randf_range(-0.05, 0.05), 0.5 + rng.randf_range(-0.05, 0.05), 0.24))
		for i in 8:
			var a := TAU * (float(i) + rng.randf() * 0.7) / 8.0
			var d := rng.randf_range(0.26, 0.38)
			centros.append(Vector3(0.5 + cos(a) * d, 0.5 + sin(a) * d, rng.randf_range(0.08, 0.15)))
	for j in nz:
		var v := (float(j) + 0.5) / nz
		for i in nx:
			var u := (float(i) + 0.5) / nx
			var k := j * nx + i
			var f := n1.get_noise_2d(u, v)
			var g := n2.get_noise_2d(u, v)
			var tierra := 0.0
			match forma:
				"blanco":
					var b := minf(minf(u, v), minf(1.0 - u, 1.0 - v))
					tierra = smoothstep(0.045, 0.2, b + 0.05 * f + 0.02 * g)
				"mar":
					tierra = 0.0
				"isla":
					var r := Vector2(u - 0.5, v - 0.5).length() * 2.0
					tierra = clampf((0.92 - r + 0.34 * f + 0.1 * g) * 2.4, 0.0, 1.0)
				"continente":
					var r2 := Vector2(u - 0.5, v - 0.5).length() * 2.0
					var warp := Vector2(n1.get_noise_2d(u + 40.0, v), n1.get_noise_2d(u, v + 40.0)) * 0.16
					var r3 := (Vector2(u - 0.5, v - 0.5) + warp).length() * 2.0
					tierra = clampf((1.08 - maxf(r3, r2 * 0.8) + 0.3 * f + 0.1 * g) * 2.2, 0.0, 1.0)
				"archipielago":
					var best := -1.0
					for c: Vector3 in centros:
						var dd := Vector2(u - c.x, v - c.y).length() / c.z
						best = maxf(best, 1.0 - dd)
					tierra = clampf((best + 0.28 * f + 0.1 * g) * 2.6, 0.0, 1.0)
			e[k] = tierra
			var rid := 1.0 - minf(absf(nr.get_noise_2d(u, v)) * 1.5, 1.0)
			var zona := smoothstep(-0.05, 0.3, nz_zona.get_noise_2d(u, v))
			var tierra_adentro := smoothstep(0.5, 0.95, tierra)
			mt[k] = tierra_adentro * (0.1 + 0.55 * rid * rid + 0.55 * zona * rid) if forma != "blanco" else 0.0
			mo[k] = clampf(nm.get_noise_2d(u, v) * 1.1 + 0.5, 0.0, 1.0) if forma != "blanco" else 0.3
	return {"e": e, "mt": mt, "mo": mo}


static func clasificar(e: float, mt: float, mo: float, arido: bool) -> int:
	if e < 0.13:
		return T.OCEANO
	if e < 0.3:
		return T.POCA_AGUA
	if e < 0.4:
		return T.PLAYA
	if arido:
		mo -= 0.25
	if mo > 0.74 and e < 0.55 and mt < 0.3:
		return T.PANTANO
	if mt > 1.0:
		return T.NEVADAS
	if mt > 0.76:
		return T.MONTANAS
	if mt > 0.46:
		return T.COLINAS
	if arido and mo < 0.3:
		return T.DESIERTO
	if mo > 0.6:
		return T.BOSQUE
	if mo > 0.46:
		return T.PRADERA
	return T.LLANURA


## Vista previa del asistente: imagen tam_px x tam_px con los colores de los tipos (sin relieve).
static func vista_previa(forma: String, sem: int, tam_px: int = 96, arido: bool = false) -> Image:
	var im := Image.create(tam_px, tam_px, false, Image.FORMAT_RGBA8)
	if forma == "semilla":
		return im
	var c := campos(forma, tam_px, tam_px, sem)
	var e: PackedFloat32Array = c["e"]
	var mt: PackedFloat32Array = c["mt"]
	var mo: PackedFloat32Array = c["mo"]
	for j in tam_px:
		for i in tam_px:
			var k := j * tam_px + i
			var t := clasificar(e[k], mt[k], mo[k], arido) if forma != "mar" else T.OCEANO
			var col := T.color(t)
			var l := 1.0
			if i > 0 and j > 0 and t >= T.COLINAS and t <= T.NEVADAS:
				l = clampf(1.0 + (mt[k] - mt[k - 1] + mt[k] - mt[k - tam_px]) * 3.0, 0.7, 1.3)
			im.set_pixel(i, j, col * Color(l, l, l, 1.0))
	return im


## Crea el mundo con tipos (todo menos "semilla"). Es una corrutina: se cede un fotograma entre bandas. prog(fraccion, texto).
static func crear(m: PM, forma: String, w: int, h: int, sem: int, nivel_mar: float, estilo: String, tree: SceneTree, prog: Callable = Callable()) -> void:
	m.estilo = estilo
	m.nuevo(w, h, sem, nivel_mar)
	var arido := estilo == "arido"
	if forma == "mar":
		m.alt.fill(float(T.DEFS[T.OCEANO]["base"]))
		return
	var gx := clampi(maxi(w, h) / 2, 64, 256)
	var gz := maxi(8, roundi(float(gx) * float(h) / float(w)))
	if prog.is_valid():
		prog.call(0.02, "Dibujando el contorno del mundo")
	await tree.process_frame
	var c := campos(forma, gx, gz, sem)
	var e: PackedFloat32Array = c["e"]
	var mt: PackedFloat32Array = c["mt"]
	var mo: PackedFloat32Array = c["mo"]
	var tipos := m.tipos
	var masc := m.masc
	var capas := PackedByteArray()
	capas.resize(4 * tipos.size())
	var dens := PackedByteArray()
	var pesos: Array = []
	for i in T.n():
		dens.append(roundi(float(T.DEFS[i]["arboles"]) * 255.0))
		pesos.append(T.DEFS[i]["capas"])
	var banda := 48
	var z := 0
	while z <= h:
		var z1 := mini(z + banda, h + 1)
		for zz in range(z, z1):
			var fv := clampf(float(zz) / float(h) * gz - 0.5, 0.0, gz - 1.001)
			var jv := int(fv)
			var tv := fv - jv
			for xx in range(0, w + 1):
				var fu := clampf(float(xx) / float(w) * gx - 0.5, 0.0, gx - 1.001)
				var iu := int(fu)
				var tu := fu - iu
				var o := jv * gx + iu
				var ev := lerpf(lerpf(e[o], e[o + 1], tu), lerpf(e[o + gx], e[o + gx + 1], tu), tv)
				var mv := lerpf(lerpf(mt[o], mt[o + 1], tu), lerpf(mt[o + gx], mt[o + gx + 1], tu), tv)
				var hv := lerpf(lerpf(mo[o], mo[o + 1], tu), lerpf(mo[o + gx], mo[o + gx + 1], tu), tv)
				var t := clasificar(ev, mv, hv, arido)
				var k := zz * m.w1 + xx
				tipos[k] = t
				masc[k] = dens[t]
				var pw: Array = pesos[t]
				capas[4 * k] = pw[0]
				capas[4 * k + 1] = pw[1]
				capas[4 * k + 2] = pw[2]
				capas[4 * k + 3] = pw[3]
		z = z1
		if prog.is_valid():
			prog.call(0.05 + 0.2 * float(z) / float(h + 1), "Asignando tipos de terreno")
		await tree.process_frame
	m.tipos = tipos
	m.masc = masc
	m.capas = capas
	var zz2 := 0
	while zz2 <= h:
		m.recalcular(Rect2i(0, zz2, m.w1, mini(96, h + 1 - zz2)))
		zz2 += 96
		if prog.is_valid():
			prog.call(0.25 + 0.7 * float(zz2) / float(h + 1), "Levantando el relieve")
		await tree.process_frame


## Modo "desde semilla": usa el generador de mundos y deja el relieve sin tipos (libre). El bosque de humedad pasa a máscara.
static func desde_generador(m: PM, w: int, sem: int, tipo: String, estilo: String, tree: SceneTree, prog: Callable = Callable()) -> bool:
	var g = GEN.new()
	if prog.is_valid():
		g.progreso.connect(func(f: float, txt: String) -> void: prog.call(f * 0.8, txt))
	var op := {"ancho": w, "tipo": tipo, "bosque": 0.6, "aldeas": 0.6, "aventuras": 0.5, "rios": 0.5, "erosion": 0.6}
	g.generar_async(sem, op)
	var res: Dictionary = await g.terminado
	if res.is_empty():
		return false
	m.estilo = estilo
	var mundo := {"terreno": res["terreno"], "caminos": res.get("caminos", []), "lugares": res.get("lugares", []), "bosque": res.get("bosque", {})}
	if not m.desde_mundo(mundo):
		return false
	m.semilla = sem
	m.poner_estilo(estilo)
	m._preparar_ruidos()
	if prog.is_valid():
		prog.call(0.85, "Plantando bosques")
	await tree.process_frame
	convertir_bosque(m)
	m.bosque_v2 = {}
	return true


## Pasa el bosque v2 (humedad) a máscara por vértice, para poder pintar árboles encima.
static func convertir_bosque(m: PM) -> void:
	var b: Dictionary = m.bosque_v2
	if b.is_empty():
		return
	var si := int(b.get("si", GEO.semilla_reducida(int(b.get("semilla", 1)))))
	var umbral := float(b.get("umbral", 0.5))
	var paso := 4
	var gw := m.ancho / paso + 2
	var gh := m.alto / paso + 2
	var f := PackedFloat32Array()
	f.resize(gw * gh)
	for j in gh:
		for i in gw:
			var v := GEO.humedad(si, int(b.get("ancho", m.ancho)), int(b.get("alto", m.alto)), float(i * paso), float(j * paso))
			f[j * gw + i] = smoothstep(umbral - 0.04, umbral + 0.1, v)
	var im := Image.create_from_data(gw, gh, false, Image.FORMAT_RF, f.to_byte_array())
	im.resize(gw * paso, gh * paso, Image.INTERPOLATE_BILINEAR)
	var g := im.get_data().to_float32_array()
	var ww := gw * paso
	for z in range(0, m.alto + 1):
		for x in range(0, m.ancho + 1):
			m.masc[z * m.w1 + x] = clampi(roundi(g[z * ww + x] * 255.0), 0, 255)
