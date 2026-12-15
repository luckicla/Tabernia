extends RefCounted
## Ríos y lagos del Pintor de mundos. Los ríos son un trazo que se suaviza con una curva, se alarga solo cuesta abajo hasta
## el mar si el trazo acaba en tierra, baja siempre (nunca sube) y talla su cauce en el terreno (a delta, así se deshace y
## sobrevive al repintado). Los lagos excavan una cuenca y añaden un disco de agua a su nivel (datos["lagos"]).

const PM := preload("res://scripts/mundo/pintor_mundo.gd")
const TF := preload("res://scripts/ui/creador/terraformar.gd")


## trazo: puntos del ratón en casillas. Devuelve la zona tocada (Rect2i en vértices) o Rect2i() si el trazo era demasiado corto.
static func rio(m: PM, trazo: Array, ancho: float = 3.0, hondo: float = 0.6) -> Rect2i:
	if trazo.size() < 2:
		return Rect2i()
	var pts_in: Array = []
	for p: Vector2 in trazo:
		if pts_in.is_empty() or (pts_in[pts_in.size() - 1] as Vector2).distance_to(p) > 1.5:
			pts_in.append(p)
	if pts_in.size() < 2:
		return Rect2i()
	var curva: PackedVector2Array = TF.curva(pts_in, 1.6)
	var pts: Array = []
	for q in curva:
		pts.append(q)
	_prolongar_cuesta_abajo(m, pts)
	var n := pts.size()
	if n < 4:
		return Rect2i()
	var hs := PackedFloat32Array()
	hs.resize(n)
	for i in n:
		hs[i] = m.alt_en((pts[i] as Vector2).x, (pts[i] as Vector2).y)
	# superficie del agua: suavizada y siempre bajando
	var suave := hs.duplicate()
	for i in n:
		var s := 0.0
		var c := 0
		for o in range(-6, 7):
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
		ys[i] = maxf(corriente, m.mar + 0.05)
	var puntos: Array = []
	var alturas: Array = []
	var anchos: Array = []
	var ia := 0
	while ia < n:
		var q: Vector2 = pts[ia]
		puntos.append([snappedf(q.x, 0.01), snappedf(q.y, 0.01)])
		alturas.append(snappedf(ys[ia], 0.01))
		anchos.append(snappedf(ancho, 0.01))
		if ia == n - 1:
			break
		ia = mini(ia + 1, n - 1)
	# cauce
	var rx0 := m.ancho
	var rz0 := m.alto
	var rx1 := 0
	var rz1 := 0
	var radio := ancho * 0.5 + 3.0 + minf(22.0, 8.0 + ancho * 1.5)
	for p: Vector2 in pts:
		rx0 = mini(rx0, floori(p.x - radio))
		rz0 = mini(rz0, floori(p.y - radio))
		rx1 = maxi(rx1, ceili(p.x + radio))
		rz1 = maxi(rz1, ceili(p.y + radio))
	var rb := Rect2i(maxi(rx0, 0), maxi(rz0, 0), 0, 0)
	rb.end = Vector2i(mini(rx1 + 1, m.ancho + 1), mini(rz1 + 1, m.alto + 1))
	m.tocar(rb)
	var paso_c := 2
	var i2 := 0
	while i2 < n:
		_carvar(m, pts[i2], ys[i2], ancho, hondo)
		i2 += paso_c
	_carvar(m, pts[n - 1], ys[n - 1], ancho, hondo)
	m.rios.append({"puntos": puntos, "alturas": alturas, "anchos": anchos})
	if m.terreno != null and is_instance_valid(m.terreno):
		m.terreno.poner_rios(m.rios)
	m.marcar(rb)
	m.meta_cambiada.emit()
	return rb


## Si el trazo acaba por encima del mar, sigue la máxima pendiente (con inercia) y, donde el terreno es llano, se dirige al mar más
## cercano, hasta llegar al agua o a un borde.
static func _prolongar_cuesta_abajo(m: PM, pts: Array) -> void:
	var fin: Vector2 = pts[pts.size() - 1]
	if m.alt_en(fin.x, fin.y) <= m.mar + 0.2:
		return
	var dir := ((pts[pts.size() - 1] as Vector2) - (pts[maxi(pts.size() - 4, 0)] as Vector2)).normalized()
	var p := fin
	var al_mar := _hacia_el_mar(m, p)
	for i in 900:
		var h0 := m.alt_en(p.x, p.y)
		var mejor := dir
		var mejor_h := 1e9
		for a in 16:
			var ang := TAU * a / 16.0
			var d := Vector2(cos(ang), sin(ang))
			var h := m.alt_en(p.x + d.x * 3.0, p.y + d.y * 3.0) + 0.15 * (1.0 - d.dot(dir))
			if h < mejor_h:
				mejor_h = h
				mejor = d
		var deseo := mejor
		if mejor_h > h0 - 0.12:
			if i % 40 == 0:
				al_mar = _hacia_el_mar(m, p)
			deseo = al_mar if al_mar != Vector2.ZERO else mejor
			if al_mar == Vector2.ZERO and mejor_h >= h0 - 0.01:
				break
		dir = (dir * 0.7 + deseo * 0.3).normalized()
		p += dir * 1.6
		if p.x < 1.0 or p.y < 1.0 or p.x > m.ancho - 1.0 or p.y > m.alto - 1.0:
			break
		pts.append(p)
		if m.alt_en(p.x, p.y) <= m.mar + 0.2:
			break


## Dirección (unitaria) hacia el punto de agua más cercano (anillos crecientes), o ZERO si no hay.
static func _hacia_el_mar(m: PM, p: Vector2) -> Vector2:
	var r := 6.0
	while r < 600.0:
		for a in 24:
			var ang := TAU * a / 24.0
			var q := p + Vector2(cos(ang), sin(ang)) * r
			if q.x < 0.0 or q.y < 0.0 or q.x > m.ancho or q.y > m.alto:
				continue
			if m.alt_en(q.x, q.y) <= m.mar + 0.2:
				return (q - p).normalized()
		r += 6.0
	return Vector2.ZERO


static func _carvar(m: PM, c: Vector2, superficie: float, ancho_rio: float, hondo: float) -> void:
	var cauce := superficie - hondo - 0.04 * ancho_rio
	var mitad := ancho_rio * 0.5
	var r := mitad + 3.0 + minf(22.0, 8.0 + ancho_rio * 1.5)
	for iz in range(maxi(0, floori(c.y - r)), mini(m.alto, ceili(c.y + r)) + 1):
		for ix in range(maxi(0, floori(c.x - r)), mini(m.ancho, ceili(c.x + r)) + 1):
			var d := Vector2(ix - c.x, iz - c.y).length()
			if d > r:
				continue
			var k := iz * m.w1 + ix
			var objetivo := cauce + maxf(0.0, d - mitad) * 0.45
			var peso := 1.0 - smoothstep(r * 0.5, r, d)
			var nuevo := minf(m.alt[k], lerpf(m.alt[k], objetivo, peso))
			if nuevo < m.alt[k] - 0.00001:
				m.sumar(k, nuevo - m.alt[k])


## Lago: cuenca circular con un disco de agua. Su nivel es el del punto más bajo de la orilla, para que no se salga.
static func lago(m: PM, c: Vector2, r: float, prof: float = 2.0) -> Rect2i:
	r = maxf(r, 2.5)
	var nivel := 1e9
	for a in 24:
		var ang := TAU * a / 24.0
		nivel = minf(nivel, m.alt_en(c.x + cos(ang) * r, c.y + sin(ang) * r))
	nivel = maxf(nivel - 0.12, m.mar + 0.25)
	var re := r * 1.5
	var rb := m.rect_vertices(c, re, 1)
	m.tocar(rb)
	for z in range(rb.position.y, rb.end.y):
		for x in range(rb.position.x, rb.end.x):
			var d := Vector2(x - c.x, z - c.y).length() / r
			if d >= 1.5:
				continue
			var k := z * m.w1 + x
			var objetivo: float
			if d < 1.0:
				objetivo = nivel - prof * (1.0 - d * d)
			else:
				objetivo = lerpf(nivel, m.alt[k], smoothstep(1.0, 1.5, d))
			var nuevo := minf(m.alt[k], objetivo)
			if nuevo < m.alt[k] - 0.00001:
				m.sumar(k, nuevo - m.alt[k])
	m.lagos.append({"uid": m.nuevo_uid("lago"), "pos": [snappedf(c.x, 0.01), snappedf(nivel, 0.01), snappedf(c.y, 0.01)],
		"r": snappedf(r * 0.9, 0.01), "color": "#2f7fa8cc"})
	m.marcar(rb)
	m.meta_cambiada.emit()
	return rb


static func quitar_ultimo_rio(m: PM) -> bool:
	if m.rios.is_empty():
		return false
	m.rios.pop_back()
	if m.terreno != null and is_instance_valid(m.terreno):
		m.terreno.poner_rios(m.rios)
	m.meta_cambiada.emit()
	return true


static func quitar_ultimo_lago(m: PM) -> bool:
	if m.lagos.is_empty():
		return false
	m.lagos.pop_back()
	m.meta_cambiada.emit()
	return true
