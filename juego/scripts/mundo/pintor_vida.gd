extends RefCounted
## Vida del Pintor de mundos: bosque (máscara de densidad de árboles), rocas y hierba alta (dispersión por MultiMesh, la lee
## Extras), aldeas rápidas (Poblado) y caminos rápidos.

const PM := preload("res://scripts/mundo/pintor_mundo.gd")
const ESC := preload("res://scripts/mundo/pintor_esculpir.gd")
const POBLADO := preload("res://scripts/ui/creador/poblado.gd")

const MODELOS_ROCA := ["roca_grande_v1", "roca_pequena_v1", "boulder_01", "rock_07", "stone_01", "namaqualand_boulder_02"]
const MODELOS_HIERBA := ["arbusto_v1", "helechos_v1", "flores_v1", "arbusto_v2", "helechos_v2", "flores_v2"]
const ID_MATA := "mata_hierba"   ## mata de hierba alta propia de Extras (planos cruzados con la textura de hierba y viento)


## Lo que esparce el pincel de hierba alta: matas con viento (siempre) y, si el paquete los trae, arbustos, helechos y flores.
static func modelos_hierba() -> Array:
	var r: Array = [ID_MATA, ID_MATA]
	r.append_array(modelos_disponibles(MODELOS_HIERBA))
	return r


static func modelos_disponibles(candidatos: Array) -> Array:
	var rec := PM._recursos()
	var r: Array = []
	for id: String in candidatos:
		if rec == null or not rec.has_method("tiene_modelo") or rec.call("tiene_modelo", id):
			r.append(id)
	return r


## Bosque: pinta (o borra) densidad de árboles. Devuelve la zona.
static func bosque(m: PM, c: Vector2, r: float, densidad: float, dureza: float, borrar: bool) -> Rect2i:
	return m.pintar_arboles(c, r, densidad, dureza, borrar)


## Esparce instancias de los modelos en el círculo. Devuelve modelo -> instancias nuevas (x, z, rot en grados, esc, nx, nz). densidad 0..1 (instancias por casilla cuadrada ~ 0,35 * densidad).
static func esparcir(m: PM, modelos: Array, c: Vector2, r: float, densidad: float, esc_min: float, esc_max: float, sem: int = 0, pend_max: float = 1.2) -> Dictionary:
	var nuevos: Dictionary = {}
	if modelos.is_empty():
		return nuevos
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(c.x * 10.0), roundi(c.y * 10.0), sem))
	var n := mini(int(PI * r * r * 0.35 * densidad), 500)   # tope por sello: los sellos se solapan al arrastrar
	n = maxi(n, 1 if rng.randf() < densidad else 0)
	var por_modelo: Dictionary = {}
	for _i in n:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * r
		var x := c.x + cos(a) * d
		var z := c.y + sin(a) * d
		if x < 1.0 or z < 1.0 or x > m.ancho - 1.0 or z > m.alto - 1.0:
			continue
		var h := m.alt_en(x, z)
		if h < m.mar + 0.35:
			continue
		var ix := clampi(roundi(x), 0, m.ancho)
		var iz := clampi(roundi(z), 0, m.alto)
		if m.pend_en(ix, iz) > pend_max:
			continue
		var modelo: String = modelos[rng.randi() % modelos.size()]
		if not por_modelo.has(modelo):
			por_modelo[modelo] = PackedFloat32Array()
		var gx := (m.alt_en(x + 1.0, z) - m.alt_en(x - 1.0, z)) * 0.5
		var gz := (m.alt_en(x, z + 1.0) - m.alt_en(x, z - 1.0)) * 0.5
		var nrm := Vector3(-gx, 1.0, -gz).normalized()
		var lista_m: PackedFloat32Array = por_modelo[modelo]
		lista_m.append_array(PackedFloat32Array(
			[x, z, rad_to_deg(rng.randf() * TAU), rng.randf_range(esc_min, esc_max), nrm.x, nrm.z]))
		por_modelo[modelo] = lista_m   # los arrays empaquetados se copian al leerlos: hay que devolverlos al diccionario
	for id: String in por_modelo:
		var arr: PackedFloat32Array = por_modelo[id]
		var actual: PackedFloat32Array = m.disp.get(id, PackedFloat32Array())
		actual.append_array(arr)
		m.disp[id] = actual
		nuevos[id] = arr
	return nuevos


## Quita las instancias de dispersión a menos de r de c. Devuelve cuántas.
static func quitar_dispersion(m: PM, c: Vector2, r: float, solo: Array = []) -> int:
	var quitadas := 0
	var r2 := r * r
	for id: String in m.disp.keys():
		if not solo.is_empty() and not (id in solo):
			continue
		var a: PackedFloat32Array = m.disp[id]
		var nuevo := PackedFloat32Array()
		for i in range(0, a.size(), 6):
			var dx := a[i] - c.x
			var dz := a[i + 1] - c.y
			if dx * dx + dz * dz <= r2:
				quitadas += 1
			else:
				nuevo.append_array(a.slice(i, i + 6))
		m.disp[id] = nuevo
	return quitadas


## Aldea rápida en un rectángulo (casillas): aplana el suelo y añade casas, plaza, farolas y calles como caminos.
## mundo = el nodo Mundo (da el catálogo de modelos). Devuelve cuántos objetos añadió.
static func aldea(m: PM, area: Rect2, sem: int, mundo: Node3D, densidad: float = 0.8) -> int:
	if area.size.x < 8.0 or area.size.y < 8.0:
		return 0
	ESC.aplanar_rect(m, area, 4.0)
	var res: Dictionary = POBLADO.generar(area, sem, mundo, {"densidad": densidad})
	var n := 0
	for o: Dictionary in res.get("objetos", []):
		var p: Array = o.get("pos", [0, 0, 0])
		o["uid"] = m.nuevo_uid("obj")
		o["pos"] = [p[0], snappedf(m.alt_en(float(p[0]), float(p[2])), 0.01), p[2]]
		m.objetos.append(o)
		n += 1
	for l: Dictionary in res.get("luces", []):
		var p2: Array = l.get("pos", [0, 2, 0])
		l["uid"] = m.nuevo_uid("luz")
		l["pos"] = [p2[0], snappedf(m.alt_en(float(p2[0]), float(p2[2])) + float(p2[1]), 0.01), p2[2]]
		m.luces.append(l)
	for cam: Dictionary in res.get("caminos", []):
		cam["mat"] = "camino_de_tierra_v1"
		m.caminos.append(cam)
	var c: Vector2 = res.get("centro", area.get_center())
	m.lugares.append({"tipo": "village", "etiqueta": "village", "nombre": "Aldea", "pos": [snappedf(c.x, 0.1), snappedf(c.y, 0.1)]})
	m.meta_cambiada.emit()
	return n


## Camino rápido: un trazo del ratón se simplifica y pasa a datos["caminos"].
static func camino(m: PM, trazo: Array, ancho: float = 2.0, mat: String = "camino_de_tierra_v1") -> bool:
	var pts: Array = []
	for p: Vector2 in trazo:
		if pts.is_empty() or (pts[pts.size() - 1] as Vector2).distance_to(p) >= 3.0:
			pts.append(p)
	if pts.size() < 2:
		return false
	var lista: Array = []
	for p: Vector2 in pts:
		lista.append([snappedf(p.x, 0.1), snappedf(p.y, 0.1)])
	m.caminos.append({"puntos": lista, "mat": mat, "ancho": ancho})
	m.meta_cambiada.emit()
	return true
