extends RefCounted
## Sitios donde no puede haber árboles ni rocas: caminos, ríos, lugares, edificios, muros y suelos pintados.
## Índice por bloques de 32 casillas (los mismos que la vegetación). Una vez llena no se modifica: los hilos de la
## vegetación la leen sin bloqueo y, si algo cambia, se hace otra y se comparan con diferencias().

const TAM := 32
const RADIOS_LUGAR := {"city": 9.0, "town": 6.5, "castle": 6.5}

var _sellos: Dictionary = {}   # bloque -> PackedFloat32Array de [ax, az, bx, bz, r, ...]
var _celdas: Dictionary = {}   # bloque -> {casilla: true}


func vacia() -> bool:
	return _sellos.is_empty() and _celdas.is_empty()


func sello(ax: float, az: float, bx: float, bz: float, r: float) -> void:
	for cz in range(floori((minf(az, bz) - r) / TAM), floori((maxf(az, bz) + r) / TAM) + 1):
		for cx in range(floori((minf(ax, bx) - r) / TAM), floori((maxf(ax, bx) + r) / TAM) + 1):
			var k := Vector2i(cx, cz)
			var a: PackedFloat32Array = _sellos.get(k, PackedFloat32Array())
			a.append_array(PackedFloat32Array([ax, az, bx, bz, r]))
			_sellos[k] = a


func circulos(lista: Array) -> void:
	for c: Variant in lista:
		sello(float(c[0]), float(c[1]), float(c[0]), float(c[1]), float(c[2]))


func caminos(lista: Array, margen: float) -> void:
	for c: Variant in lista:
		var ps: Array = c.get("puntos", [])
		var r := float(c.get("ancho", 2.0)) * 0.5 + margen
		if ps.size() < 3:
			_tramos(ps, r)
			continue
		# el camino se dibuja en curva: se sigue la misma curva, no los puntos en línea recta
		var curva := Curve2D.new()
		curva.bake_interval = 1.5
		for i in ps.size():
			var a: Array = ps[maxi(i - 1, 0)]
			var b: Array = ps[mini(i + 1, ps.size() - 1)]
			var tg := Vector2(float(b[0]) - float(a[0]), float(b[1]) - float(a[1])) / 6.0
			curva.add_point(Vector2(float(ps[i][0]), float(ps[i][1])), -tg, tg)
		var q := curva.get_baked_points()
		for i in q.size() - 1:
			sello(q[i].x, q[i].y, q[i + 1].x, q[i + 1].y, r)


func _tramos(ps: Array, r: float) -> void:
	for i in ps.size() - 1:
		sello(float(ps[i][0]), float(ps[i][1]), float(ps[i + 1][0]), float(ps[i + 1][1]), r)


func rios(lista: Array, margen: float) -> void:
	for rio: Variant in lista:
		var ps: Array = rio.get("puntos", [])
		var ws: Array = rio.get("anchos", [])
		for i in ps.size() - 1:
			var w := float(ws[i]) if i < ws.size() else 2.0
			sello(float(ps[i][0]), float(ps[i][1]), float(ps[i + 1][0]), float(ps[i + 1][1]), w * 0.5 + margen)


func lugares(lista: Array) -> void:
	for p: Variant in lista:
		var x := float(p["pos"][0])
		var z := float(p["pos"][1])
		sello(x, z, x, z, float(RADIOS_LUGAR.get(str(p.get("tipo", "")), 3.5)))


func muros(lista: Array, margen: float) -> void:
	for w: Variant in lista:
		var a: Array = w.get("a", [0, 0])
		var b: Array = w.get("b", [0, 0])
		sello(float(a[0]), float(a[1]), float(b[0]), float(b[1]), margen)


func suelos(d: Dictionary) -> void:
	for k: String in d:
		var p := k.split(",")
		if p.size() != 2:
			continue
		var c := Vector2i(int(p[0]), int(p[1]))
		var b := Vector2i(floori(c.x / float(TAM)), floori(c.y / float(TAM)))
		if not _celdas.has(b):
			_celdas[b] = {}
		(_celdas[b] as Dictionary)[c] = true


func libre(x: float, z: float) -> bool:
	var k := Vector2i(floori(x / TAM), floori(z / TAM))
	var cs: Variant = _celdas.get(k)
	if cs != null and (cs as Dictionary).has(Vector2i(floori(x), floori(z))):
		return false
	var s: Variant = _sellos.get(k)
	if s == null:
		return true
	var a: PackedFloat32Array = s
	for i in range(0, a.size(), 5):
		var vx := a[i + 2] - a[i]
		var vz := a[i + 3] - a[i + 1]
		var l2 := vx * vx + vz * vz
		var t := clampf(((x - a[i]) * vx + (z - a[i + 1]) * vz) / l2, 0.0, 1.0) if l2 > 0.0001 else 0.0
		var dx := x - a[i] - vx * t
		var dz := z - a[i + 1] - vz * t
		if dx * dx + dz * dz < a[i + 4] * a[i + 4]:
			return false
	return true


## Bloques que no son iguales en las dos.
func diferencias(otra: RefCounted) -> Array:
	var r: Dictionary = {}
	for par: Array in [[_sellos, otra._sellos], [_celdas, otra._celdas]]:
		for a: Dictionary in par:
			for k: Vector2i in a:
				if not r.has(k) and (not (par[0] as Dictionary).has(k) or not (par[1] as Dictionary).has(k) or par[0][k] != par[1][k]):
					r[k] = true
	return r.keys()
