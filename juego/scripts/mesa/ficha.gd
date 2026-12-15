extends Node3D
## Ficha de la mesa: un token plano en el suelo (disco con relieve, anillo del color y el retrato recortado)
## y, encima, el personaje 2D de pie (standee que gira hacia la cámara). Según `estilo`:
##   "standee": token (sin retrato) + figura de pie
##   "incrustado": solo el retrato dentro del token, sin figura
##   "ambos": token con retrato + figura de pie
## La figura mide 1,2 casillas de alto (1,8 m con 1 casilla = 1,5 m). En cenital solo se ve el token.

const Criatura3D := preload("res://scripts/comun/criatura3d.gd")
const Nube := preload("res://scripts/nube.gd")
const ALTURA_HUMANA: float = 1.2
const ALTURA_OJOS: float = 1.12
const GROSOR_BASE: float = 0.09
const RADIO_PEANA_M: float = 0.0125   ## radio de peana.glb en metros

const SHADER_BARRA := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, cull_disabled;
uniform float frac = 1.0;
uniform float alfa = 1.0;
uniform vec3 col_alto = vec3(0.32, 0.78, 0.27);
uniform vec3 col_bajo = vec3(0.85, 0.14, 0.1);
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 e = vec2(0.035, 0.16);
	vec2 d = min(UV, 1.0 - UV);
	bool borde = d.x < e.x * 0.5 || d.y < e.y;
	float x = clamp((UV.x - e.x * 0.5) / (1.0 - e.x), 0.0, 1.0);
	vec3 lleno = mix(col_bajo, col_alto, frac);
	vec3 vacio = vec3(0.24, 0.1, 0.08);
	vec3 c = x < frac ? lleno : vacio;
	if (x < frac && UV.y > 0.55) c *= 1.18;
	ALBEDO = borde ? vec3(0.02, 0.012, 0.006) : c;
	ALPHA = alfa;
}
"""

var id: String = ""
var datos: Dictionary = {}
var casilla: Vector2i = Vector2i.ZERO
var casilla_vis: Vector2i = Vector2i.ZERO   ## casilla por la que pasa ahora (para la niebla) mientras se mueve suave
var tam: float = 1.0
var color: Color = Color("c9a56a")
var plano: bool = false
var estilo_ficha: String = "ambos":
	set(v):
		estilo_ficha = v
		_distribuir()
var primera_persona: bool = false:   ## mi ficha vista desde sus propios ojos: sin figura
	set(v):
		primera_persona = v
		_distribuir()
var altura_fn: Callable = Callable()   ## Callable(x, z, y_ref) -> float: altura de la superficie bajo la casilla (terreno, rocas, mesas...). y_ref = NAN: la del suelo
## Aspecto de las etiquetas sobre la ficha (ajustes de la mesa).
var escala_etiquetas: float = 1.0:
	set(v):
		escala_etiquetas = clampf(v, 0.4, 3.0)
		_distribuir()
var ver_nombre: bool = true:
	set(v):
		ver_nombre = v
		_distribuir()
var ver_barra: bool = true:
	set(v):
		ver_barra = v
		_distribuir()
var ver_estados: bool = true:
	set(v):
		ver_estados = v
		_distribuir()
## Criaturas en la mesa (ajuste del cliente): true = modelo 3D animado encima de la ficha; false = su imagen (o miniatura del modelo)
## encima de la ficha y sin cargar ningun modelo 3D (ahorra memoria).
var criaturas_3d: bool = true:
	set(v):
		if v == criaturas_3d:
			return
		criaturas_3d = v
		_asegurar_criatura()
		_ajustar_criatura()
		_estado_criatura()
		_actualizar_mini()
		_distribuir()
var animar_movimiento: bool = true
var contorno_hover: bool = true
var alto_contraste: bool = false:
	set(v):
		alto_contraste = v
		_estilo()
var _estados_txt: Label3D = Label3D.new()

var _base: MeshInstance3D = MeshInstance3D.new()
var _aro: MeshInstance3D = MeshInstance3D.new()
var _pivote: Node3D = Node3D.new()
var _retrato: MeshInstance3D = MeshInstance3D.new()
var _mat_base: StandardMaterial3D = StandardMaterial3D.new()
var _mat_aro: StandardMaterial3D = StandardMaterial3D.new()
var _mat_ret: StandardMaterial3D = StandardMaterial3D.new()
var _sprite: Sprite3D = Sprite3D.new()
var _nombre: Label3D = Label3D.new()
var _inicial: Label3D = Label3D.new()
var _barra: MeshInstance3D = MeshInstance3D.new()
var _mat_barra: ShaderMaterial = ShaderMaterial.new()
var _tex_retrato: Texture2D = null   # recortado en círculo
var _tex_figura: Texture2D = null    # imagen vertical propia (opcional)
var _retrato_real: bool = false      ## true: el retrato es una imagen de verdad (no el emblema ni el icono de relleno)
var _mini: Texture2D = null          ## miniatura del modelo 3D (criaturas sin imagen): ocupa el sitio de la imagen en 2D
var _mini_circ: ImageTexture = null
var _mini_firma: String = ""
static var _minis_ext: Dictionary = {}   ## url del modelo -> miniatura capturada una vez
var _alfa: float = 1.0
var _peana: Node3D = null            ## peana.glb del paquete de recursos (base real con el retrato en su material "retrato")
var _mat_peana_ret: StandardMaterial3D = null
var _mats_peana: Array = []
var _ver_retrato: bool = true
var _hover: bool = false
var _sel: bool = false
var _tween: Tween = null
var _tex_propia: bool = false
var _colocada: bool = false
var _alto_fig: float = 0.9
var _ancho_fig: float = 0.9
var _fig_visible: bool = true
var _suave: bool = false
var _dest: Vector3 = Vector3.ZERO
var _pies_y: float = GROSOR_BASE      ## altura de la superficie de la peana: ahí apoya la criatura
var _criatura: Node3D = null         ## Criatura3D animada (paquete de recursos) en vez del standee; null = ficha normal
var _crit_firma: String = ""
var _pos_ant: Vector3 = Vector3.ZERO
var _vel_crit: float = 0.0
var _vivo_ant: float = 1.0


func _init(p_id: String = "") -> void:
	id = p_id
	_mat_base.albedo_color = Color("4a3020")
	_mat_base.roughness = 0.72
	_mat_base.metallic = 0.05
	_mat_aro.roughness = 0.32
	_mat_aro.metallic = 0.55
	_mat_aro.emission_enabled = true
	_mat_aro.emission_energy_multiplier = 0.45
	_mat_ret.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_ret.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_ret.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_mat_ret.render_priority = 1

	var cil := CylinderMesh.new()
	cil.radial_segments = 32
	cil.rings = 1
	cil.height = GROSOR_BASE
	_base.mesh = cil
	_base.material_override = _mat_base
	_base.position = Vector3(0.0, GROSOR_BASE * 0.5, 0.0)
	_base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_base)

	var tor := TorusMesh.new()
	tor.rings = 32
	tor.ring_segments = 6
	_aro.mesh = tor
	_aro.material_override = _mat_aro
	_aro.scale = Vector3(1.0, 0.55, 1.0)
	_aro.position = Vector3(0.0, GROSOR_BASE, 0.0)
	_aro.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_aro)

	_montar_peana()
	_pivote.position = Vector3(0.0, GROSOR_BASE + 0.012, 0.0)
	add_child(_pivote)
	_retrato.mesh = QuadMesh.new()
	_retrato.material_override = _mat_ret
	_retrato.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_retrato.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivote.add_child(_retrato)

	_sprite.shaded = false
	_sprite.transparent = true
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	_sprite.double_sided = true
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_sprite)

	for l: Label3D in [_nombre, _inicial, _estados_txt]:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.shaded = false
		l.double_sided = true
		l.outline_modulate = Color(0.03, 0.02, 0.01, 1.0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.render_priority = 10
		l.outline_render_priority = 9
		add_child(l)
	_nombre.font_size = 32
	_nombre.fixed_size = true
	_nombre.pixel_size = 0.0005
	_nombre.outline_size = 12
	_estados_txt.font_size = 24
	_estados_txt.fixed_size = true
	_estados_txt.pixel_size = 0.0005
	_estados_txt.outline_size = 10
	_estados_txt.modulate = Color(1.0, 0.82, 0.5)
	_inicial.font_size = 96
	_inicial.pixel_size = 0.006
	_inicial.outline_size = 16

	var sb := Shader.new()
	sb.code = SHADER_BARRA
	_mat_barra.shader = sb
	_mat_barra.render_priority = 5
	_barra.mesh = QuadMesh.new()
	_barra.material_override = _mat_barra
	add_child(_barra)
	set_process(false)
	_poner_generica()
	_distribuir()


# ---------- datos ----------

func _num(k: String, def: float) -> float:
	var v: Variant = datos.get(k, def)
	if v is float or v is int:
		return float(v)
	return def


func aplicar(d: Dictionary, animar: bool) -> void:
	for k: Variant in d.keys():
		datos[k] = d[k]
	tam = clampf(_num("tam", 1.0), 0.5, 8.0)
	if datos.has("color"):
		color = Color.from_string(str(datos["color"]), color)
	_nombre.text = str(datos.get("nombre", ""))
	_inicial.text = _nombre.text.left(1).to_upper()
	_mat_aro.albedo_color = color
	_mat_aro.emission = color
	var pgm: float = _num("pg_max", 0.0)
	_barra.visible = pgm > 0.0 and ver_barra
	if pgm > 0.0:
		_mat_barra.set_shader_parameter("frac", clampf(_num("pg", 0.0) / pgm, 0.0, 1.0))
	if not _tex_propia:
		_poner_generica()
	_asegurar_criatura()
	_ajustar_criatura()
	_actualizar_mini()
	_distribuir()
	var nc := Vector2i(int(_num("x", casilla.x)), int(_num("y", casilla.y)))
	var hh: float = _num("h", NAN) if datos.has("h") else NAN
	if nc != casilla or not _colocada or (not is_nan(hh) and absf(hh - position.y) > 0.01 and not _suave):
		mover_a(nc, animar and _colocada, hh)
	var txt := ", ".join(PackedStringArray(datos.get("estados", []) if typeof(datos.get("estados", [])) == TYPE_ARRAY else []))
	if txt != _estados_txt.text:
		_estados_txt.text = txt
		_distribuir()
	_estilo()
	_estado_criatura()


## Retrato (se recorta en círculo para el token).
func poner_textura(tex: Texture2D, real: bool = true) -> void:
	_retrato_real = real and tex != null
	if tex == null:
		_tex_propia = false
		_poner_generica()
	else:
		var t: ImageTexture = recortar_circulo(tex)
		if t == null:
			return
		_tex_propia = true
		_tex_retrato = t
		_mat_ret.albedo_texture = t
		_inicial.visible = false
	_distribuir()


## Imagen vertical propia para la figura de pie (con transparencia). Sin ella, la figura es el retrato en medallón.
func poner_figura(tex: Texture2D) -> void:
	_tex_figura = tex
	_distribuir()


# ---------- criatura 3D animada ----------

## datos["criatura3d"] = {"id": "trasgo", "v": 1}: la ficha muestra esa criatura animada en vez del standee. Sin paquete, queda el standee.
func _asegurar_criatura() -> void:
	var cd: Variant = datos.get("criatura3d")
	var firma := ""
	if typeof(cd) == TYPE_DICTIONARY and criaturas_3d:
		if str((cd as Dictionary).get("modelo", "")) != "":
			firma = "ext|%s|%s|%s" % [str(cd["modelo"]), str(cd.get("tam", "")), str(cd.get("escala", 1.0))]
		elif str((cd as Dictionary).get("id", "")) != "":
			firma = "%s|%d" % [str(cd["id"]), int((cd as Dictionary).get("v", 1))]
	if firma == _crit_firma:
		return
	_crit_firma = firma
	if _criatura != null:
		_criatura.queue_free()
		_criatura = null
	if firma == "":
		return
	var c: Node3D = Criatura3D.new()
	c.position = Vector3(0.0, _pies_y, 0.0)
	add_child(c)
	if firma.begins_with("ext|"):
		_cargar_modelo_propio(c, cd, firma)
	elif c.poner(str(cd["id"]), int(cd.get("v", 1))):
		_adoptar_criatura(c)
	else:
		c.queue_free()
		_crit_firma = ""


## Miniatura del modelo para el modo 2D (o mientras carga): la del paquete de recursos o, en modelos subidos, una captura hecha una vez.
func _actualizar_mini() -> void:
	var cd: Variant = datos.get("criatura3d")
	var m: Texture2D = null
	var firma := ""
	if typeof(cd) == TYPE_DICTIONARY:
		if str((cd as Dictionary).get("modelo", "")) != "":
			firma = "ext|" + str(cd["modelo"])
			m = _minis_ext.get(str(cd["modelo"]))
			if m == null and not criaturas_3d and str(datos.get("imagen", "")) == "" and not _minis_ext.has("?" + str(cd["modelo"])):
				_minis_ext["?" + str(cd["modelo"])] = true
				_capturar_mini(str(cd["modelo"]))
		elif str((cd as Dictionary).get("id", "")) != "":
			firma = "%s|%d" % [str(cd["id"]), int((cd as Dictionary).get("v", 1))]
			m = Recursos.miniatura(Recursos.modelo_criatura(str(cd["id"]), int((cd as Dictionary).get("v", 1))))
	if firma == _mini_firma and (m == _mini):
		return
	_mini_firma = firma
	_mini = m
	_mini_circ = recortar_circulo(m) if m != null else null


func _capturar_mini(url: String) -> void:
	var b: PackedByteArray = await Nube.bytes(url)
	if b.is_empty():
		return
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_buffer(b, "", st) != OK:
		return
	var nodo := doc.generate_scene(st) as Node3D
	if nodo == null or not is_inside_tree():
		if nodo != null:
			nodo.free()
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(160, 160)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.add_child(nodo)
	var caja := AABB()
	var primera := true
	for mi in nodo.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		if m3.mesh == null:
			continue
		var bb := m3.global_transform * m3.get_aabb() if m3.is_inside_tree() else m3.transform * m3.get_aabb()
		caja = bb if primera else caja.merge(bb)
		primera = false
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(maxf(caja.size.y, caja.size.x), 0.01) * 1.15
	cam.position = caja.get_center() + Vector3(0.0, 0.0, maxf(caja.size.z, 1.0) * 3.0 + 2.0)
	vp.add_child(cam)
	cam.current = true
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-35.0, 25.0, 0.0)
	vp.add_child(luz)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.7)
	vp.add_child(env)
	add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if img != null and not img.is_empty():
		_minis_ext[url] = ImageTexture.create_from_image(img)
		if is_instance_valid(self) and is_inside_tree():
			_actualizar_mini()
			_distribuir()


func _adoptar_criatura(c: Node3D) -> void:
	_criatura = c
	_pos_ant = position
	set_process(true)
	_vivo_ant = _vida_relativa()
	_ajustar_criatura()
	_alto_fig = maxf(float(c.call("altura")), 0.3)
	_distribuir()
	_estado_criatura()


## Modelo GLB subido por un usuario (tab_criaturas): se baja de la nube (o es un archivo local) y se carga en tiempo de ejecución.
func _cargar_modelo_propio(c: Node3D, cd: Dictionary, firma: String) -> void:
	var b: PackedByteArray = await Nube.bytes(str(cd["modelo"]))
	if firma != _crit_firma or not is_instance_valid(c):
		return
	var nodo: Node3D = null
	if not b.is_empty():
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_buffer(b, "", st) == OK:
			nodo = doc.generate_scene(st) as Node3D
	if nodo == null or not c.poner_modelo(nodo, str(cd.get("tam", "Mediano")), float(cd.get("escala", 1.0))):
		c.queue_free()
		_crit_firma = ""
		return
	_adoptar_criatura(c)


## El tamaño de la ficha (casillas) manda sobre el del modelo: un trasgo "Grande" ocupa 2 casillas.
func _ajustar_criatura() -> void:
	if _criatura == null:
		return
	var n := maxi(1, roundi(tam))
	if n != int(_criatura.get("tam_casillas")):
		_criatura.call("ajustar_a", n)
		_alto_fig = maxf(float(_criatura.call("altura")), 0.3)


func _vida_relativa() -> float:
	var pgm: float = _num("pg_max", 0.0)
	return clampf(_num("pg", 0.0) / pgm, 0.0, 1.0) if pgm > 0.0 else 1.0


func _estado_criatura() -> void:
	if _criatura == null:
		return
	var v := _vida_relativa()
	_criatura.estado(v)
	_vivo_ant = v


func tiene_criatura() -> bool:
	return _criatura != null


## Que la criatura ataque (el master lo pide desde su ventana). Devuelve false si no hay criatura o no se puede animar.
func atacar() -> bool:
	if _criatura == null:
		return false
	_criatura.atacar()
	return true


func animar_criatura(nombre: String) -> void:
	if _criatura != null:
		_criatura.animar(nombre)


## Reposo, andar o correr según lo que se haya movido la ficha (se llama desde _process).
func _animar_criatura(dt: float) -> void:
	if dt <= 0.0:
		return
	var d := position - _pos_ant
	_pos_ant = position
	var v := Vector2(d.x, d.z).length() / dt
	_vel_crit = lerpf(_vel_crit, v, clampf(dt * 8.0, 0.0, 1.0))
	_criatura.mover(_vel_crit if _vel_crit > 0.12 else 0.0)
	if v > 0.4:
		var yaw := atan2(d.x, d.z)
		_criatura.rotation.y = lerp_angle(_criatura.rotation.y, yaw, clampf(dt * 10.0, 0.0, 1.0))


## Con paquete de recursos la base es peana.glb (el anillo de color va alrededor); sin él, la base de siempre.
func _montar_peana() -> void:
	if not Recursos.tiene_modelo("peana"):
		return
	var inst := Recursos.instanciar("peana")
	if inst == null:
		return
	_peana = inst
	add_child(_peana)
	for mi: Node in _peana.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		m3.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in m3.mesh.get_surface_count():
			var mat := m3.get_active_material(i) as StandardMaterial3D
			if mat == null:
				continue
			var c := mat.duplicate() as StandardMaterial3D
			m3.set_surface_override_material(i, c)
			_mats_peana.append(c)
			if mat.resource_name == "retrato":
				_mat_peana_ret = c
				c.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_base.visible = false


## Altura (en el espacio de la ficha) de lo más alto de la peana ya escalada: la superficie donde pisa la criatura.
func _techo_peana() -> float:
	var techo := 0.0
	for m in _peana.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var t := Transform3D.IDENTITY
		var a: Node = mi
		while a != null and a != self:
			if a is Node3D:
				t = (a as Node3D).transform * t
			a = a.get_parent()
		techo = maxf(techo, (t * mi.get_aabb()).end.y)
	return techo


func _poner_generica() -> void:
	var n: int = 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c: Color = color.darkened(0.5)
	var r: float = n * 0.5
	for y in range(n):
		for x in range(n):
			var d: float = Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var a: float = clampf(r - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, a))
	_tex_retrato = ImageTexture.create_from_image(img)
	_mat_ret.albedo_texture = _tex_retrato
	_inicial.visible = true


static func recortar_circulo(tex: Texture2D) -> ImageTexture:
	var src: Image = tex.get_image()
	if src == null or src.is_empty():
		return null
	var img: Image = src.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var lado: int = mini(img.get_width(), img.get_height())
	var cuad: Image = img.get_region(Rect2i((img.get_width() - lado) / 2, (img.get_height() - lado) / 2, lado, lado))
	if lado > 256:
		cuad.resize(256, 256, Image.INTERPOLATE_BILINEAR)
		lado = 256
	var r: float = lado * 0.5
	for y in range(lado):
		for x in range(lado):
			var d: float = Vector2(x + 0.5 - r, y + 0.5 - r).length()
			if d > r - 1.5:
				var px: Color = cuad.get_pixel(x, y)
				px.a *= clampf(r - d, 0.0, 1.0)
				cuad.set_pixel(x, y, px)
	cuad.generate_mipmaps()
	return ImageTexture.create_from_image(cuad)


# ---------- forma ----------

func _distribuir() -> void:
	var r: float = tam * 0.47
	var cil := _base.mesh as CylinderMesh
	cil.bottom_radius = r
	cil.top_radius = r * 0.93
	var tor := _aro.mesh as TorusMesh
	tor.outer_radius = r * 0.99
	tor.inner_radius = r * 0.87
	_pies_y = GROSOR_BASE
	if _peana != null:
		_peana.scale = Vector3.ONE * (r * 0.9 / RADIO_PEANA_M)
		tor.outer_radius = r * 1.0
		tor.inner_radius = r * 0.88
		_pies_y = maxf(_techo_peana(), GROSOR_BASE)
	(_retrato.mesh as QuadMesh).size = Vector2.ONE * (r * 2.0 * 0.82)
	# qué se ve según el estilo
	# Una ficha sin imagen propia (solo el emblema o el icono de relleno) no levanta una figura de pie con ese emblema:
	# lleva el icono plano sobre la peana, igual que todas las demás fichas.
	var con_figura: bool = _retrato_real or _tex_figura != null or _mini_circ != null
	var ver_retrato: bool = plano or estilo_ficha != "standee" or (not con_figura and _criatura == null)
	var ver_fig: bool = not plano and not primera_persona and estilo_ficha != "incrustado" and (con_figura or _criatura != null)
	if _criatura != null:
		ver_retrato = false
		ver_fig = false
		_criatura.visible = not primera_persona
		_criatura.position = Vector3(0.0, _pies_y, 0.0)   # de pie sobre la superficie de la peana, centrada
	_ver_retrato = ver_retrato
	_retrato.visible = ver_retrato and _peana == null
	# Sin imagen propia, una criatura con modelo usa la miniatura de su modelo (en 2D o mientras el 3D carga).
	var usa_mini: bool = _criatura == null and not _retrato_real and _mini_circ != null
	var tex_ret: Texture2D = _mini_circ if usa_mini else _tex_retrato
	_mat_ret.albedo_texture = tex_ret
	if _mat_peana_ret != null:
		_mat_peana_ret.albedo_texture = tex_ret if ver_retrato else null
	_fig_visible = ver_fig
	_sprite.visible = ver_fig
	_inicial.visible = _inicial.visible and false
	# figura
	var tex: Texture2D = _tex_figura if _tex_figura != null else tex_ret
	_sprite.texture = tex
	var tw: float = float(maxi(tex.get_width(), 1))
	var th: float = float(maxi(tex.get_height(), 1))
	var asp: float = tw / th
	if _criatura != null:
		_ancho_fig = tam * 0.9
	elif _tex_figura != null:
		_alto_fig = minf(ALTURA_HUMANA * tam, tam * 1.1 / asp)
	else:
		_alto_fig = minf(ALTURA_HUMANA * tam, tam * 0.9 / asp)
		_alto_fig = minf(_alto_fig, tam * 0.9)
	_ancho_fig = _alto_fig * asp
	_sprite.pixel_size = _alto_fig / th
	_sprite.position = Vector3(0.0, GROSOR_BASE + 0.02 + _alto_fig * 0.5, 0.0)
	# etiquetas
	var e: float = escala_etiquetas
	_nombre.visible = ver_nombre
	_estados_txt.visible = ver_estados and _estados_txt.text != ""
	_barra.visible = ver_barra and _num("pg_max", 0.0) > 0.0
	_nombre.scale = Vector3.ONE * e
	_estados_txt.scale = Vector3.ONE * e
	if plano:
		_barra.position = Vector3(0.0, 0.14, tam * 0.5 + 0.1)
		_nombre.position = Vector3(0.0, 0.14, tam * 0.5 + 0.3 * e)
		_estados_txt.position = Vector3(0.0, 0.14, tam * 0.5 + 0.55 * e)
	else:
		var tope: float = _pies_y + 0.02 + _alto_fig if (ver_fig or _criatura != null) else 0.22
		_barra.position = Vector3(0.0, tope + 0.1, 0.0)
		_nombre.position = Vector3(0.0, tope + 0.26 * e, 0.0)
		_estados_txt.position = Vector3(0.0, tope + 0.5 * e, 0.0)
	(_barra.mesh as QuadMesh).size = Vector2((tam * 0.6 + 0.1) * e, 0.09 * e)
	_inicial.visible = false


## Colores de la barra de vida para daltónicos: azul y naranja en vez de verde y rojo.
func poner_daltonismo(modo: String) -> void:
	var alto := Color(0.32, 0.78, 0.27)
	var bajo := Color(0.85, 0.14, 0.1)
	match modo:
		"protanopia", "deuteranopia":
			alto = Color(0.25, 0.55, 0.95)
			bajo = Color(0.98, 0.62, 0.1)
		"tritanopia":
			alto = Color(0.15, 0.75, 0.75)
			bajo = Color(0.9, 0.2, 0.55)
	_mat_barra.set_shader_parameter("col_alto", Vector3(alto.r, alto.g, alto.b))
	_mat_barra.set_shader_parameter("col_bajo", Vector3(bajo.r, bajo.g, bajo.b))


func poner_plano(p: bool) -> void:
	plano = p
	_distribuir()


## Orienta el retrato del token para que su "arriba" apunte lejos de la cámara (yaw de la cámara).
func orientar(yaw: float) -> void:
	_pivote.rotation.y = yaw


func _y_en(x: float, z: float, ref: float = NAN) -> float:
	if altura_fn.is_valid():
		return float(altura_fn.call(x, z, ref))
	return 0.0


## Centro de la casilla c. `h` = altura ya conocida (guardada o elegida con el gizmo); sin ella se busca la superficie del suelo.
func centro_de(c: Vector2i, h: float = NAN) -> Vector3:
	var x: float = c.x + tam * 0.5
	var z: float = c.y + tam * 0.5
	return Vector3(x, h if not is_nan(h) else _y_en(x, z), z)


func celda_de(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x - tam * 0.5), roundi(p.z - tam * 0.5))


func ojos() -> Vector3:
	return position + Vector3(0.0, ALTURA_OJOS * maxf(tam, 1.0), 0.0)


func centro_picking() -> Vector3:
	var h: float = 0.08 if ((plano or not _fig_visible) and _criatura == null) else _pies_y + 0.02 + _alto_fig * 0.5
	return position + Vector3(0.0, h, 0.0)


## Radio del área de clic: toda la peana (la mitad de la casilla), o la figura si es más ancha.
func radio_clic() -> float:
	var r: float = tam * 0.5
	if _criatura != null or _fig_visible:
		r = maxf(r, minf(_ancho_fig, tam * 1.2) * 0.5)
	return r


## Altura del área de clic sobre la base de la ficha: solo la peana si es plana, y hasta lo alto de la figura si está de pie.
func alto_clic() -> float:
	if (plano or not _fig_visible) and _criatura == null:
		return maxf(_pies_y, GROSOR_BASE) + 0.12
	return _pies_y + 0.02 + _alto_fig


## Rayo contra el cilindro de la ficha (el tamaño de su peana, y hasta lo alto de la figura). Devuelve la distancia o -1.
func golpe_rayo(o: Vector3, n: Vector3) -> float:
	var r: float = radio_clic()
	var y0: float = position.y
	var y1: float = position.y + alto_clic()
	var dx: float = o.x - position.x
	var dz: float = o.z - position.z
	var a: float = n.x * n.x + n.z * n.z
	var t0: float = -INF
	var t1: float = INF
	if a > 1e-8:
		var b: float = dx * n.x + dz * n.z
		var c: float = dx * dx + dz * dz - r * r
		var disc: float = b * b - a * c
		if disc < 0.0:
			return -1.0
		var sq: float = sqrt(disc)
		t0 = (-b - sq) / a
		t1 = (-b + sq) / a
	elif dx * dx + dz * dz > r * r:
		return -1.0
	if absf(n.y) > 1e-8:
		var ta: float = (y0 - o.y) / n.y
		var tb: float = (y1 - o.y) / n.y
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
	elif o.y < y0 or o.y > y1:
		return -1.0
	if t1 < 0.0 or t0 > t1:
		return -1.0
	return maxf(t0, 0.0)


func radio_picking() -> float:
	return radio_clic()


# ---------- movimiento ----------

func mover_a(c: Vector2i, animar: bool = true, h: float = NAN) -> void:
	casilla = c
	casilla_vis = c
	datos["x"] = c.x
	datos["y"] = c.y
	if is_nan(h):
		datos.erase("h")
	else:
		datos["h"] = h
	animar = animar and animar_movimiento
	_colocada = true
	_suave = false
	if _tween != null and _tween.is_valid():
		_tween.kill()
	var destino: Vector3 = centro_de(c, h)
	if animar and is_inside_tree():
		_tween = create_tween()
		_tween.tween_property(self, "position", destino, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		position = destino


func arrastrar_a(p: Vector3) -> void:
	_suave = false
	if _tween != null and _tween.is_valid():
		_tween.kill()
	position = Vector3(p.x, _y_en(p.x, p.z, p.y), p.z)


## Posición libre (andando): se fija tal cual, con la y que dé el llamante.
func poner_pos(p: Vector3) -> void:
	_suave = false
	if _tween != null and _tween.is_valid():
		_tween.kill()
	position = p
	casilla_vis = celda_de(p)


## Movimiento suave hacia una posición recibida por la red (otro jugador andando).
func ir_suave(p: Vector3) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_dest = p
	_suave = true
	casilla_vis = celda_de(p)
	set_process(true)


func _process(dt: float) -> void:
	if _suave:
		var k: float = 1.0 - exp(-12.0 * dt)
		position = position.lerp(_dest, k)
		if position.distance_to(_dest) < 0.004:
			position = _dest
			_suave = false
	if _criatura != null:
		_animar_criatura(dt)
	elif not _suave:
		set_process(false)


# ---------- aspecto ----------

func poner_visibilidad(vis: bool, alfa: float) -> void:
	visible = vis
	_alfa = alfa
	_mat_barra.set_shader_parameter("alfa", alfa)
	var t := BaseMaterial3D.TRANSPARENCY_ALPHA if alfa < 0.99 else BaseMaterial3D.TRANSPARENCY_DISABLED
	_mat_base.transparency = t
	_mat_aro.transparency = t
	_mat_base.albedo_color.a = alfa
	for m: StandardMaterial3D in _mats_peana:
		m.transparency = t
	_estilo()


func resaltar(hover: bool, sel: bool) -> void:
	_hover = hover
	_sel = sel
	_estilo()


func _estilo() -> void:
	var brillo: float = 1.0 if _sel else (0.6 if (_hover and contorno_hover) else 0.0)
	if alto_contraste and (_sel or _hover):
		brillo = 1.6
	_mat_aro.albedo_color = Color(color.r, color.g, color.b, _alfa).lerp(Color(1, 1, 1, _alfa), brillo * 0.3)
	_mat_aro.emission_energy_multiplier = 0.45 + brillo * 1.1
	_mat_ret.albedo_color = Color(1.0, 1.0, 1.0, _alfa)
	if _mat_peana_ret != null:
		var cr := Color(1.0, 1.0, 1.0, _alfa) if _ver_retrato else Color(0.29, 0.19, 0.125, _alfa)
		_mat_peana_ret.albedo_color = cr
	for m: StandardMaterial3D in _mats_peana:
		if m != _mat_peana_ret:
			m.albedo_color.a = _alfa
	var m: float = 1.0 + brillo * 0.25
	_sprite.modulate = Color(m, m, m, _alfa)
	_nombre.modulate = Color(1.0, 0.95 if _sel else 1.0, 0.8 if _sel else 1.0, _alfa)
	_inicial.modulate = Color(1.0, 1.0, 1.0, _alfa)
