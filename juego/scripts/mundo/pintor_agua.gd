extends RefCounted
## Ríos y lagos del Pintor de mundos. Los ríos son un trazo que se suaviza con una curva, se alarga solo cuesta abajo hasta
## el mar si el trazo acaba en tierra, baja siempre (nunca sube) y talla su cauce en el terreno (a delta, así se deshace y
## sobrevive al repintado). Los lagos excavan una cuenca y añaden un disco de agua a su nivel (datos["lagos"]).

const PM := preload("res://scripts/mundo/pintor_mundo.gd")
const TF := preload("res://scripts/ui/creador/terraformar.gd")


## Río como trabajo por etapas: en cada paso(ms) hace lo que cabe en el presupuesto y devuelve true cuando acabó. Así soltar el
## ratón tras un río largo no congela el programa (prolongar cuesta abajo y tallar el cauce se reparten entre fotogramas).
class RioJob extends RefCounted:
	var m: PM
	var ancho := 3.0
	var hondo := 0.6
	var pts: Array = []
	var etapa := 0               ## 0 prolongar cuesta abajo, 1 alturas del agua, 2 tallar el cauce, 3 cerrar
	var i := 0
	var p := Vector2.ZERO
	var dir := Vector2.RIGHT
	var al_mar := Vector2.ZERO
	var al_mar_listo := false
	var ys := PackedFloat32Array()
	var rb := Rect2i()
	var hecho := false
	var tocado := Rect2i()

	func _init(modelo: PM, trazo: Array, ancho_rio: float, hondo_rio: float) -> void:
		m = modelo
		ancho = ancho_rio
		hondo = hondo_rio
		var pts_in: Array = []
		for q: Vector2 in trazo:
			if pts_in.is_empty() or (pts_in[pts_in.size() - 1] as Vector2).distance_to(q) > 1.5:
				pts_in.append(q)
		if pts_in.size() < 2:
			hecho = true
			return
		var curva: PackedVector2Array = TF.curva(pts_in, 1.6)
		for q in curva:
			pts.append(q)
		var fin: Vector2 = pts[pts.size() - 1]
		if m.alt_en(fin.x, fin.y) <= m.mar + 0.2:
			etapa = 1
		else:
			dir = ((pts[pts.size() - 1] as Vector2) - (pts[maxi(pts.size() - 4, 0)] as Vector2)).normalized()
			p = fin
			i = 0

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

	func paso(ms: float) -> bool:
		if hecho:
			return true
		var t0 := Time.get_ticks_usec()
		if etapa == 0:
			if not al_mar_listo:
				al_mar = _hacia_el_mar(m, p)
				al_mar_listo = true
			while i < 900:
				i += 1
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
						etapa = 1
						break
				dir = (dir * 0.7 + deseo * 0.3).normalized()
				p += dir * 1.6
				if p.x < 1.0 or p.y < 1.0 or p.x > m.ancho - 1.0 or p.y > m.alto - 1.0:
					etapa = 1
					break
				pts.append(p)
				if m.alt_en(p.x, p.y) <= m.mar + 0.2:
					etapa = 1
					break
				if (i & 7) == 0 and float(Time.get_ticks_usec() - t0) / 1000.0 >= ms:
					return false
			if etapa == 0:
				etapa = 1
			if float(Time.get_ticks_usec() - t0) / 1000.0 >= ms:
				return false
		if etapa == 1:
			var n := pts.size()
			if n < 4:
				hecho = true
				return true
			var hs := PackedFloat32Array()
			hs.resize(n)
			for k in n:
				hs[k] = m.alt_en((pts[k] as Vector2).x, (pts[k] as Vector2).y)
			var suave := hs.duplicate()
			for k in n:
				var s0 := 0.0
				var c0 := 0
				for o in range(-6, 7):
					var j := k + o
					if j >= 0 and j < n:
						s0 += hs[j]
						c0 += 1
				suave[k] = s0 / c0
			var corriente := 1e9
			ys.resize(n)
			for k in n:
				corriente = minf(corriente, suave[k] - 0.3)
				ys[k] = maxf(corriente, m.mar + 0.05)
			var rx0 := m.ancho
			var rz0 := m.alto
			var rx1 := 0
			var rz1 := 0
			var radio := ancho * 0.5 + 3.0 + minf(22.0, 8.0 + ancho * 1.5)
			for q: Vector2 in pts:
				rx0 = mini(rx0, floori(q.x - radio))
				rz0 = mini(rz0, floori(q.y - radio))
				rx1 = maxi(rx1, ceili(q.x + radio))
				rz1 = maxi(rz1, ceili(q.y + radio))
			rb = Rect2i(maxi(rx0, 0), maxi(rz0, 0), 0, 0)
			rb.end = Vector2i(mini(rx1 + 1, m.ancho + 1), mini(rz1 + 1, m.alto + 1))
			m.tocar(rb)
			etapa = 2
			i = 0
			if float(Time.get_ticks_usec() - t0) / 1000.0 >= ms:
				return false
		if etapa == 2:
			var n2 := pts.size()
			while i < n2:
				_carvar(m, pts[i], ys[i], ancho, hondo)
				i += 2
				if float(Time.get_ticks_usec() - t0) / 1000.0 >= ms:
					return false
			_carvar(m, pts[n2 - 1], ys[n2 - 1], ancho, hondo)
			etapa = 3
			if float(Time.get_ticks_usec() - t0) / 1000.0 >= ms:
				return false
		if etapa == 3:
			var puntos: Array = []
			var alturas: Array = []
			var anchos: Array = []
			for k in pts.size():
				var q2: Vector2 = pts[k]
				puntos.append([snappedf(q2.x, 0.01), snappedf(q2.y, 0.01)])
				alturas.append(snappedf(ys[k], 0.01))
				anchos.append(snappedf(ancho, 0.01))
			m.rios.append({"puntos": puntos, "alturas": alturas, "anchos": anchos})
			if m.terreno != null and is_instance_valid(m.terreno):
				m.terreno.poner_rios(m.rios)
			m.marcar(rb)
			m.meta_cambiada.emit()
			tocado = rb
			hecho = true
		return hecho


## Lago como trabajo por etapas (la cuenca se excava por filas entre fotogramas).
class LagoJob extends RefCounted:
	var m: PM
	var c := Vector2.ZERO
	var r := 3.0
	var prof := 2.0
	var nivel := 0.0
	var rb := Rect2i()
	var z := 0
	var preparado := false
	var hecho := false
	var tocado := Rect2i()

	func _init(modelo: PM, centro: Vector2, radio: float, profundidad: float) -> void:
		m = modelo
		c = centro
		r = maxf(radio, 2.5)
		prof = profundidad

	func paso(ms: float) -> bool:
		if hecho:
			return true
		var t0 := Time.get_ticks_usec()
		if not preparado:
			preparado = true
			nivel = 1e9
			for a in 24:
				var ang := TAU * a / 24.0
				nivel = minf(nivel, m.alt_en(c.x + cos(ang) * r, c.y + sin(ang) * r))
			nivel = maxf(nivel - 0.12, m.mar + 0.25)
			rb = m.rect_vertices(c, r * 1.5, 1)
			m.tocar(rb)
			z = rb.position.y
		while z < rb.end.y:
			var dz := float(z) - c.y
			for x in range(rb.position.x, rb.end.x):
				var d := Vector2(x - c.x, dz).length() / r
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
			z += 1
			if (z & 3) == 0 and float(Time.get_ticks_usec() - t0) / 1000.0 >= ms:
				return false
		m.lagos.append({"uid": m.nuevo_uid("lago"), "pos": [snappedf(c.x, 0.01), snappedf(nivel, 0.01), snappedf(c.y, 0.01)],
			"r": snappedf(r * 0.9, 0.01), "color": "#2f7fa8cc"})
		m.marcar(rb)
		m.meta_cambiada.emit()
		tocado = rb
		hecho = true
		return true


## trazo: puntos del ratón en casillas. Devuelve la zona tocada (Rect2i en vértices) o Rect2i() si el trazo era demasiado corto.
## Hace todo de golpe (la interfaz usa RioJob para repartirlo entre fotogramas).
static func rio(m: PM, trazo: Array, ancho: float = 3.0, hondo: float = 0.6) -> Rect2i:
	var job := RioJob.new(m, trazo, ancho, hondo)
	while not job.paso(1e9):
		pass
	return job.tocado


## Lago: cuenca circular con un disco de agua. Su nivel es el del punto más bajo de la orilla, para que no se salga.
## Hace todo de golpe (la interfaz usa LagoJob).
static func lago(m: PM, c: Vector2, r: float, prof: float = 2.0) -> Rect2i:
	var job := LagoJob.new(m, c, r, prof)
	while not job.paso(1e9):
		pass
	return job.tocado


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
