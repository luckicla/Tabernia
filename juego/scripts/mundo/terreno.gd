extends Node3D
## Terreno exterior: malla de alturas por chunks con LOD, shader de 4 capas (hierba, tierra, roca, nieve),
## agua, ríos y pinceles. 1 casilla = 1 unidad; el origen del nodo es la esquina (0,0) del terreno.
## Serializa a {"activo","res","ancho","alto","alturas":base64 float32,"capas":base64 u8 RGBA,"agua","nieve","rios"}.
## Capas por vértice: RGBA = peso pintado (hierba, tierra, roca, nieve) por su cobertura; todo a 0 = automático
## (pendiente y altura). Sin autoload Recursos usa colores lisos de respaldo.

signal cambiado

const CAMINOS := preload("res://scripts/mundo/caminos.gd")

const TAM_CHUNK := 32
const LOD_PASOS := [1, 2, 4]
const LOD_FIN := [64.0, 150.0, 100000.0]
const FALDA := 2.0
const NOMBRES_CAPA := ["hierba", "tierra", "roca", "nieve"]
const PALABRAS_CAPA := {
	"hierba": ["hierba", "grass", "pasto", "meadow"],
	"tierra": ["tierra", "ground", "dirt", "gravel", "grava", "mud", "soil", "sand", "arena"],
	"roca": ["roca", "rock", "stone", "granite", "piedra"],
	"nieve": ["nieve", "snow"],
}
const COLORES_RESPALDO := [Color(0.27, 0.42, 0.17), Color(0.43, 0.33, 0.22), Color(0.48, 0.46, 0.43), Color(0.93, 0.95, 0.98)]

const SHADER_TERRENO := """
shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert;
uniform sampler2D t_hierba : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D t_tierra : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D t_roca : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D t_nieve : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 c_hierba : source_color = vec3(0.27, 0.42, 0.17);
uniform vec3 c_tierra : source_color = vec3(0.43, 0.33, 0.22);
uniform vec3 c_roca : source_color = vec3(0.48, 0.46, 0.43);
uniform vec3 c_nieve : source_color = vec3(0.93, 0.95, 0.98);
uniform float escala = 0.2;
uniform float agua = 0.0;
uniform float nieve_h = 100000.0;
uniform float roca_ini = 0.28;
uniform float roca_fin = 0.68;
varying vec3 pm;
varying vec3 nm;
void vertex() {
	pm = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 n = normalize(nm);
	float pend = 1.0 - n.y;
	float r = smoothstep(roca_ini, roca_fin, pend);
	float ruido = sin(pm.x * 0.37) * sin(pm.z * 0.31) + 0.5 * sin(pm.x * 0.83 + pm.z * 0.71);
	float s = smoothstep(nieve_h - 3.0, nieve_h + 3.0, pm.y + ruido * 1.6) * (1.0 - smoothstep(0.30, 0.55, pend));
	float orilla = 1.0 - smoothstep(agua + 0.1, agua + 1.6, pm.y);
	float parche = 0.5 + 0.5 * sin(pm.x * 0.13 + sin(pm.z * 0.21) * 2.0) * sin(pm.z * 0.17 + sin(pm.x * 0.19) * 2.0);
	float t = clamp(orilla + parche * parche * 0.28 * smoothstep(0.06, 0.2, pend) , 0.0, 1.0);
	vec4 a = vec4((1.0 - t) * (1.0 - r) * (1.0 - s), t * (1.0 - r) * (1.0 - s), r * (1.0 - s * 0.7), s);
	a /= max(a.x + a.y + a.z + a.w, 0.0001);
	float ps = COLOR.r + COLOR.g + COLOR.b + COLOR.a;
	vec4 w = a;
	if (ps > 0.002) {
		w = mix(a, COLOR / ps, clamp(ps, 0.0, 1.0));
	}
	vec2 uv = pm.xz * escala;
	vec3 ch = (texture(t_hierba, uv).rgb * 0.6 + texture(t_hierba, uv * 0.31 + vec2(0.37, 0.11)).rgb * 0.4) * c_hierba;
	vec3 ct = texture(t_tierra, uv).rgb * c_tierra;
	vec3 bw = pow(abs(n), vec3(4.0));
	bw /= bw.x + bw.y + bw.z;
	vec3 cr = (texture(t_roca, pm.zy * escala).rgb * bw.x + texture(t_roca, uv).rgb * bw.y + texture(t_roca, pm.xy * escala).rgb * bw.z) * c_roca;
	vec3 cn = texture(t_nieve, uv).rgb * c_nieve;
	vec3 col = ch * w.x + ct * w.y + cr * w.z + cn * w.w;
	float variacion = 0.9 + 0.2 * (0.5 + 0.5 * sin(pm.x * 0.05 + sin(pm.z * 0.07) * 1.7) * sin(pm.z * 0.045));
	ALBEDO = col * variacion;
	ROUGHNESS = 0.96;
}
"""

const SHADER_AGUA := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_lambert;
uniform sampler2D alturas : filter_linear, repeat_disable;
uniform vec2 tam = vec2(64.0, 64.0);
uniform float nivel = 0.0;
uniform vec3 somero : source_color = vec3(0.30, 0.66, 0.64);
uniform vec3 hondo : source_color = vec3(0.03, 0.17, 0.31);
varying vec3 pm;
void vertex() {
	pm = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
vec2 olas(vec2 p, float t) {
	float a = p.x * 0.9 + t * 1.3;
	float b = p.y * 0.7 - t * 1.1;
	float c = p.x * 2.1 - p.y * 1.7 + t * 2.0;
	float d = p.x * 4.3 + p.y * 3.1 - t * 2.6;
	return vec2(-sin(a) * cos(b) * 0.9 - cos(c) * 1.05 - cos(d) * 0.4, cos(a) * sin(b) * 0.7 + cos(c) * 0.85 + sin(d) * 0.3);
}
void fragment() {
	vec2 uv = (pm.xz + 0.5) / (tam + 1.0);
	float h = texture(alturas, uv).r;
	float prof = nivel - h;
	if (prof < -0.05) {
		discard;
	}
	float lejos = clamp(length(pm - INV_VIEW_MATRIX[3].xyz) / 90.0, 0.0, 1.0);
	vec2 g = olas(pm.xz, TIME) * (1.0 - lejos);
	float espesor = clamp(prof / 7.0, 0.0, 1.0);
	vec3 col = mix(somero, hondo, sqrt(espesor));
	float borde = prof + 0.12 * (g.x + g.y);
	float espuma = (1.0 - smoothstep(0.0, 0.38, borde)) * (0.5 + 0.5 * sin(pm.x * 3.0 + pm.z * 2.2 - TIME * 1.6)) * (0.6 + 0.4 * sin(pm.x * 1.3 - pm.z * 1.9 + TIME * 0.7));
	vec3 nrm = normalize(vec3(-g.x * 0.07, 1.0, -g.y * 0.07));
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	col = mix(col, vec3(0.72, 0.84, 0.92), fres * 0.55);
	col = mix(col, vec3(0.93, 0.96, 0.97), clamp(espuma, 0.0, 1.0) * 0.8);
	ALBEDO = col;
	ROUGHNESS = 0.07;
	SPECULAR = 0.75;
	ALPHA = clamp(mix(0.30, 0.93, smoothstep(0.0, 2.8, prof)) * smoothstep(-0.05, 0.22, prof) + espuma * 0.5, 0.0, 1.0);
}
"""

const SHADER_RIO := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert;
uniform vec3 somero : source_color = vec3(0.27, 0.5, 0.52);
uniform vec3 hondo : source_color = vec3(0.05, 0.22, 0.32);
void vertex() {
	float d = length((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - INV_VIEW_MATRIX[3].xyz);
	VERTEX.y += clamp(d / 140.0, 0.0, 1.0) * 0.6;
}
void fragment() {
	float centro = 1.0 - abs(UV.x * 2.0 - 1.0);
	float flujo = 0.5 + 0.5 * sin(UV.y * 6.0 - TIME * 1.8 + sin(UV.x * 9.0) * 2.0);
	vec3 col = mix(somero, hondo, smoothstep(0.0, 0.8, centro));
	col = mix(col, vec3(0.9, 0.95, 0.96), flujo * 0.18 * (1.0 - centro * 0.5));
	ALBEDO = col;
	ROUGHNESS = 0.08;
	SPECULAR = 0.7;
	ALPHA = smoothstep(0.0, 0.6, COLOR.a) * 0.88;
}
"""

var ancho: int = 0
var alto: int = 0
var alturas := PackedFloat32Array()   ## (ancho+1)*(alto+1)
var capas := PackedByteArray()        ## 4 bytes por vértice (hierba, tierra, roca, nieve)
var nivel_agua: float = -0.5
var nieve_altura: float = 100000.0
var rios: Array = []
## Para fijar a mano qué material usa cada capa: {"hierba":"id",...}. Vacío = se busca por nombre en Recursos.
var materiales_capas: Dictionary = {}
var calidad: int = 1 : set = set_calidad   ## 0 baja, 1 media, 2 alta (sombras)

var _mat_terreno: ShaderMaterial
var _mat_agua: ShaderMaterial
var _mat_rio: ShaderMaterial
var _chunks: Dictionary = {}
var _chunks_nodo: Node3D
var _agua: MeshInstance3D
var _rios_nodo: Node3D
var _tex_alturas: ImageTexture
var _pendientes: Dictionary = {}
var _ref_aplanar: float = NAN
var _texturas_listas: bool = false


func _ready() -> void:
	_asegurar_nodos()


# ----------------------------------------------------------------------------------------------
# Datos
# ----------------------------------------------------------------------------------------------

func crear_plano(w: int, h: int, altura: float = 0.0, agua: float = -0.5) -> void:
	ancho = maxi(w, 1)
	alto = maxi(h, 1)
	alturas.resize((ancho + 1) * (alto + 1))
	alturas.fill(altura)
	capas.resize(4 * (ancho + 1) * (alto + 1))
	capas.fill(0)
	nivel_agua = agua
	nieve_altura = 100000.0
	rios = []
	_reconstruir_todo()


func cargar(d: Dictionary) -> void:
	ancho = maxi(int(d.get("ancho", 0)), 1)
	alto = maxi(int(d.get("alto", 0)), 1)
	var n := (ancho + 1) * (alto + 1)
	alturas = PackedFloat32Array()
	var s := str(d.get("alturas", ""))
	if s != "":
		alturas = Marshalls.base64_to_raw(s).to_float32_array()
	if alturas.size() != n:
		alturas.resize(n)
		alturas.fill(0.0)
	capas = PackedByteArray()
	s = str(d.get("capas", ""))
	if s != "":
		capas = Marshalls.base64_to_raw(s)
	if capas.size() != 4 * n:
		capas.resize(4 * n)
		capas.fill(0)
	nivel_agua = float(d.get("agua", -0.5))
	rios = d.get("rios", []).duplicate(true)
	if d.has("nieve"):
		nieve_altura = float(d["nieve"])
	else:
		var mx := -1e9
		for v in alturas:
			mx = maxf(mx, v)
		nieve_altura = mx * 0.72 if mx > 8.0 else 100000.0
	_reconstruir_todo()


func a_dict() -> Dictionary:
	var hay_pintura := false
	for b in capas:
		if b != 0:
			hay_pintura = true
			break
	return {
		"activo": true, "res": 1, "ancho": ancho, "alto": alto,
		"alturas": Marshalls.raw_to_base64(alturas.to_byte_array()),
		"capas": Marshalls.raw_to_base64(capas) if hay_pintura else "",
		"agua": nivel_agua, "nieve": nieve_altura, "rios": rios.duplicate(true),
	}


func _i(ix: int, iz: int) -> int:
	return iz * (ancho + 1) + ix


func _h(ix: int, iz: int) -> float:
	return alturas[_i(clampi(ix, 0, ancho), clampi(iz, 0, alto))]


## Altura del terreno en coordenadas de mundo (interpolación bilineal).
func altura_en(x: float, z: float) -> float:
	if alturas.is_empty():
		return 0.0
	x = clampf(x, 0.0, float(ancho))
	z = clampf(z, 0.0, float(alto))
	var ix := mini(int(x), ancho - 1)
	var iz := mini(int(z), alto - 1)
	var fx := x - ix
	var fz := z - iz
	var w := ancho + 1
	var k := iz * w + ix
	return lerpf(lerpf(alturas[k], alturas[k + 1], fx), lerpf(alturas[k + w], alturas[k + w + 1], fx), fz)


func normal_en(x: float, z: float) -> Vector3:
	var e := 0.5
	return Vector3(altura_en(x - e, z) - altura_en(x + e, z), 2.0 * e, altura_en(x, z - e) - altura_en(x, z + e)).normalized()


## Rayo contra el terreno (para el pincel y el editor). Devuelve Vector3 o null.
func rayo(origen: Vector3, dir: Vector3, max_dist: float = 600.0) -> Variant:
	var paso := 0.5
	var t := 0.0
	var previo := 0.0
	while t < max_dist:
		var p := origen + dir * t
		if p.x >= -1.0 and p.x <= ancho + 1.0 and p.z >= -1.0 and p.z <= alto + 1.0:
			var d := p.y - altura_en(p.x, p.z)
			if d <= 0.0:
				var a := previo
				var b := t
				for _k in 6:
					var m := (a + b) * 0.5
					var q := origen + dir * m
					if q.y - altura_en(q.x, q.z) > 0.0:
						a = m
					else:
						b = m
				var r := origen + dir * b
				r.y = altura_en(r.x, r.z)
				return r
		previo = t
		t += paso + t * 0.01
	return null


# ----------------------------------------------------------------------------------------------
# Materiales
# ----------------------------------------------------------------------------------------------

func _recursos() -> Node:
	var arbol := Engine.get_main_loop() as SceneTree
	return arbol.root.get_node_or_null("Recursos") if arbol else null


func _textura_capa(capa: String) -> Texture2D:
	var rec := _recursos()
	if rec == null or not rec.has_method("material"):
		return null
	var id := str(materiales_capas.get(capa, ""))
	if id == "" and rec.has_method("materiales"):
		var lista = rec.call("materiales", "terreno")
		if lista is Array:
			for e in lista:
				var txt := (str(e.get("id", "")) + " " + str(e.get("nombre", ""))).to_lower()
				for palabra in PALABRAS_CAPA[capa]:
					if txt.contains(palabra):
						id = str(e.get("id", ""))
						break
				if id != "":
					break
	if id == "":
		return null
	var m = rec.call("material", id)
	if m is BaseMaterial3D:
		return m.albedo_texture
	return null


func _preparar_materiales() -> void:
	if _mat_terreno == null:
		var sh := Shader.new()
		sh.code = SHADER_TERRENO
		_mat_terreno = ShaderMaterial.new()
		_mat_terreno.shader = sh
		var sa := Shader.new()
		sa.code = SHADER_AGUA
		_mat_agua = ShaderMaterial.new()
		_mat_agua.shader = sa
		var sr := Shader.new()
		sr.code = SHADER_RIO
		_mat_rio = ShaderMaterial.new()
		_mat_rio.shader = sr
	for i in 4:
		var capa: String = NOMBRES_CAPA[i]
		var tex := _textura_capa(capa)
		_mat_terreno.set_shader_parameter("t_" + capa, tex)
		_mat_terreno.set_shader_parameter("c_" + capa, Color(1, 1, 1) if tex != null else COLORES_RESPALDO[i])
	_mat_terreno.set_shader_parameter("agua", nivel_agua)
	_mat_terreno.set_shader_parameter("nieve_h", nieve_altura)
	_mat_agua.set_shader_parameter("nivel", nivel_agua)
	_mat_agua.set_shader_parameter("tam", Vector2(ancho, alto))


## Vuelve a buscar las texturas en Recursos (por si el paquete se carga más tarde).
func refrescar_materiales() -> void:
	_preparar_materiales()


func set_calidad(c: int) -> void:
	calidad = clampi(c, 0, 2)
	var sombra := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if calidad >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in _chunks:
		for m in _chunks[k].get_children():
			(m as MeshInstance3D).cast_shadow = sombra


# ----------------------------------------------------------------------------------------------
# Malla
# ----------------------------------------------------------------------------------------------

func _asegurar_nodos() -> void:
	if _chunks_nodo == null:
		_chunks_nodo = Node3D.new()
		_chunks_nodo.name = "Chunks"
		add_child(_chunks_nodo)
		_rios_nodo = Node3D.new()
		_rios_nodo.name = "Rios"
		add_child(_rios_nodo)


func _reconstruir_todo() -> void:
	_asegurar_nodos()
	_preparar_materiales()
	for k in _chunks:
		_chunks[k].queue_free()
	_chunks.clear()
	_pendientes.clear()
	for cz in ceili(float(alto) / TAM_CHUNK):
		for cx in ceili(float(ancho) / TAM_CHUNK):
			_construir_chunk(cx, cz, false)
	_actualizar_agua()
	_construir_rios()
	cambiado.emit()


func _construir_chunk(cx: int, cz: int, solo_lod0: bool) -> void:
	var clave := Vector2i(cx, cz)
	var x0 := cx * TAM_CHUNK
	var z0 := cz * TAM_CHUNK
	var nx := mini(TAM_CHUNK, ancho - x0)
	var nz := mini(TAM_CHUNK, alto - z0)
	var nodo: Node3D = _chunks.get(clave)
	if nodo == null:
		nodo = Node3D.new()
		nodo.name = "Chunk_%d_%d" % [cx, cz]
		_chunks_nodo.add_child(nodo)
		_chunks[clave] = nodo
		for l in LOD_PASOS.size():
			var mi := MeshInstance3D.new()
			mi.material_override = _mat_terreno
			mi.visibility_range_begin = 0.0 if l == 0 else float(LOD_FIN[l - 1])
			mi.visibility_range_end = 0.0 if l == LOD_PASOS.size() - 1 else float(LOD_FIN[l])
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if calidad >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			nodo.add_child(mi)
		solo_lod0 = false
	for l in LOD_PASOS.size():
		var mi := nodo.get_child(l) as MeshInstance3D
		if solo_lod0 and l > 0:
			_pendientes[clave] = true
			continue
		mi.mesh = _malla(x0, z0, nx, nz, LOD_PASOS[l])


func _cortes(n: int, paso: int) -> PackedInt32Array:
	var r := PackedInt32Array()
	var v := 0
	while v < n:
		r.append(v)
		v += paso
	r.append(n)
	return r


func _malla(x0: int, z0: int, nx: int, nz: int, paso: int) -> ArrayMesh:
	var xs := _cortes(nx, paso)
	var zs := _cortes(nz, paso)
	var cx := xs.size()
	var cz := zs.size()
	var verts := PackedVector3Array()
	var norm := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(cx * cz)
	norm.resize(cx * cz)
	cols.resize(cx * cz)
	for b in cz:
		var z := z0 + zs[b]
		for a in cx:
			var x := x0 + xs[a]
			var k := b * cx + a
			verts[k] = Vector3(x, _h(x, z), z)
			norm[k] = Vector3((_h(x - 1, z) - _h(x + 1, z)) * 0.5, 1.0, (_h(x, z - 1) - _h(x, z + 1)) * 0.5).normalized()
			var ci := 4 * _i(x, z)
			cols[k] = Color(capas[ci] / 255.0, capas[ci + 1] / 255.0, capas[ci + 2] / 255.0, capas[ci + 3] / 255.0)
	var idx := PackedInt32Array()
	for b in cz - 1:
		for a in cx - 1:
			var i00 := b * cx + a
			var i10 := i00 + 1
			var i01 := i00 + cx
			var i11 := i01 + 1
			idx.append_array([i00, i10, i01, i10, i11, i01])
	# faldones en los bordes para tapar las grietas entre LOD
	var bordes: Array = []
	var l1 := PackedInt32Array()
	var l2 := PackedInt32Array()
	var l3 := PackedInt32Array()
	var l4 := PackedInt32Array()
	for a in cx:
		l1.append(a)
		l2.append((cz - 1) * cx + a)
	for b in cz:
		l3.append(b * cx)
		l4.append(b * cx + cx - 1)
	bordes = [l1, l2, l3, l4]
	for lista in bordes:
		var base := verts.size()
		for k in lista:
			verts.append(verts[k] - Vector3(0, FALDA, 0))
			norm.append(norm[k])
			cols.append(cols[k])
		for j in lista.size() - 1:
			var i: int = lista[j]
			var i2: int = lista[j + 1]
			idx.append_array([i, i2, base + j, i2, base + j + 1, base + j])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norm
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var malla := ArrayMesh.new()
	malla.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return malla


func _refrescar_zona(x0: int, z0: int, x1: int, z1: int, parcial: bool, agua_tocada: bool) -> void:
	var c0x := maxi(0, (x0 - 1) / TAM_CHUNK)
	var c1x := mini(ceili(float(ancho) / TAM_CHUNK) - 1, (x1 + 1) / TAM_CHUNK)
	var c0z := maxi(0, (z0 - 1) / TAM_CHUNK)
	var c1z := mini(ceili(float(alto) / TAM_CHUNK) - 1, (z1 + 1) / TAM_CHUNK)
	for cz in range(c0z, c1z + 1):
		for cx in range(c0x, c1x + 1):
			_construir_chunk(cx, cz, parcial)
	if agua_tocada:
		_actualizar_textura_agua()


# ----------------------------------------------------------------------------------------------
# Agua y ríos
# ----------------------------------------------------------------------------------------------

func _actualizar_textura_agua() -> void:
	var img := Image.create_from_data(ancho + 1, alto + 1, false, Image.FORMAT_RF, alturas.to_byte_array())
	if _tex_alturas == null:
		_tex_alturas = ImageTexture.create_from_image(img)
	else:
		_tex_alturas.update(img)
	_mat_agua.set_shader_parameter("alturas", _tex_alturas)


func _actualizar_agua() -> void:
	_actualizar_textura_agua()
	if _agua == null:
		_agua = MeshInstance3D.new()
		_agua.name = "Agua"
		_agua.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_agua.material_override = _mat_agua
		add_child(_agua)
	var margen := 160.0
	var plano := PlaneMesh.new()
	plano.size = Vector2(ancho + margen * 2.0, alto + margen * 2.0)
	_agua.mesh = plano
	_agua.position = Vector3(ancho * 0.5, nivel_agua, alto * 0.5)
	_mat_agua.set_shader_parameter("nivel", nivel_agua)
	_mat_agua.set_shader_parameter("tam", Vector2(ancho, alto))
	_mat_terreno.set_shader_parameter("agua", nivel_agua)


func poner_nivel_agua(n: float) -> void:
	nivel_agua = n
	_actualizar_agua()
	cambiado.emit()


## rios: [{"puntos":[[x,z],...], "alturas":[y,...], "anchos":[w,...]}]
func poner_rios(lista: Array) -> void:
	rios = lista.duplicate(true)
	_construir_rios()


func _construir_rios() -> void:
	for h in _rios_nodo.get_children():
		_rios_nodo.remove_child(h)
		h.queue_free()
	for r in rios:
		var pts := PackedVector3Array()
		var anchos := PackedFloat32Array()
		var ps: Array = r.get("puntos", [])
		var hs: Array = r.get("alturas", [])
		var ws: Array = r.get("anchos", [])
		for i in ps.size():
			pts.append(Vector3(float(ps[i][0]), float(hs[i]) - 0.12, float(ps[i][1])))
			var wi := float(ws[i]) if i < ws.size() else 2.0
			anchos.append(wi * minf(1.0, 0.3 + 0.7 * float(i) / 6.0))
		var malla := CAMINOS.malla_cinta(pts, anchos, Callable(self, "altura_en"), 0.1, 1.0, 6.0)
		if malla == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = malla
		mi.material_override = _mat_rio
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rios_nodo.add_child(mi)


# ----------------------------------------------------------------------------------------------
# Pinceles
# ----------------------------------------------------------------------------------------------

## Llamar al empezar a pulsar (fija la altura de referencia del pincel "aplanar").
func iniciar_trazo(centro: Vector3) -> void:
	_ref_aplanar = altura_en(centro.x, centro.z)


## Al soltar: reconstruye los LOD lejanos que se saltaron durante el trazo.
func fin_trazo() -> void:
	_ref_aplanar = NAN
	for clave in _pendientes:
		_construir_chunk(clave.x, clave.y, false)
	_pendientes.clear()
	cambiado.emit()


## modo: "subir", "bajar", "alisar", "aplanar", "pintar". fuerza: unidades por segundo (alturas) o 0..1 por segundo (pintura).
## capa: 0 hierba, 1 tierra, 2 roca, 3 nieve, -1 borrar pintura (vuelve al automático). dt: tiempo del fotograma.
func pincel(modo: String, centro: Vector3, radio: float, fuerza: float, capa: int = 0, dt: float = 1.0) -> void:
	if alturas.is_empty() or radio <= 0.0:
		return
	var x0 := maxi(0, floori(centro.x - radio))
	var x1 := mini(ancho, ceili(centro.x + radio))
	var z0 := maxi(0, floori(centro.z - radio))
	var z1 := mini(alto, ceili(centro.z + radio))
	if x1 < x0 or z1 < z0:
		return
	if is_nan(_ref_aplanar):
		_ref_aplanar = altura_en(centro.x, centro.z)
	var copia := PackedFloat32Array()
	if modo == "alisar":
		var ww := x1 - x0 + 1
		copia.resize(ww * (z1 - z0 + 1))
		for z in range(z0, z1 + 1):
			for x in range(x0, x1 + 1):
				var s := 0.0
				for dz in range(-1, 2):
					for dx in range(-1, 2):
						s += _h(x + dx, z + dz)
				copia[(z - z0) * ww + (x - x0)] = s / 9.0
	var ww2 := x1 - x0 + 1
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			var d := Vector2(x - centro.x, z - centro.z).length() / radio
			if d >= 1.0:
				continue
			var t := 1.0 - d
			var f := t * t * (3.0 - 2.0 * t)
			var k := _i(x, z)
			match modo:
				"subir":
					alturas[k] += fuerza * f * dt
				"bajar":
					alturas[k] -= fuerza * f * dt
				"alisar":
					alturas[k] = lerpf(alturas[k], copia[(z - z0) * ww2 + (x - x0)], clampf(f * fuerza * dt * 0.6, 0.0, 1.0))
				"aplanar":
					alturas[k] = lerpf(alturas[k], _ref_aplanar, clampf(f * fuerza * dt * 0.5, 0.0, 1.0))
				"pintar":
					_pintar_vertice(k, capa, clampf(f * fuerza * dt, 0.0, 1.0))
	var hubo_altura := modo != "pintar"
	_refrescar_zona(x0, z0, x1, z1, true, hubo_altura)
	cambiado.emit()


func _pintar_vertice(k: int, capa: int, q: float) -> void:
	var ci := 4 * k
	var c := Vector4(capas[ci], capas[ci + 1], capas[ci + 2], capas[ci + 3]) / 255.0
	var s := c.x + c.y + c.z + c.w
	if capa < 0:
		s = maxf(0.0, s - q)
		var cn := c / maxf(c.x + c.y + c.z + c.w, 0.0001)
		c = cn * s
	else:
		var n := Vector4(0, 0, 0, 0)
		if s > 0.001:
			n = c / s
		else:
			n[capa] = 1.0
		var objetivo := Vector4(0, 0, 0, 0)
		objetivo[capa] = 1.0
		n = n.lerp(objetivo, q)
		s = minf(1.0, s + q)
		c = n * s
	for j in 4:
		capas[ci + j] = clampi(roundi(c[j] * 255.0), 0, 255)
