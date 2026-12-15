extends Node3D
## Caminos con curva (Curve3D) pegados al terreno.
## Cada camino es {"puntos":[[x,y],...], "mat":"<material>", "ancho":2.0} (x,y en casillas; y es la z del mundo).
## Malla de cinta con 5 columnas: los bordes tienen alfa 0 (se funden con el terreno) y el shader sube la cinta
## con la distancia a la cámara para que los LOD del terreno no la tapen.
## Si hay autoload Recursos, usa su material de la categoría "camino"; si no, un color liso.

const ELEVACION := 0.07
const PASO := 0.75
const TILE_M := 3.0
## Calles: banda adoquinada de bordes duros (material "camino" de Recursos) con aceras opcionales elevadas.
## Camino de calle: {"puntos":[[x,z],...], "mat":"<material camino>", "ancho":3.0 (casillas), "calle":true,
##   "acera":true, "acera_ancho":0.7 (casillas), "acera_mat":"<material>"}
const CALLE_Y := 0.03
const ACERA_ALTO := 0.12
const ACERA_ANCHO := 0.7

const SHADER_CAMINO := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, diffuse_lambert;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 color : source_color = vec3(0.5, 0.41, 0.29);
uniform float subida = 0.55;
uniform float niebla_ini = 100000.0;
uniform float niebla_fin = 200000.0;
varying float dcam;
void vertex() {
	float d = length((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - INV_VIEW_MATRIX[3].xyz);
	dcam = d;
	VERTEX.y += clamp(d / 140.0, 0.0, 1.0) * subida;
}
void fragment() {
	vec3 t = texture(tex, UV).rgb;
	float v = 0.92 + 0.08 * sin(UV.y * 3.1 + UV.x * 2.3);
	ALBEDO = t * color * v;
	ALPHA = smoothstep(0.0, 0.85, COLOR.a) * (1.0 - smoothstep(niebla_ini, niebla_fin, dcam));
	ROUGHNESS = 0.95;
}
"""

var terreno: Object = null
## Si es mayor que 0, los tramos de camino se ocultan más allá de esta distancia (casillas): mundos enormes.
var distancia_max: float = 0.0
## Rango de la niebla de distancia (casillas): los caminos se desvanecen en él. Ver Terreno.niebla_rango().
var niebla := Vector2(100000.0, 200000.0)
var caminos: Array = []
var _shader: Shader
var _materiales: Dictionary = {}
var _puentes_actual: Array = []
var _calles: Dictionary = {}   # indice -> {"p": PackedVector2Array, "w": medio ancho, "aw": ancho de acera, "min": Vector2, "max": Vector2}


func construir(lista: Array, terreno_ref: Object) -> void:
	terreno = terreno_ref
	caminos = lista.duplicate(true)
	_vaciar()
	for i in caminos.size():
		_crear(i)


func set_niebla(rango: Vector2) -> void:
	niebla = rango
	for id in _materiales:
		var m = _materiales[id]
		if m is ShaderMaterial:
			m.set_shader_parameter("niebla_ini", niebla.x)
			m.set_shader_parameter("niebla_fin", niebla.y)


func actualizar_camino(indice: int) -> void:
	## Reconstruye un camino tras editarlo (o tras modificar el terreno bajo él).
	if indice < 0 or indice >= caminos.size():
		return
	for h in get_children():
		var nombre := String(h.name)
		if nombre == "Camino%d" % indice or nombre.begins_with("Camino%d_" % indice):
			remove_child(h)
			h.queue_free()
	_crear(indice)


func _vaciar() -> void:
	_calles.clear()
	for h in get_children():
		remove_child(h)
		h.queue_free()


func _crear(i: int) -> void:
	var c: Dictionary = caminos[i]
	if bool(c.get("calle", false)):
		_crear_calle(i)
		return
	var pts := PackedVector3Array()
	for p in c.get("puntos", []):
		var x := float(p[0])
		var z := float(p[1])
		pts.append(Vector3(x, _alt(x, z), z))
	if pts.size() < 2:
		return
	var ancho := float(c.get("ancho", 2.0))
	_puentes_actual = c.get("puentes", [])
	var alt := Callable(self, "_alt_cb")
	# los caminos largos se parten en tramos (con un punto en común) para poder ocultar los lejanos
	var tramo := 24 if distancia_max > 0.0 else pts.size()
	var i0 := 0
	var parte := 0
	while i0 < pts.size() - 1:
		var i1 := mini(i0 + tramo, pts.size() - 1)
		var sub := pts.slice(i0, i1 + 1)
		var anchos := PackedFloat32Array()
		anchos.resize(sub.size())
		anchos.fill(ancho)
		var malla := malla_cinta(sub, anchos, alt, ELEVACION, PASO, TILE_M)
		if malla != null:
			var mi := MeshInstance3D.new()
			mi.name = "Camino%d" % i if parte == 0 else "Camino%d_%d" % [i, parte]
			mi.mesh = malla
			mi.material_override = _material(str(c.get("mat", "")))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if distancia_max > 0.0:
				mi.visibility_range_end = distancia_max
			add_child(mi)
		parte += 1
		i0 = i1
	_colocar_puentes(i, _puentes_actual)


func _alt_cb(x: float, z: float) -> float:
	var h := _alt(x, z)
	# tablero de un puente: altura recta entre las dos orillas mientras se cruza el agua
	for pu in _puentes_actual:
		var a := Vector2(pu["a"][0], pu["a"][1])
		var b := Vector2(pu["b"][0], pu["b"][1])
		var ab := b - a
		var l2 := ab.length_squared()
		if l2 < 0.0001:
			continue
		var t := (Vector2(x, z) - a).dot(ab) / l2
		if t > 0.0 and t < 1.0 and (Vector2(x, z) - (a + ab * t)).length() < float(pu.get("ancho", 2.0)):
			return maxf(h, lerpf(float(pu["ya"]), float(pu["yb"]), t))
	return h


## Pone el modelo "puente_piedra" (si hay paquete de recursos) sobre cada cruce de río del camino: se estira al largo
## del tramo, se orienta a lo largo del camino y su parte alta queda a la altura del tablero.
func _colocar_puentes(i: int, lista: Array) -> void:
	var rec := get_node_or_null("/root/Recursos")
	if rec == null or not rec.has_method("tiene_modelo") or not rec.tiene_modelo("puente_piedra"):
		return
	for k in lista.size():
		var pu: Dictionary = lista[k]
		var m: Node3D = rec.instanciar("puente_piedra")
		if m == null:
			continue
		var a := Vector2(pu["a"][0], pu["a"][1])
		var b := Vector2(pu["b"][0], pu["b"][1])
		var largo := a.distance_to(b)
		var caja := AABB()
		var primero := true
		for n in m.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var bb := mi.global_transform * mi.get_aabb() if m.is_inside_tree() else mi.transform * mi.get_aabb()
			caja = bb if primero else caja.merge(bb)
			primero = false
		var largo_m := maxf(caja.size.x, caja.size.z)
		var en_x := caja.size.x >= caja.size.z
		var esc := (largo + 2.0) / maxf(largo_m, 0.01)
		esc = clampf(esc, 0.2, 6.0)
		m.name = "Puente%d_%d" % [i, k]
		add_child(m)
		var centro := (a + b) * 0.5
		var ang := atan2(b.y - a.y, b.x - a.x)
		m.rotation.y = -ang if en_x else -ang + PI * 0.5
		m.scale = Vector3.ONE * esc
		var cy := (caja.position.y + caja.size.y) * esc if not primero else 0.0
		m.position = Vector3(centro.x, float(pu["ya"]) - cy + 0.1, centro.y)


func _alt(x: float, z: float) -> float:
	if terreno != null and terreno.has_method("altura_en"):
		return terreno.altura_en(x, z)
	return 0.0


func _material(id: String) -> Material:
	if _materiales.has(id):
		return _materiales[id]
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CAMINO
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("niebla_ini", niebla.x)
	m.set_shader_parameter("niebla_fin", niebla.y)
	var tex := _textura(id)
	if tex != null:
		m.set_shader_parameter("tex", tex)
		m.set_shader_parameter("color", Color(1, 1, 1))
	_materiales[id] = m
	return m


func _textura(id: String) -> Texture2D:
	var arbol := Engine.get_main_loop() as SceneTree
	var rec: Node = arbol.root.get_node_or_null("Recursos") if arbol else null
	if rec == null or not rec.has_method("material"):
		return null
	if id == "" and rec.has_method("materiales"):
		var lista = rec.call("materiales", "camino")
		if lista is Array and not lista.is_empty():
			id = str(lista[0].get("id", ""))
	if id == "":
		return null
	var mat = rec.call("material", id)
	if mat is BaseMaterial3D:
		return mat.albedo_texture
	return null


## Cinta con curva Catmull-Rom (techo: la y de la curva es un máximo, para ríos que no deben flotar sobre las orillas). alt: Callable(x,z)->float para pegar al terreno (si no es válido usa la y de los puntos).
## Devuelve null si no hay curva suficiente. Columnas: bordes con alfa 0, centro 1.
static func malla_cinta(pts: PackedVector3Array, anchos: PackedFloat32Array, alt: Callable, elevacion: float,
		paso: float, tile: float, techo: bool = false) -> ArrayMesh:
	if pts.size() < 2:
		return null
	var curva := Curve3D.new()
	curva.bake_interval = paso
	var n := pts.size()
	for i in n:
		var a := pts[maxi(i - 1, 0)]
		var b := pts[mini(i + 1, n - 1)]
		var tg := (b - a) * 0.5
		curva.add_point(pts[i], -tg / 3.0, tg / 3.0)
	var base := curva.get_baked_points()
	if base.size() < 2:
		return null
	# anchos por punto base, interpolados por posición a lo largo de la curva
	var offs := PackedFloat32Array()
	for i in n:
		offs.append(curva.get_closest_offset(pts[i]))
	var largo := curva.get_baked_length()
	var cols := [-1.0, -0.62, 0.0, 0.62, 1.0]
	var alfas := [0.0, 0.9, 1.0, 0.9, 0.0]
	var v := PackedVector3Array()
	var nm := PackedVector3Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var m := base.size()
	var seg := 0
	var ancho_ref := 0.0
	for k in m:
		var off := minf(k * paso, largo)
		while seg < n - 2 and offs[seg + 1] < off:
			seg += 1
		var t := 0.0
		var d := offs[seg + 1] - offs[seg]
		if d > 0.0001:
			t = clampf((off - offs[seg]) / d, 0.0, 1.0)
		var w := lerpf(anchos[seg], anchos[seg + 1], t) * 0.5
		ancho_ref = w * 2.0
		var p := base[k]
		var tg := (base[mini(k + 1, m - 1)] - base[maxi(k - 1, 0)])
		tg.y = 0.0
		if tg.length_squared() < 0.000001:
			tg = Vector3(1, 0, 0)
		tg = tg.normalized()
		var der := Vector3(-tg.z, 0, tg.x)
		for c in 5:
			var q: Vector3 = p + der * (cols[c] * w)
			if alt.is_valid():
				q.y = alt.call(q.x, q.z) + elevacion
				if techo:
					q.y = p.y if absf(cols[c]) < 0.9 else minf(q.y + 0.05, p.y)
				var e := 0.5
				var nn := Vector3(alt.call(q.x - e, q.z) - alt.call(q.x + e, q.z), 2.0 * e, alt.call(q.x, q.z - e) - alt.call(q.x, q.z + e))
				nm.append(nn.normalized())
			else:
				q.y = p.y + elevacion
				nm.append(Vector3.UP)
			v.append(q)
			col.append(Color(1, 1, 1, alfas[c]))
			uv.append(Vector2((cols[c] * 0.5 + 0.5) * ancho_ref / tile, off / tile))
	for k in m - 1:
		for c in 4:
			var i0 := k * 5 + c
			var i1 := i0 + 1
			var i2 := i0 + 5
			var i3 := i2 + 1
			idx.append_array([i0, i2, i1, i1, i2, i3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var malla := ArrayMesh.new()
	malla.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return malla


# ------------------------------------------------------------------ calles con aceras
static func puntos_curva(pts: PackedVector3Array, paso: float) -> PackedVector3Array:
	var curva := Curve3D.new()
	curva.bake_interval = paso
	var n := pts.size()
	for i in n:
		var a := pts[maxi(i - 1, 0)]
		var b := pts[mini(i + 1, n - 1)]
		var tg := (b - a) * 0.5
		curva.add_point(pts[i], -tg / 3.0, tg / 3.0)
	return curva.get_baked_points()


static func _quad(v: PackedVector3Array, nn: PackedVector3Array, uv: PackedVector2Array, idx: PackedInt32Array,
		p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, uv0: Vector2, uv1: Vector2) -> void:
	var o := v.size()
	var q1 := p1
	var q3 := p3
	var u1 := Vector2(uv1.x, uv0.y)
	var u3 := Vector2(uv0.x, uv1.y)
	if (p1 - p0).cross(p2 - p0).dot(n) > 0.0:
		q1 = p3
		q3 = p1
		u1 = Vector2(uv0.x, uv1.y)
		u3 = Vector2(uv1.x, uv0.y)
	v.append_array([p0, q1, p2, q3])
	for k in 4:
		nn.append(n)
	uv.append_array([uv0, u1, uv1, u3])
	idx.append_array([o, o + 1, o + 2, o, o + 2, o + 3])


func _mat_plano(id: String, categoria: String, palabras: Array, color: Color) -> Material:
	var arbol := Engine.get_main_loop() as SceneTree
	var rec: Node = arbol.root.get_node_or_null("Recursos") if arbol else null
	if rec != null and rec.has_method("material"):
		if id == "" and rec.has_method("materiales"):
			var lista = rec.call("materiales", categoria)
			if lista is Array and not lista.is_empty():
				id = str(lista[0].get("id", ""))
				for e in lista:
					var s := (str(e.get("id", "")) + " " + str(e.get("nombre", ""))).to_lower()
					for pal: String in palabras:
						if s.contains(pal):
							id = str(e.get("id", id))
							break
		if id != "":
			var m = rec.call("material", id)
			if m is Material:
				return m
	var s := StandardMaterial3D.new()
	s.albedo_color = color
	s.roughness = 0.95
	return s


func _crear_calle(i: int) -> void:
	var c: Dictionary = caminos[i]
	var pts := PackedVector3Array()
	for p in c.get("puntos", []):
		pts.append(Vector3(float(p[0]), 0.0, float(p[1])))
	if pts.size() < 2:
		return
	var base := puntos_curva(pts, 0.5)
	var m := base.size()
	if m < 2:
		return
	var w := float(c.get("ancho", 3.0)) * 0.5
	var acera := bool(c.get("acera", false))
	var aw := float(c.get("acera_ancho", ACERA_ANCHO))
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var izq := PackedVector3Array()
	var der_p := PackedVector3Array()
	var dirs := PackedVector3Array()
	var largo := 0.0
	var offs := PackedFloat32Array()
	for k in m:
		var p := base[k]
		var tg := base[mini(k + 1, m - 1)] - base[maxi(k - 1, 0)]
		tg.y = 0.0
		tg = tg.normalized() if tg.length_squared() > 0.000001 else Vector3(1, 0, 0)
		var d := Vector3(-tg.z, 0, tg.x)
		dirs.append(d)
		if k > 0:
			largo += base[k].distance_to(base[k - 1])
		offs.append(largo)
		izq.append(p - d * w)
		der_p.append(p + d * w)
	# banda de calzada
	var sv := PackedVector3Array()
	var sn := PackedVector3Array()
	var su := PackedVector2Array()
	var si := PackedInt32Array()
	for k in m:
		var a := izq[k]
		var b := der_p[k]
		a.y = _alt(a.x, a.z) + CALLE_Y
		b.y = _alt(b.x, b.z) + CALLE_Y
		sv.append_array([a, b])
		sn.append_array([Vector3.UP, Vector3.UP])
		su.append_array([Vector2(0.0, offs[k] / TILE_M), Vector2(w * 2.0 / TILE_M, offs[k] / TILE_M)])
	for k in m - 1:
		var o := k * 2
		si.append_array([o, o + 2, o + 1, o + 1, o + 2, o + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = sv
	arr[Mesh.ARRAY_NORMAL] = sn
	arr[Mesh.ARRAY_TEX_UV] = su
	arr[Mesh.ARRAY_INDEX] = si
	var malla := ArrayMesh.new()
	malla.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = "Camino%d" % i
	mi.mesh = malla
	mi.material_override = _mat_plano(str(c.get("mat", "")), "camino", ["adoqu", "cobble"], Color(0.42, 0.38, 0.34))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	if not acera:
		return
	# aceras elevadas a los dos lados
	for lado in [-1.0, 1.0]:
		for k in m - 1:
			var p0 := base[k]
			var p1 := base[k + 1]
			var d0: Vector3 = dirs[k] * lado
			var d1: Vector3 = dirs[k + 1] * lado
			var ib0 := p0 + d0 * w
			var ib1 := p1 + d1 * w
			var ob0 := p0 + d0 * (w + aw)
			var ob1 := p1 + d1 * (w + aw)
			var y_ib0 := _alt(ib0.x, ib0.z) + CALLE_Y
			var y_ib1 := _alt(ib1.x, ib1.z) + CALLE_Y
			var y_ob0 := _alt(ob0.x, ob0.z) + CALLE_Y
			var y_ob1 := _alt(ob1.x, ob1.z) + CALLE_Y
			var u0 := Vector2(0.0, offs[k] / TILE_M)
			var u1 := Vector2(aw / TILE_M, offs[k + 1] / TILE_M)
			var ibb0 := Vector3(ib0.x, y_ib0, ib0.z)
			var ibb1 := Vector3(ib1.x, y_ib1, ib1.z)
			var ibt0 := Vector3(ib0.x, y_ib0 + ACERA_ALTO, ib0.z)
			var ibt1 := Vector3(ib1.x, y_ib1 + ACERA_ALTO, ib1.z)
			var obt0 := Vector3(ob0.x, y_ob0 + ACERA_ALTO, ob0.z)
			var obt1 := Vector3(ob1.x, y_ob1 + ACERA_ALTO, ob1.z)
			var obb0 := Vector3(ob0.x, y_ob0, ob0.z)
			var obb1 := Vector3(ob1.x, y_ob1, ob1.z)
			_quad(v, nn, uv, idx, ibb0, ibb1, ibt1, ibt0, -(d0 + d1).normalized(), u0, u1)
			_quad(v, nn, uv, idx, ibt0, ibt1, obt1, obt0, Vector3.UP, u0, u1)
			_quad(v, nn, uv, idx, obt0, obt1, obb1, obb0, (d0 + d1).normalized(), u0, u1)
	var arr2 := []
	arr2.resize(Mesh.ARRAY_MAX)
	arr2[Mesh.ARRAY_VERTEX] = v
	arr2[Mesh.ARRAY_NORMAL] = nn
	arr2[Mesh.ARRAY_TEX_UV] = uv
	arr2[Mesh.ARRAY_INDEX] = idx
	var malla2 := ArrayMesh.new()
	malla2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr2)
	var mi2 := MeshInstance3D.new()
	mi2.name = "Acera%d" % i
	mi2.mesh = malla2
	mi2.material_override = _mat_plano(str(c.get("acera_mat", "")), "suelo", ["stone", "piedra", "monaster"], Color(0.5, 0.47, 0.43))
	mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi2)
	var p2 := PackedVector2Array()
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for q in base:
		var q2 := Vector2(q.x, q.z)
		p2.append(q2)
		mn = mn.min(q2)
		mx = mx.max(q2)
	var ext := w + aw + 0.3
	_calles[i] = {"p": p2, "w": w, "aw": aw, "min": mn - Vector2(ext, ext), "max": mx + Vector2(ext, ext)}


## Altura que suman las aceras en (x, z) para quien anda por encima (rampa corta en el bordillo).
func altura_extra(x: float, z: float) -> float:
	if _calles.is_empty():
		return 0.0
	var q := Vector2(x, z)
	var h := 0.0
	for k in _calles:
		var d: Dictionary = _calles[k]
		var mn: Vector2 = d["min"]
		var mx: Vector2 = d["max"]
		if q.x < mn.x or q.y < mn.y or q.x > mx.x or q.y > mx.y:
			continue
		var p: PackedVector2Array = d["p"]
		var dm := INF
		for j in p.size() - 1:
			var c := Geometry2D.get_closest_point_to_segment(q, p[j], p[j + 1])
			dm = minf(dm, q.distance_to(c))
		var s: float = dm - float(d["w"])
		var aw: float = d["aw"]
		var e := 0.0
		if s > 0.0 and s < 0.12:
			e = ACERA_ALTO * s / 0.12
		elif s >= 0.12 and s <= aw:
			e = ACERA_ALTO
		elif s > aw and s < aw + 0.12:
			e = ACERA_ALTO * (1.0 - (s - aw) / 0.12)
		h = maxf(h, e)
	return h
