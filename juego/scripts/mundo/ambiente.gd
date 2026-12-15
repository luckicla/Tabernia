extends Node3D
## Cielo, sol, niebla, tonemap, glow y partículas ambientales del mundo. Lo usa mundo.gd cuando gestiona_ambiente.
## Claves de datos["mundo"]["ambiente"]:
##   hora (0-24), interior (bool), niebla (0-1),
##   cielo: id de un cielo HDRI de Recursos ("dia_claro", "nublado"...) o "" = automático (HDRI de día si hay, si no cielo procedural),
##   clima: "despejado" | "lluvia" | "nieve" | "niebla",
##   particulas: false apaga polvo, luciérnagas, lluvia y nieve (por defecto true).
## Calidad (Ajustes.calidad): baja = sin glow ni ajustes, pocas partículas; media y alta = glow suave; alta = sombras del sol.

const CLIMAS := ["despejado", "lluvia", "nieve", "niebla"]
## Dirección del sol dentro de cada HDRI (acimut atan2(x, z) y elevación), medida en la propia imagen.
const SOL_HDRI := {"dia_claro": [36.0, 42.7], "nublado": [29.5, 23.0]}
const SIGNO_ROTACION := 1.0

var sol: DirectionalLight3D = null
var entorno: Environment = null
var calidad: String = "media"
var editando: bool = false
var calidad_forzada: String = ""   ## "" = la de Ajustes

var _sky_proc: Sky = null
var _mat_proc: ProceduralSkyMaterial = null
var _luces: Dictionary = {}
var _activos: Dictionary = {}
var _pos_ultima: Vector3 = Vector3.ZERO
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
	var media_alta := calidad != "baja"
	# tonemap y retoques de color
	entorno.tonemap_mode = Environment.TONE_MAPPER_FILMIC if interior else Environment.TONE_MAPPER_ACES
	entorno.tonemap_white = 6.0
	entorno.tonemap_exposure = 1.0 if interior else 1.2
	entorno.glow_enabled = media_alta
	if media_alta:
		entorno.glow_intensity = 0.55
		entorno.glow_strength = 0.9
		entorno.glow_bloom = 0.04
		entorno.glow_hdr_threshold = 1.1
		entorno.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT if interior else Environment.GLOW_BLEND_MODE_SCREEN
	entorno.adjustment_enabled = media_alta
	if media_alta:
		entorno.adjustment_contrast = 1.05
		entorno.adjustment_saturation = 1.08
	if interior:
		_interior(niebla)
	else:
		_exterior(a, t, dia, d01, cielo, niebla, clima)
	_particulas(a, interior, clima, dia)


func _interior(niebla: float) -> void:
	_niebla_fisica = false
	sol.visible = false
	sol.shadow_enabled = false
	entorno.background_mode = Environment.BG_COLOR
	entorno.background_color = Color(0.018, 0.012, 0.008)
	entorno.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	entorno.ambient_light_color = Color(0.5, 0.4, 0.32)
	entorno.ambient_light_energy = 0.16
	entorno.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	entorno.fog_enabled = niebla > 0.0
	if niebla > 0.0:
		entorno.fog_density = niebla * 0.05
		entorno.fog_light_color = Color(0.08, 0.06, 0.05)
		entorno.fog_sky_affect = 1.0


func _exterior(a: Dictionary, t: float, dia: float, d01: float, cielo: Color, niebla: float, clima: String) -> void:
	var mal_tiempo: bool = clima != "despejado"
	var id := str(a.get("cielo", ""))
	var explicito: bool = id != ""
	if id == "":
		id = "nublado" if mal_tiempo else ("dia_claro" if dia > 0.3 else "")
	var env_cielo: Environment = null
	var r := _rec()
	if id != "" and r != null and r.has_method("cielo"):
		env_cielo = r.call("cielo", id) as Environment
	var hdri: bool = env_cielo != null and env_cielo.sky != null
	var energia_dia: float = 0.55 + 0.45 * smoothstep(0.0, 0.45, d01)
	var tono_cielo: Color = cielo
	if hdri:
		var sky: Sky = env_cielo.sky
		sky.radiance_size = Sky.RADIANCE_SIZE_256 if calidad == "alta" else Sky.RADIANCE_SIZE_128
		entorno.background_mode = Environment.BG_SKY
		entorno.sky = sky
		entorno.background_energy_multiplier = energia_dia if (dia > 0.0 or not explicito) else 0.07 + 0.3 * smoothstep(-0.25, 0.0, dia)
		entorno.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		entorno.ambient_light_energy = 1.15 * (0.45 + 0.55 * d01)
		entorno.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		tono_cielo = Color(0.62, 0.72, 0.86).lerp(Color(0.62, 0.64, 0.68), 0.6 if mal_tiempo else 0.0)
	else:
		if _sky_proc == null:
			_mat_proc = ProceduralSkyMaterial.new()
			_mat_proc.sky_curve = 0.18
			_mat_proc.ground_curve = 0.06
			_mat_proc.sun_angle_max = 28.0
			_mat_proc.sun_curve = 0.12
			_mat_proc.use_debanding = true
			_sky_proc = Sky.new()
			_sky_proc.sky_material = _mat_proc
			_sky_proc.radiance_size = Sky.RADIANCE_SIZE_64
		var hor: Color = _color_horizonte(t)
		if mal_tiempo:
			hor = hor.lerp(Color(0.6, 0.62, 0.66) * (0.3 + 0.7 * d01), 0.65)
		_mat_proc.sky_top_color = cielo
		_mat_proc.sky_horizon_color = hor
		var tierra := Color(0.2, 0.22, 0.14).lerp(hor, 0.25) * (0.35 + 0.65 * d01)
		_mat_proc.ground_horizon_color = tierra
		_mat_proc.ground_bottom_color = tierra.darkened(0.45)
		_mat_proc.sky_energy_multiplier = 1.0
		entorno.background_mode = Environment.BG_SKY
		entorno.background_energy_multiplier = 1.0
		entorno.sky = _sky_proc
		entorno.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		entorno.ambient_light_color = cielo.lerp(Color(0.62, 0.62, 0.68), 0.5)
		entorno.ambient_light_energy = 0.75 + 0.4 * d01
		entorno.reflected_light_source = Environment.REFLECTION_SOURCE_BG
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
		sol.light_color = Color(1.0, 0.55, 0.3).lerp(Color(1.0, 0.96, 0.88), clampf(dia * 1.7, 0.0, 1.0))
		sol.light_energy = 1.35 * smoothstep(0.0, 0.2, dia)
	else:
		sol.rotation_degrees = Vector3(-50.0, 40.0, 0.0)
		sol.light_color = Color(0.45, 0.55, 0.95)
		sol.light_energy = 0.22
	if mal_tiempo:
		sol.light_energy *= 0.35
		entorno.ambient_light_energy *= 0.9
	sol.shadow_enabled = calidad == "alta" and not mal_tiempo
	sol.directional_shadow_max_distance = 60.0
	sol.shadow_blur = 1.2
	# niebla de distancia suave
	var dens: float = 0.0012 + niebla * 0.025
	if clima == "niebla":
		dens += 0.022
	elif clima == "lluvia":
		dens += 0.006
	elif clima == "nieve":
		dens += 0.009
	_niebla_fisica = true
	entorno.fog_enabled = true
	entorno.fog_density = dens
	entorno.fog_light_color = tono_cielo.lerp(Color(0.6, 0.62, 0.66), 0.35)
	entorno.fog_sky_affect = 0.35 if clima != "niebla" else 0.9
	entorno.fog_sun_scatter = 0.12 if d01 > 0.0 else 0.0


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
		"luciernagas": quiere and not interior and dia < 0.12 and clima == "despejado",
		"lluvia": quiere and not interior and clima == "lluvia",
		"nieve": quiere and not interior and clima == "nieve",
	}
	var alguna := false
	for k: String in cfg:
		var on: bool = cfg[k]
		if on and not _luces.has(k):
			_luces[k] = _crear(k)
		if _luces.has(k):
			var p: GPUParticles3D = _luces[k]
			var n: int = _cantidad({"polvo": 70, "luciernagas": 40, "lluvia": 1800, "nieve": 900}[k])
			if p.amount != n:
				p.amount = n
			p.visible = on
			p.emitting = on
		alguna = alguna or on
		_activos[k] = on
	_alguna = alguna
	set_process(alguna or _niebla_fisica)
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
	if tipo == "polvo" or tipo == "luciernagas":
		p.preprocess = p.lifetime
	p.process_material = pm
	quad.material = mat
	p.draw_pass_1 = quad
	p.emitting = false
	p.visible = false
	add_child(p)
	return p


func _process(_dt: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if _niebla_fisica and cam != null:
		var f: bool = cam.projection != Camera3D.PROJECTION_ORTHOGONAL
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
			"lluvia", "nieve":
				p.global_position = Vector3(foco.x, suelo + (13.0 if k == "lluvia" else 9.0), foco.z)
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
	set_process(false)
