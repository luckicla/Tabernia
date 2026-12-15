extends RefCounted
## Poblado rápido: casillas (x, z) de un rectángulo -> calles con aceras, casas orientadas a la calle, plaza con pozo,
## farolas (luces) y detalles (barriles, carretas). Devuelve listas para añadir a datos del mundo; no toca el terreno.
## Uso: var r := Poblado.generar(Rect2(x, z, w, h), semilla, mundo, {"densidad": 0.8, "estilo": "aldea"})
##      r = {"objetos": [...], "luces": [...], "caminos": [...], "centro": Vector2}

const M2U := 1.0 / 1.5


static func _id(mundo: Node3D, preferidos: Array, cat: String, palabras: Array, defecto: String) -> String:
	for p: String in preferidos:
		for cat2: Variant in mundo.call("categorias_modelos"):
			for e: Variant in mundo.call("catalogo_modelos", str(cat2)):
				if str((e as Dictionary).get("id", "")) == p:
					return p
	for e: Variant in mundo.call("catalogo_modelos", cat):
		var t := (str((e as Dictionary).get("id", "")) + " " + str((e as Dictionary).get("nombre", ""))).to_lower()
		for w: String in palabras:
			if t.contains(w):
				return str((e as Dictionary).get("id", ""))
	return defecto


static func generar(area: Rect2, semilla: int, mundo: Node3D, op: Dictionary = {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = semilla
	var dens := clampf(float(op.get("densidad", 0.8)), 0.2, 1.0)
	var objs: Array = []
	var luces: Array = []
	var caminos: Array = []
	var casa := _id(mundo, ["casa_aldea"], "exterior", ["casa", "house", "cottage"], "casa")
	var pozo := _id(mundo, ["pozo"], "exterior", ["pozo", "well"], "pozo")
	var carreta := _id(mundo, ["carreta"], "exterior", ["carreta", "cart", "wagon"], "carreta")
	var barril := _id(mundo, [], "contenedores", ["barril", "barrel"], "barril")
	var caja := _id(mundo, [], "contenedores", ["caja", "crate", "box"], "caja")
	var c := area.get_center()
	var horizontal := area.size.x >= area.size.y
	var largo := area.size.x if horizontal else area.size.y
	var corto := area.size.y if horizontal else area.size.x
	var eje := Vector2(1, 0) if horizontal else Vector2(0, 1)
	var perp := Vector2(-eje.y, eje.x)
	var ancho_calle := 3.0   # casillas (4,5 m)
	# calle mayor con una curva suave
	var pts_principal: Array = []
	var n_p := maxi(int(largo / 6.0), 2)
	for i in n_p + 1:
		var u := float(i) / n_p
		var q := c + eje * (u - 0.5) * (largo - 1.0) + perp * sin(u * PI * 1.5 + semilla * 0.37) * corto * 0.06
		pts_principal.append([snappedf(q.x, 0.25), snappedf(q.y, 0.25)])
	caminos.append({"puntos": pts_principal, "mat": "", "ancho": ancho_calle, "calle": true, "acera": true})
	var calles: Array = [pts_principal]
	# calles transversales cada ~12 casillas
	var n_t := int(largo / 13.0)
	for i in n_t:
		var u := (float(i) + 1.0) / (n_t + 1.0)
		var base := c + eje * (u - 0.5) * (largo - 1.0)
		var lado := (corto - 2.0) * 0.5
		if lado < 5.0:
			continue
		var a := base + perp * -lado
		var b := base + perp * lado
		var tr: Array = [[snappedf(a.x, 0.25), snappedf(a.y, 0.25)], [snappedf(base.x, 0.25), snappedf(base.y, 0.25)], [snappedf(b.x, 0.25), snappedf(b.y, 0.25)]]
		caminos.append({"puntos": tr, "mat": "", "ancho": ancho_calle * 0.8, "calle": true, "acera": true})
		calles.append(tr)
	# plaza en el centro: pozo y barriles
	objs.append({"modelo": pozo, "pos": [c.x, 0.0, c.y], "rot": rng.randf_range(0, 360), "esc": 1.0})
	for k in 3:
		var ang := TAU * (float(k) + rng.randf()) / 3.0
		var pp := c + Vector2(cos(ang), sin(ang)) * 3.2
		objs.append({"modelo": barril if k != 1 else caja, "pos": [pp.x, 0.0, pp.y], "rot": rng.randf_range(0, 360), "esc": 1.0})
	# casas a ambos lados de cada calle
	var ocupado: Array = [Rect2(c - Vector2(2.6, 2.6), Vector2(5.2, 5.2))]
	for calle: Array in calles:
		for i in calle.size() - 1:
			var p0 := Vector2(calle[i][0], calle[i][1])
			var p1 := Vector2(calle[i + 1][0], calle[i + 1][1])
			var seg := p1 - p0
			var l := seg.length()
			if l < 2.0:
				continue
			var dir := seg / l
			var nor := Vector2(-dir.y, dir.x)
			var paso := 4.6
			var s := 2.2
			while s < l - 1.5:
				for lado: float in [-1.0, 1.0]:
					if rng.randf() > dens:
						continue
					var dist_calle := ancho_calle * 0.5 + 2.4 + rng.randf() * 0.8
					var pos := p0 + dir * s + nor * lado * dist_calle
					if not area.grow(-1.2).has_point(pos):
						continue
					var caja_r := Rect2(pos - Vector2(1.6, 1.6), Vector2(3.2, 3.2))
					var choca := false
					for o: Rect2 in ocupado:
						if o.intersects(caja_r):
							choca = true
							break
					if choca:
						continue
					ocupado.append(caja_r)
					# el frente del modelo mira a +Z: gira para que mire a la calle
					var mira := -nor * lado
					var rot := rad_to_deg(atan2(mira.x, mira.y))
					objs.append({"modelo": casa, "pos": [pos.x, 0.0, pos.y], "rot": snappedf(rot, 1.0), "esc": 1.0})
					if rng.randf() < 0.35:
						var det := pos + nor * lado * -2.3 + dir * 1.6
						objs.append({"modelo": barril if rng.randf() < 0.5 else caja, "pos": [det.x, 0.0, det.y], "rot": rng.randf_range(0, 360), "esc": 1.0})
				s += paso + rng.randf() * 1.8
		# farolas de luz cálida cada 8 casillas
		var acum := 0.0
		for i in calle.size() - 1:
			var p0 := Vector2(calle[i][0], calle[i][1])
			var p1 := Vector2(calle[i + 1][0], calle[i + 1][1])
			var l := p0.distance_to(p1)
			var dir := (p1 - p0) / maxf(l, 0.001)
			var nor := Vector2(-dir.y, dir.x)
			var s2 := 1.0 - acum
			while s2 < l:
				var lp := p0 + dir * s2 + nor * (ancho_calle * 0.5 + 0.35)
				luces.append({"pos": [lp.x, 2.1, lp.y], "color": "#ffb36b", "energia": 1.3, "radio": 6.0, "parpadeo": true})
				s2 += 8.0
			acum = fposmod(acum + l, 8.0)
	if rng.randf() < 0.8:
		var cp := c + Vector2(4.5, -4.0)
		objs.append({"modelo": carreta, "pos": [cp.x, 0.0, cp.y], "rot": rng.randf_range(0, 360), "esc": 1.0})
	return {"objetos": objs, "luces": luces, "caminos": caminos, "centro": c}
