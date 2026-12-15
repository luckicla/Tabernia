extends RefCounted
## Herramientas de esculpir del Pintor de mundos. Todas trabajan sobre el modelo (PintorMundo): suman a la altura y a `delta`,
## así lo esculpido sobrevive si luego se repinta el tipo de terreno. Unidades: casillas; los pinceles "continuos" reciben dt.

const PM := preload("res://scripts/mundo/pintor_mundo.gd")
const TF := preload("res://scripts/ui/creador/terraformar.gd")

const HERRAMIENTAS := ["subir", "bajar", "alisar", "aplanar", "montana", "colina", "crater", "valle", "acantilado", "terraza", "ruido", "erosion"]
## Cuáles se aplican de forma continua mientras se mantiene pulsado (el resto son sellos de un solo clic).
const CONTINUAS := ["subir", "bajar", "alisar", "aplanar", "ruido", "erosion", "terraza"]


## Proxy mínimo con lo que Terraformar espera de un terreno (alturas, ancho, alto, refresco). No toca el 3D.
class Proxy extends RefCounted:
	signal cambiado
	var ancho: int = 0
	var alto: int = 0
	var alturas := PackedFloat32Array()
	func _refrescar_zona(_a: int, _b: int, _c: int, _d: int, _e: bool, _f: bool) -> void:
		pass


static func continua(h: String) -> bool:
	return h in CONTINUAS


## Banda de filas [x, y) a la que se limitan las herramientas (el pincel grande se reparte en bandas entre fotogramas). (-1, -1) = todo.
static var banda := Vector2i(-1, -1)


static func _zona(m: PM, c: Vector2, r: float) -> Rect2i:
	var rb := m.rect_vertices(c, r, 1)
	m.tocar(rb)
	if banda.x >= 0:
		var z0 := maxi(rb.position.y, banda.x)
		var z1 := mini(rb.end.y, banda.y)
		rb = Rect2i(rb.position.x, z0, rb.size.x, maxi(z1 - z0, 0))
	return rb


static func subir(m: PM, c: Vector2, r: float, fuerza: float, dureza: float, dt: float, signo: float = 1.0) -> void:
	var rb := _zona(m, c, r)
	var r2 := r * r
	var inv := 1.0 / r
	var k0 := signo * fuerza * dt
	for z in range(rb.position.y, rb.end.y):
		var dz := float(z) - c.y
		var dz2 := dz * dz
		if dz2 >= r2:
			continue
		var hx := sqrt(r2 - dz2)
		var xa := maxi(rb.position.x, ceili(c.x - hx))
		var xb := mini(rb.end.x - 1, floori(c.x + hx))
		var fila := z * m.w1
		for x in range(xa, xb + 1):
			var dx := float(x) - c.x
			var dh := k0 * PM._caida(sqrt(dz2 + dx * dx) * inv, dureza)
			var k := fila + x
			m.alt[k] += dh
			m.delta[k] += dh
	m.marcar(rb)


static func alisar(m: PM, c: Vector2, r: float, fuerza: float, dureza: float, dt: float) -> void:
	var rb := _zona(m, c, r)
	var nx := rb.size.x
	var nz := rb.size.y
	if nx <= 0 or nz <= 0:
		return
	# media de 5x5 en dos pasadas (horizontal y vertical): 10 sumas por vértice en vez de 25
	var hor := PackedFloat32Array()
	hor.resize((nz + 4) * nx)
	for zz in nz + 4:
		var gz := clampi(rb.position.y - 2 + zz, 0, m.alto)
		var fila := gz * m.w1
		for x in nx:
			var gx := rb.position.x + x
			var s0 := 0.0
			for dx in range(-2, 3):
				s0 += m.alt[fila + clampi(gx + dx, 0, m.ancho)]
			hor[zz * nx + x] = s0
	var r2 := r * r
	var inv := 1.0 / r
	var kf := fuerza * dt * 0.5
	for z in nz:
		var gz := rb.position.y + z
		var dz := float(gz) - c.y
		var dz2 := dz * dz
		if dz2 >= r2:
			continue
		var hx := sqrt(r2 - dz2)
		var xa := maxi(0, ceili(c.x - hx) - rb.position.x)
		var xb := mini(nx - 1, floori(c.x + hx) - rb.position.x)
		for x in range(xa, xb + 1):
			var gx := rb.position.x + x
			var dx := float(gx) - c.x
			var media := (hor[z * nx + x] + hor[(z + 1) * nx + x] + hor[(z + 2) * nx + x] + hor[(z + 3) * nx + x] + hor[(z + 4) * nx + x]) * 0.04
			var k := gz * m.w1 + gx
			var f := clampf(PM._caida(sqrt(dz2 + dx * dx) * inv, dureza) * kf, 0.0, 1.0)
			m.sumar(k, (media - m.alt[k]) * f)
	m.marcar(rb)


## altura = NAN: usa la altura del punto donde empezó el trazo.
static func aplanar(m: PM, c: Vector2, r: float, fuerza: float, dureza: float, dt: float, altura: float = NAN) -> void:
	var rb := _zona(m, c, r)
	var objetivo := altura
	if is_nan(objetivo):
		if is_nan(m.ref_aplanar()):
			m.fijar_ref_aplanar(m.alt_en(c.x, c.y))
		objetivo = m.ref_aplanar()
	var r2 := r * r
	var inv := 1.0 / r
	var kf := fuerza * dt * 0.6
	for z in range(rb.position.y, rb.end.y):
		var dz := float(z) - c.y
		var dz2 := dz * dz
		if dz2 >= r2:
			continue
		var hx := sqrt(r2 - dz2)
		var xa := maxi(rb.position.x, ceili(c.x - hx))
		var xb := mini(rb.end.x - 1, floori(c.x + hx))
		for x in range(xa, xb + 1):
			var dx := float(x) - c.x
			var k := z * m.w1 + x
			var f := clampf(PM._caida(sqrt(dz2 + dx * dx) * inv, dureza) * kf, 0.0, 1.0)
			m.sumar(k, (objetivo - m.alt[k]) * f)
	m.marcar(rb)


## Sello de montaña: un clic y sale una montaña con crestas. altura = altura del pico en casillas.
static func montana(m: PM, c: Vector2, r: float, altura: float, sem: int = 1) -> void:
	var rb := _zona(m, c, r)
	var fn := FastNoiseLite.new()
	fn.seed = sem
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn.fractal_octaves = 4
	fn.frequency = 0.06
	var fr := FastNoiseLite.new()
	fr.seed = sem + 5
	fr.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fr.fractal_type = FastNoiseLite.FRACTAL_FBM
	fr.fractal_octaves = 3
	fr.frequency = 0.045
	for z in range(rb.position.y, rb.end.y):
		for x in range(rb.position.x, rb.end.x):
			var d := Vector2(x - c.x, z - c.y).length() / r
			if d >= 1.0:
				continue
			var cono := pow(1.0 - d, 1.5)
			var cresta := 1.0 - minf(absf(fr.get_noise_2d(x, z)) * 1.8, 1.0)
			var rel := cono * (0.6 + 0.55 * cresta * cresta + 0.2 * fn.get_noise_2d(x, z))
			m.sumar(z * m.w1 + x, altura * rel)
	m.marcar(rb)


static func colina(m: PM, c: Vector2, r: float, altura: float, sem: int = 1) -> void:
	var rb := _zona(m, c, r)
	var fn := FastNoiseLite.new()
	fn.seed = sem
	fn.frequency = 0.08
	for z in range(rb.position.y, rb.end.y):
		for x in range(rb.position.x, rb.end.x):
			var d := Vector2(x - c.x, z - c.y).length() / r
			if d >= 1.0:
				continue
			var f := 1.0 - smoothstep(0.0, 1.0, d)
			m.sumar(z * m.w1 + x, altura * f * f * (1.0 + 0.12 * fn.get_noise_2d(x, z)) + altura * 0.35 * f * (1.0 - f))
	m.marcar(rb)


static func crater(m: PM, c: Vector2, r: float, prof: float) -> void:
	var rb := _zona(m, c, r)
	for z in range(rb.position.y, rb.end.y):
		for x in range(rb.position.x, rb.end.x):
			var d := Vector2(x - c.x, z - c.y).length() / r
			if d >= 1.0:
				continue
			var cuenco := -prof * (1.0 - smoothstep(0.0, 0.66, d))
			var borde := prof * 0.45 * exp(-pow((d - 0.78) / 0.13, 2.0)) * (1.0 - smoothstep(0.88, 1.0, d))
			m.sumar(z * m.w1 + x, cuenco + borde)
	m.marcar(rb)


static func valle(m: PM, c: Vector2, r: float, prof: float) -> void:
	var rb := _zona(m, c, r)
	for z in range(rb.position.y, rb.end.y):
		for x in range(rb.position.x, rb.end.x):
			var d := Vector2(x - c.x, z - c.y).length() / r
			if d >= 1.0:
				continue
			var f := 1.0 - smoothstep(0.0, 1.0, d)
			m.sumar(z * m.w1 + x, -prof * f * sqrt(f))
	m.marcar(rb)


# ------------------------------------------------------------------ las que ya tiene Terraformar (con deshacer y delta)
static func _envolver(m: PM, rc_antes: Rect2i, f: Callable) -> void:
	m.tocar(rc_antes)
	var p := Proxy.new()
	p.ancho = m.ancho
	p.alto = m.alto
	p.alturas = m.alt.duplicate()
	var rc: Rect2i = f.call(p)
	var a: PackedFloat32Array = p.alturas
	var r2 := rc_antes.merge(rc)
	m.tocar(r2)
	for z in range(maxi(r2.position.y, 0), mini(r2.end.y, m.alto + 1)):
		for x in range(maxi(r2.position.x, 0), mini(r2.end.x, m.ancho + 1)):
			var k := z * m.w1 + x
			var dh := a[k] - m.alt[k]
			if absf(dh) > 0.00001:
				m.sumar(k, dh)
	m.marcar(r2)


static func ruido(m: PM, c: Vector2, r: float, fuerza: float, dt: float, sem: int = 1) -> void:
	var rb := _zona(m, c, r)
	var fn := FastNoiseLite.new()
	fn.seed = sem
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn.fractal_octaves = 4
	fn.frequency = 0.09
	var r2 := r * r
	var k0 := fuerza * dt
	for z in range(rb.position.y, rb.end.y):
		var dz := float(z) - c.y
		var dz2 := dz * dz
		if dz2 >= r2:
			continue
		var hx := sqrt(r2 - dz2)
		var xa := maxi(rb.position.x, ceili(c.x - hx))
		var xb := mini(rb.end.x - 1, floori(c.x + hx))
		for x in range(xa, xb + 1):
			var dx := float(x) - c.x
			var d := sqrt(dz2 + dx * dx)
			var q := 1.0 - d / r
			m.sumar(z * m.w1 + x, fn.get_noise_2d(x, z) * k0 * q * q * (3.0 - 2.0 * q))
	m.marcar(rb)


## Erosión térmica local: el material de las pendientes fuertes baja a los vecinos más bajos (una pasada por sello).
static func erosion(m: PM, c: Vector2, r: float, fuerza: float) -> void:
	var rb := _zona(m, c, r)
	var z0 := maxi(rb.position.y, 1)
	var z1 := mini(rb.end.y, m.alto)
	if z1 <= z0:
		return
	var f0 := clampf(fuerza, 0.0, 1.0) * 1.6
	var talud := 0.55
	var fila0 := z0 - 1
	var copia := m.alt.slice(fila0 * m.w1, (z1 + 1) * m.w1)
	var r2 := r * r
	var w1 := m.w1
	for z in range(z0, z1):
		var dz := float(z) - c.y
		var dz2 := dz * dz
		if dz2 >= r2:
			continue
		var hx := sqrt(r2 - dz2)
		var xa := maxi(maxi(rb.position.x, 1), ceili(c.x - hx))
		var xb := mini(mini(rb.end.x - 1, m.ancho - 1), floori(c.x + hx))
		for x in range(xa, xb + 1):
			var dx := float(x) - c.x
			var q := clampf(1.0 - sqrt(dz2 + dx * dx) / r, 0.0, 1.0)
			var f := q * q * (3.0 - 2.0 * q) * f0
			var k := z * w1 + x
			var ck := (z - fila0) * w1 + x
			for o: int in [1, -1, w1, -w1]:
				var dif: float = copia[ck] - copia[ck + o]
				if dif > talud:
					var mov := (dif - talud) * 0.25 * f
					m.sumar(k, -mov)
					m.sumar(k + o, mov)
	m.marcar(Rect2i(rb.position.x, z0 - 1, rb.size.x, z1 - z0 + 2))


## Escalones: redondea la altura a múltiplos de paso con una transición suave.
static func terraza(m: PM, c: Vector2, r: float, paso: float, fuerza: float) -> void:
	var rb := _zona(m, c, r)
	paso = maxf(paso, 0.2)
	var f0 := clampf(fuerza, 0.0, 1.0)
	var r2 := r * r
	for z in range(rb.position.y, rb.end.y):
		var dz := float(z) - c.y
		var dz2 := dz * dz
		if dz2 >= r2:
			continue
		var hx := sqrt(r2 - dz2)
		var xa := maxi(rb.position.x, ceili(c.x - hx))
		var xb := mini(rb.end.x - 1, floori(c.x + hx))
		for x in range(xa, xb + 1):
			var dx := float(x) - c.x
			var q0 := clampf(1.0 - sqrt(dz2 + dx * dx) / r, 0.0, 1.0)
			var k := z * m.w1 + x
			var h := m.alt[k]
			var q := h / paso
			var base := floorf(q)
			var obj := (base + smoothstep(0.62, 0.9, q - base)) * paso
			m.sumar(k, (obj - h) * q0 * q0 * (3.0 - 2.0 * q0) * f0)
	m.marcar(rb)


## Pared entre a y b: el lado izquierdo (según el sentido del trazo) sube `altura` (o baja si es negativa).
static func acantilado(m: PM, a: Vector2, b: Vector2, altura: float, ancho_zona: float = 8.0) -> void:
	var r := Rect2i(maxi(0, floori(minf(a.x, b.x) - ancho_zona - 3)), maxi(0, floori(minf(a.y, b.y) - ancho_zona - 3)), 0, 0)
	r.end = Vector2i(mini(m.ancho + 1, ceili(maxf(a.x, b.x) + ancho_zona + 3)), mini(m.alto + 1, ceili(maxf(a.y, b.y) + ancho_zona + 3)))
	_envolver(m, r, func(p: Object) -> Rect2i: return TF.acantilado(p, a, b, altura, ancho_zona, 1.2))


static func aplanar_rect(m: PM, rect: Rect2, borde: float = 3.0) -> void:
	var r := Rect2i(maxi(0, floori(rect.position.x - borde - 2)), maxi(0, floori(rect.position.y - borde - 2)), 0, 0)
	r.end = Vector2i(mini(m.ancho + 1, ceili(rect.end.x + borde + 2)), mini(m.alto + 1, ceili(rect.end.y + borde + 2)))
	_envolver(m, r, func(p: Object) -> Rect2i: return TF.aplanar_area(p, rect, borde))


## Aplica una herramienta por su id. Devuelve true si fue un sello de un solo clic (la UI no la repite).
static func aplicar(m: PM, herr: String, c: Vector2, r: float, fuerza: float, dureza: float, dt: float, op: Dictionary = {}) -> void:
	match herr:
		"subir": subir(m, c, r, fuerza, dureza, dt, 1.0)
		"bajar": subir(m, c, r, fuerza, dureza, dt, -1.0)
		"alisar": alisar(m, c, r, fuerza, dureza, dt)
		"aplanar": aplanar(m, c, r, fuerza, dureza, dt, float(op.get("altura", NAN)))
		"montana": montana(m, c, r, float(op.get("altura", 20.0)), int(op.get("semilla", 1)))
		"colina": colina(m, c, r, float(op.get("altura", 6.0)), int(op.get("semilla", 1)))
		"crater": crater(m, c, r, float(op.get("altura", 6.0)))
		"valle": valle(m, c, r, float(op.get("altura", 6.0)))
		"ruido": ruido(m, c, r, fuerza * 0.5, dt, int(op.get("semilla", 1)))
		"erosion": erosion(m, c, r, clampf(fuerza * 0.12 * dt * 6.0, 0.0, 1.0))
		"terraza": terraza(m, c, r, float(op.get("paso", 2.0)), clampf(fuerza * dt * 0.5, 0.0, 1.0))
