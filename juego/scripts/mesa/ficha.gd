extends Node3D
## Ficha de la mesa: standee con el avatar recortado en círculo, anillo de color en el suelo,
## nombre y barra de PG. Billboard solo en Y (iso/libre/seguir); tumbada mirando arriba en cenital.

const SHADER_ANILLO := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec4 color : source_color = vec4(1.0);
uniform float brillo = 0.0;
uniform float alfa = 1.0;
void fragment() {
	float d = length(UV - vec2(0.5));
	float fuera = 0.47;
	float dentro = fuera - (0.05 + brillo * 0.03);
	float anillo = smoothstep(dentro - 0.012, dentro, d) * (1.0 - smoothstep(fuera, fuera + 0.012, d));
	float relleno = (1.0 - smoothstep(fuera - 0.01, fuera, d)) * 0.35;
	vec3 c = mix(vec3(0.05, 0.03, 0.02), mix(color.rgb, vec3(1.0), brillo * 0.35), anillo);
	ALBEDO = c;
	ALPHA = max(anillo, relleno) * alfa;
}
"""

const SHADER_BARRA := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, cull_disabled;
uniform float frac = 1.0;
uniform float alfa = 1.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec3 lleno = mix(vec3(0.75, 0.12, 0.1), vec3(0.3, 0.7, 0.25), frac);
	vec3 vacio = vec3(0.08, 0.05, 0.03);
	ALBEDO = UV.x < frac ? lleno : vacio;
	ALPHA = alfa;
}
"""

var id: String = ""
var datos: Dictionary = {}
var casilla: Vector2i = Vector2i.ZERO
var tam: float = 1.0
var color: Color = Color("c9a56a")
var plano: bool = false

var _anillo: MeshInstance3D = MeshInstance3D.new()
var _mat_anillo: ShaderMaterial = ShaderMaterial.new()
var _sprite: Sprite3D = Sprite3D.new()
var _nombre: Label3D = Label3D.new()
var _inicial: Label3D = Label3D.new()
var _barra: MeshInstance3D = MeshInstance3D.new()
var _mat_barra: ShaderMaterial = ShaderMaterial.new()
var _alfa: float = 1.0
var _hover: bool = false
var _sel: bool = false
var _tween: Tween = null
var _tex_propia: bool = false
var _colocada: bool = false


func _init(p_id: String = "") -> void:
	id = p_id
	var sh := Shader.new()
	sh.code = SHADER_ANILLO
	_mat_anillo.shader = sh
	_mat_anillo.render_priority = 1
	_anillo.mesh = QuadMesh.new()
	_anillo.material_override = _mat_anillo
	_anillo.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_anillo.position = Vector3(0.0, 0.03, 0.0)
	add_child(_anillo)

	_sprite.shaded = false
	_sprite.transparent = true
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	_sprite.double_sided = true
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_sprite)

	for l: Label3D in [_nombre, _inicial]:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.shaded = false
		l.double_sided = true
		l.outline_modulate = Color.BLACK
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(l)
	_nombre.font_size = 48
	_nombre.pixel_size = 0.0055
	_nombre.outline_size = 12
	_inicial.font_size = 96
	_inicial.pixel_size = 0.006
	_inicial.outline_size = 16

	var sb := Shader.new()
	sb.code = SHADER_BARRA
	_mat_barra.shader = sb
	_barra.mesh = QuadMesh.new()
	_barra.material_override = _mat_barra
	add_child(_barra)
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
	_mat_anillo.set_shader_parameter("color", color)
	var pgm: float = _num("pg_max", 0.0)
	_barra.visible = pgm > 0.0
	if pgm > 0.0:
		_mat_barra.set_shader_parameter("frac", clampf(_num("pg", 0.0) / pgm, 0.0, 1.0))
	if not _tex_propia:
		_poner_generica()
	_distribuir()
	var nc := Vector2i(int(_num("x", casilla.x)), int(_num("y", casilla.y)))
	if nc != casilla or not _colocada:
		mover_a(nc, animar and _colocada)
	_estilo()


func poner_textura(tex: Texture2D) -> void:
	if tex == null:
		_tex_propia = false
		_poner_generica()
	else:
		var t: ImageTexture = recortar_circulo(tex)
		if t == null:
			return
		_tex_propia = true
		_sprite.texture = t
		_inicial.visible = false
	_distribuir()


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
	_sprite.texture = ImageTexture.create_from_image(img)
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
	var diam: float = tam * 0.88
	var base: float = 0.08
	(_anillo.mesh as QuadMesh).size = Vector2(tam, tam)
	(_barra.mesh as QuadMesh).size = Vector2(tam * 0.8, 0.1)
	var ancho_tex: float = 64.0
	if _sprite.texture != null:
		ancho_tex = float(maxi(_sprite.texture.get_width(), 1))
	_sprite.pixel_size = diam / ancho_tex
	if plano:
		_sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		_sprite.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		_sprite.position = Vector3(0.0, 0.06, 0.0)
		_inicial.position = Vector3(0.0, 0.1, 0.0)
		_barra.position = Vector3(0.0, 0.12, tam * 0.5 + 0.1)
		_nombre.position = Vector3(0.0, 0.12, tam * 0.5 + 0.36)
	else:
		_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		_sprite.rotation_degrees = Vector3.ZERO
		_sprite.position = Vector3(0.0, base + diam * 0.5, 0.0)
		_inicial.position = Vector3(0.0, base + diam * 0.5, 0.02)
		_barra.position = Vector3(0.0, base + diam + 0.1, 0.0)
		_nombre.position = Vector3(0.0, base + diam + 0.34, 0.0)


func poner_plano(p: bool) -> void:
	plano = p
	_distribuir()


func centro_de(c: Vector2i) -> Vector3:
	return Vector3(c.x + tam * 0.5, 0.0, c.y + tam * 0.5)


func celda_de(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x - tam * 0.5), roundi(p.z - tam * 0.5))


func centro_picking() -> Vector3:
	var h: float = 0.06 if plano else 0.08 + tam * 0.44
	return position + Vector3(0.0, h, 0.0)


func radio_picking() -> float:
	return tam * 0.46


# ---------- movimiento ----------

func mover_a(c: Vector2i, animar: bool = true) -> void:
	casilla = c
	datos["x"] = c.x
	datos["y"] = c.y
	_colocada = true
	if _tween != null and _tween.is_valid():
		_tween.kill()
	var destino: Vector3 = centro_de(c)
	if animar and is_inside_tree():
		_tween = create_tween()
		_tween.tween_property(self, "position", destino, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		position = destino


func arrastrar_a(p: Vector3) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	position = Vector3(p.x, 0.0, p.z)


# ---------- aspecto ----------

func poner_visibilidad(vis: bool, alfa: float) -> void:
	visible = vis
	_alfa = alfa
	_mat_anillo.set_shader_parameter("alfa", alfa)
	_mat_barra.set_shader_parameter("alfa", alfa)
	_estilo()


func resaltar(hover: bool, sel: bool) -> void:
	_hover = hover
	_sel = sel
	_estilo()


func _estilo() -> void:
	var brillo: float = 1.0 if _sel else (0.6 if _hover else 0.0)
	_mat_anillo.set_shader_parameter("brillo", brillo)
	var m: float = 1.0 + brillo * 0.25
	_sprite.modulate = Color(m, m, m, _alfa)
	_nombre.modulate = Color(1.0, 0.95 if _sel else 1.0, 0.8 if _sel else 1.0, _alfa)
	_inicial.modulate = Color(1.0, 1.0, 1.0, _alfa)
