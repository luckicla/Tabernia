extends RefCounted
## Herramientas de terreno del creador que no están en terreno.gd (solo trae subir, bajar, alisar, aplanar y pintar):
## ruido, erosión local, terrazas, acantilados, rampas, cauces de río, lagos y poblados.
## Todo escribe en terreno.alturas y refresca la zona con terreno._refrescar_zona (si hace falta una función pública,
## ver "API creador 0.5.0" en PLAN.md).
## Unidades: casillas (x, z) y alturas en unidades de mundo.

const FORMA_BORDE := 0.35


static func _idx(t: Object, x: int, z: int) -> int:
	return z * (int(t.get("ancho")) + 1) + x


static func _alt(t: Object, x: int, z: int) -> float:
	var a: PackedFloat32Array = t.get("alturas")
	var w: int = int(t.get("ancho"))
	var h: int = int(t.get("alto"))
	return a[clampi(z, 0, h) * (w + 1) + clampi(x, 0, w)]


static func refrescar(t: Object, x0: int, z0: int, x1: int, z1: int, agua: bool = true) -> void:
	x0 = clampi(x0, 0, int(t.get("ancho")))
	x1 = clampi(x1, 0, int(t.get("ancho")))
	z0 = clampi(z0, 0, int(t.get("alto")))
	z1 = clampi(z1, 0, int(t.get("alto")))
	if t.has_method("_refrescar_zona"):
		t.call("_refrescar_zona", x0, z0, x1, z1, true, agua)
	elif t.has_method("cargar") and t.has_method("a_dict"):
		t.call("cargar", t.call("a_dict"))
	t.emit_signal("cambiado")


static func _rect(t: Object, c: Vector2, r: float) -> Rect2i:
	var w: int = int(t.get("ancho"))
	var h: int = int(t.get("alto"))
	return Rect2i(maxi(0, floori(c.x - r)), maxi(0, floori(c.y - r)),
		mini(w, ceili(c.x + r)) - maxi(0, floori(c.x - r)) + 1, mini(h, ceili(c.y + r)) - maxi(0, floori(c.y - r)) + 1)


static func _caida(d: float, r: float) -> float:
	var q := clampf(1.0 - d / r, 0.0, 1.0)
	return q * q * (3.0 - 2.0 * q)


## Suma ruido fractal dentro del pincel (relieve local).
static func ruido(t: Object, c: Vector2, r: float, fuerza: float, semilla: int = 1, dt: float = 1.0) -> Rect2i:
	var a: PackedFloat32Array = t.get("alturas")
	var rc := _rect(t, c, r)
	var fn := FastNoiseLite.new()
	fn.seed = semilla
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn.fractal_octaves = 4
	fn.frequency = 0.09
	for z in range(rc.position.y, rc.end.y):
		for x in range(rc.position.x, rc.end.x):
			var d := Vector2(x - c.x, z - c.y).length()
			if d >= r:
				continue
			a[_idx(t, x, z)] += fn.get_noise_2d(x, z) * fuerza * _caida(d, r) * dt
	t.set("alturas", a)
	refrescar(t, rc.position.x, rc.position.y, rc.end.x, rc.end.y)
	return rc


## Erosión térmica local: el material de las pendientes fuertes baja a los vecinos más bajos.
static func erosion(t: Object, c: Vector2, r: float, fuerza: float, pasadas: int = 3) -> Rect2i:
	var a: PackedFloat32Array = t.get("alturas")
	var rc := _rect(t, c, r)
	var w: int = int(t.get("ancho"))
	var h: int = int(t.get("alto"))
	var talud := 0.55
	for _p in pasadas:
		var copia := a.duplicate()
		for z in range(maxi(rc.position.y, 1), mini(rc.end.y, h)):
			for x in range(maxi(rc.position.x, 1), mini(rc.end.x, w)):
				var d := Vector2(x - c.x, z - c.y).length()
				if d >= r:
					continue
				var k := _idx(t, x, z)
				var f := _caida(d, r) * clampf(fuerza, 0.0, 1.0)
				for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var k2 := _idx(t, x + o.x, z + o.y)
					var dif: float = copia[k] - copia[k2]
					if dif > talud:
						var mov := (dif - talud) * 0.25 * f
						a[k] -= mov
						a[k2] += mov
	t.set("alturas", a)
	refrescar(t, rc.position.x, rc.position.y, rc.end.x, rc.end.y)
	return rc


## Escalones: redondea la altura a múltiplos de paso con una transición suave.
static func terraza(t: Object, c: Vector2, r: float, paso: float, fuerza: float = 1.0) -> Rect2i:
	var a: PackedFloat32Array = t.get("alturas")
	var rc := _rect(t, c, r)
	paso = maxf(paso, 0.2)
	for z in range(rc.position.y, rc.end.y):
		for x in range(rc.position.x, rc.end.x):
			var d := Vector2(x - c.x, z - c.y).length()
			if d >= r:
				continue
			var k := _idx(t, x, z)
			var h := a[k]
			var q := h / paso
			var base := floorf(q)
			var fr := q - base
			# meseta con talud corto: la mayor parte del escalón es plana
			var s := smoothstep(0.62, 0.9, fr)
			var obj := (base + s) * paso
			a[k] = lerpf(h, obj, _caida(d, r) * clampf(fuerza, 0.0, 1.0))
	t.set("alturas", a)
	refrescar(t, rc.position.x, rc.position.y, rc.end.x, rc.end.y)
	return rc


## Acantilado a lo largo de la recta a-b: un lado sube `altura` (o baja si es negativa) con una pared casi vertical.
## ancho = zona de influencia hacia el lado alto (casillas).
static func acantilado(t: Object, pa: Vector2, pb: Vector2, altura: float, ancho: float = 6.0, pared: float = 1.2) -> Rect2i:
	var a: PackedFloat32Array = t.get("alturas")
	var minp := Vector2(minf(pa.x, pb.x), minf(pa.y, pb.y)) - Vector2(ancho + pared, ancho + pared)
	var maxp := Vector2(maxf(pa.x, pb.x), maxf(pa.y, pb.y)) + Vector2(ancho + pared, ancho + pared)
	var rc := Rect2i(maxi(0, floori(minp.x)), maxi(0, floori(minp.y)), 0, 0)
	rc.end = Vector2i(mini(int(t.get("ancho")), ceili(maxp.x)) + 1, mini(int(t.get("alto")), ceili(maxp.y)) + 1)
	var ab := pb - pa
	var l2 := maxf(ab.length_squared(), 0.0001)
	var n := Vector2(-ab.y, ab.x).normalized()
	for z in range(rc.position.y, rc.end.y):
		for x in range(rc.position.x, rc.end.x):
			var p := Vector2(x, z)
			var s := clampf((p - pa).dot(ab) / l2, 0.0, 1.0)
			var proy := pa + ab * s
			var lado := (p - proy).dot(n)           # >0: lado alto
			var t_raw := (p - pa).dot(ab) / l2
			if t_raw < -0.02 or t_raw > 1.02:
				continue
			var extremo := 1.0
			var q := smoothstep(-pared, pared * 0.3, lado)
			var falda := 1.0 - smoothstep(ancho * 0.6, ancho + pared, lado)   # fuera del lado alto el efecto se apaga
			var peso := q * (1.0 if lado <= 0.0 else falda)
			a[_idx(t, x, z)] += altura * peso * extremo
	t.set("alturas", a)
	refrescar(t, rc.position.x, rc.position.y, rc.end.x, rc.end.y)
	return rc


## Rampa entre a y b: la altura pasa linealmente de la de a a la de b dentro de un pasillo de `ancho` casillas.
static func rampa(t: Object, pa: Vector2, pb: Vector2, ancho: float = 4.0, borde: float = 3.0) -> Rect2i:
	var a: PackedFloat32Array = t.get("alturas")
	var w: int = int(t.get("ancho"))
	var h: int = int(t.get("alto"))
	var ha := _alt_bil(a, w, h, pa)
	var hb := _alt_bil(a, w, h, pb)
	var m := ancho * 0.5 + borde
	var rc := Rect2i(maxi(0, floori(minf(pa.x, pb.x) - m)), maxi(0, floori(minf(pa.y, pb.y) - m)), 0, 0)
	rc.end = Vector2i(mini(w, ceili(maxf(pa.x, pb.x) + m)) + 1, mini(h, ceili(maxf(pa.y, pb.y) + m)) + 1)
	var ab := pb - pa
	var l2 := maxf(ab.length_squared(), 0.0001)
	for z in range(rc.position.y, rc.end.y):
		for x in range(rc.position.x, rc.end.x):
			var p := Vector2(x, z)
			var s := clampf((p - pa).dot(ab) / l2, 0.0, 1.0)
			var d := (p - (pa + ab * s)).length()
			if d > m:
				continue
			var peso := 1.0 - smoothstep(ancho * 0.5, m, d)
			var obj := lerpf(ha, hb, s)
			var k := _idx(t, x, z)
			a[k] = lerpf(a[k], obj, peso)
	t.set("alturas", a)
	refrescar(t, rc.position.x, rc.position.y, rc.end.x, rc.end.y)
	return rc


static func _alt_bil(a: PackedFloat32Array, w: int, h: int, p: Vector2) -> float:
	var x := clampf(p.x, 0.0, float(w))
	var z := clampf(p.y, 0.0, float(h))
	var ix := mini(int(x), w - 1)
	var iz := mini(int(z), h - 1)
	var fx := x - ix
	var fz := z - iz
	var k := iz * (w + 1) + ix
	return lerpf(lerpf(a[k], a[k + 1], fx), lerpf(a[k + w + 1], a[k + w + 2], fx), fz)


## Aplana un rectángulo (casillas) a la altura media y funde los bordes.
static func aplanar_area(t: Object, rect: Rect2, borde: float = 3.0) -> Rect2i:
	var a: PackedFloat32Array = t.get("alturas")
	var w: int = int(t.get("ancho"))
	var h: int = int(t.get("alto"))
	var s := 0.0
	var n := 0
	for z in range(maxi(0, floori(rect.position.y)), mini(h, ceili(rect.end.y)) + 1):
		for x in range(maxi(0, floori(rect.position.x)), mini(w, ceili(rect.end.x)) + 1):
			s += a[_idx(t, x, z)]
			n += 1
	if n == 0:
		return Rect2i()
	var obj := s / n
	var rc := Rect2i(maxi(0, floori(rect.position.x - borde)), maxi(0, floori(rect.position.y - borde)), 0, 0)
	rc.end = Vector2i(mini(w, ceili(rect.end.x + borde)) + 1, mini(h, ceili(rect.end.y + borde)) + 1)
	var c := rect.get_center()
	for z in range(rc.position.y, rc.end.y):
		for x in range(rc.position.x, rc.end.x):
			var dx := maxf(maxf(rect.position.x - x, x - rect.end.x), 0.0)
			var dz := maxf(maxf(rect.position.y - z, z - rect.end.y), 0.0)
			var d := Vector2(dx, dz).length()
			if d >= borde:
				continue
			var peso := 1.0 - smoothstep(0.0, borde, d)
			var k := _idx(t, x, z)
			a[k] = lerpf(a[k], obj, peso)
	t.set("alturas", a)
	refrescar(t, rc.position.x, rc.position.y, rc.end.x, rc.end.y)
	return rc


## Curva de Catmull-Rom por los puntos (x, z) con un punto cada `paso` casillas.
static func curva(pts: Array, paso: float = 1.0) -> PackedVector2Array:
	var res := PackedVector2Array()
	var n := pts.size()
	if n < 2:
		return res
	for i in n - 1:
		var p0 := _pv(pts[maxi(i - 1, 0)])
		var p1 := _pv(pts[i])
		var p2 := _pv(pts[i + 1])
		var p3 := _pv(pts[mini(i + 2, n - 1)])
		var largo := maxf(p1.distance_to(p2), 0.001)
		var pasos := maxi(int(ceil(largo / paso)), 1)
		for j in pasos:
			var u := float(j) / pasos
			var u2 := u * u
			var u3 := u2 * u
			res.append(0.5 * ((2.0 * p1) + (-p0 + p2) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3))
	res.append(_pv(pts[n - 1]))
	return res


static func _pv(v: Variant) -> Vector2:
	if v is Vector2:
		return v
	return Vector2(float(v[0]), float(v[1]))


## Río por los puntos trazados: talla el cauce y devuelve la entrada para terreno.rios
## {"puntos":[[x,z],...], "alturas":[...], "anchos":[...]} (la superficie baja siempre de la fuente a la desembocadura).
static func rio(t: Object, trazo: Array, ancho: float = 3.0, prof: float = 0.9) -> Dictionary:
	var pts := curva(trazo, 1.0)
	if pts.size() < 2:
		return {}
	var a: PackedFloat32Array = t.get("alturas")
	var w: int = int(t.get("ancho"))
	var h: int = int(t.get("alto"))
	var n := pts.size()
	var sup := PackedFloat32Array()
	sup.resize(n)
	# superficie: altura del terreno suavizada y monótona (nunca sube aguas abajo)
	var crudo := PackedFloat32Array()
	crudo.resize(n)
	for i in n:
		crudo[i] = _alt_bil(a, w, h, pts[i])
	var suave := crudo.duplicate()
	for i in n:
		var s := 0.0
		var q := 0
		for o in range(-5, 6):
			var j := i + o
			if j >= 0 and j < n:
				s += crudo[j]
				q += 1
		suave[i] = s / q
	var tope := 1e9
	for i in n:
		tope = minf(tope - 0.004, suave[i] - 0.12)
		sup[i] = tope
	var x0 := w
	var z0 := h
	var x1 := 0
	var z1 := 0
	var anchos: Array = []
	var puntos: Array = []
	var alturas: Array = []
	for i in n:
		var ai := ancho * (0.55 + 0.45 * float(i) / maxf(n - 1, 1))
		var cauce := sup[i] - prof - 0.03 * ai
		var r := ai * 0.5 + 2.4
		var c := pts[i]
		for iz in range(maxi(0, floori(c.y - r)), mini(h, ceili(c.y + r)) + 1):
			for ix in range(maxi(0, floori(c.x - r)), mini(w, ceili(c.x + r)) + 1):
				var d := Vector2(ix - c.x, iz - c.y).length()
				if d > r:
					continue
				var peso := 1.0 - smoothstep(ai * 0.45, r, d)
				var k := _idx(t, ix, iz)
				a[k] = minf(a[k], lerpf(a[k], cauce, peso))
				x0 = mini(x0, ix)
				z0 = mini(z0, iz)
				x1 = maxi(x1, ix)
				z1 = maxi(z1, iz)
		puntos.append([snappedf(c.x, 0.01), snappedf(c.y, 0.01)])
		alturas.append(snappedf(sup[i], 0.01))
		anchos.append(snappedf(ai, 0.01))
	t.set("alturas", a)
	refrescar(t, x0, z0, x1, z1)
	return {"puntos": puntos, "alturas": alturas, "anchos": anchos}


## Lago circular: excava una cuenca hasta nivel-prof y suaviza la orilla. Devuelve la zona tocada.
static func lago(t: Object, c: Vector2, r: float, nivel: float, prof: float = 1.2) -> Rect2i:
	var a: PackedFloat32Array = t.get("alturas")
	var re := r * 1.45
	var rc := _rect(t, c, re)
	for z in range(rc.position.y, rc.end.y):
		for x in range(rc.position.x, rc.end.x):
			var d := Vector2(x - c.x, z - c.y).length()
			if d >= re:
				continue
			var k := _idx(t, x, z)
			var fondo := nivel - prof * (1.0 - pow(clampf(d / r, 0.0, 1.0), 2.0) * 0.55)
			var objetivo := fondo
			if d > r * 0.55:
				objetivo = lerpf(fondo, a[k], smoothstep(r * 0.55, re, d))
			a[k] = minf(a[k], objetivo)
	t.set("alturas", a)
	refrescar(t, rc.position.x, rc.position.y, rc.end.x, rc.end.y)
	return rc


## Pendiente (0 plano, 1 = 45 grados) en un punto.
static func pendiente(t: Object, x: float, z: float) -> float:
	var n: Vector3 = t.call("normal_en", x, z)
	return sqrt(maxf(1.0 - n.y * n.y, 0.0)) / maxf(n.y, 0.01)
