extends Node3D
## Cielo, sol, niebla, tonemap, glow y partículas ambientales del mundo. Lo usa mundo.gd cuando gestiona_ambiente.
## Claves de datos["mundo"]["ambiente"]:
##   hora (0-24), interior (bool), niebla (0-1),
##   cielo: id de un cielo HDRI de Recursos ("dia_claro", "nublado"...) o "" = automático (HDRI de día si hay, si no cielo procedural),
##   clima: "despejado" | "lluvia" | "nieve" | "niebla",
##   particulas: false apaga polvo, luciérnagas, lluvia y nieve (por defecto true).
## Claves nuevas de 0.4.0 (todas opcionales; sin ellas el cielo sale de la hora como siempre):
##   preajuste: id de PREAJUSTES (solo informativo; los valores ya van escritos en el diccionario),
##   color_cielo, color_horizonte, color_sol, color_ambiente, color_niebla: "#rrggbb",
##   nubes (0-1 cobertura), estrellas (0-1, solo se ven de noche), sol_energia y ambiente_energia (multiplicadores, 1 = normal),
##   nieve_suelo (0-1): capa de nieve sobre suelos, muros y terreno (caras que miran arriba),
##   relampagos (bool): destellos y trueno lejano, ceniza (bool): ceniza y brasas.
## Con cualquiera de ellas el cielo es el procedural con shader (nubes y estrellas), no un HDRI automático.
## Calidad (Ajustes.calidad): baja = sin glow ni ajustes, pocas partículas; media y alta = glow suave; alta = sombras del sol.

const CLIMAS := ["despejado", "lluvia", "nieve", "niebla", "arena"]
## Climas que ofrece la ventana "Cielo y clima": [id, nombre]. Los que no son climas del motor (nubes, tormenta, ventisca, ceniza) son combinaciones de claves.
const CLIMAS_UI := [["despejado", "Despejado"], ["nubes", "Nubes"], ["lluvia", "Lluvia"], ["tormenta", "Tormenta"], ["nieve", "Nieve"],
	["ventisca", "Ventisca"], ["niebla", "Niebla"], ["ceniza", "Ceniza"], ["arena", "Arena"]]
## Tipos de espacio: [id, nombre, grupo]. Los de grupo "plano" son cielos propios (astral, abismo, feérico).
const ESPACIOS := [["exterior", "Exterior", "base"], ["interior", "Interior", "base"], ["cueva", "Cueva", "base"], ["subterraneo", "Subterráneo", "base"],
	["astral", "Plano astral", "plano"], ["abismo", "Abismo", "plano"], ["feerico", "Plano feérico", "plano"]]
## Dirección del sol dentro de cada HDRI (acimut atan2(x, z) y elevación), medida en la propia imagen.
const SOL_HDRI := {"dia_claro": [36.0, 42.7], "nublado": [29.5, 23.0]}
const SIGNO_ROTACION := 1.0
const CLAVES_NUEVAS := ["preajuste", "color_cielo", "color_horizonte", "color_sol", "color_ambiente", "color_niebla", "nubes", "estrellas",
	"sol_energia", "ambiente_energia", "nieve_suelo", "relampagos", "ceniza"]

## Preajustes de cielo. Cada uno trae todas las claves nuevas más hora, clima y niebla: aplicarlo = copiarlo en el ambiente.
const PREAJUSTES := {
	"despejado": {"nombre": "Despejado", "valores": {"hora": 11.0, "clima": "despejado", "niebla": 0.0, "nubes": 0.3, "estrellas": 0.0,
		"color_cielo": "#1448b4", "color_horizonte": "#a4c3e6", "color_sol": "#fff2da", "color_ambiente": "#9db3d8", "color_niebla": "#b8cce6",
		"sol_energia": 1.0, "ambiente_energia": 1.0, "nieve_suelo": 0.0, "relampagos": false, "ceniza": false}},
	"atardecer": {"nombre": "Atardecer", "valores": {"hora": 18.3, "clima": "despejado", "niebla": 0.05, "nubes": 0.5, "estrellas": 0.0,
		"color_cielo": "#3a3f8a", "color_horizonte": "#ff8c4a", "color_sol": "#ff9a55", "color_ambiente": "#b0828c", "color_niebla": "#d89a78",
		"sol_energia": 1.1, "ambiente_energia": 0.85, "nieve_suelo": 0.0, "relampagos": false, "ceniza": false}},
	"noche_estrellada": {"nombre": "Noche estrellada", "valores": {"hora": 23.0, "clima": "despejado", "niebla": 0.0, "nubes": 0.1, "estrellas": 1.0,
		"color_cielo": "#050b24", "color_horizonte": "#1a2650", "color_sol": "#8ea2ff", "color_ambiente": "#26325c", "color_niebla": "#141c38",
		"sol_energia": 1.6, "ambiente_energia": 0.9, "nieve_suelo": 0.0, "relampagos": false, "ceniza": false}},
	"tormenta": {"nombre": "Tormenta", "valores": {"hora": 15.0, "clima": "lluvia", "niebla": 0.1, "nubes": 1.0, "estrellas": 0.0,
		"color_cielo": "#232a36", "color_horizonte": "#5d6674", "color_sol": "#cfd8e6", "color_ambiente": "#6c7584", "color_niebla": "#555e6b",
		"sol_energia": 0.5, "ambiente_energia": 0.8, "nieve_suelo": 0.0, "relampagos": true, "ceniza": false}},
	"nevado": {"nombre": "Nevado", "valores": {"hora": 13.0, "clima": "nieve", "niebla": 0.12, "nubes": 0.8, "estrellas": 0.0,
		"color_cielo": "#7d93ad", "color_horizonte": "#d5e0ea", "color_sol": "#eef4ff", "color_ambiente": "#b7c6d9", "color_niebla": "#cfdbe8",
		"sol_energia": 0.75, "ambiente_energia": 1.1, "nieve_suelo": 1.0, "relampagos": false, "ceniza": false}},
	"niebla_espesa": {"nombre": "Niebla espesa", "valores": {"hora": 9.0, "clima": "despejado", "niebla": 0.75, "nubes": 0.6, "estrellas": 0.0,
		"color_cielo": "#8d98a4", "color_horizonte": "#b9c0c6", "color_sol": "#f2efe6", "color_ambiente": "#aab2b8", "color_niebla": "#b4bcc2",
		"sol_energia": 0.5, "ambiente_energia": 1.0, "nieve_suelo": 0.0, "relampagos": false, "ceniza": false}},
	"infernal": {"nombre": "Infernal", "valores": {"hora": 17.0, "clima": "despejado", "niebla": 0.25, "nubes": 0.9, "estrellas": 0.0,
		"color_cielo": "#160403", "color_horizonte": "#c92c0c", "color_sol": "#ff6a28", "color_ambiente": "#7a2a1c", "color_niebla": "#4a120c",
		"sol_energia": 0.9, "ambiente_energia": 0.9, "nieve_suelo": 0.0, "relampagos": false, "ceniza": true}},
	"oscuridad": {"nombre": "Oscuridad total", "valores": {"hora": 0.0, "clima": "despejado", "niebla": 0.0, "nubes": 0.0, "estrellas": 0.0,
		"color_cielo": "#000000", "color_horizonte": "#000000", "color_sol": "#000000", "color_ambiente": "#000000", "color_niebla": "#000000",
		"sol_energia": 0.0, "ambiente_energia": 0.0, "nieve_suelo": 0.0, "relampagos": false, "ceniza": false}},
}
const ORDEN_PREAJUSTES := ["despejado", "atardecer", "noche_estrellada", "tormenta", "nevado", "niebla_espesa", "infernal", "oscuridad"]

const SHADER_CIELO := """
shader_type sky;
uniform vec3 cima : source_color = vec3(0.16, 0.36, 0.78);
uniform vec3 horizonte : source_color = vec3(0.66, 0.78, 0.92);
uniform vec3 tierra : source_color = vec3(0.2, 0.22, 0.14);
uniform vec3 tierra_baja : source_color = vec3(0.1, 0.1, 0.07);
uniform vec3 disco_color : source_color = vec3(1.0, 0.95, 0.85);
uniform float disco_tam = 0.035;
uniform float halo = 0.3;
uniform vec3 nube_clara : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 nube_oscura : source_color = vec3(0.55, 0.6, 0.7);
uniform float nubes = 0.0;
uniform float estrellas = 0.0;
uniform float destello = 0.0;
uniform int octavas = 4;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}
float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		if (i >= octavas) { break; }
		v += a * ruido(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 col;
	if (d.y >= 0.0) {
		col = mix(horizonte, cima, pow(clamp(d.y, 0.0, 1.0), 0.45));
	} else {
		col = mix(tierra, tierra_baja, pow(clamp(-d.y, 0.0, 1.0), 0.4));
	}
	vec3 sd = LIGHT0_DIRECTION;
	float cs = max(dot(d, sd), 0.0);
	col += disco_color * halo * pow(cs, 7.0) * (1.0 - clamp(abs(d.y) * 1.6, 0.0, 1.0));
	col += disco_color * halo * 0.5 * pow(cs, 40.0);
	if (!AT_CUBEMAP_PASS) {
		if (estrellas > 0.0 && d.y > 0.0) {
			vec3 p = d * 85.0;
			vec3 ip = floor(p);
			vec3 fp = fract(p);
			float h = hash3(ip);
			vec3 c = vec3(hash3(ip + 3.1), hash3(ip + 7.7), hash3(ip + 11.3)) * 0.6 + 0.2;
			float e = step(1.0 - 0.045 * estrellas, h) * smoothstep(0.2, 0.0, length(fp - c));
			e *= 0.65 + 0.35 * sin(TIME * 2.0 + h * 80.0);
			col += vec3(0.85, 0.9, 1.0) * e * 1.6 * smoothstep(0.0, 0.18, d.y);
		}
		float disco = smoothstep(disco_tam, disco_tam * 0.82, acos(clamp(dot(d, sd), -1.0, 1.0)));
		col = mix(col, disco_color * 3.0, disco * step(-0.02, d.y));
		if (nubes > 0.0 && d.y > 0.0) {
			vec2 uv = d.xz / (d.y + 0.14) * 0.85 + vec2(TIME * 0.006, TIME * 0.0025);
			float n = fbm(uv);
			float t = mix(0.78, 0.3, nubes);
			float c = smoothstep(t, t + 0.2, n) * smoothstep(0.0, 0.16, d.y);
			vec3 nc = mix(nube_clara, nube_oscura, smoothstep(t, t + 0.4, n));
			nc += disco_color * 0.25 * pow(cs, 6.0);
			col = mix(col, nc, clamp(c * (0.55 + 0.45 * nubes), 0.0, 1.0));
		}
		col += vec3(0.6, 0.66, 0.95) * destello;
	}
	COLOR = col;
}
"""

var sol: DirectionalLight3D = null
var entorno: Environment = null
## Terreno del mundo (lo pone mundo.gd): su niebla de distancia se coordina con el cielo.
var terreno: Object = null
var calidad: String = "media"
var editando: bool = false
var calidad_forzada: String = ""   ## "" = la de Ajustes

var _sky_proc: Sky = null
var _mat_cielo: ShaderMaterial = null
var _mat_nieve: ShaderMaterial = null
var _nieve: float = 0.0
var _nieve_t: float = 0.0
var _tormenta: bool = false
var _rel_prox: float = 4.0
var _rel_t: float = -1.0           # tiempo desde el último relámpago (-1 = ninguno en curso)
var _trueno_en: float = -1.0
var _base_amb: float = 0.0
var _base_sol: float = 0.0
var _base_sol_col: Color = Color.WHITE
var _luces: Dictionary = {}
var _activos: Dictionary = {}
var _pos_ultima: Vector3 = Vector3.ZERO
var _dens_base: float = 0.0       # densidad de la niebla a ras de suelo; desde el aire se reduce para no tapar el mapa
var _niebla_fisica: bool = false   # el ambiente pide niebla de distancia (se apaga con la cámara ortográfica)
var _alguna: bool = false


func configurar(p_sol: DirectionalLight3D, p_entorno: Environment) -> void:
	sol = p_sol
	entorno = p_entorno
	set_process(false)


func _calidad_ajustes() -> String:
	if calidad_forzada != "":
		return calidad_forzada
	var st := Engine.get_main_loop() as SceneTree
	var aj: Node = st.root.get_node_or_null("Ajustes") if st != null else null
	if aj != null and "calidad" in aj:
		return str(aj.get("calidad"))
	return calidad


func _rec() -> Node:
	var st := Engine.get_main_loop() as SceneTree
	return st.root.get_node_or_null("Recursos") if st != null else null


func _muestra(puntos: Array, t: float) -> Color:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(puntos.map(func(e: Array) -> float: return e[0] / 24.0))
	g.colors = PackedColorArray(puntos.map(func(e: Array) -> Color: return e[1]))
	return g.sample(clampf(t / 24.0, 0.0, 1.0))


## Color del cielo alto según la hora.
func _color_cielo(t: float) -> Color:
	return _muestra([[0.0, Color(0.01, 0.015, 0.045)], [5.0, Color(0.02, 0.03, 0.08)], [6.4, Color(0.24, 0.3, 0.55)],
		[8.0, Color(0.2, 0.42, 0.82)], [12.0, Color(0.16, 0.36, 0.78)], [16.5, Color(0.2, 0.4, 0.78)],
		[18.3, Color(0.27, 0.3, 0.55)], [20.0, Color(0.05, 0.06, 0.15)], [24.0, Color(0.01, 0.015, 0.045)]], t)


## Color del horizonte según la hora (más cálido al amanecer y al atardecer).
func _color_horizonte(t: float) -> Color:
	return _muestra([[0.0, Color(0.04, 0.05, 0.11)], [5.0, Color(0.07, 0.08, 0.16)], [6.3, Color(0.98, 0.58, 0.36)],
		[8.0, Color(0.7, 0.8, 0.92)], [12.0, Color(0.66, 0.78, 0.92)], [16.5, Color(0.78, 0.78, 0.82)],
		[18.3, Color(1.0, 0.56, 0.3)], [20.0, Color(0.2, 0.14, 0.2)], [24.0, Color(0.04, 0.05, 0.11)]], t)


static func preajuste(id: String) -> Dictionary:
	return ((PREAJUSTES.get(id, {}) as Dictionary).get("valores", {}) as Dictionary).duplicate(true)


static func lista_preajustes() -> Array:
	var r: Array = []
	for id: String in ORDEN_PREAJUSTES:
		r.append([id, str((PREAJUSTES[id] as Dictionary)["nombre"])])
	return r


## Valores que pone cada clima de CLIMAS_UI en el ambiente.
static func valores_clima(id: String) -> Dictionary:
	match id:
		"nubes": return {"clima": "despejado", "nubes": 0.9, "relampagos": false, "ceniza": false}
		"lluvia": return {"clima": "lluvia", "relampagos": false, "ceniza": false}
		"tormenta": return {"clima": "lluvia", "relampagos": true, "nubes": 1.0, "ceniza": false}
		"nieve": return {"clima": "nieve", "relampagos": false, "ceniza": false}
		"ventisca": return {"clima": "nieve", "niebla": 0.45, "nubes": 0.9, "nieve_suelo": 1.0, "relampagos": false, "ceniza": false}
		"niebla": return {"clima": "niebla", "relampagos": false, "ceniza": false}
		"ceniza": return {"clima": "despejado", "ceniza": true, "niebla": 0.2, "nubes": 0.8, "relampagos": false}
		"arena": return {"clima": "arena", "niebla": 0.2, "relampagos": false, "ceniza": false}
	return {"clima": "despejado", "relampagos": false, "ceniza": false}


## Clima de la lista CLIMAS_UI que corresponde a un ambiente (para marcar el botón).
static func clima_ui(a: Dictionary) -> String:
	var c := str(a.get("clima", "despejado"))
	if c == "lluvia":
		return "tormenta" if bool(a.get("relampagos", false)) else "lluvia"
	if c == "nieve":
		return "ventisca" if float(a.get("nieve_suelo", 0.0)) > 0.9 and float(a.get("niebla", 0.0)) >= 0.4 else "nieve"
	if c == "despejado":
		if bool(a.get("ceniza", false)):
			return "ceniza"
		if float(a.get("nubes", 0.0)) >= 0.85:
			return "nubes"
	return c if CLIMAS.has(c) else "despejado"


## Valores de un tipo de espacio (se mezclan con el ambiente). Las claves de `QUITAR_ESPACIO` se borran antes.
const QUITAR_ESPACIO := ["color_cielo", "color_horizonte", "color_sol", "color_ambiente", "color_niebla", "estrellas"]
static func valores_espacio(id: String) -> Dictionary:
	match id:
		"interior": return {"espacio": "interior", "interior": true}
		"cueva": return {"espacio": "cueva", "interior": true, "niebla": 0.3, "color_ambiente": "#46566a", "color_niebla": "#0c121a"}
		"subterraneo": return {"espacio": "subterraneo", "interior": true, "niebla": 0.4, "color_ambiente": "#6a4228", "color_niebla": "#1c0f08"}
		"astral": return {"espacio": "astral", "interior": false, "cielo": "", "preajuste": "", "hora": 23.0, "clima": "despejado", "niebla": 0.15, "nubes": 0.4, "estrellas": 1.0,
			"color_cielo": "#1a0b3a", "color_horizonte": "#7a4fd0", "color_sol": "#c8b0ff", "color_ambiente": "#5a4a9a", "color_niebla": "#3a2a6a",
			"sol_energia": 1.2, "ambiente_energia": 1.1, "nieve_suelo": 0.0, "relampagos": false, "ceniza": false}
		"abismo": return {"espacio": "abismo", "interior": false, "cielo": "", "preajuste": "", "hora": 17.0, "clima": "despejado", "niebla": 0.3, "nubes": 0.9, "estrellas": 0.0,
			"color_cielo": "#14020a", "color_horizonte": "#8a0a1a", "color_sol": "#ff3020", "color_ambiente": "#5a1a22", "color_niebla": "#2a0408",
			"sol_energia": 0.8, "ambiente_energia": 0.9, "nieve_suelo": 0.0, "relampagos": false, "ceniza": true}
		"feerico": return {"espacio": "feerico", "interior": false, "cielo": "", "preajuste": "", "hora": 20.0, "clima": "despejado", "niebla": 0.1, "nubes": 0.5, "estrellas": 0.7,
			"color_cielo": "#2a2a8a", "color_horizonte": "#ff9ae0", "color_sol": "#ffd0f8", "color_ambiente": "#a08ae0", "color_niebla": "#c8a0f0",
			"sol_energia": 1.1, "ambiente_energia": 1.2, "nieve_suelo": 0.0, "relampagos": false, "ceniza": false}
	return {"espacio": "exterior", "interior": false}


## Copia un preajuste dentro de un diccionario de ambiente (sin tocar interior ni cielo HDRI).
static func volcar_preajuste(a: Dictionary, id: String) -> void:
	var v := preajuste(id)
	if v.is_empty():
		return
	for k: String in v:
		a[k] = v[k]
	a["preajuste"] = id
	a["cielo"] = ""
	a["interior"] = false


## Quita las claves nuevas: el cielo vuelve a salir solo de la hora.
static func quitar_personalizado(a: Dictionary) -> void:
	for k: String in CLAVES_NUEVAS:
		a.erase(k)


static func es_personalizado(a: Dictionary) -> bool:
	for k: String in CLAVES_NUEVAS:
		if a.has(k):
			return true
	return false


func _col(a: Dictionary, clave: String, defecto: Color) -> Color:
	var v: Variant = a.get(clave)
	if typeof(v) == TYPE_STRING and str(v) != "":
		return Color.html(str(v))
	return defecto


## Aplica el diccionario "ambiente" al sol y al entorno. mundo.gd lo llama en cada cambio.
func aplicar(a: Dictionary, p_editando: bool = false) -> void:
	editando = p_editando
	calidad = _calidad_ajustes()
	var t := fposmod(float(a.get("hora", 12.0)), 24.0)
	var interior := bool(a.get("interior", false))
	var niebla := clampf(float(a.get("niebla", 0.0)), 0.0, 1.0)
	var clima := str(a.get("clima", "despejado"))
	if not CLIMAS.has(clima):
		clima = "despejado"
	var dia := sin((t - 6.0) / 12.0 * PI)
	var d01 := clampf(dia, 0.0, 1.0)
	var cielo := _color_cielo(t)
	var alta := calidad == "alta"
	var media_alta := calidad != "baja"
	# tonemap y retoques de color
	entorno.tonemap_mode = Environment.TONE_MAPPER_FILMIC if interior else Environment.TONE_MAPPER_ACES
	entorno.tonemap_white = 6.0
	entorno.tonemap_exposure = 1.0 if interior else 1.2
	entorno.glow_enabled = alta   # el glow solo en calidad alta
	if alta:
		entorno.glow_intensity = 0.55
		entorno.glow_strength = 0.9
		entorno.glow_bloom = 0.04
		entorno.glow_hdr_threshold = 1.1
		entorno.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT if interior else Environment.GLOW_BLEND_MODE_SCREEN
	entorno.volumetric_fog_enabled = false   # la niebla volumétrica no existe en Compatibility
	entorno.adjustment_enabled = media_alta
	if media_alta:
		entorno.adjustment_contrast = 1.05
		entorno.adjustment_saturation = 1.08
	_tormenta = false
	if interior:
		_interior(a, niebla)
	else:
		_exterior(a, t, dia, d01, cielo, niebla, clima)
	_tormenta = bool(a.get("relampagos", false)) and not interior
	if not _tormenta:
		_rel_t = -1.0
		_trueno_en = -1.0
	_aplicar_nieve(0.0 if interior else clampf(float(a.get("nieve_suelo", 0.0)), 0.0, 1.0))
	_particulas(a, interior, clima, dia)
	_niebla_terreno(interior)


## Mundos grandes: niebla de profundidad del terreno (oculta el límite de carga). En los pequeños solo se iguala el color.
func _niebla_terreno(interior: bool) -> void:
	if terreno == null or not is_instance_valid(terreno) or interior or entorno == null:
		return
	if not terreno.has_method("aplicar_niebla"):
		return
	if maxi(int(terreno.get("ancho")), int(terreno.get("alto"))) > 400:
		terreno.call("aplicar_niebla", entorno)
	elif terreno.has_method("poner_color_niebla"):
		terreno.call("poner_color_niebla", entorno.fog_light_color)


func _interior(a: Dictionary, niebla: float) -> void:
	_niebla_fisica = false
	sol.visible = false
	sol.shadow_enabled = false
	entorno.background_mode = Environment.BG_COLOR
	entorno.background_color = Color(0.018, 0.012, 0.008)
	entorno.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	entorno.ambient_light_color = _col(a, "color_ambiente", Color(0.5, 0.4, 0.32))
	entorno.ambient_light_energy = 0.16 * maxf(float(a.get("ambiente_energia", 1.0)), 0.0)
	entorno.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	entorno.fog_enabled = niebla > 0.0
	if niebla > 0.0:
		entorno.fog_density = niebla * 0.05
		entorno.fog_light_color = _col(a, "color_niebla", Color(0.08, 0.06, 0.05))
		entorno.fog_sky_affect = 1.0


func _crear_cielo() -> void:
	var sh := Shader.new()
	sh.code = SHADER_CIELO
	_mat_cielo = ShaderMaterial.new()
	_mat_cielo.shader = sh
	_sky_proc = Sky.new()
	_sky_proc.sky_material = _mat_cielo
	_sky_proc.radiance_size = Sky.RADIANCE_SIZE_64
	_sky_proc.process_mode = Sky.PROCESS_MODE_QUALITY   # el radiance no se actualiza cada fotograma aunque el shader use TIME


func _exterior(a: Dictionary, t: float, dia: float, d01: float, cielo: Color, niebla: float, clima: String) -> void:
	var personalizado := es_personalizado(a)
	var mal_tiempo: bool = clima != "despejado"
	var id := str(a.get("cielo", ""))
	var explicito: bool = id != ""
	if id == "" and not personalizado:
		id = "nublado" if mal_tiempo else ("dia_claro" if dia > 0.3 else "")
	var env_cielo: Environment = null
	var r := _rec()
	if id != "" and r != null and r.has_method("cielo"):
		env_cielo = r.call("cielo", id) as Environment
	var hdri: bool = env_cielo != null and env_cielo.sky != null
	var energia_dia: float = 0.55 + 0.45 * smoothstep(0.0, 0.45, d01)
	var tono_cielo: Color = cielo
	var e_sol: float = maxf(float(a.get("sol_energia", 1.0)), 0.0)
	var e_amb: float = maxf(float(a.get("ambiente_energia", 1.0)), 0.0)
	var col_sol_dia: Color = Color(1.0, 0.55, 0.3).lerp(Color(1.0, 0.96, 0.88), clampf(dia * 1.7, 0.0, 1.0))
	var col_sol_noche: Color = Color(0.45, 0.55, 0.95)
	if a.has("color_sol"):
		col_sol_dia = _col(a, "color_sol", col_sol_dia)
		col_sol_noche = col_sol_dia
	if hdri:
		var sky: Sky = env_cielo.sky
		sky.radiance_size = Sky.RADIANCE_SIZE_256 if calidad == "alta" else Sky.RADIANCE_SIZE_128
		entorno.background_mode = Environment.BG_SKY
		entorno.sky = sky
		entorno.background_energy_multiplier = energia_dia if (dia > 0.0 or not explicito) else 0.07 + 0.3 * smoothstep(-0.25, 0.0, dia)
		entorno.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		entorno.ambient_light_energy = 1.15 * (0.45 + 0.55 * d01) * e_amb
		entorno.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		tono_cielo = Color(0.62, 0.72, 0.86).lerp(Color(0.62, 0.64, 0.68), 0.6 if mal_tiempo else 0.0)
	else:
		if _sky_proc == null:
			_crear_cielo()
		var hor: Color = _color_horizonte(t)
		if mal_tiempo and not personalizado:
			hor = hor.lerp(Color(0.6, 0.62, 0.66) * (0.3 + 0.7 * d01), 0.65)
		var cima: Color = _col(a, "color_cielo", cielo)
		hor = _col(a, "color_horizonte", hor)
		var tierra := Color(0.2, 0.22, 0.14).lerp(hor, 0.25) * (0.35 + 0.65 * d01)
		if personalizado:
			tierra = hor.lerp(cima, 0.35).darkened(0.35)
		var sd: Color = col_sol_dia if dia > 0.0 else col_sol_noche
		var nub: float = clampf(float(a.get("nubes", 0.0)), 0.0, 1.0)
		var estr: float = clampf(float(a.get("estrellas", 0.0)), 0.0, 1.0) * (1.0 - smoothstep(-0.12, 0.12, dia))
		_mat_cielo.set_shader_parameter("cima", cima)
		_mat_cielo.set_shader_parameter("horizonte", hor)
		_mat_cielo.set_shader_parameter("tierra", tierra)
		_mat_cielo.set_shader_parameter("tierra_baja", tierra.darkened(0.45))
		_mat_cielo.set_shader_parameter("disco_color", sd if e_sol > 0.01 else Color.BLACK)
		_mat_cielo.set_shader_parameter("disco_tam", 0.035 if dia > 0.0 else 0.03)
		_mat_cielo.set_shader_parameter("halo", (0.34 if dia > 0.0 else 0.12) * minf(e_sol, 1.5))
		var amb_c: Color = _col(a, "color_ambiente", cima.lerp(Color(0.62, 0.62, 0.68), 0.5))
		_mat_cielo.set_shader_parameter("nube_clara", amb_c.lerp(sd, 0.45).lightened(0.15) * (0.35 + 0.65 * maxf(d01, 0.25 if personalizado else 0.0)))
		_mat_cielo.set_shader_parameter("nube_oscura", cima.lerp(hor, 0.3).darkened(0.25))
		_mat_cielo.set_shader_parameter("nubes", nub)
		_mat_cielo.set_shader_parameter("estrellas", estr if media_alta_calidad() else 0.0)
		_mat_cielo.set_shader_parameter("destello", 0.0)
		_mat_cielo.set_shader_parameter("octavas", 2 if calidad == "baja" else (4 if calidad == "alta" else 3))
		entorno.background_mode = Environment.BG_SKY
		entorno.background_energy_multiplier = 1.0
		entorno.sky = _sky_proc
		entorno.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		entorno.ambient_light_color = amb_c
		entorno.ambient_light_energy = (0.75 + 0.4 * d01) * e_amb
		entorno.reflected_light_source = Environment.REFLECTION_SOURCE_BG if e_amb > 0.01 else Environment.REFLECTION_SOURCE_DISABLED
		tono_cielo = hor
	# sol
	sol.visible = true
	var elev: float = 14.0 + 62.0 * d01
	var azimut: float = (t - 6.0) / 12.0 * 180.0 - 90.0
	if hdri:
		var s: Array = SOL_HDRI.get(id, [0.0, 40.0])
		elev = float(s[1])
		entorno.sky_rotation = Vector3(0.0, deg_to_rad((azimut - float(s[0])) * SIGNO_ROTACION), 0.0)
	else:
		entorno.sky_rotation = Vector3.ZERO
	if dia > 0.0:
		sol.rotation_degrees = Vector3(-elev, azimut, 0.0)
		sol.light_color = col_sol_dia
		sol.light_energy = 1.35 * smoothstep(0.0, 0.2, dia) * e_sol
	else:
		sol.rotation_degrees = Vector3(-50.0, 40.0, 0.0)
		sol.light_color = col_sol_noche
		sol.light_energy = 0.22 * e_sol
	if mal_tiempo and not personalizado:
		sol.light_energy *= 0.35
		entorno.ambient_light_energy *= 0.9
	if sol.light_energy <= 0.001:
		sol.visible = false
	sol.shadow_enabled = calidad == "alta" and not (mal_tiempo and not personalizado) and sol.visible
	sol.directional_shadow_max_distance = 60.0
	sol.shadow_blur = 1.2
	_base_amb = entorno.ambient_light_energy
	_base_sol = sol.light_energy
	_base_sol_col = sol.light_color
	# niebla de distancia suave
	var dens: float = 0.0012 + niebla * 0.025
	if clima == "niebla":
		dens += 0.022
	elif clima == "lluvia":
		dens += 0.006
	elif clima == "nieve":
		dens += 0.009
	elif clima == "arena":
		dens += 0.016
	_niebla_fisica = true
	_dens_base = dens
	entorno.fog_enabled = true
	entorno.fog_density = dens
	var col_niebla: Color = tono_cielo.lerp(Color(0.6, 0.62, 0.66), 0.35)
	if clima == "arena":
		col_niebla = Color(0.78, 0.66, 0.44)
	if a.has("color_niebla"):
		col_niebla = _col(a, "color_niebla", col_niebla)
	entorno.fog_light_color = col_niebla
	entorno.fog_sky_affect = clampf(0.35 + niebla * 0.6, 0.0, 0.95) if clima != "niebla" else 0.9
	entorno.fog_sun_scatter = 0.12 if (d01 > 0.0 and e_sol > 0.01) else 0.0


func media_alta_calidad() -> bool:
	return calidad != "baja"


# ------------------------------------------------------------------ relámpagos
## Dispara un relámpago ahora (también lo usa la prueba). Trueno lejano y suave poco después.
func relampago() -> void:
	if entorno == null or sol == null:
		return
	_rel_t = 0.0
	_trueno_en = randf_range(0.5, 2.6)


func _intensidad_relampago(t: float) -> float:
	if t < 0.0 or t > 0.5:
		return 0.0
	return clampf(1.0 - t / 0.5, 0.0, 1.0) * (1.0 if fmod(t, 0.17) < 0.075 else 0.3)


func _tick_relampago(dt: float) -> void:
	if not _tormenta:
		return
	if _rel_t < 0.0:
		_rel_prox -= dt
		if _rel_prox <= 0.0:
			_rel_prox = randf_range(5.0, 14.0)
			relampago()
	if _rel_t >= 0.0:
		_rel_t += dt
		var f := _intensidad_relampago(_rel_t)
		entorno.ambient_light_energy = _base_amb + f * 1.4
		sol.visible = true
		sol.light_color = _base_sol_col.lerp(Color(0.82, 0.87, 1.0), clampf(f * 1.5, 0.0, 1.0))
		sol.light_energy = maxf(_base_sol, f * 2.4)
		if _mat_cielo != null:
			_mat_cielo.set_shader_parameter("destello", f * 0.7)
		if _rel_t > 0.5:
			_rel_t = -1.0
			entorno.ambient_light_energy = _base_amb
			sol.light_color = _base_sol_col
			sol.light_energy = _base_sol
			sol.visible = _base_sol > 0.001
			if _mat_cielo != null:
				_mat_cielo.set_shader_parameter("destello", 0.0)
	if _trueno_en >= 0.0:
		_trueno_en -= dt
		if _trueno_en < 0.0:
			_trueno_en = -1.0
			var snd := _nodo_sonido()
			if snd != null:
				snd.call("tocar", "golpe", 0.2)


func _nodo_sonido() -> Node:
	var st := Engine.get_main_loop() as SceneTree
	var n: Node = st.root.get_node_or_null("Sonido") if st != null else null
	return n if n != null and n.has_method("tocar") else null


# ------------------------------------------------------------------ capa de nieve
const SHADER_NIEVE := """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
uniform float cantidad = 1.0;
uniform vec3 color : source_color = vec3(0.78, 0.84, 0.93);
uniform float espesor = 0.02;
varying float arriba;
varying vec2 pxz;
float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	arriba = wn.y;
	VERTEX += NORMAL * espesor * step(0.5, wn.y);
	pxz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	float cubre = cantidad * smoothstep(0.45, 0.8, arriba);
	float n = 0.6 * ruido(pxz * 1.7) + 0.4 * ruido(pxz * 6.1);
	if (n > cubre * 1.15) { discard; }
	float g = ruido(pxz * 14.0);
	ALBEDO = color * (0.92 + 0.08 * g);
	ROUGHNESS = 0.6;
	SPECULAR = 0.55;
}
"""


func _aplicar_nieve(c: float) -> void:
	var antes := _nieve
	_nieve = c * (0.6 if editando else 1.0)
	if _nieve > 0.0:
		if _mat_nieve == null:
			var sh := Shader.new()
			sh.code = SHADER_NIEVE
			_mat_nieve = ShaderMaterial.new()
			_mat_nieve.shader = sh
		_mat_nieve.set_shader_parameter("cantidad", _nieve)
	if _nieve > 0.0 or antes > 0.0:
		_barrer_nieve()
	_nieve_t = 0.0


## Pone o quita la capa de nieve (material_overlay) en suelos, muros y terreno. Se repite mientras nieva por si el mundo se reconstruye.
func _barrer_nieve() -> void:
	var mundo := get_parent()
	if mundo == null:
		return
	for nombre: String in ["_n_suelos", "_n_muros", "_n_extra"]:
		var raiz: Variant = mundo.get(nombre)
		if raiz is Node:
			_nieve_en(raiz as Node)


func _nieve_en(n: Node) -> void:
	var nombre := String(n.name).to_lower()
	if nombre.contains("agua") or nombre.contains("rios") or n is MultiMeshInstance3D:
		return
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if _nieve > 0.0:
			if mi.material_overlay != _mat_nieve:
				mi.material_overlay = _mat_nieve
		elif mi.material_overlay == _mat_nieve and _mat_nieve != null:
			mi.material_overlay = null
	for c in n.get_children():
		_nieve_en(c)


# ------------------------------------------------------------------ partículas
func _cantidad(base: int) -> int:
	match calidad:
		"baja": return maxi(base / 4, 8)
		"alta": return base
	return base / 2


func _particulas(a: Dictionary, interior: bool, clima: String, dia: float) -> void:
	var quiere: bool = bool(a.get("particulas", true)) and not editando
	var cfg := {
		"polvo": quiere and interior,
		"luciernagas": quiere and not interior and dia < 0.12 and clima == "despejado" and str(a.get("preajuste", "")) != "oscuridad" and not bool(a.get("ceniza", false)),
		"lluvia": quiere and not interior and clima == "lluvia",
		"nieve": quiere and not interior and clima == "nieve",
		"arena": quiere and not interior and clima == "arena",
		"ceniza": quiere and not interior and bool(a.get("ceniza", false)),
		"brasas": quiere and not interior and bool(a.get("ceniza", false)),
	}
	var alguna := false
	for k: String in cfg:
		var on: bool = cfg[k]
		if on and not _luces.has(k):
			_luces[k] = _crear(k)
		if _luces.has(k):
			var p: GPUParticles3D = _luces[k]
			var n: int = _cantidad({"polvo": 70, "luciernagas": 40, "lluvia": 1800, "nieve": 900, "ceniza": 500, "brasas": 90, "arena": 700}[k])
			if p.amount != n:
				p.amount = n
			p.visible = on
			p.emitting = on
		alguna = alguna or on
		_activos[k] = on
	_alguna = alguna
	set_process(alguna or _niebla_fisica or _tormenta or _nieve > 0.0)
	if alguna:
		_seguir_camara()


func _material_billboard(col: Color, aditivo: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if aditivo else BaseMaterial3D.BLEND_MODE_MIX
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.disable_receive_shadows = true
	m.no_depth_test = false
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _disco_suave() -> GradientTexture2D:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	g.offsets = PackedFloat32Array([0.0, 1.0])
	var tx := GradientTexture2D.new()
	tx.gradient = g
	tx.fill = GradientTexture2D.FILL_RADIAL
	tx.fill_from = Vector2(0.5, 0.5)
	tx.fill_to = Vector2(0.5, 0.0)
	tx.width = 32
	tx.height = 32
	return tx


func _rampa(alfa_max: float) -> GradientTexture1D:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, alfa_max), Color(1, 1, 1, alfa_max), Color(1, 1, 1, 0)])
	g.offsets = PackedFloat32Array([0.0, 0.15, 0.85, 1.0])
	var tx := GradientTexture1D.new()
	tx.gradient = g
	return tx


func _crear(tipo: String) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Particulas_" + tipo
	p.top_level = true
	p.local_coords = false
	p.fixed_fps = 45
	p.visibility_aabb = AABB(Vector3(-30, -30, -30), Vector3(60, 60, 60))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	var quad := QuadMesh.new()
	var mat: StandardMaterial3D
	match tipo:
		"polvo":
			p.lifetime = 9.0
			pm.emission_box_extents = Vector3(5.0, 1.6, 5.0)
			pm.direction = Vector3(0.2, 0.1, 0.0)
			pm.spread = 180.0
			pm.initial_velocity_min = 0.02
			pm.initial_velocity_max = 0.1
			pm.gravity = Vector3.ZERO
			pm.scale_min = 0.5
			pm.scale_max = 1.2
			pm.color_ramp = _rampa(0.42)
			quad.size = Vector2(0.035, 0.035)
			mat = _material_billboard(Color(1.0, 0.86, 0.66, 1.0), true)
		"luciernagas":
			p.lifetime = 7.0
			pm.emission_box_extents = Vector3(10.0, 1.3, 10.0)
			pm.direction = Vector3(0, 0.3, 0)
			pm.spread = 180.0
			pm.initial_velocity_min = 0.1
			pm.initial_velocity_max = 0.45
			pm.gravity = Vector3.ZERO
			pm.damping_min = 0.05
			pm.damping_max = 0.15
			pm.turbulence_enabled = true
			pm.turbulence_noise_strength = 0.6
			pm.turbulence_noise_scale = 3.0
			pm.turbulence_influence_min = 0.03
			pm.turbulence_influence_max = 0.08
			pm.scale_min = 0.7
			pm.scale_max = 1.3
			pm.color_ramp = _rampa(1.0)
			quad.size = Vector2(0.16, 0.16)
			mat = _material_billboard(Color(0.78, 1.0, 0.35, 1.0), true)
			mat.albedo_texture = _disco_suave()
		"lluvia":
			p.lifetime = 1.15
			pm.emission_box_extents = Vector3(9.0, 0.2, 9.0)
			pm.direction = Vector3(0.12, -1.0, 0.0)
			pm.spread = 1.5
			pm.initial_velocity_min = 17.0
			pm.initial_velocity_max = 20.0
			pm.gravity = Vector3.ZERO
			pm.particle_flag_align_y = true
			pm.color = Color(1, 1, 1, 0.55)
			quad.size = Vector2(0.022, 0.6)
			mat = _material_billboard(Color(0.8, 0.88, 1.0, 0.7), false)
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			mat.billboard_keep_scale = true
			p.preprocess = 1.2
		"nieve":
			p.lifetime = 9.0
			pm.emission_box_extents = Vector3(9.0, 0.2, 9.0)
			pm.direction = Vector3(0.15, -1.0, 0.0)
			pm.spread = 25.0
			pm.initial_velocity_min = 1.0
			pm.initial_velocity_max = 1.7
			pm.gravity = Vector3.ZERO
			pm.scale_min = 0.6
			pm.scale_max = 1.5
			pm.turbulence_enabled = true
			pm.turbulence_noise_strength = 0.8
			pm.turbulence_noise_scale = 2.5
			pm.turbulence_influence_min = 0.02
			pm.turbulence_influence_max = 0.06
			pm.color = Color(1, 1, 1, 0.9)
			quad.size = Vector2(0.085, 0.085)
			mat = _material_billboard(Color(1, 1, 1, 0.85), false)
			mat.albedo_texture = _disco_suave()
			p.preprocess = 9.0
		"ceniza":
			p.lifetime = 10.0
			pm.emission_box_extents = Vector3(9.0, 0.2, 9.0)
			pm.direction = Vector3(0.3, -1.0, 0.0)
			pm.spread = 30.0
			pm.initial_velocity_min = 0.5
			pm.initial_velocity_max = 1.1
			pm.gravity = Vector3.ZERO
			pm.scale_min = 0.5
			pm.scale_max = 1.6
			pm.turbulence_enabled = true
			pm.turbulence_noise_strength = 0.9
			pm.turbulence_noise_scale = 2.0
			pm.turbulence_influence_min = 0.02
			pm.turbulence_influence_max = 0.07
			pm.color_ramp = _rampa(0.85)
			quad.size = Vector2(0.07, 0.07)
			mat = _material_billboard(Color(0.16, 0.12, 0.11, 1.0), false)
			mat.albedo_texture = _disco_suave()
			p.preprocess = 10.0
		"arena":
			p.lifetime = 4.0
			pm.emission_box_extents = Vector3(9.0, 3.0, 9.0)
			pm.direction = Vector3(1.0, -0.08, 0.2)
			pm.spread = 12.0
			pm.initial_velocity_min = 6.0
			pm.initial_velocity_max = 10.0
			pm.gravity = Vector3.ZERO
			pm.scale_min = 0.5
			pm.scale_max = 1.4
			pm.turbulence_enabled = true
			pm.turbulence_noise_strength = 1.2
			pm.turbulence_noise_scale = 2.0
			pm.turbulence_influence_min = 0.03
			pm.turbulence_influence_max = 0.1
			pm.color_ramp = _rampa(0.6)
			quad.size = Vector2(0.05, 0.05)
			mat = _material_billboard(Color(0.82, 0.68, 0.42, 1.0), false)
			mat.albedo_texture = _disco_suave()
			p.preprocess = 4.0
		"brasas":
			p.lifetime = 6.0
			pm.emission_box_extents = Vector3(9.0, 0.2, 9.0)
			pm.direction = Vector3(0.2, 1.0, 0.0)
			pm.spread = 35.0
			pm.initial_velocity_min = 0.5
			pm.initial_velocity_max = 1.5
			pm.gravity = Vector3.ZERO
			pm.turbulence_enabled = true
			pm.turbulence_noise_strength = 1.0
			pm.turbulence_noise_scale = 2.5
			pm.turbulence_influence_min = 0.03
			pm.turbulence_influence_max = 0.09
			pm.scale_min = 0.5
			pm.scale_max = 1.2
			pm.color_ramp = _rampa(1.0)
			quad.size = Vector2(0.1, 0.1)
			mat = _material_billboard(Color(1.0, 0.45, 0.12, 1.0), true)
			mat.albedo_texture = _disco_suave()
			p.preprocess = 6.0
	if tipo == "polvo" or tipo == "luciernagas":
		p.preprocess = p.lifetime
	p.process_material = pm
	quad.material = mat
	p.draw_pass_1 = quad
	p.emitting = false
	p.visible = false
	add_child(p)
	return p


func _process(dt: float) -> void:
	_tick_relampago(dt)
	if _nieve > 0.0:
		_nieve_t += dt
		if _nieve_t > 0.8:
			_nieve_t = 0.0
			_barrer_nieve()
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if _niebla_fisica and cam != null:
		var f: bool = cam.projection != Camera3D.PROJECTION_ORTHOGONAL
		if f and entorno.fog_enabled and _dens_base > 0.0:
			var alto_cam := clampf((cam.global_position.y - 15.0) / 120.0, 0.0, 1.0)
			entorno.fog_density = _dens_base * (1.0 - 0.9 * alto_cam)
		if entorno.fog_enabled != f:
			entorno.fog_enabled = f
			# vista 2D cenital: fondo liso oscuro en vez del suelo del cielo
			if f:
				entorno.background_mode = Environment.BG_SKY
			else:
				entorno.background_mode = Environment.BG_COLOR
				entorno.background_color = Color(0.05, 0.04, 0.03)
	if _alguna:
		_seguir_camara()


## Las partículas viven alrededor de lo que ve la cámara: bajo ella si está cerca del suelo, en el punto de mira si está alta.
func _seguir_camara() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	var o: Vector3 = cam.global_position
	var f: Vector3 = -cam.global_transform.basis.z
	var foco: Vector3 = o
	var suelo: float = o.y - 1.5
	if o.y > 6.0:
		suelo = 0.0
		if f.y < -0.05:
			var tt: float = -o.y / f.y
			foco = o + f * minf(tt, 120.0)
		else:
			foco = Vector3(o.x, 0.0, o.z)
	if foco.distance_to(_pos_ultima) < 0.01:
		return
	_pos_ultima = foco
	for k: String in _luces:
		var p: GPUParticles3D = _luces[k]
		if not p.visible:
			continue
		match k:
			"lluvia", "nieve", "ceniza":
				p.global_position = Vector3(foco.x, suelo + (13.0 if k == "lluvia" else 9.0), foco.z)
			"brasas":
				p.global_position = Vector3(foco.x, suelo + 0.3, foco.z)
			"luciernagas":
				p.global_position = Vector3(foco.x, suelo + 1.4, foco.z)
			"polvo":
				p.global_position = Vector3(foco.x, suelo + 1.8, foco.z)


func apagar() -> void:
	for k: String in _luces:
		var p: GPUParticles3D = _luces[k]
		p.emitting = false
		p.visible = false
	_alguna = false
	_niebla_fisica = false
	_tormenta = false
	_aplicar_nieve(0.0)
	set_process(false)
