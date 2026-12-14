extends Node3D
## Niebla de guerra: 1 bit por casilla (1 = revelada) en un PackedByteArray, pintada como capa oscura sobre el suelo.

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform sampler2D mapa : filter_linear, repeat_disable;
uniform vec4 color : source_color = vec4(0.102, 0.067, 0.039, 1.0);
uniform float opacidad = 1.0;
void fragment() {
	float rev = smoothstep(0.1, 0.9, texture(mapa, UV).r);
	ALBEDO = color.rgb;
	ALPHA = (1.0 - rev) * opacidad;
}
"""

var ancho: int = 24
var alto: int = 16
var activa: bool = false
var reveladas: PackedByteArray = PackedByteArray()
var vista_master: bool = false:
	set(v):
		vista_master = v
		_mat.set_shader_parameter("opacidad", 0.5 if v else 1.0)

var _img: Image = null
var _tex: ImageTexture = null
var _malla: MeshInstance3D = MeshInstance3D.new()
var _mat: ShaderMaterial = ShaderMaterial.new()


func _init() -> void:
	var sh := Shader.new()
	sh.code = SHADER
	_mat.shader = sh
	_mat.render_priority = 0
	_mat.set_shader_parameter("opacidad", 1.0)
	_malla.material_override = _mat
	_malla.position.y = 0.02
	_malla.visible = false
	add_child(_malla)
	configurar(24, 16)


func configurar(p_ancho: int, p_alto: int) -> void:
	ancho = maxi(p_ancho, 1)
	alto = maxi(p_alto, 1)
	var pm := PlaneMesh.new()
	pm.size = Vector2(ancho, alto)
	_malla.mesh = pm
	_malla.position = Vector3(ancho * 0.5, 0.02, alto * 0.5)
	_img = Image.create(ancho, alto, false, Image.FORMAT_L8)
	_tex = ImageTexture.create_from_image(_img)
	_mat.set_shader_parameter("mapa", _tex)
	_ajustar_bytes()
	_refrescar()


func poner(p_activa: bool, p_reveladas: PackedByteArray) -> void:
	activa = p_activa
	reveladas = p_reveladas.duplicate()
	_ajustar_bytes()
	_refrescar()


func _ajustar_bytes() -> void:
	var n: int = ceili(ancho * alto / 8.0)
	if reveladas.size() != n:
		reveladas.resize(n)


func _bit(c: Vector2i) -> bool:
	var i: int = c.y * ancho + c.x
	return (reveladas[i >> 3] & (1 << (i & 7))) != 0


func esta_revelada(c: Vector2i) -> bool:
	if not activa:
		return true
	if c.x < 0 or c.y < 0 or c.x >= ancho or c.y >= alto:
		return true
	return _bit(c)


func pintar(c: Vector2i, revelar: bool) -> bool:
	if c.x < 0 or c.y < 0 or c.x >= ancho or c.y >= alto:
		return false
	if _bit(c) == revelar:
		return false
	var i: int = c.y * ancho + c.x
	if revelar:
		reveladas[i >> 3] = reveladas[i >> 3] | (1 << (i & 7))
	else:
		reveladas[i >> 3] = reveladas[i >> 3] & ~(1 << (i & 7))
	_img.set_pixel(c.x, c.y, Color(1.0 if revelar else 0.0, 0.0, 0.0))
	_tex.update(_img)
	return true


func _refrescar() -> void:
	for y in range(alto):
		for x in range(ancho):
			_img.set_pixel(x, y, Color(1.0 if _bit(Vector2i(x, y)) else 0.0, 0.0, 0.0))
	_tex.update(_img)
	_malla.visible = activa
