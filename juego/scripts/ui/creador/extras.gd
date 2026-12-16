extends Node3D
## Extras del mundo que mundo.gd no conoce: lagos, dispersión de vegetación y rocas (MultiMesh por chunk con
## visibility_range), zonas de niebla y colisiones correctas de todo lo colocado.
## Uso (el editor y, cuando el integrador lo pida, mundo.gd):
##   var e := Extras.new(); mundo.add_child(e); e.construir(mundo, datos_del_mundo)
## Claves de datos["mundo"] que lee:
##   "lagos":        [{uid, pos:[x,nivel,z], r, color}]                       (casillas)
##   "zonas_niebla": [{uid, pos:[x,y,z], r, alto, color, densidad}]
##   "dispersion":   [{modelo, n, d:<base64 float32 x,z,rot,esc,nx,nz por instancia>, col:bool}]
## Colisiones: un StaticBody3D por chunk en la capa CAPA_COLISION con una forma por objeto/instancia.

const M2U := 1.0 / 1.5
const CAPA_COLISION := 4
const TAM_CHUNK := 32
const FLOATS := 6   ## x, z, rot, esc, nx, nz
const DIST_VISTA := 150.0
const DIST_VISTA_PEQ := 70.0

const SHADER_LAGO := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;
uniform vec4 color : source_color = vec4(0.12, 0.33, 0.45, 0.78);
uniform float t = 0.0;
varying vec3 vw;
void vertex() { vw = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 q = UV - vec2(0.5);
	float d = length(q) * 2.0;
	if (d > 1.0) { discard; }
	float o1 = sin(vw.x * 1.7 + TIME * 0.9) * cos(vw.z * 1.3 - TIME * 0.7);
	float o2 = sin(vw.x * 3.9 - TIME * 1.4 + vw.z * 2.2) * 0.5;
	vec3 n = normalize(vec3(o1 * 0.08 + o2 * 0.05, 1.0, o2 * 0.06 - o1 * 0.05));
	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
	float borde = 1.0 - smoothstep(0.78, 1.0, d);
	ALBEDO = color.rgb;
	ROUGHNESS = 0.06;
	METALLIC = 0.15;
	SPECULAR = 0.8;
	ALPHA = color.a * (0.35 + 0.65 * borde);
}
"""

const SHADER_NIEBLA := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform vec4 color : source_color = vec4(0.82, 0.86, 0.9, 1.0);
uniform float densidad = 0.5;
void fragment() {
	float f = abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = color.rgb;
	ALPHA = clamp(pow(f, 1.6) * densidad, 0.0, 0.92);
}
"""

const ID_MATA := "mata_hierba"   ## matas de hierba alta: dos planos cruzados con la textura de hierba del paquete (sin modelo propio)
const SHADER_MATA := """
shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tinte : source_color = vec3(0.78, 0.95, 0.62);
uniform float viento = 0.09;
float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
void vertex() {
	float h = 1.0 - UV.y;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float f = sin(TIME * 1.7 + w.x * 0.6 + w.z * 0.45) + 0.5 * sin(TIME * 2.9 + w.z * 1.1);
	VERTEX.x += f * viento * h * h;
	VERTEX.z += f * viento * 0.5 * h * h;
}
void fragment() {
	float h = 1.0 - UV.y;
	float x = UV.x * 6.0;
	float alt = 0.55 + 0.45 * hash(floor(x) + 3.0);
	float dx = abs(fract(x) - 0.5);
	if (h > alt || dx > (1.0 - h / alt) * 0.45 + 0.02) {
		discard;
	}
	ALBEDO = texture(tex, vec2(x * 0.3, h * 0.6)).rgb * tinte * mix(0.5, 1.15, h / alt);
	ROUGHNESS = 1.0;
}
"""

var mundo: Node3D = null
var datos: Dictionary = {}
var editando: bool = false
var colisiones_activas: bool = true
## modelo -> {"arr": PackedFloat32Array, "col": bool}
var grupos: Dictionary = {}

var _n_lagos: Node3D = Node3D.new()
var _n_niebla: Node3D = Node3D.new()
var _n_disp: Node3D = Node3D.new()
var _n_col: Node3D = Node3D.new()
var _mat_lago: ShaderMaterial
var _mat_niebla: ShaderMaterial
var _partes: Dictionary = {}       # modelo -> {"partes": [{malla, xf}], "aabb": AABB}
var _chunks: Dictionary = {}       # "modelo|cx|cz" -> Node3D
var _sucios: Dictionary = {}       # "cx|cz" -> true (chunks de dispersión por rehacer)
var _calidad_alta: bool = false


func _init() -> void:
	name = "ExtrasMundo"
	_n_lagos.name = "Lagos"
	_n_niebla.name = "ZonasNiebla"
	_n_disp.name = "Dispersion"
	_n_col.name = "Colisiones"
	for n: Node3D in [_n_lagos, _n_niebla, _n_disp, _n_col]:
		add_child(n)
	set_process(false)


func construir(p_mundo: Node3D, p_datos: Dictionary, p_editando: bool = false) -> void:
	mundo = p_mundo
	datos = p_datos
	editando = p_editando
	_calidad_alta = bool(mundo.get("calidad_alta")) if mundo != null else false
	cargar_dispersion()
	reconstruir_todo()


func reconstruir_todo() -> void:
	reconstruir_luces()
	reconstruir_lagos()
	reconstruir_niebla()
	reconstruir_dispersion()
	reconstruir_colisiones()


# ------------------------------------------------------------------ luces foco y ambiental
## Las luces con tipo "foco" o "ambiental" cuelgan como hija del nodo de luz del mundo (que se apaga con la mascara de luz);
## asi se mueven con el. Sombras solo en calidad alta y si la luz las pide.
func reconstruir_luces() -> void:
	if mundo == null:
		return
	for d: Variant in datos.get("luces", []):
		if d is Dictionary:
			luz_especial(d as Dictionary)


func luz_especial(d: Dictionary) -> void:
	if mundo == null or not mundo.has_method("nodo_de"):
		return
	var base: Node3D = mundo.call("nodo_de", "luces", str(d.get("uid", ""))) as Node3D
	if base == null:
		return
	var firma := "%s|%s|%s|%s|%s|%s|%s" % [d.get("tipo", ""), d.get("color", ""), d.get("energia", ""), d.get("radio", ""), d.get("sombras", ""), d.get("angulo", ""), d.get("incl", "")]
	var viejo := base.get_node_or_null("LuzEspecial")
	if viejo != null and str(viejo.get_meta("firma", "")) == firma:
		return
	if viejo != null:
		base.remove_child(viejo)
		viejo.queue_free()
	var tipo := str(d.get("tipo", "puntual"))
	if tipo != "foco" and tipo != "ambiental":
		return
	var col := _col(d.get("color"), Color("ffb070"))
	var en := float(d.get("energia", 1.5))
	var r := maxf(float(d.get("radio", 6.0)), 0.5)
	var sombra := _calidad_alta and bool(d.get("sombras", false))
	if base is OmniLight3D:
		(base as OmniLight3D).light_cull_mask = 0  ## la puntual del mundo no alumbra: lo hace la especial
	if tipo == "foco":
		var f := SpotLight3D.new()
		f.name = "LuzEspecial"
		f.light_color = col
		f.light_energy = en * 2.0
		f.spot_range = r * 1.6
		f.spot_angle = float(d.get("angulo", 40.0))
		f.spot_attenuation = 1.0
		f.shadow_enabled = sombra
		f.rotation_degrees = Vector3(float(d.get("incl", -90.0)), 0, 0)
		f.set_meta("firma", firma)
		base.add_child(f)
	else:
		var o := OmniLight3D.new()
		o.name = "LuzEspecial"
		o.light_color = col
		o.light_energy = en * 0.6
		o.omni_range = r * 3.0
		o.omni_attenuation = 0.3
		o.shadow_enabled = false
		o.set_meta("firma", firma)
		base.add_child(o)


# ------------------------------------------------------------------ vista previa de lluvia y nieve
## ambiente.gd apaga las particulas mientras se edita; el creador dibuja las suyas, ligeras, siguiendo a la camara.
var _clima_p: GPUParticles3D = null
var _clima_tipo: String = ""


func poner_clima(clima: String, particulas: bool, interior: bool) -> void:
	var tipo := clima if (particulas and not interior and (clima == "lluvia" or clima == "nieve")) else ""
	if tipo == _clima_tipo and (_clima_p != null or tipo == ""):
		return
	_clima_tipo = tipo
	if _clima_p != null:
		remove_child(_clima_p)
		_clima_p.queue_free()
		_clima_p = null
	if tipo == "":
		return
	var cal := int(AjustesCreador.v("rend_calidad"))
	var n: int = [350, 700, 1400][clampi(cal, 0, 2)] if tipo == "lluvia" else [250, 500, 900][clampi(cal, 0, 2)]
	var p := GPUParticles3D.new()
	p.amount = n
	p.lifetime = 0.8 if tipo == "lluvia" else 7.0
	p.visibility_aabb = AABB(Vector3(-60, -40, -60), Vector3(120, 60, 120))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22, 0.1, 22)
	pm.gravity = Vector3(0, -28 if tipo == "lluvia" else -1.2, 0)
	pm.direction = Vector3(0.15, -1, 0) if tipo == "lluvia" else Vector3(0.1, -1, 0)
	pm.spread = 3.0 if tipo == "lluvia" else 25.0
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 2.0
	p.process_material = pm
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.02, 0.55, 0.02) if tipo == "lluvia" else Vector3(0.07, 0.07, 0.07)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.7, 0.8, 1.0, 0.55) if tipo == "lluvia" else Color(1, 1, 1, 0.9)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = m
	p.draw_pass_1 = mesh
	add_child(p)
	_clima_p = p


## Sigue a la camara (llamar desde _process del editor).
func seguir_clima(cam: Camera3D) -> void:
	if _clima_p == null or cam == null:
		return
	var o := cam.global_position
	var f := -cam.global_basis.z
	var foco := o
	if o.y > 8.0 and f.y < -0.05:
		foco = o + f * minf(-o.y / f.y, 80.0)
	elif o.y > 8.0:
		foco = Vector3(o.x, 0, o.z)
	var base_y := 0.0 if o.y > 8.0 else o.y - 1.5
	(_clima_p.process_material as ParticleProcessMaterial).emission_box_extents = Vector3(22, 0.1, 22) if o.y < 40.0 else Vector3(minf(o.y * 0.35, 60.0), 0.1, minf(o.y * 0.35, 60.0))
	_clima_p.global_position = Vector3(foco.x, base_y + 13.0, foco.z)


# ------------------------------------------------------------------ utilidades
func _alt(x: float, z: float) -> float:
	if mundo != null and mundo.has_method("altura_en"):
		return float(mundo.call("altura_en", x, z))
	return 0.0


func _vaciar(n: Node) -> void:
	for h in n.get_children():
		n.remove_child(h)
		h.queue_free()


static func _col(s: Variant, def: Color) -> Color:
	if s is String and Color.html_is_valid(s):
		return Color.html(s)
	return def


static func codificar(arr: PackedFloat32Array) -> String:
	if arr.is_empty():
		return ""
	return Marshalls.raw_to_base64(arr.to_byte_array().compress(FileAccess.COMPRESSION_ZSTD)) + "|" + str(arr.size() * 4)


static func decodificar(s: String) -> PackedFloat32Array:
	if s == "":
		return PackedFloat32Array()
	var p := s.split("|")
	if p.size() != 2:
		return PackedFloat32Array()
	var bruto := Marshalls.base64_to_raw(p[0]).decompress(int(p[1]), FileAccess.COMPRESSION_ZSTD)
	return bruto.to_float32_array()


# ------------------------------------------------------------------ lagos
func reconstruir_lagos() -> void:
	_vaciar(_n_lagos)
	if _mat_lago == null:
		var sh := Shader.new()
		sh.code = SHADER_LAGO
		_mat_lago = ShaderMaterial.new()
		_mat_lago.shader = sh
	for d: Variant in datos.get("lagos", []):
		var l := d as Dictionary
		var p := _v3(l.get("pos"))
		var r := float(l.get("r", 4.0)) * 1.12
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(r * 2.0, r * 2.0)
		mi.mesh = pm
		var mat := _mat_lago.duplicate() as ShaderMaterial
		var c := _col(l.get("color"), Color(0.12, 0.33, 0.45, 0.78))
		mat.set_shader_parameter("color", c)
		mi.material_override = mat
		mi.position = Vector3(p.x, p.y, p.z)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = not bool(l.get("ed_oculto", false))
		mi.set_meta("uid", str(l.get("uid", "")))
		_n_lagos.add_child(mi)


## Nodo vivo de un lago o zona de niebla por uid (para el gizmo).
func nodo_de(tipo: String, uid: String) -> Node3D:
	var padre: Node3D = _n_lagos if tipo == "lagos" else _n_niebla
	for h in padre.get_children():
		if str(h.get_meta("uid", "")) == uid:
			return h as Node3D
	return null


func _v3(a: Variant) -> Vector3:
	if a is Array and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


# ------------------------------------------------------------------ zonas de niebla
func reconstruir_niebla() -> void:
	_vaciar(_n_niebla)
	if _mat_niebla == null:
		var sh := Shader.new()
		sh.code = SHADER_NIEBLA
		_mat_niebla = ShaderMaterial.new()
		_mat_niebla.shader = sh
	for d: Variant in datos.get("zonas_niebla", []):
		var z := d as Dictionary
		var p := _v3(z.get("pos"))
		var r := float(z.get("r", 4.0))
		var h := float(z.get("alto", 3.0))
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = h * 2.0
		sm.radial_segments = 24
		sm.rings = 12
		mi.mesh = sm
		var mat := _mat_niebla.duplicate() as ShaderMaterial
		mat.set_shader_parameter("color", _col(z.get("color"), Color(0.82, 0.86, 0.9)))
		mat.set_shader_parameter("densidad", clampf(float(z.get("densidad", 0.5)), 0.05, 1.0))
		mi.material_override = mat
		mi.set_meta("uid", str(z.get("uid", "")))
		mi.visible = not bool(z.get("ed_oculto", false))
		mi.position = p
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_n_niebla.add_child(mi)


## Cambia solo el nodo de un lago o zona (tras moverlo o editarlo).
func actualizar_item(tipo: String, _i: int) -> void:
	if tipo == "lagos":
		reconstruir_lagos()
	elif tipo == "zonas_niebla":
		reconstruir_niebla()


# ------------------------------------------------------------------ modelos y partes
func _info_modelo(id: String) -> Dictionary:
	if _partes.has(id):
		return _partes[id]
	if id == ID_MATA:
		var im := _info_mata()
		_partes[id] = im
		return im
	var info := {"partes": [], "aabb": AABB(Vector3(-0.3, 0, -0.3), Vector3(0.6, 0.8, 0.6))}
	if mundo != null and mundo.has_method("crear_modelo"):
		var raiz := mundo.call("crear_modelo", id) as Node3D
		if raiz != null:
			var partes: Array = []
			_recoger(raiz, Transform3D.IDENTITY, partes)
			info["partes"] = partes
			if raiz.has_meta("aabb"):
				info["aabb"] = raiz.get_meta("aabb")
			raiz.free()
	_partes[id] = info
	return info


## Mata de hierba: dos planos cruzados (8 triángulos por mata, un solo MultiMesh por chunk, con viento suave en el shader).
func _info_mata() -> Dictionary:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var nrm := PackedVector3Array()
	var idx := PackedInt32Array()
	var ancho := 0.7
	var alto := 0.6
	for k in 2:
		var d := Vector3(cos(k * PI * 0.5), 0.0, sin(k * PI * 0.5)) * ancho * 0.5
		var b := v.size()
		v.append_array([-d, d, d + Vector3(0, alto, 0), -d + Vector3(0, alto, 0)])
		uv.append_array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
		for _i in 4:
			nrm.append(Vector3.UP)
		idx.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_INDEX] = idx
	var malla := ArrayMesh.new()
	malla.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var sh := Shader.new()
	sh.code = SHADER_MATA
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var tex: Texture2D = null
	var rec := get_tree().root.get_node_or_null("Recursos") if is_inside_tree() else null
	if rec != null and rec.has_method("material"):
		for id: String in ["hierba_verde_v1", "grass_001", "hierba_con_flores_v1"]:
			if rec.has_method("tiene_material") and not rec.call("tiene_material", id):
				continue
			var m = rec.call("material", id)
			if m is BaseMaterial3D and (m as BaseMaterial3D).albedo_texture != null:
				tex = (m as BaseMaterial3D).albedo_texture
				break
	if tex != null:
		mat.set_shader_parameter("tex", tex)
	else:
		var im := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		im.fill(Color(0.35, 0.55, 0.2))
		mat.set_shader_parameter("tex", ImageTexture.create_from_image(im))
	malla.surface_set_material(0, mat)
	return {"partes": [{"malla": malla, "xf": Transform3D.IDENTITY}], "aabb": AABB(Vector3(-0.35, 0, -0.35), Vector3(0.7, alto, 0.7))}


func _recoger(n: Node, xf: Transform3D, partes: Array) -> void:
	var local := xf
	if n is Node3D:
		local = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and partes.size() < 8:
		partes.append({"malla": (n as MeshInstance3D).mesh, "xf": local})
	for h in n.get_children():
		_recoger(h, local, partes)


# ------------------------------------------------------------------ dispersión
const ZONAS := preload("res://scripts/mundo/zonas_libres.gd")
var _zonas: RefCounted = ZONAS.new()   # caminos y ríos: lo esparcido encima no se dibuja (los datos no se tocan)


func _crear_zonas() -> void:
	var z := ZONAS.new()
	z.caminos(datos.get("caminos", []), 0.35)
	var t: Variant = datos.get("terreno", {})
	if t is Dictionary:
		z.rios((t as Dictionary).get("rios", []), 0.2)
	_zonas = z


func actualizar_zonas() -> void:
	var antes := _zonas
	_crear_zonas()
	for k: Vector2i in antes.diferencias(_zonas):
		_sucios["%d|%d" % [k.x, k.y]] = true
	set_process(not _sucios.is_empty())


## Planta o roca esparcida que toca el rayo, o {}. Mismo formato que Vegetacion.elegir más "grupo" e "i" (para sacar()).
func elegir(o: Vector3, n: Vector3, largo: float) -> Dictionary:
	var r := {}
	var md := largo
	var fin := o + n * largo
	for id: String in grupos:
		if id == ID_MATA:
			continue
		var bb: AABB = _info_modelo(id)["aabb"]
		var a: PackedFloat32Array = grupos[id]["arr"]
		for i in range(0, a.size(), FLOATS):
			var pie := Vector3(a[i], _alt(a[i], a[i + 1]), a[i + 1])
			var alto := bb.size.y * a[i + 3]
			var radio := maxf(bb.size.x, bb.size.z) * a[i + 3] * (0.3 if bb.size.y > 2.0 else 0.45)
			# descarte rápido: distancia del centro al rayo
			var c := pie + Vector3(0, alto * 0.5, 0)
			var t := (c - o).dot(n)
			if t < 0.0 or t - alto > md or (o + n * t).distance_to(c) > alto * 0.5 + radio + 0.3:
				continue
			var par := Geometry3D.get_closest_points_between_segments(o, fin, pie, pie + Vector3(0, alto * 0.92, 0))
			if par[0].distance_to(par[1]) > maxf(radio, 0.3) or not _zonas.libre(a[i], a[i + 1]):
				continue
			var d := o.distance_to(par[0])
			if d < md:
				md = d
				r = {"d": d, "x": a[i], "z": a[i + 1], "y": pie.y, "modelo": id, "rot": fposmod(a[i + 2], 360.0), "esc": a[i + 3], "grupo": id, "i": i}
	return r


## Quita del grupo lo que devolvió elegir() y lo deja guardado.
func sacar(h: Dictionary) -> void:
	var a: PackedFloat32Array = grupos[h["grupo"]]["arr"]
	var i := int(h["i"])
	var q := a.slice(0, i)
	q.append_array(a.slice(i + FLOATS))
	grupos[h["grupo"]]["arr"] = q
	_sucios["%d|%d" % [floori(float(h["x"]) / TAM_CHUNK), floori(float(h["z"]) / TAM_CHUNK)]] = true
	set_process(true)
	guardar_dispersion()


func cargar_dispersion() -> void:
	grupos.clear()
	for g: Variant in datos.get("dispersion", []):
		var gd := g as Dictionary
		var id := str(gd.get("modelo", ""))
		if id == "":
			continue
		grupos[id] = {"arr": decodificar(str(gd.get("d", ""))), "col": bool(gd.get("col", true))}


## Escribe los grupos en datos["dispersion"] (formato compacto).
func guardar_dispersion() -> void:
	var lista: Array = []
	for id: String in grupos:
		var a: PackedFloat32Array = grupos[id]["arr"]
		if a.is_empty():
			continue
		lista.append({"modelo": id, "n": a.size() / FLOATS, "d": codificar(a), "col": bool(grupos[id]["col"])})
	datos["dispersion"] = lista


func total_instancias() -> int:
	var n := 0
	for id: String in grupos:
		n += (grupos[id]["arr"] as PackedFloat32Array).size() / FLOATS
	return n


## Añade instancias (x, z, rot, esc, nx, nz por cada una) y marca sus chunks para rehacerlos.
func agregar(modelo: String, pts: PackedFloat32Array, col: bool = true) -> void:
	if pts.is_empty():
		return
	if not grupos.has(modelo):
		grupos[modelo] = {"arr": PackedFloat32Array(), "col": col}
	var a: PackedFloat32Array = grupos[modelo]["arr"]
	a.append_array(pts)
	grupos[modelo]["arr"] = a
	for i in range(0, pts.size(), FLOATS):
		_sucios["%d|%d" % [floori(pts[i] / TAM_CHUNK), floori(pts[i + 1] / TAM_CHUNK)]] = true
	set_process(true)


## Quita las instancias a menos de r de c (casillas, x z). Devuelve cuántas.
func borrar_en(c: Vector2, r: float) -> int:
	var n := 0
	var r2 := r * r
	for id: String in grupos:
		var a: PackedFloat32Array = grupos[id]["arr"]
		var nuevo := PackedFloat32Array()
		for i in range(0, a.size(), FLOATS):
			var dx := a[i] - c.x
			var dz := a[i + 1] - c.y
			if dx * dx + dz * dz <= r2:
				n += 1
				_sucios["%d|%d" % [floori(a[i] / TAM_CHUNK), floori(a[i + 1] / TAM_CHUNK)]] = true
			else:
				nuevo.append_array(a.slice(i, i + FLOATS))
		grupos[id]["arr"] = nuevo
	if n > 0:
		set_process(true)
	return n


func hay_instancias_en(c: Vector2, r: float) -> bool:
	var r2 := r * r
	for id: String in grupos:
		var a: PackedFloat32Array = grupos[id]["arr"]
		for i in range(0, a.size(), FLOATS):
			var dx := a[i] - c.x
			var dz := a[i + 1] - c.y
			if dx * dx + dz * dz <= r2:
				return true
	return false


## Marca los chunks de un rectángulo (casillas) para rehacerlos (el terreno cambió bajo la vegetación).
func marcar_zona(r: Rect2i) -> void:
	for cz in range(floori(float(r.position.y) / TAM_CHUNK), floori(float(r.end.y) / TAM_CHUNK) + 1):
		for cx in range(floori(float(r.position.x) / TAM_CHUNK), floori(float(r.end.x) / TAM_CHUNK) + 1):
			_sucios["%d|%d" % [cx, cz]] = true
	set_process(true)


func _process(_dt: float) -> void:
	if _sucios.is_empty():
		set_process(false)
		return
	var claves := _sucios.keys()
	_sucios.clear()
	for k: String in claves:
		var p := k.split("|")
		_rehacer_chunk(int(p[0]), int(p[1]))
	set_process(not _sucios.is_empty())


func reconstruir_dispersion() -> void:
	_vaciar(_n_disp)
	_chunks.clear()
	_crear_zonas()
	var celdas: Dictionary = {}
	for id: String in grupos:
		var a: PackedFloat32Array = grupos[id]["arr"]
		for i in range(0, a.size(), FLOATS):
			celdas["%d|%d" % [floori(a[i] / TAM_CHUNK), floori(a[i + 1] / TAM_CHUNK)]] = true
	for k: String in celdas:
		var p := k.split("|")
		_rehacer_chunk(int(p[0]), int(p[1]))


func _rehacer_chunk(cx: int, cz: int) -> void:
	# fuera lo viejo de ese chunk
	for k: String in _chunks.keys():
		var p := k.split("|")
		if int(p[1]) == cx and int(p[2]) == cz:
			var viejo: Node = _chunks[k]
			if is_instance_valid(viejo):
				viejo.get_parent().remove_child(viejo)
				viejo.queue_free()
			_chunks.erase(k)
	for id: String in grupos:
		var a: PackedFloat32Array = grupos[id]["arr"]
		var idx: Array = []
		for i in range(0, a.size(), FLOATS):
			if floori(a[i] / TAM_CHUNK) == cx and floori(a[i + 1] / TAM_CHUNK) == cz and _zonas.libre(a[i], a[i + 1]):
				idx.append(i)
		if idx.is_empty():
			continue
		var info := _info_modelo(id)
		var raiz := Node3D.new()
		raiz.name = "D_%s_%d_%d" % [id.validate_node_name(), cx, cz]
		var tr: Array = []
		for i: int in idx:
			tr.append(_transformada(a, i))
		var bb: AABB = info["aabb"]
		var peq := bb.size.y < 1.4
		for parte: Dictionary in info["partes"]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = parte["malla"]
			mm.instance_count = idx.size()
			for j in idx.size():
				mm.set_instance_transform(j, (tr[j] as Transform3D) * (parte["xf"] as Transform3D))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _calidad_alta else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = DIST_VISTA_PEQ if peq else DIST_VISTA
			mmi.visibility_range_end_margin = 10.0
			raiz.add_child(mmi)
		if bool(grupos[id]["col"]) and colisiones_activas:
			raiz.add_child(_cuerpo_instancias(bb, tr))
		_n_disp.add_child(raiz)
		_chunks["%s|%d|%d" % [id, cx, cz]] = raiz


func _transformada(a: PackedFloat32Array, i: int) -> Transform3D:
	var x := a[i]
	var z := a[i + 1]
	var rot := deg_to_rad(a[i + 2])
	var esc := a[i + 3]
	var up := Vector3(a[i + 4], 1.0, a[i + 5]).normalized()
	var b := Basis.IDENTITY
	if up.dot(Vector3.UP) < 0.9999:
		var eje := Vector3.UP.cross(up).normalized()
		b = Basis(eje, Vector3.UP.angle_to(up))
	b = b * Basis(Vector3.UP, rot) * Basis.from_scale(Vector3.ONE * esc)
	return Transform3D(b, Vector3(x, _alt(x, z), z))


func _cuerpo_instancias(bb: AABB, tr: Array) -> StaticBody3D:
	var cuerpo := StaticBody3D.new()
	cuerpo.collision_layer = CAPA_COLISION
	cuerpo.collision_mask = 0
	var es_arbol := bb.size.y > 2.0 and bb.size.y > bb.size.x * 1.2
	var formas: Dictionary = {}
	var n := 0
	for t: Transform3D in tr:
		if n >= 500:
			break
		var esc := t.basis.get_scale().x
		var k := maxi(roundi(esc * 4.0), 1)
		if not formas.has(k):
			var e := float(k) / 4.0
			if es_arbol:
				var cs := CylinderShape3D.new()
				cs.radius = clampf(minf(bb.size.x, bb.size.z) * 0.14, 0.12, 0.9) * e
				cs.height = bb.size.y * e
				formas[k] = cs
			else:
				var bx := BoxShape3D.new()
				bx.size = Vector3(maxf(bb.size.x * 0.8, 0.25), maxf(bb.size.y, 0.25), maxf(bb.size.z * 0.8, 0.25)) * e
				formas[k] = bx
		var cs2 := CollisionShape3D.new()
		cs2.shape = formas[k]
		cs2.transform = Transform3D(Basis.IDENTITY, t.origin + Vector3(0, bb.size.y * 0.5 * esc, 0))
		cuerpo.add_child(cs2)
		n += 1
	return cuerpo


# ------------------------------------------------------------------ colisiones de los objetos
## Una forma por objeto (caja del modelo; cilindro para árboles y columnas). Se salta lo que flota a más de 0,9 sobre el terreno,
## las luces, las armas y las herramientas sueltas, y lo muy plano. Corrige el caso de objetos sobre colinas (y > 0,9 absoluto).
func reconstruir_colisiones() -> void:
	_vaciar(_n_col)
	if not colisiones_activas or mundo == null:
		return
	var rec: Node = null
	var st := Engine.get_main_loop() as SceneTree
	if st != null:
		rec = st.root.get_node_or_null("Recursos")
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "Objetos"
	cuerpo.collision_layer = CAPA_COLISION
	cuerpo.collision_mask = 0
	for d: Variant in datos.get("objetos", []):
		var o := d as Dictionary
		if bool(o.get("oculto", false)) and not editando:
			continue
		var id := str(o.get("modelo", ""))
		var cat := ""
		if rec != null and rec.has_method("datos_modelo"):
			cat = str((rec.call("datos_modelo", id) as Dictionary).get("categoria", ""))
		if cat in ["luces", "armas", "herramientas", "sistema"]:
			continue
		var info := _info_modelo(id)
		var bb: AABB = info["aabb"]
		var esc := float(o.get("esc", 1.0))
		var e3 := _v3_o(o.get("esc3"), Vector3.ONE)
		var p := _v3(o.get("pos"))
		var base := _alt(p.x, p.z)
		if bb.size.y * esc * e3.y < 0.12 or p.y - base + bb.position.y * esc > 0.9:
			continue
		var tam := Vector3(bb.size.x * esc * e3.x, bb.size.y * esc * e3.y, bb.size.z * esc * e3.z)
		var f := 0.3 if cat == "naturaleza" else 0.92
		tam.x = maxf(tam.x * f, 0.2)
		tam.z = maxf(tam.z * f, 0.2)
		var cs := CollisionShape3D.new()
		var forma: Shape3D
		if cat == "naturaleza" and bb.size.y > bb.size.x * 1.2:
			var cil := CylinderShape3D.new()
			cil.radius = maxf(minf(tam.x, tam.z) * 0.5, 0.15)
			cil.height = tam.y
			forma = cil
		else:
			var bx := BoxShape3D.new()
			bx.size = tam
			forma = bx
		cs.shape = forma
		var rx := float(o.get("rotx", 0.0))
		var rz := float(o.get("rotz", 0.0))
		var b := Basis.from_euler(Vector3(deg_to_rad(rx), deg_to_rad(float(o.get("rot", 0.0))), deg_to_rad(rz)), EULER_ORDER_YXZ)
		var centro_local := (bb.get_center() * esc * Vector3(e3.x, e3.y, e3.z))
		cs.transform = Transform3D(b, p + b * centro_local)
		cuerpo.add_child(cs)
	_n_col.add_child(cuerpo)


func _v3_o(a: Variant, def: Vector3) -> Vector3:
	if a is Array and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return def


## Recuento para pruebas.
func stats() -> Dictionary:
	var formas := 0
	for c in _n_col.get_children():
		formas += c.get_child_count()
	var inst := 0
	for k in _chunks:
		for h in (_chunks[k] as Node).get_children():
			if h is MultiMeshInstance3D:
				inst += (h as MultiMeshInstance3D).multimesh.instance_count
	return {"instancias": total_instancias(), "chunks": _chunks.size(), "multimesh_inst": inst,
		"formas_objetos": formas, "lagos": _n_lagos.get_child_count(), "nieblas": _n_niebla.get_child_count()}


# ------------------------------------------------------------------ ver colisiones y zonas
var _debug_col: Node3D = null


func mostrar_zonas(v: bool) -> void:
	_n_lagos.visible = v or not editando
	_n_niebla.visible = v or not editando


## Dibuja las formas de colisión (cajas y cilindros) en verde translúcido.
func mostrar_colisiones(v: bool) -> void:
	if _debug_col != null:
		remove_child(_debug_col)
		_debug_col.queue_free()
		_debug_col = null
	if not v:
		return
	_debug_col = Node3D.new()
	_debug_col.name = "DebugColisiones"
	add_child(_debug_col)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.2, 1.0, 0.3, 0.9)
	mat.no_depth_test = true
	for fuente: Node in [_n_col, _n_disp]:
		for cuerpo in _todas_formas(fuente):
			var cs := cuerpo as CollisionShape3D
			if cs.shape == null:
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = cs.shape.get_debug_mesh()
			mi.material_override = mat
			mi.global_transform = cs.global_transform
			_debug_col.add_child(mi)


func _todas_formas(n: Node) -> Array:
	var r: Array = []
	for h in n.get_children():
		if h is CollisionShape3D:
			r.append(h)
		else:
			r.append_array(_todas_formas(h))
	return r
