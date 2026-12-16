extends Node3D
## Marcas de la mesa: regla, plantillas de área (círculo, cono, línea, cubo), trazos libres y pings.
## Los puntos de los dibujos están en coordenadas de mesa (x, z) en casillas.

const SHADER_PING := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec4 color : source_color = vec4(1.0);
uniform float t = 0.0;
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float r = 0.1 + t * 0.9;
	float anillo = smoothstep(r - 0.07, r - 0.02, d) * (1.0 - smoothstep(r - 0.02, r + 0.01, d));
	float centro = (1.0 - smoothstep(0.03, 0.06, d)) * (1.0 - t);
	ALBEDO = color.rgb;
	ALPHA = max(anillo, centro) * (1.0 - t);
}
"""

const Y: float = 0.045

var casilla_m: float = 1.5
var unidad: String = "casillas"   ## "casillas", "metros" o "pies": lo que se escribe en la regla
var ping_duracion: float = 1.5
var _material: StandardMaterial3D = StandardMaterial3D.new()
var _shader_ping: Shader = Shader.new()
var _datos: Array[Dictionary] = []
var _nodos: Array[Node3D] = []
var _previa: MeshInstance3D = null
var _regla: Node3D = null
var _ultimo_ping: Vector2 = Vector2(-999.0, -999.0)
var _ultimo_ping_ms: int = 0


func _init() -> void:
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.vertex_color_use_as_albedo = true
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_material.render_priority = 3
	_shader_ping.code = SHADER_PING


# ---------- dibujos permanentes ----------

func agregar(d: Dictionary) -> bool:
	var h: int = d.hash()
	for e: Dictionary in _datos:
		if e.hash() == h:
			return false
	var m: MeshInstance3D = _malla(d, false)
	if m == null:
		return false
	add_child(m)
	_datos.append(d.duplicate(true))
	_nodos.append(m)
	return true


func borrar() -> void:
	for n: Node3D in _nodos:
		n.queue_free()
	_nodos.clear()
	_datos.clear()


## Identidad de un dibujo, igual en todos los equipos (por la red los números pueden llegar como enteros o decimales).
static func clave(d: Dictionary) -> String:
	var t := str(d.get("tipo", ""))
	for p: Variant in d.get("puntos", []):
		if p is Array and (p as Array).size() >= 2:
			t += "|%.2f,%.2f" % [float(p[0]), float(p[1])]
	return t


func quitar(d: Dictionary) -> bool:
	var k := clave(d)
	for i in _datos.size():
		if clave(_datos[i]) == k:
			_nodos[i].queue_free()
			_nodos.remove_at(i)
			_datos.remove_at(i)
			return true
	return false


## El dibujo que hay en ese punto (el último que se puso si hay varios); {} si no hay ninguno.
func en_punto(p: Vector2) -> Dictionary:
	for i in range(_datos.size() - 1, -1, -1):
		var d: Dictionary = _datos[i]
		var ps := _pts(d)
		var poly := _poligono(str(d.get("tipo", "")), ps)
		if poly.size() >= 3:
			if Geometry2D.is_point_in_polygon(p, poly):
				return d
		else:
			for j in ps.size() - 1:
				if Geometry2D.get_closest_point_to_segment(p, ps[j], ps[j + 1]).distance_to(p) < 0.35:
					return d
	return {}


func lista() -> Array[Dictionary]:
	return _datos


# ---------- vista previa y regla ----------

func mostrar_previa(d: Dictionary) -> void:
	quitar_previa()
	_previa = _malla(d, true)
	if _previa != null:
		add_child(_previa)


func quitar_previa() -> void:
	if _previa != null:
		_previa.queue_free()
		_previa = null


func mostrar_regla(a: Vector2, b: Vector2) -> void:
	quitar_regla()
	_regla = Node3D.new()
	var d: Dictionary = {"tipo": "regla", "puntos": [[a.x, a.y], [b.x, b.y]], "color": "#f0e2b8"}
	var m: MeshInstance3D = _malla(d, false)
	_regla.add_child(m)
	var cas: float = a.distance_to(b)
	var l := Label3D.new()
	match unidad:
		"metros": l.text = "%.1f m" % (cas * casilla_m)
		"pies": l.text = "%.0f pies" % (cas * casilla_m / 0.3048)
		_: l.text = "%.1f casillas  /  %.1f m" % [cas, cas * casilla_m]
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.shaded = false
	l.font_size = 48
	l.pixel_size = 0.0065
	l.outline_size = 14
	l.outline_modulate = Color.BLACK
	l.position = Vector3((a.x + b.x) * 0.5, 0.7, (a.y + b.y) * 0.5)
	_regla.add_child(l)
	add_child(_regla)


func quitar_regla() -> void:
	if _regla != null:
		_regla.queue_free()
		_regla = null


# ---------- pings ----------

func ping(p: Vector2, color: Color) -> void:
	var ahora: int = Time.get_ticks_msec()
	if p.distance_to(_ultimo_ping) < 0.05 and ahora - _ultimo_ping_ms < 500:
		return
	_ultimo_ping = p
	_ultimo_ping_ms = ahora
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(5.0, 5.0)
	m.mesh = q
	m.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	m.position = Vector3(p.x, 0.06, p.y)
	var mat := ShaderMaterial.new()
	mat.shader = _shader_ping
	mat.render_priority = 4
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("t", 0.0)
	m.material_override = mat
	add_child(m)
	var tw: Tween = create_tween()
	tw.tween_property(mat, "shader_parameter/t", 1.0, maxf(ping_duracion * 0.5, 0.6)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(m.queue_free)


# ---------- geometría ----------

func _pts(d: Dictionary) -> Array[Vector2]:
	var r: Array[Vector2] = []
	var arr: Variant = d.get("puntos", [])
	if arr is Array:
		for q: Variant in (arr as Array):
			if q is Array and (q as Array).size() >= 2:
				r.append(Vector2(float((q as Array)[0]), float((q as Array)[1])))
	return r


func _poligono(tipo: String, p: Array[Vector2]) -> PackedVector2Array:
	var poly := PackedVector2Array()
	if p.size() < 2:
		return poly
	var a: Vector2 = p[0]
	var b: Vector2 = p[p.size() - 1]
	var largo: float = a.distance_to(b)
	if largo < 0.01:
		return poly
	var dir: Vector2 = (b - a) / largo
	var perp := Vector2(-dir.y, dir.x)
	match tipo:
		"circulo":
			for i in range(48):
				var ang: float = TAU * i / 48.0
				poly.append(a + Vector2(cos(ang), sin(ang)) * largo)
		"cono":
			poly.append(a)
			poly.append(b + perp * largo * 0.5)
			poly.append(b - perp * largo * 0.5)
		"linea":
			poly.append(a + perp * 0.5)
			poly.append(b + perp * 0.5)
			poly.append(b - perp * 0.5)
			poly.append(a - perp * 0.5)
		"cubo":
			poly.append(a + perp * largo * 0.5)
			poly.append(a + dir * largo + perp * largo * 0.5)
			poly.append(a + dir * largo - perp * largo * 0.5)
			poly.append(a - perp * largo * 0.5)
	return poly


func _v(p: Vector2, c: Color, im: ImmediateMesh) -> void:
	im.surface_set_color(c)
	im.surface_add_vertex(Vector3(p.x, Y, p.y))


func _malla(d: Dictionary, previa: bool) -> MeshInstance3D:
	var tipo: String = str(d.get("tipo", ""))
	var p: Array[Vector2] = _pts(d)
	if p.size() < 2:
		return null
	var col: Color = Color.from_string(str(d.get("color", "#c9a56a")), Color("c9a56a"))
	var relleno := Color(col.r, col.g, col.b, 0.22 if previa else 0.3)
	var borde := Color(col.r, col.g, col.b, 0.95)
	var im := ImmediateMesh.new()
	match tipo:
		"circulo", "cono", "linea", "cubo":
			var poly: PackedVector2Array = _poligono(tipo, p)
			if poly.size() < 3:
				return null
			im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in range(1, poly.size() - 1):
				_v(poly[0], relleno, im)
				_v(poly[i], relleno, im)
				_v(poly[i + 1], relleno, im)
			im.surface_end()
			im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
			for q in poly:
				_v(q, borde, im)
			_v(poly[0], borde, im)
			im.surface_end()
		"trazo":
			im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in range(p.size() - 1):
				var a: Vector2 = p[i]
				var b: Vector2 = p[i + 1]
				if a.distance_to(b) < 0.001:
					continue
				var n: Vector2 = Vector2((b - a).normalized().y * -1.0, (b - a).normalized().x) * 0.05
				_v(a + n, borde, im)
				_v(b + n, borde, im)
				_v(b - n, borde, im)
				_v(a + n, borde, im)
				_v(b - n, borde, im)
				_v(a - n, borde, im)
			im.surface_end()
		"regla":
			var a2: Vector2 = p[0]
			var b2: Vector2 = p[1]
			im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			var dd: Vector2 = b2 - a2
			if dd.length() > 0.01:
				var n2 := Vector2(-dd.normalized().y, dd.normalized().x) * 0.04
				_v(a2 + n2, borde, im)
				_v(b2 + n2, borde, im)
				_v(b2 - n2, borde, im)
				_v(a2 + n2, borde, im)
				_v(b2 - n2, borde, im)
				_v(a2 - n2, borde, im)
			for e: Vector2 in [a2, b2]:
				for i in range(12):
					var t0: float = TAU * i / 12.0
					var t1: float = TAU * (i + 1) / 12.0
					_v(e, borde, im)
					_v(e + Vector2(cos(t0), sin(t0)) * 0.13, borde, im)
					_v(e + Vector2(cos(t1), sin(t1)) * 0.13, borde, im)
			im.surface_end()
		_:
			return null
	var mi := MeshInstance3D.new()
	mi.mesh = im
	mi.material_override = _material
	return mi
