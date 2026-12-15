extends MeshInstance3D
## Cuadrícula pegada a lo que haya debajo de cada casilla: terreno (con sus curvas), suelo, rocas, mesas, puentes...
## Cada casilla toma la altura de su centro con un rayo hacia abajo contra las colisiones del mundo y el terreno:
## sobre el terreno sus líneas siguen la pendiente; encima de un objeto forman un cuadrado plano a la altura de su tapa.
## Se redibuja alrededor del punto que mira la cámara (no entera, para que los mundos enormes sigan fluidos).
## Mesa la crea y la mueve con `centrar(Vector3, radio)`; `superficie` es Callable(x, z, y_ref) -> float de la mesa.

const ELEVACION := 0.05           ## las líneas flotan un poco para no parpadear con el terreno
const ALTO_MAX := 3.2             ## hasta qué altura sobre el terreno se buscan objetos donde apoyar la casilla
const UMBRAL := 0.14              ## diferencia con el terreno a partir de la cual la casilla es "plana elevada"

var superficie: Callable = Callable()        ## (x, z, y_ref) -> altura de la superficie más alta hasta y_ref
var altura_terreno: Callable = Callable()    ## (x, z) -> altura del terreno
var hay_objetos := false                     ## false: no hace falta lanzar rayos (solo hay terreno)
var color := Color(0.96, 0.9, 0.74, 0.62)
var ancho := 24
var alto := 16
var activa := true:
	set(v):
		activa = v
		visible = v
var _centro := Vector2(-9999.0, -9999.0)
var _radio := 0
var _mat := StandardMaterial3D.new()
var lineas := 0                              ## líneas dibujadas la última vez (pruebas)
var _suciedad := true
var _cache: Dictionary = {}                  ## casilla (x * 65536 + z) -> altura de su centro: los rayos solo se lanzan una vez por casilla
var max_radio := 34


func _init() -> void:
	name = "Cuadricula"
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.vertex_color_use_as_albedo = true
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.no_depth_test = false
	_mat.render_priority = 1
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func invalidar() -> void:
	_suciedad = true


## El mundo ha cambiado (objetos, terreno): hay que volver a medir las alturas.
func invalidar_alturas() -> void:
	_cache.clear()
	_suciedad = true


## Redibuja si el centro se ha movido lo bastante o ha cambiado el radio.
func centrar(c: Vector3, radio: float) -> void:
	if not activa:
		return
	var r := clampi(int(ceil(radio)), 10, max_radio)
	var p := Vector2(c.x, c.z)
	if not _suciedad and r == _radio and p.distance_to(_centro) < maxf(float(r) * 0.28, 3.0):
		return
	_suciedad = false
	_radio = r
	_centro = p
	reconstruir()


func _h_t(x: float, z: float) -> float:
	return float(altura_terreno.call(x, z)) if altura_terreno.is_valid() else 0.0


func reconstruir() -> void:
	var x0 := clampi(int(floor(_centro.x)) - _radio, 0, ancho)
	var x1 := clampi(int(floor(_centro.x)) + _radio, 0, ancho)
	var z0 := clampi(int(floor(_centro.y)) - _radio, 0, alto)
	var z1 := clampi(int(floor(_centro.y)) + _radio, 0, alto)
	if x1 <= x0 or z1 <= z0:
		mesh = null
		lineas = 0
		return
	var nx := x1 - x0
	var nz := z1 - z0
	# Altura de cada casilla (centro) y si está elevada sobre el terreno.
	var cel_h := PackedFloat32Array()
	var cel_el := PackedByteArray()
	cel_h.resize(nx * nz)
	cel_el.resize(nx * nz)
	for j in nz:
		for i in nx:
			var cx := float(x0 + i) + 0.5
			var cz := float(z0 + j) + 0.5
			var t := _h_t(cx, cz)
			var h := t
			if hay_objetos and superficie.is_valid():
				var clave := (x0 + i) * 65536 + (z0 + j)
				if _cache.has(clave):
					h = _cache[clave]
				else:
					h = float(superficie.call(cx, cz, t + ALTO_MAX))
					_cache[clave] = h
			var k := j * nx + i
			cel_h[k] = h
			cel_el[k] = 1 if h - t > UMBRAL else 0
	var pos := PackedVector3Array()
	var col := PackedColorArray()
	var cent := Vector2(_centro.x, _centro.y)
	var rr := float(_radio)
	# Aristas con la pendiente del terreno: una por casilla en cada dirección (arriba e izquierda) y el borde final.
	for j in range(nz + 1):
		for i in range(nx + 1):
			var vx := float(x0 + i)
			var vz := float(z0 + j)
			if i < nx and not _elevada(cel_el, nx, nz, i, j) or (i < nx and j == nz):
				_arista(pos, col, Vector3(vx, _h_t(vx, vz), vz), Vector3(vx + 1.0, _h_t(vx + 1.0, vz), vz), cent, rr)
			if j < nz and not _elevada(cel_el, nx, nz, i, j) or (j < nz and i == nx):
				_arista(pos, col, Vector3(vx, _h_t(vx, vz), vz), Vector3(vx, _h_t(vx, vz + 1.0), vz + 1.0), cent, rr)
	# Casillas elevadas: cuadrado plano a la altura de su tapa.
	for j in nz:
		for i in nx:
			var k := j * nx + i
			if cel_el[k] == 0:
				continue
			var y := cel_h[k]
			var ax := float(x0 + i)
			var az := float(z0 + j)
			var a := Vector3(ax, y, az)
			var b := Vector3(ax + 1.0, y, az)
			var c := Vector3(ax + 1.0, y, az + 1.0)
			var d := Vector3(ax, y, az + 1.0)
			_arista(pos, col, a, b, cent, rr)
			_arista(pos, col, b, c, cent, rr)
			_arista(pos, col, c, d, cent, rr)
			_arista(pos, col, d, a, cent, rr)
	lineas = pos.size() / 2
	if pos.is_empty():
		mesh = null
		return
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_COLOR] = col
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arr)
	mesh = m


## ¿La casilla (i, j) de la ventana está elevada? (fuera de la ventana: no).
func _elevada(el: PackedByteArray, nx: int, nz: int, i: int, j: int) -> bool:
	if i < 0 or j < 0 or i >= nx or j >= nz:
		return false
	return el[j * nx + i] == 1


func _arista(pos: PackedVector3Array, col: PackedColorArray, a: Vector3, b: Vector3, centro: Vector2, rr: float) -> void:
	a.y += ELEVACION
	b.y += ELEVACION
	pos.append(a)
	pos.append(b)
	col.append(_color_en(a, centro, rr))
	col.append(_color_en(b, centro, rr))


func _color_en(p: Vector3, centro: Vector2, rr: float) -> Color:
	var d := Vector2(p.x, p.z).distance_to(centro) / rr
	var c := color
	c.a *= clampf(1.6 - d * 1.5, 0.0, 1.0)
	return c
