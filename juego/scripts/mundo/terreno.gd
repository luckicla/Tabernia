extends Node3D
## Terreno exterior: malla de alturas en chunks con streaming alrededor de la cámara, 4 niveles de LOD con
## uniones sin grietas, malla construida en hilos de fondo, shader de 4 capas (hierba, tierra, roca, nieve),
## un único plano de agua que sigue a la cámara, ríos y pinceles. 1 casilla = 1 unidad = 1,5 m; el origen del
## nodo es la esquina (0,0) del terreno.
##
## Serializa a {"activo","res","ancho","alto","alturas_z","alt_min","alt_esc","capas_z","agua","nieve","rios"}.
## Formato de alturas (fmt 2): u16 con escala (alt_min + q * alt_esc), codificado en diferencias entre casillas
## consecutivas, planos de bytes bajos y altos, comprimido con zstd y en base64. cargar() también lee el formato
## viejo ("alturas": float32 en base64, "capas": u8 RGBA en base64).
## Capas por vértice: RGBA = peso pintado (hierba, tierra, roca, nieve) por su cobertura; todo a 0 = automático
## (pendiente y altura). Si "capas" está vacío no hay nada pintado. Sin autoload Recursos usa colores lisos.
##
## Streaming: solo existen los chunks a menos de radio_vista casillas de la cámara (Ajustes.calidad: baja 400 m,
## media 800 m, alta 1500 m). Cada chunk tiene una sola malla con el LOD que toca por distancia (pasos 1, 2, 4, 8),
## con las aristas ajustadas al vecino más grosero (sin grietas) y un faldón pequeño de seguridad.

signal cambiado
signal chunk_cargado(clave: Vector2i)
signal chunk_descargado(clave: Vector2i)
## Zona de casillas cuyas alturas han cambiado (pincel), para que la vegetación y otros se ajusten.
signal zona_cambiada(rect: Rect2i)
## Se emite cuando no queda nada pendiente de construir alrededor de la cámara.
signal carga_completa

const CAMINOS := preload("res://scripts/mundo/caminos.gd")

const TAM_CHUNK := 32
const LOD_PASOS := [1, 2, 4, 8]
## Distancias (casillas) a las que se pasa de LOD 0 a 1, de 1 a 2 y de 2 a 3.
const LOD_DIST := [60.0, 140.0, 300.0]
const M_POR_CASILLA := 1.5
## Radio de vista en metros por calidad (0 baja, 1 media, 2 alta).
const RADIO_METROS := [240.0, 800.0, 1500.0]
## Perfil mínimo (Intel N95, 30 FPS): LOD más cercano y distancias de LOD más cortas en calidad baja; colisión en radio corto.
const LOD_DIST_CAL := [[24.0, 55.0, 110.0], [60.0, 140.0, 300.0], [60.0, 140.0, 300.0]]
const LOD_MIN_CAL := [1, 0, 0]
const RADIO_COL_CAL := [40.0, 72.0, 96.0]
const NIEBLA_INI := 0.58
const NIEBLA_FIN := 0.93
## Mundos con menos chunks que esto se construyen de golpe al cargar.
const CHUNKS_SINCRONOS := 150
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
uniform vec3 c_nieve : source_color = vec3(0.80, 0.84, 0.91);
uniform float escala = 0.2;
uniform float agua = 0.0;
uniform float nieve_h = 100000.0;
uniform float roca_ini = 0.28;
uniform float roca_fin = 0.68;
uniform vec3 niebla_color : source_color = vec3(0.72, 0.8, 0.9);
uniform float niebla_ini = 100000.0;
uniform float niebla_fin = 200000.0;
varying vec3 pm;
varying vec3 nm;
varying float dcam;
void vertex() {
	pm = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	dcam = length(pm - INV_VIEW_MATRIX[3].xyz);
}
void fragment() {
	vec3 n = normalize(nm);
	float pend = 1.0 - n.y;
	float r = smoothstep(roca_ini, roca_fin, pend);
	float ruido = sin(pm.x * 0.37) * sin(pm.z * 0.31) + 0.5 * sin(pm.x * 0.83 + pm.z * 0.71);
	float s = smoothstep(nieve_h - 3.0, nieve_h + 3.0, pm.y + ruido * 1.6) * (1.0 - smoothstep(0.14, 0.34, pend));
	s *= clamp(0.55 + 0.6 * (0.5 + 0.5 * ruido), 0.0, 1.0);
	float orilla = 1.0 - smoothstep(agua + 0.1, agua + 1.6, pm.y);
	float parche = 0.5 + 0.5 * sin(pm.x * 0.13 + sin(pm.z * 0.21) * 2.0) * sin(pm.z * 0.17 + sin(pm.x * 0.19) * 2.0);
	float t = clamp(orilla + parche * parche * 0.28 * smoothstep(0.06, 0.2, pend) , 0.0, 1.0);
	vec4 a = vec4((1.0 - t) * (1.0 - r) * (1.0 - s), t * (1.0 - r) * (1.0 - s), r * (1.0 - s * 0.45), s);
	a /= max(a.x + a.y + a.z + a.w, 0.0001);
	// sin array de color (chunk sin pintar) COLOR vale blanco: suma 4, imposible en pintura real (suma <= 1)
	float ps = COLOR.r + COLOR.g + COLOR.b + COLOR.a;
	vec4 w = a;
	if (ps > 0.002 && ps < 1.5) {
		w = mix(a, COLOR / ps, clamp(ps, 0.0, 1.0));
	}
	// la nieve (pintada o automática) solo se queda en cimas y repisas: en las pendientes y bajo la línea de nieve asoma la roca
	float cima = (nieve_h < 50000.0) ? smoothstep(nieve_h - 14.0, nieve_h + 2.0, pm.y + ruido * 2.0) : 1.0;
	float ladera = smoothstep(0.16, 0.42, pend);
	float pierde = w.w * clamp(max(ladera, 1.0 - cima), 0.0, 1.0);
	w.w -= pierde;
	w.z += pierde;
	vec2 uv = pm.xz * escala;
	vec3 ch = (texture(t_hierba, uv).rgb * 0.6 + texture(t_hierba, uv * 0.31 + vec2(0.37, 0.11)).rgb * 0.4) * c_hierba;
	vec3 ct = (texture(t_tierra, uv).rgb * 0.6 + texture(t_tierra, uv * 0.29 + vec2(0.53, 0.21)).rgb * 0.4) * c_tierra;
	vec3 bw = pow(abs(n), vec3(4.0));
	bw /= bw.x + bw.y + bw.z;
	vec3 cr = (texture(t_roca, pm.zy * escala).rgb * bw.x + texture(t_roca, uv).rgb * bw.y + texture(t_roca, pm.xy * escala).rgb * bw.z) * c_roca;
	vec3 cn = texture(t_nieve, uv).rgb * c_nieve * (0.86 + 0.14 * clamp(n.y, 0.0, 1.0)) * (0.92 + 0.08 * ruido);
	vec3 col = ch * w.x + ct * w.y + cr * w.z + cn * w.w;
	float variacion = 0.9 + 0.2 * (0.5 + 0.5 * sin(pm.x * 0.05 + sin(pm.z * 0.07) * 1.7) * sin(pm.z * 0.045));
	float nf = smoothstep(niebla_ini, niebla_fin, dcam);
	ALBEDO = col * variacion * (1.0 - nf);
	EMISSION = niebla_color * nf;
	ROUGHNESS = 0.96;
}
"""

const SHADER_AGUA := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_lambert;
uniform sampler2D alturas : filter_linear, repeat_disable;
uniform vec2 tam = vec2(64.0, 64.0);
uniform vec2 tex_n = vec2(65.0, 65.0);
uniform float paso_tex = 1.0;
uniform float nivel = 0.0;
uniform vec3 somero : source_color = vec3(0.30, 0.66, 0.64);
uniform vec3 hondo : source_color = vec3(0.03, 0.17, 0.31);
uniform vec3 niebla_color : source_color = vec3(0.72, 0.8, 0.9);
uniform float niebla_ini = 100000.0;
uniform float niebla_fin = 200000.0;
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
	vec2 uv = (pm.xz / paso_tex + 0.5) / tex_n;
	float h = texture(alturas, uv).r;
	float prof = nivel - h;
	if (prof < -0.05) {
		discard;
	}
	float dist = length(pm - INV_VIEW_MATRIX[3].xyz);
	float lejos = clamp(dist / 90.0, 0.0, 1.0);
	vec2 g = olas(pm.xz, TIME) * (1.0 - lejos);
	float espesor = clamp(prof / 7.0, 0.0, 1.0);
	vec3 col = mix(somero, hondo, sqrt(espesor));
	float borde = prof + 0.12 * (g.x + g.y);
	float espuma = (1.0 - smoothstep(0.0, 0.38, borde)) * (0.5 + 0.5 * sin(pm.x * 3.0 + pm.z * 2.2 - TIME * 1.6)) * (0.6 + 0.4 * sin(pm.x * 1.3 - pm.z * 1.9 + TIME * 0.7)) * (1.0 - lejos);
	vec3 nrm = normalize(vec3(-g.x * 0.07, 1.0, -g.y * 0.07));
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	col = mix(col, vec3(0.72, 0.84, 0.92), fres * 0.55);
	col = mix(col, vec3(0.93, 0.96, 0.97), clamp(espuma, 0.0, 1.0) * 0.8);
	float nf = smoothstep(niebla_ini, niebla_fin, dist);
	ALBEDO = col * (1.0 - nf);
	EMISSION = niebla_color * nf;
	ROUGHNESS = 0.07;
	SPECULAR = 0.75 * (1.0 - nf);
	float alfa = clamp(mix(0.30, 0.93, smoothstep(0.0, 2.8, prof)) * smoothstep(-0.05, 0.22, prof) + espuma * 0.5, 0.0, 1.0);
	ALPHA = mix(alfa, 1.0, nf);
}
"""

const SHADER_RIO := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert;
uniform vec3 somero : source_color = vec3(0.27, 0.5, 0.52);
uniform vec3 hondo : source_color = vec3(0.05, 0.22, 0.32);
uniform vec3 niebla_color : source_color = vec3(0.72, 0.8, 0.9);
uniform float niebla_ini = 100000.0;
uniform float niebla_fin = 200000.0;
varying float dcam;
void vertex() {
	float d = length((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - INV_VIEW_MATRIX[3].xyz);
	dcam = d;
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
	ALPHA = smoothstep(0.0, 0.6, COLOR.a) * 0.88 * (1.0 - smoothstep(niebla_ini, niebla_fin, dcam));
}
"""


## Un chunk del terreno: su malla (una sola, con el LOD actual) y su estado de construcción.
class Ch:
	var clave := Vector2i.ZERO
	var mi: MeshInstance3D = null
	var lod: int = -1                   ## LOD de la malla construida (-1 = aún sin malla)
	var lod_des: int = 0                ## LOD que toca por distancia
	var bordes := PackedInt32Array([1, 1, 1, 1])       ## pasos de las 4 aristas en la malla construida (-x, +x, -z, +z)
	var bordes_des := PackedInt32Array([1, 1, 1, 1])
	var version: int = 0                ## sube con cada edición: invalida los trabajos en vuelo


var ancho: int = 0
var alto: int = 0
var alturas := PackedFloat32Array()   ## (ancho+1)*(alto+1)
var capas := PackedByteArray()        ## 4 bytes por vértice (hierba, tierra, roca, nieve); vacío = nada pintado
var nivel_agua: float = -0.5
var nieve_altura: float = 100000.0
var rios: Array = []
## Para fijar a mano qué material usa cada capa: {"hierba":"id",...}. Vacío = se busca por nombre en Recursos.
var materiales_capas: Dictionary = {}
var calidad: int = 1 : set = set_calidad   ## 0 baja, 1 media, 2 alta (sombras)
## Radio de carga en casillas. Se calcula de la calidad; se puede fijar a mano con poner_radio_vista().
var radio_vista: float = 533.0
## Máximo de mallas de chunk que se aplican por fotograma (la construcción en sí va en hilos).
var max_chunks_frame: int = 4
## Hilos de fondo a la vez (0 = automático: núcleos - 1, entre 1 y 4).
var max_hilos: int = 0
## Si no es null, el terreno carga alrededor de este nodo en vez de la cámara activa.
var objetivo: Node3D = null
var niebla_color := Color(0.72, 0.8, 0.9)
## Para pruebas y estadísticas.
var total_construidos: int = 0
var ms_aplicar_max: float = 0.0
## Coste en el hilo principal de _process (ms): peor y medio, para medir tirones.
var ms_process_max: float = 0.0
var ms_revisar_max: float = 0.0
var _ms_acum: float = 0.0
var _n_proc: int = 0

var _mat_terreno: ShaderMaterial
var _mat_agua: ShaderMaterial
var _mat_rio: ShaderMaterial
var _chunks: Dictionary = {}          # Vector2i -> Ch
var _chunks_nodo: Node3D
var _agua: MeshInstance3D
var _rios_nodo: Node3D
var _tex_alturas: ImageTexture
var _tex_dim := Vector2i.ZERO
var _agua_sucia: bool = false
var _t_agua: float = 0.0
var _ref_aplanar: float = NAN
var _calidad_fijada: bool = false
var _radio_fijado: bool = false
var _pool: Array = []                 # MeshInstance3D libres
var _topologias: Dictionary = {}      # cx*4096+cz -> PackedInt32Array
var _pend: Dictionary = {}            # Vector2i -> true (chunks por (re)construir)
var _en_vuelo: Dictionary = {}        # Vector2i -> job
var _listos: Array = []
var _mutex := Mutex.new()
var _cam := Vector3.ZERO              # posición de carga en coordenadas locales
var _cam_rev := Vector3(1e9, 0, 1e9)
var _t_rev: float = 99.0
var _revisar_pedido: bool = true
var _tenia_pendiente: bool = true
var _cola_rios: Array = []
var _nchx: int = 0
var _nchz: int = 0
var _ortho_factor: float = 1.0
var _job_id: int = 0
var _version_ctr: int = 1
var _dt: float = 0.016
var _slice_keys: Array = []
var _slice_i: int = 0
var _fase: int = 0
var _slice_cam := Vector3.ZERO
var _celda_rev := Vector2i(-99999, -99999)
## Colisión: un StaticBody3D con HeightMapShape3D por chunk (32x32 casillas) solo alrededor del objetivo/cámara.
var colision_activa: bool = true
var radio_colision: float = 72.0
var _col_nodo: Node3D
var _col: Dictionary = {}             # Vector2i -> StaticBody3D
var _col_t: float = 99.0
var _col_centro := Vector3(1e9, 0, 1e9)
var _col_pedido: bool = true


func _ready() -> void:
	_asegurar_nodos()
	if not _calidad_fijada:
		var aj := get_node_or_null("/root/Ajustes")
		if aj != null:
			calidad = {"baja": 0, "media": 1, "alta": 2}.get(str(aj.get("calidad")), 1)
			_calidad_fijada = false


func _exit_tree() -> void:
	_esperar_hilos()


# ----------------------------------------------------------------------------------------------
# Datos
# ----------------------------------------------------------------------------------------------

func crear_plano(w: int, h: int, altura: float = 0.0, agua: float = -0.5) -> void:
	ancho = maxi(w, 1)
	alto = maxi(h, 1)
	alturas.resize((ancho + 1) * (alto + 1))
	alturas.fill(altura)
	capas = PackedByteArray()
	nivel_agua = agua
	nieve_altura = 100000.0
	rios = []
	_reconstruir_todo()


## Compatibilidad con Mundo: construir(datos_terreno, ancho, alto).
func construir(d: Dictionary, _w: int = 0, _h: int = 0) -> void:
	cargar(d)


func cargar(d: Dictionary) -> void:
	ancho = maxi(int(d.get("ancho", 0)), 1)
	alto = maxi(int(d.get("alto", 0)), 1)
	var n := (ancho + 1) * (alto + 1)
	var nueva := PackedFloat32Array()   # se arma aparte y se asigna de una vez (los hilos leen `alturas` mientras tanto)
	if d.has("alturas_z"):
		nueva = descomprimir_alturas(d, n)
	else:
		var s := str(d.get("alturas", ""))
		if s != "":
			nueva = Marshalls.base64_to_raw(s).to_float32_array()
	if nueva.size() != n:
		nueva.resize(n)
		nueva.fill(0.0)
	alturas = nueva
	capas = PackedByteArray()
	if d.has("capas_z"):
		var bruto := Marshalls.base64_to_raw(str(d["capas_z"]))
		capas = bruto.decompress(int(d.get("capas_n", 4 * n)), FileAccess.COMPRESSION_ZSTD)
	else:
		var s2 := str(d.get("capas", ""))
		if s2 != "":
			capas = Marshalls.base64_to_raw(s2)
	if capas.size() != 4 * n:
		capas = PackedByteArray()
	nivel_agua = float(d.get("agua", -0.5))
	if d.has("materiales_capas") and d["materiales_capas"] is Dictionary:
		materiales_capas = (d["materiales_capas"] as Dictionary).duplicate()   # textura elegida para cada capa (Pintor de mundos)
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
	var d := {
		"activo": true, "res": 1, "fmt": 2, "ancho": ancho, "alto": alto,
		"agua": nivel_agua, "nieve": nieve_altura, "rios": rios.duplicate(true),
	}
	d.merge(comprimir_alturas(alturas))
	var hay_pintura := false
	for b in capas:
		if b != 0:
			hay_pintura = true
			break
	if not materiales_capas.is_empty():
		d["materiales_capas"] = materiales_capas.duplicate()
	if hay_pintura:
		d["capas_z"] = Marshalls.raw_to_base64(capas.compress(FileAccess.COMPRESSION_ZSTD))
		d["capas_n"] = capas.size()
	else:
		d["capas"] = ""
	return d


## u16 con escala + diferencias + planos de bytes + zstd. Devuelve {"alturas_z","alt_min","alt_esc","alt_n"}.
static func comprimir_alturas(alturas: PackedFloat32Array) -> Dictionary:
	var n := alturas.size()
	var mn := 1e30
	var mx := -1e30
	for v in alturas:
		mn = minf(mn, v)
		mx = maxf(mx, v)
	if n == 0:
		mn = 0.0
		mx = 0.0
	var esc := (mx - mn) / 65535.0
	if esc <= 0.0:
		esc = 1.0
	var inv := 1.0 / esc
	var bytes := PackedByteArray()
	bytes.resize(2 * n)
	var prev := 0
	for k in n:
		var q := int((alturas[k] - mn) * inv + 0.5)
		var dif := (q - prev) & 0xFFFF
		prev = q
		bytes[k] = dif & 255
		bytes[n + k] = dif >> 8
	return {
		"alturas_z": Marshalls.raw_to_base64(bytes.compress(FileAccess.COMPRESSION_ZSTD)),
		"alt_min": mn, "alt_esc": esc, "alt_n": 2 * n,
	}


static func descomprimir_alturas(d: Dictionary, n: int) -> PackedFloat32Array:
	var r := PackedFloat32Array()
	var bruto := Marshalls.base64_to_raw(str(d["alturas_z"]))
	var bytes := bruto.decompress(int(d.get("alt_n", 2 * n)), FileAccess.COMPRESSION_ZSTD)
	if bytes.size() != 2 * n:
		return r
	var mn := float(d.get("alt_min", 0.0))
	var esc := float(d.get("alt_esc", 1.0))
	r.resize(n)
	var q := 0
	for k in n:
		q = (q + (bytes[k] | (bytes[n + k] << 8))) & 0xFFFF
		r[k] = mn + q * esc
	return r


func _i(ix: int, iz: int) -> int:
	return iz * (ancho + 1) + ix


func _h(ix: int, iz: int) -> float:
	var a: PackedFloat32Array = alturas
	var k := _i(clampi(ix, 0, ancho), clampi(iz, 0, alto))
	return a[k] if k >= 0 and k < a.size() else 0.0


## Altura del terreno en coordenadas de mundo (interpolación bilineal).
func altura_en(x: float, z: float) -> float:
	# Los hilos de vegetación y de chunks llaman a esto mientras el principal puede reasignar `alturas` (cargar, crear_plano):
	# se toma una copia local del array (comparte búfer, sin copiar datos) y todas las comprobaciones y lecturas van sobre ella.
	# Antes se leía el miembro varias veces y un cambio entre medias daba "Bad address index" (error intermitente en 2048).
	var a: PackedFloat32Array = alturas
	var an: int = ancho
	var al: int = alto
	if a.is_empty() or is_nan(x) or is_nan(z) or an < 1 or al < 1:
		return 0.0
	x = clampf(x, 0.0, float(an))
	z = clampf(z, 0.0, float(al))
	var ix := mini(int(x), an - 1)
	var iz := mini(int(z), al - 1)
	var fx := x - ix
	var fz := z - iz
	var w := an + 1
	var k := iz * w + ix
	if k < 0 or k + w + 1 >= a.size():
		return 0.0
	return lerpf(lerpf(a[k], a[k + 1], fx), lerpf(a[k + w], a[k + w + 1], fx), fz)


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
	_aplicar_niebla_materiales()


## Vuelve a buscar las texturas en Recursos (por si el paquete se carga más tarde).
func refrescar_materiales() -> void:
	_preparar_materiales()


func set_calidad(c: int) -> void:
	calidad = clampi(c, 0, 2)
	_calidad_fijada = true
	radio_colision = RADIO_COL_CAL[calidad]
	if not _radio_fijado:
		radio_vista = RADIO_METROS[calidad] / M_POR_CASILLA
	_aplicar_niebla_materiales()
	for k in _chunks:
		var ch: Ch = _chunks[k]
		if ch.mi != null:
			ch.mi.cast_shadow = _sombra_para(ch.lod)
	_revisar_pedido = true


## Fija el radio de carga (casillas) a mano; 0 vuelve al de la calidad.
func poner_radio_vista(r: float) -> void:
	_radio_fijado = r > 0.0
	radio_vista = r if r > 0.0 else RADIO_METROS[calidad] / M_POR_CASILLA
	_aplicar_niebla_materiales()
	_revisar_pedido = true


## Rango de la niebla de distancia en casillas (inicio, fin), coordinado con el radio de carga.
func niebla_rango() -> Vector2:
	# Desde el aire la niebla se retrasa: la distancia a la cámara es grande pero se ve el mapa entero.
	return Vector2(radio_vista * NIEBLA_INI * (1.0 + 3.0 * _niebla_alt), radio_vista * NIEBLA_FIN * (1.0 + 2.0 * _niebla_alt))


var _niebla_alt: float = 0.0     ## 0 a ras de suelo, 1 con la cámara muy alta
var _env_niebla: Environment = null


func _ajustar_niebla_altura(h: float) -> void:
	var f := clampf((h - 25.0) / maxf(radio_vista * 0.5, 60.0), 0.0, 1.0)
	if absf(f - _niebla_alt) < 0.02:
		return
	_niebla_alt = f
	if _env_niebla != null and _env_niebla.fog_enabled:
		var r := niebla_rango()
		_env_niebla.fog_depth_begin = r.x
		_env_niebla.fog_depth_end = r.y * 1.04
	_aplicar_niebla_materiales()


## Ajusta una Environment para que su niebla de profundidad tape el límite de carga y copia su color.
func aplicar_niebla(env: Environment) -> void:
	if env == null:
		return
	var r := niebla_rango()
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = r.x
	env.fog_depth_end = r.y * 1.04
	env.fog_depth_curve = 1.0
	env.fog_sky_affect = 0.0
	_env_niebla = env
	niebla_color = env.fog_light_color
	_aplicar_niebla_materiales()


func poner_color_niebla(c: Color) -> void:
	niebla_color = c
	_aplicar_niebla_materiales()


func _aplicar_niebla_materiales() -> void:
	if _mat_terreno == null:
		return
	var r := niebla_rango()
	for m in [_mat_terreno, _mat_agua, _mat_rio]:
		m.set_shader_parameter("niebla_color", niebla_color)
		m.set_shader_parameter("niebla_ini", r.x)
		m.set_shader_parameter("niebla_fin", r.y)


func _sombra_para(lod: int) -> int:
	return GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (calidad >= 2 and lod <= 1) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ----------------------------------------------------------------------------------------------
# Streaming y LOD
# ----------------------------------------------------------------------------------------------

func _asegurar_nodos() -> void:
	if _chunks_nodo == null:
		_chunks_nodo = Node3D.new()
		_chunks_nodo.name = "Chunks"
		add_child(_chunks_nodo)
		_rios_nodo = Node3D.new()
		_rios_nodo.name = "Rios"
		add_child(_rios_nodo)
		_col_nodo = Node3D.new()
		_col_nodo.name = "Colision"
		add_child(_col_nodo)


func _reconstruir_todo() -> void:
	_asegurar_nodos()
	_esperar_hilos()
	_preparar_materiales()
	for k in _chunks:
		_descargar_ficha(_chunks[k])
	_chunks.clear()
	_pend.clear()
	_en_vuelo.clear()
	_listos.clear()
	_topologias.clear()
	_col_vaciar()
	_nchx = ceili(float(ancho) / TAM_CHUNK)
	_nchz = ceili(float(alto) / TAM_CHUNK)
	_actualizar_agua()
	_construir_rios()
	if is_inside_tree():
		_cam = _pos_carga()
		_revisar(_cam)
		if _pend.size() <= CHUNKS_SINCRONOS:
			_construir_pendientes_ahora()
	else:
		_revisar_pedido = true
	cambiado.emit()


## Construye de golpe todo lo pendiente (pruebas, mundos pequeños). No usa hilos.
func _construir_pendientes_ahora() -> void:
	var claves := _pend.keys()
	for clave in claves:
		var ch: Ch = _chunks.get(clave)
		if ch != null:
			_construir_ahora(ch)
	_pend.clear()


## Carga todo lo que toca alrededor de "centro" (o de la cámara) y espera a que esté construido.
## Bloquea: pensado para pruebas y capturas.
func cargar_ahora(centro: Variant = null) -> void:
	if centro is Vector3:
		_cam = to_local(centro as Vector3)
	else:
		_cam = _pos_carga()
	_revisar(_cam)
	_esperar_hilos()
	_recoger_listos(true)
	_construir_pendientes_ahora()
	_revisar(_cam)
	_construir_pendientes_ahora()
	if colision_activa:
		_actualizar_colision(_cam, 100000)


func listo() -> bool:
	return _pend.is_empty() and _en_vuelo.is_empty() and _listos.is_empty()


func stats() -> Dictionary:
	return {"cargados": _chunks.size(), "pendientes": _pend.size(), "en_vuelo": _en_vuelo.size(),
		"pool": _pool.size(), "construidos": total_construidos, "radio": radio_vista}


func _pos_carga() -> Vector3:
	_ortho_factor = 1.0
	if objetivo != null and is_instance_valid(objetivo):
		return to_local(objetivo.global_position)
	var vp := get_viewport()
	if vp != null:
		var c := vp.get_camera_3d()
		if c != null:
			if c.projection == Camera3D.PROJECTION_ORTHOGONAL:
				_ortho_factor = clampf(c.size / 40.0, 1.0, 3.0)
			return to_local(c.global_position)
	return Vector3(ancho * 0.5, 0.0, alto * 0.5)


func _dist_chunk(cx: int, cz: int, p: Vector3) -> float:
	var x0 := float(cx * TAM_CHUNK)
	var z0 := float(cz * TAM_CHUNK)
	var x1 := minf(x0 + TAM_CHUNK, float(ancho))
	var z1 := minf(z0 + TAM_CHUNK, float(alto))
	var dx := maxf(maxf(x0 - p.x, p.x - x1), 0.0)
	var dz := maxf(maxf(z0 - p.z, p.z - z1), 0.0)
	return sqrt(dx * dx + dz * dz)


func _dist_lod(cx: int, cz: int, p: Vector3) -> float:
	var d := _dist_chunk(cx, cz, p)
	var hc := altura_en(cx * TAM_CHUNK + TAM_CHUNK * 0.5, cz * TAM_CHUNK + TAM_CHUNK * 0.5)
	var dy := maxf(p.y - hc, 0.0) * 0.5
	return sqrt(d * d + dy * dy) / _ortho_factor


## LOD por distancia con histéresis (actual = LOD que ya tenía).
func _lod_para(d: float, actual: int) -> int:
	var ld: Array = LOD_DIST_CAL[calidad]
	var l: int = LOD_MIN_CAL[calidad]
	for i in ld.size():
		var lim: float = ld[i]
		if actual > i:
			lim *= 0.92   # ya estaba más lejos: para acercarse hay que pasar un poco más adentro
		elif actual >= 0 and actual <= i:
			lim *= 1.08
		if d >= lim:
			l = maxi(l, i + 1)
	return l


func _paso_vecino(clave: Vector2i, p: int) -> int:
	var v: Ch = _chunks.get(clave)
	if v == null:
		return p
	return maxi(p, LOD_PASOS[v.lod_des])


## Revisión completa de una vez (carga inicial, pruebas): crea los chunks, decide su LOD y los pendientes.
func _revisar(cam: Vector3) -> void:
	_cam_rev = cam
	_t_rev = 0.0
	_revisar_pedido = false
	_crear_ventana(cam, true)
	_slice_keys = _chunks.keys()
	_slice_i = 0
	_fase = 0
	_slice_cam = cam
	_slice(cam, 1 << 60)
	_slice_i = 0
	_fase = 1
	_slice(cam, 1 << 60)
	_fase = 0
	_slice_keys = []
	_slice_i = 0


## Crea los chunks que entran en el radio. Con "completo" falso solo mira la franja exterior (la cámara se ha
## movido poco desde la última vez).
func _crear_ventana(cam: Vector3, completo: bool) -> void:
	if _nchx <= 0 or _nchz <= 0:
		return
	var r := radio_vista
	var cx0 := maxi(0, floori((cam.x - r) / TAM_CHUNK))
	var cx1 := mini(_nchx - 1, floori((cam.x + r) / TAM_CHUNK))
	var cz0 := maxi(0, floori((cam.z - r) / TAM_CHUNK))
	var cz1 := mini(_nchz - 1, floori((cam.z + r) / TAM_CHUNK))
	var interior := maxf(r - 3.0 * TAM_CHUNK, 0.0)
	var i2 := interior * interior
	var nuevos: Array = []
	for cz in range(cz0, cz1 + 1):
		for cx in range(cx0, cx1 + 1):
			if not completo:
				var vx := cx * TAM_CHUNK + 16.0 - cam.x
				var vz := cz * TAM_CHUNK + 16.0 - cam.z
				if vx * vx + vz * vz < i2:
					continue
			var clave := Vector2i(cx, cz)
			if _chunks.has(clave):
				continue
			var d := _dist_chunk(cx, cz, cam)
			if d <= r:
				var nuevo := Ch.new()
				nuevo.clave = clave
				nuevo.version = _version_ctr
				_version_ctr += 1
				nuevo.lod_des = _lod_para(_dist_lod(cx, cz, cam), -1)
				_chunks[clave] = nuevo
				nuevos.append([d, clave])
	# los pendientes se encolan del más cercano al más lejano
	nuevos.sort_custom(func(u, v) -> bool: return u[0] < v[0])
	for n in nuevos:
		_pend[n[1]] = true


## Evalúa chunks de la lista en trozos (LOD, descarga, vecinos) gastando como mucho "limite_us" microsegundos.
## Fase 0: distancia, descarga y LOD de cada uno. Fase 1: pasos de las aristas (ya con todos los LOD al día) y pendientes.
func _slice(cam: Vector3, limite_us: int) -> void:
	var t0 := Time.get_ticks_usec()
	var r := radio_vista
	var n := 0
	while _slice_i < _slice_keys.size():
		var clave: Vector2i = _slice_keys[_slice_i]
		_slice_i += 1
		var ch: Ch = _chunks.get(clave)
		if ch == null:
			continue
		if _fase == 0:
			var d := _dist_chunk(clave.x, clave.y, cam)
			if d > r + TAM_CHUNK:
				_chunks.erase(clave)
				_pend.erase(clave)
				_descargar_ficha(ch)
				chunk_descargado.emit(clave)
			elif d > (LOD_DIST_CAL[calidad] as Array)[2] * 1.4:
				ch.lod_des = 3   # lejos del todo: sin calcular la altura ni la histéresis
			else:
				ch.lod_des = _lod_para(_dist_lod(clave.x, clave.y, cam), ch.lod)
		else:
			var p: int = LOD_PASOS[ch.lod_des]
			var b := PackedInt32Array([
				_paso_vecino(Vector2i(clave.x - 1, clave.y), p), _paso_vecino(Vector2i(clave.x + 1, clave.y), p),
				_paso_vecino(Vector2i(clave.x, clave.y - 1), p), _paso_vecino(Vector2i(clave.x, clave.y + 1), p)])
			ch.bordes_des = b
			if ch.lod != ch.lod_des or ch.bordes != b:
				_pend[clave] = true
			else:
				_pend.erase(clave)
		n += 1
		if (n & 15) == 0 and Time.get_ticks_usec() - t0 > limite_us:
			return


## Un paso por fotograma de la revisión repartida: así 3000 chunks no cuestan 15 ms de golpe.
func _revisar_paso(cam: Vector3) -> void:
	var celda := Vector2i(floori(cam.x / TAM_CHUNK), floori(cam.z / TAM_CHUNK))
	if _revisar_pedido or celda != _celda_rev:
		var completo := _revisar_pedido or (cam - _cam_rev).length() > 3.0 * TAM_CHUNK
		_crear_ventana(cam, completo)
		_celda_rev = celda
		_cam_rev = cam
		_revisar_pedido = false
	if _slice_i >= _slice_keys.size():
		if _fase == 0 and not _slice_keys.is_empty():
			_fase = 1
		else:
			_fase = 0
			_slice_keys = _chunks.keys()
			_slice_cam = cam
		_slice_i = 0
	_slice(cam, 2000)


func _descargar_ficha(ch: Ch) -> void:
	ch.version += 1
	if ch.mi != null:
		ch.mi.visible = false
		_pool.append(ch.mi)
		ch.mi = null


func _tomar_ficha() -> MeshInstance3D:
	var mi: MeshInstance3D
	if not _pool.is_empty():
		mi = _pool.pop_back()
	else:
		mi = MeshInstance3D.new()
		mi.mesh = ArrayMesh.new()
		mi.material_override = _mat_terreno
		_chunks_nodo.add_child(mi)
	mi.visible = true
	return mi


func _hilos_max() -> int:
	return max_hilos if max_hilos > 0 else clampi(OS.get_processor_count() - 1, 1, 4)


func _process(dt: float) -> void:
	if _chunks_nodo == null or alturas.is_empty():
		return
	var t_ini := Time.get_ticks_usec()
	_process_interno(dt)
	var ms := (Time.get_ticks_usec() - t_ini) / 1000.0
	ms_process_max = maxf(ms_process_max, ms)
	_ms_acum += ms
	_n_proc += 1


func ms_process_medio() -> float:
	return _ms_acum / maxf(_n_proc, 1)


func reiniciar_medidas() -> void:
	ms_process_max = 0.0
	ms_revisar_max = 0.0
	ms_aplicar_max = 0.0
	_ms_acum = 0.0
	_n_proc = 0


func _process_interno(dt: float) -> void:
	var cam := _pos_carga()
	_cam = cam
	_ajustar_niebla_altura(cam.y)
	_dt = dt
	_t_rev += dt
	var t_r := Time.get_ticks_usec()
	_revisar_paso(cam)
	ms_revisar_max = maxf(ms_revisar_max, (Time.get_ticks_usec() - t_r) / 1000.0)
	_despachar()
	_recoger_listos(false)
	var pendiente := not (_pend.is_empty() and _en_vuelo.is_empty() and _listos.is_empty())
	if _tenia_pendiente and not pendiente:
		carga_completa.emit()
	_tenia_pendiente = pendiente
	_mover_agua(cam)
	_t_agua += dt
	if _agua_sucia and _t_agua > 0.25:
		_agua_sucia = false
		_t_agua = 0.0
		_actualizar_textura_agua()
	_procesar_rios()
	_col_t += dt
	if colision_activa and (_col_pedido or _col_t > 0.25):
		_col_t = 0.0
		_actualizar_colision(cam, 3)


func _crear_job(ch: Ch) -> Dictionary:
	var x0 := ch.clave.x * TAM_CHUNK
	var z0 := ch.clave.y * TAM_CHUNK
	var nx := mini(TAM_CHUNK, ancho - x0)
	var nz := mini(TAM_CHUNK, alto - z0)
	var paso: int = LOD_PASOS[ch.lod_des]
	var cxn := _cortes(nx, paso).size()
	var czn := _cortes(nz, paso).size()
	return {
		"clave": ch.clave, "version": ch.version, "lod": ch.lod_des, "bordes": ch.bordes_des,
		"x0": x0, "z0": z0, "nx": nx, "nz": nz, "paso": paso, "idx": _topologia(cxn, czn), "arr": null,
	}


func _despachar() -> void:
	# se encolan más trabajos que hilos para que nunca falte uno listo al llegar el siguiente fotograma
	var maxh := maxi(_hilos_max() * 2, 4)
	while _en_vuelo.size() < maxh and not _pend.is_empty():
		var mejor := Vector2i.ZERO
		var md := 1e30
		var hay := false
		var vistos := 0
		for clave in _pend:
			vistos += 1
			if vistos > 40:
				break
			if _en_vuelo.has(clave):
				continue
			var vx: float = clave.x * TAM_CHUNK + TAM_CHUNK * 0.5 - _cam.x
			var vz: float = clave.y * TAM_CHUNK + TAM_CHUNK * 0.5 - _cam.z
			var d: float = vx * vx + vz * vz
			if d < md:
				md = d
				mejor = clave
				hay = true
		if not hay:
			break
		_pend.erase(mejor)
		var ch: Ch = _chunks[mejor]
		var job := _crear_job(ch)
		_job_id += 1
		job["id"] = _job_id
		_en_vuelo[mejor] = job
		job["tarea"] = WorkerThreadPool.add_task(_trabajo.bind(job), false, "terreno_chunk")


func _trabajo(job: Dictionary) -> void:
	var arr := _datos_malla(job["x0"], job["z0"], job["nx"], job["nz"], job["paso"], job["bordes"], job["idx"])
	job["arr"] = arr
	_mutex.lock()
	_listos.append(job)
	_mutex.unlock()


## Aplica los resultados de los hilos respetando el presupuesto por fotograma. todo = sin límite.
func _recoger_listos(todo: bool) -> void:
	var t0 := Time.get_ticks_usec()
	var aplicados := 0
	# con fotogramas lentos (GPU floja) se aplican más por fotograma para no quedarse atrás
	var factor := clampi(int(_dt / 0.033) + 1, 1, 6)
	var tope := max_chunks_frame * factor
	while true:
		_mutex.lock()
		var job: Variant = null
		if not _listos.is_empty():
			job = _listos.pop_front()
		_mutex.unlock()
		if job == null:
			break
		if job.has("tarea"):
			WorkerThreadPool.wait_for_task_completion(job["tarea"])
		var clave: Vector2i = job["clave"]
		var ch: Ch = _chunks.get(clave)
		var ej: Variant = _en_vuelo.get(clave)
		if ej != null and int(ej["id"]) == int(job["id"]):
			_en_vuelo.erase(clave)
		if ch != null:
			if ch.version == job["version"]:
				_aplicar(ch, job)
				aplicados += 1
			else:
				_pend[clave] = true
		if not todo and (aplicados >= tope or Time.get_ticks_usec() - t0 > 4000 * factor):
			break
	if aplicados > 0:
		ms_aplicar_max = maxf(ms_aplicar_max, (Time.get_ticks_usec() - t0) / 1000.0)


func _esperar_hilos() -> void:
	for clave in _en_vuelo:
		var job: Dictionary = _en_vuelo[clave]
		if job.has("tarea"):
			WorkerThreadPool.wait_for_task_completion(job["tarea"])
	_en_vuelo.clear()
	_mutex.lock()
	_listos.clear()
	_mutex.unlock()


func _aplicar(ch: Ch, job: Dictionary) -> void:
	var primero := ch.mi == null
	if primero:
		ch.mi = _tomar_ficha()
	var m := ch.mi.mesh as ArrayMesh
	m.clear_surfaces()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, job["arr"])
	ch.lod = job["lod"]
	ch.bordes = job["bordes"]
	ch.mi.cast_shadow = _sombra_para(ch.lod)
	total_construidos += 1
	if primero:
		chunk_cargado.emit(ch.clave)


func _construir_ahora(ch: Ch) -> void:
	var job := _crear_job(ch)
	job["arr"] = _datos_malla(job["x0"], job["z0"], job["nx"], job["nz"], job["paso"], job["bordes"], job["idx"])
	_pend.erase(ch.clave)
	_aplicar(ch, job)


func _cortes(n: int, paso: int) -> PackedInt32Array:
	var r := PackedInt32Array()
	var v := 0
	while v < n:
		r.append(v)
		v += paso
	r.append(n)
	return r


## Índices de una rejilla de cx por cz vértices más 4 faldones (solo depende del tamaño: se comparte).
func _topologia(cx: int, cz: int) -> PackedInt32Array:
	var clave := cx * 4096 + cz
	if _topologias.has(clave):
		return _topologias[clave]
	var idx := PackedInt32Array()
	for b in cz - 1:
		for a in cx - 1:
			var i00 := b * cx + a
			var i10 := i00 + 1
			var i01 := i00 + cx
			var i11 := i01 + 1
			idx.append_array([i00, i10, i01, i10, i11, i01])
	# faldones: bloques de vértices tras la rejilla: borde z mínimo (cx), z máximo (cx), x mínimo (cz), x máximo (cz)
	var base := cx * cz
	var listas := [[], [], [], []]
	for a in cx:
		listas[0].append(a)
		listas[1].append((cz - 1) * cx + a)
	for b in cz:
		listas[2].append(b * cx)
		listas[3].append(b * cx + cx - 1)
	for lista in listas:
		for j in lista.size() - 1:
			var i: int = lista[j]
			var i2: int = lista[j + 1]
			idx.append_array([i, i2, base + j, i2, base + j + 1, base + j])
		base += lista.size()
	_topologias[clave] = idx
	return idx


## Altura sobre una arista ajustada a la rejilla del vecino más grosero (paso "e"), para que no haya grietas.
## t0 es la coordenada mínima de la arista, pos la de este vértice (relativa al chunk) y n la longitud de la arista.
func _h_arista(fijo: int, t0: int, pos: int, n: int, e: int, en_x: bool) -> float:
	var a := (pos / e) * e
	var b := mini(a + e, n)
	if a >= n:
		a = n
		b = n
	var ha: float
	var hb: float
	if en_x:
		ha = _h(t0 + a, fijo)
		hb = _h(t0 + b, fijo)
	else:
		ha = _h(fijo, t0 + a)
		hb = _h(fijo, t0 + b)
	if b == a:
		return ha
	return lerpf(ha, hb, float(pos - a) / float(b - a))


func _datos_malla(x0: int, z0: int, nx: int, nz: int, paso: int, bordes: PackedInt32Array, idx: PackedInt32Array) -> Array:
	var xs := _cortes(nx, paso)
	var zs := _cortes(nz, paso)
	var cx := xs.size()
	var cz := zs.size()
	var n := cx * cz
	var total := n + 2 * (cx + cz)
	var verts := PackedVector3Array()
	var norm := PackedVector3Array()
	verts.resize(total)
	norm.resize(total)
	var hay_col := not capas.is_empty()
	var cols := PackedColorArray()
	if hay_col:
		cols.resize(total)
	var w1 := ancho + 1
	var ew: int = bordes[0]
	var ee: int = bordes[1]
	var en: int = bordes[2]
	var es: int = bordes[3]
	for b in cz:
		var z := z0 + zs[b]
		for a in cx:
			var x := x0 + xs[a]
			var k := b * cx + a
			var y := alturas[z * w1 + x]
			var s := paso
			# aristas pegadas a un vecino más grosero: se siguen sus segmentos y se normaliza con su paso
			if a == 0 and ew > paso:
				y = _h_arista(x, z0, zs[b], nz, ew, false)
				s = maxi(s, ew)
			elif a == cx - 1 and ee > paso:
				y = _h_arista(x, z0, zs[b], nz, ee, false)
				s = maxi(s, ee)
			if b == 0 and en > paso:
				y = _h_arista(z, x0, xs[a], nx, en, true)
				s = maxi(s, en)
			elif b == cz - 1 and es > paso:
				y = _h_arista(z, x0, xs[a], nx, es, true)
				s = maxi(s, es)
			verts[k] = Vector3(x, y, z)
			var xl := maxi(x - s, 0)
			var xr := mini(x + s, ancho)
			var zu := maxi(z - s, 0)
			var zd := mini(z + s, alto)
			var dxs := float(maxi(xr - xl, 1))
			var dzs := float(maxi(zd - zu, 1))
			norm[k] = Vector3((alturas[z * w1 + xl] - alturas[z * w1 + xr]) / dxs, 1.0,
				(alturas[zu * w1 + x] - alturas[zd * w1 + x]) / dzs).normalized()
			if hay_col:
				var ci := 4 * (z * w1 + x)
				cols[k] = Color(capas[ci] / 255.0, capas[ci + 1] / 255.0, capas[ci + 2] / 255.0, capas[ci + 3] / 255.0)
	# faldones: copia de cada arista bajada un poco (cubre cualquier resto de grieta, p. ej. con un vecino aún sin cargar)
	var falda := 0.5 + 0.5 * paso
	var base := n
	var listas := [[], [], [], []]
	for a in cx:
		listas[0].append(a)
		listas[1].append((cz - 1) * cx + a)
	for b in cz:
		listas[2].append(b * cx)
		listas[3].append(b * cx + cx - 1)
	for lista in listas:
		for j in lista.size():
			var o: int = lista[j]
			verts[base + j] = verts[o] - Vector3(0, falda, 0)
			norm[base + j] = norm[o]
			if hay_col:
				cols[base + j] = cols[o]
		base += lista.size()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norm
	if hay_col:
		arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	return arr


## Reconstruye ya (en el hilo principal) los chunks que tocan la zona editada, con su LOD actual.
## Refresca la malla de una zona (pública: el creador la llama tras pintar o esculpir).
func refrescar_zona(x0: int, z0: int, x1: int, z1: int, parcial: bool = true, agua: bool = false) -> void:
	_refrescar_zona(x0, z0, x1, z1, parcial, agua)


func _refrescar_zona(x0: int, z0: int, x1: int, z1: int, _parcial: bool, agua_tocada: bool) -> void:
	_col_invalidar(x0, z0, x1, z1)
	var c0x := maxi(0, (x0 - 1) / TAM_CHUNK)
	var c1x := mini(_nchx - 1, (x1 + 1) / TAM_CHUNK)
	var c0z := maxi(0, (z0 - 1) / TAM_CHUNK)
	var c1z := mini(_nchz - 1, (z1 + 1) / TAM_CHUNK)
	for cz in range(c0z, c1z + 1):
		for cx in range(c0x, c1x + 1):
			var ch: Ch = _chunks.get(Vector2i(cx, cz))
			if ch == null:
				continue
			ch.version += 1   # invalida lo que haya en vuelo
			if ch.lod < 0:
				continue
			ch.lod_des = ch.lod
			ch.bordes_des = ch.bordes
			_construir_ahora(ch)
	if agua_tocada:
		_agua_sucia = true
		zona_cambiada.emit(Rect2i(x0, z0, x1 - x0 + 1, z1 - z0 + 1))


# ----------------------------------------------------------------------------------------------
# Colisión del suelo (HeightMapShape3D por chunk, en streaming junto al objetivo)
# ----------------------------------------------------------------------------------------------

func _col_vaciar() -> void:
	for k in _col:
		var b: StaticBody3D = _col[k]
		if is_instance_valid(b):
			b.queue_free()
	_col.clear()
	_col_pedido = true
	_col_centro = Vector3(1e9, 0, 1e9)


## Fuerza a rehacer la colisión de los chunks que tocan esa zona (pincel).
func _col_invalidar(x0: int, z0: int, x1: int, z1: int) -> void:
	if _col.is_empty():
		return
	for cz in range(maxi(0, (z0 - 1) / TAM_CHUNK), mini(_nchz - 1, (z1 + 1) / TAM_CHUNK) + 1):
		for cx in range(maxi(0, (x0 - 1) / TAM_CHUNK), mini(_nchx - 1, (x1 + 1) / TAM_CHUNK) + 1):
			var k := Vector2i(cx, cz)
			if _col.has(k):
				var b: StaticBody3D = _col[k]
				if is_instance_valid(b):
					b.queue_free()
				_col.erase(k)
	_col_pedido = true


func _crear_col_chunk(cx: int, cz: int) -> void:
	var x0 := cx * TAM_CHUNK
	var z0 := cz * TAM_CHUNK
	var nx := mini(TAM_CHUNK, ancho - x0)
	var nz := mini(TAM_CHUNK, alto - z0)
	if nx < 1 or nz < 1:
		return
	var datos := PackedFloat32Array()
	datos.resize((nx + 1) * (nz + 1))
	var o := 0
	for z in nz + 1:
		var fila := (z0 + z) * (ancho + 1) + x0
		for x in nx + 1:
			datos[o] = alturas[fila + x]
			o += 1
	var forma := HeightMapShape3D.new()
	forma.map_width = nx + 1
	forma.map_depth = nz + 1
	forma.map_data = datos
	var cs := CollisionShape3D.new()
	cs.shape = forma
	var b := StaticBody3D.new()
	b.name = "Col_%d_%d" % [cx, cz]
	b.position = Vector3(x0 + nx * 0.5, 0.0, z0 + nz * 0.5)
	b.add_child(cs)
	_col_nodo.add_child(b)
	_col[Vector2i(cx, cz)] = b


## Crea los chunks de colisión a menos de radio_colision casillas de "pos" (coordenadas locales) y quita los lejanos.
## "maximo" limita cuántos se crean en esta llamada (reparto por fotogramas).
func _actualizar_colision(pos: Vector3, maximo: int) -> void:
	if _col_nodo == null or alturas.is_empty() or _nchx <= 0:
		return
	_col_pedido = false
	_col_centro = pos
	var r := radio_colision
	var pendientes: Array = []
	for cz in range(maxi(0, floori((pos.z - r) / TAM_CHUNK)), mini(_nchz - 1, floori((pos.z + r) / TAM_CHUNK)) + 1):
		for cx in range(maxi(0, floori((pos.x - r) / TAM_CHUNK)), mini(_nchx - 1, floori((pos.x + r) / TAM_CHUNK)) + 1):
			if _dist_chunk(cx, cz, pos) <= r and not _col.has(Vector2i(cx, cz)):
				pendientes.append([_dist_chunk(cx, cz, pos), cx, cz])
	pendientes.sort()
	var hechos := 0
	for p in pendientes:
		if hechos >= maximo:
			_col_pedido = true
			break
		_crear_col_chunk(int(p[1]), int(p[2]))
		hechos += 1
	var quitar: Array = []
	for k in _col:
		if _dist_chunk(k.x, k.y, pos) > r * 1.5 + TAM_CHUNK:
			quitar.append(k)
	for k in quitar:
		var b: StaticBody3D = _col[k]
		if is_instance_valid(b):
			b.queue_free()
		_col.erase(k)


func colision_stats() -> Dictionary:
	return {"chunks": _col.size(), "radio": radio_colision}


# ----------------------------------------------------------------------------------------------
# Agua y ríos
# ----------------------------------------------------------------------------------------------

## Textura de alturas para el agua: a resolución completa hasta 1025 y reducida por salto en mundos mayores.
func _actualizar_textura_agua() -> void:
	var paso := maxi(1, ceili(float(maxi(ancho, alto)) / 1024.0))
	var tw := ancho / paso + 1
	var th := alto / paso + 1
	var img: Image
	if paso == 1:
		img = Image.create_from_data(tw, th, false, Image.FORMAT_RF, alturas.to_byte_array())
	else:
		var sub := PackedFloat32Array()
		sub.resize(tw * th)
		var w1 := ancho + 1
		for j in th:
			var fila := j * paso * w1
			for i in tw:
				sub[j * tw + i] = alturas[fila + i * paso]
		img = Image.create_from_data(tw, th, false, Image.FORMAT_RF, sub.to_byte_array())
	if _tex_alturas == null or _tex_dim != Vector2i(tw, th):
		_tex_alturas = ImageTexture.create_from_image(img)
		_tex_dim = Vector2i(tw, th)
	else:
		_tex_alturas.update(img)
	_mat_agua.set_shader_parameter("alturas", _tex_alturas)
	_mat_agua.set_shader_parameter("tex_n", Vector2(tw, th))
	_mat_agua.set_shader_parameter("paso_tex", float(paso))


func _actualizar_agua() -> void:
	_actualizar_textura_agua()
	if _agua == null:
		_agua = MeshInstance3D.new()
		_agua.name = "Agua"
		_agua.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_agua.material_override = _mat_agua
		_agua.extra_cull_margin = 16384.0
		add_child(_agua)
	_mat_agua.set_shader_parameter("nivel", nivel_agua)
	_mat_agua.set_shader_parameter("tam", Vector2(ancho, alto))
	_mat_terreno.set_shader_parameter("agua", nivel_agua)
	_mover_agua(_pos_carga() if is_inside_tree() else Vector3(ancho * 0.5, 0, alto * 0.5), true)


## Un solo plano grande que sigue a la cámara (se desplaza a saltos de 16 casillas; las olas van en coordenadas de mundo).
func _mover_agua(cam: Vector3, forzar: bool = false) -> void:
	if _agua == null:
		return
	var lado := (radio_vista * 1.15 + 40.0) * 2.0
	var plano: PlaneMesh = _agua.mesh as PlaneMesh
	if plano == null or forzar or absf(plano.size.x - lado) > 1.0:
		plano = PlaneMesh.new()
		plano.size = Vector2(lado, lado)
		_agua.mesh = plano
	_agua.position = Vector3(snappedf(cam.x, 16.0), nivel_agua, snappedf(cam.z, 16.0))


func poner_nivel_agua(n: float) -> void:
	nivel_agua = n
	_actualizar_agua()
	cambiado.emit()


## rios: [{"puntos":[[x,z],...], "alturas":[y,...], "anchos":[w,...]}]
func poner_rios(lista: Array) -> void:
	rios = lista.duplicate(true)
	_construir_rios()


const RIO_TRAMO := 24

## Los ríos se parten en tramos de 24 puntos (cada uno con su visibility_range) y se construyen
## poco a poco, unos pocos por fotograma, para no congelar el juego con mundos enormes.
func _construir_rios() -> void:
	_cola_rios.clear()
	for h in _rios_nodo.get_children():
		_rios_nodo.remove_child(h)
		h.queue_free()
	for r in rios:
		var ps: Array = r.get("puntos", [])
		var hs: Array = r.get("alturas", [])
		var ws: Array = r.get("anchos", [])
		var i0 := 0
		while i0 < ps.size() - 1:
			var i1 := mini(i0 + RIO_TRAMO, ps.size() - 1)
			_cola_rios.append({"ps": ps, "hs": hs, "ws": ws, "i0": i0, "i1": i1})
			i0 = i1
	if not is_inside_tree():
		_procesar_rios(true)


func _procesar_rios(todo: bool = false) -> void:
	var t0 := Time.get_ticks_usec()
	while not _cola_rios.is_empty():
		var q: Dictionary = _cola_rios.pop_front()
		var ps: Array = q["ps"]
		var hs: Array = q["hs"]
		var ws: Array = q["ws"]
		var pts := PackedVector3Array()
		var anchos := PackedFloat32Array()
		for i in range(int(q["i0"]), int(q["i1"]) + 1):
			pts.append(Vector3(float(ps[i][0]), float(hs[i]) - 0.12, float(ps[i][1])))
			var wi := float(ws[i]) if i < ws.size() else 2.0
			anchos.append(wi * minf(1.0, 0.3 + 0.7 * float(i) / 6.0))
		var malla := CAMINOS.malla_cinta(pts, anchos, Callable(self, "altura_en"), 0.1, 1.0, 6.0)
		if malla != null:
			var mi := MeshInstance3D.new()
			mi.mesh = malla
			mi.material_override = _mat_rio
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = radio_vista * NIEBLA_FIN if (ancho > 400 or alto > 400) else 0.0
			_rios_nodo.add_child(mi)
		if not todo and Time.get_ticks_usec() - t0 > 2500:
			break


# ----------------------------------------------------------------------------------------------
# Pinceles
# ----------------------------------------------------------------------------------------------

## Llamar al empezar a pulsar (fija la altura de referencia del pincel "aplanar").
func iniciar_trazo(centro: Vector3) -> void:
	_ref_aplanar = altura_en(centro.x, centro.z)


## Al soltar el pincel.
func fin_trazo() -> void:
	_ref_aplanar = NAN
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
	if modo == "pintar" and capas.is_empty():
		capas.resize(4 * alturas.size())
		capas.fill(0)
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
