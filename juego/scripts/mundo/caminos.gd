extends Node3D
## Caminos con curva (Curve3D) pegados al terreno.
## Cada camino es {"puntos":[[x,y],...], "mat":"<material>", "ancho":2.0} (x,y en casillas; y es la z del mundo).
## Malla de cinta con 5 columnas: los bordes tienen alfa 0 (se funden con el terreno) y el shader sube la cinta
## con la distancia a la cámara para que los LOD del terreno no la tapen.
## Si hay autoload Recursos, usa su material de la categoría "camino"; si no, un color liso.

const ELEVACION := 0.07
const PASO := 0.75
const TILE_M := 3.0
## Las calles ({"calle": true}) son caminos empedrados: la misma cinta con el borde más marcado. Los mapas viejos pueden traer
## "acera", "acera_ancho" y "acera_mat": ya no se usan (un pueblo medieval no tiene aceras).
const MAT_CAMINO := "camino_de_tierra_v2"
const MAT_CALLE := "cobblestone_01"
const ALFAS := [0.0, 0.9, 1.0, 0.9, 0.0]
const ALFAS_CALLE := [0.35, 1.0, 1.0, 1.0, 0.35]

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
	for h in get_children():
		remove_child(h)
		h.queue_free()


func _crear(i: int) -> void:
	var c: Dictionary = caminos[i]
	var calle := bool(c.get("calle", false))
	var mat := material_de(str(c.get("mat", "")), calle)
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
		var malla := malla_cinta(sub, anchos, alt, ELEVACION, PASO, TILE_M, false, ALFAS_CALLE if calle else ALFAS)
		if malla != null:
			var mi := MeshInstance3D.new()
			mi.name = "Camino%d" % i if parte == 0 else "Camino%d_%d" % [i, parte]
			mi.mesh = malla
			mi.material_override = _material(mat)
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


## Material que se usa de verdad: el elegido o, si es uno de los modernos que había antes (o ninguno), su equivalente medieval.
static func material_de(id: String, calle: bool) -> String:
	var arbol := Engine.get_main_loop() as SceneTree
	var rec: Node = arbol.root.get_node_or_null("Recursos") if arbol else null
	if rec != null and rec.has_method("camino_medieval"):
		id = str(rec.call("camino_medieval", id))
	return id if id != "" else (MAT_CALLE if calle else MAT_CAMINO)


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
		paso: float, tile: float, techo: bool = false, alfas: Array = ALFAS) -> ArrayMesh:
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
	var v := PackedVector3Array()
	var nm := PackedVector3Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var m := base.size()
	var seg := 0
	var ancho_ref := 0.0
	var recorrido := 0.0
	for k in m:
		# la curva no reparte los puntos cada "paso" exacto: se mide el recorrido de verdad (si no, la textura se estira)
		if k > 0:
			recorrido += base[k].distance_to(base[k - 1])
		var off := minf(recorrido, largo)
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
