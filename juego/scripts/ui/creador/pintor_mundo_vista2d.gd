extends Control
## Vista 2D del Pintor de mundos: el mapa tal como es el terreno. Un shader lee las alturas, las texturas pintadas y los árboles
## y dibuja cada punto con la textura real del material de su capa (hierba, tierra, roca, nieve) mezclada por los pesos de capa,
## con relieve sombreado (hillshade), el agua con su color y profundidad y los bosques como copas. Como lo hace la GPU, pintar
## solo cuesta subir los datos que cambiaron y el mapa se ve igual con 512 que con 1024.
##
## Capas (de abajo arriba): el mapa (SubViewport que solo se redibuja cuando cambia algo), la capa fija (cuadrícula, ríos, lagos,
## caminos, lugares y la hierba/rocas esparcidas) y la capa de cursor (pincel, trazos previos, cámara y regla).
## Zoom con la rueda hacia el cursor, arrastre con el botón central (o Espacio + clic), todo con suavizado y sin poder perder el
## mapa fuera de la pantalla. Doble clic central (o Alt + doble clic) centra, F encuadra todo.
## Emite pincel(estado, pos, boton): estado 0 = pulsar, 1 = arrastrar, 2 = soltar, 3 = pasar el ratón; pos en casillas.

const PM := preload("res://scripts/mundo/pintor_mundo.gd")
const T := preload("res://scripts/mundo/pintor_tipos.gd")

signal pincel(estado: int, pos: Vector2, boton: int)
signal vista_cambiada

const ESCALA_MAX := 60.0
const MARGEN_MIN := 90.0          ## píxeles del mapa que siempre deben quedar a la vista
const SUAVIZADO := 16.0

const SHADER := """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D d_alt : filter_nearest, repeat_disable;
uniform sampler2D d_capas : filter_linear, repeat_disable;
uniform sampler2D d_masc : filter_linear, repeat_disable;
uniform sampler2D t_hierba : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D t_tierra : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D t_roca : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D t_nieve : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 c_hierba : source_color = vec3(0.27, 0.42, 0.17);
uniform vec3 c_tierra : source_color = vec3(0.43, 0.33, 0.22);
uniform vec3 c_roca : source_color = vec3(0.48, 0.46, 0.43);
uniform vec3 c_nieve : source_color = vec3(0.80, 0.84, 0.91);
uniform vec2 dim = vec2(129.0, 129.0);
uniform vec2 origen = vec2(0.0);
uniform float escala = 1.0;
uniform float mar = 0.0;
uniform float nieve_h = 46.0;
uniform float hay_capas = 0.0;
uniform float tex_base = 0.2;

float alt_en(vec2 p) {
	vec2 q = clamp(p, vec2(0.0), dim - vec2(1.001));
	ivec2 i = ivec2(q);
	vec2 f = q - vec2(i);
	float a = texelFetch(d_alt, i, 0).r;
	float b = texelFetch(d_alt, i + ivec2(1, 0), 0).r;
	float c = texelFetch(d_alt, i + ivec2(0, 1), 0).r;
	float d = texelFetch(d_alt, i + ivec2(1, 1), 0).r;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// textura de una capa a escala de mapa: la del suelo real cuando se acerca y, al alejar, la misma textura agrandada por octavas
// (así siempre se ve su grano y no solo su color medio)
vec3 muestra(sampler2D t, vec2 p, float oct, float f) {
	vec3 a = texture(t, p * tex_base * exp2(oct)).rgb;
	vec3 a2 = texture(t, p * tex_base * exp2(oct + 1.0)).rgb;
	vec3 b = texture(t, p * tex_base * exp2(oct) * 0.31 + vec2(0.37, 0.11)).rgb;
	return mix(a, a2, f) * 0.65 + b * 0.35;
}

void fragment() {
	vec2 px = FRAGCOORD.xy;
	vec2 p = (px - origen) / escala;
	if (p.x < 0.0 || p.y < 0.0 || p.x > dim.x - 1.0 || p.y > dim.y - 1.0) {
		COLOR = vec4(0.059, 0.039, 0.024, 1.0);
	} else {
		float h = alt_en(p);
		float e = max(0.8, 0.7 / escala);
		float gx = (alt_en(p + vec2(e, 0.0)) - alt_en(p - vec2(e, 0.0))) / (2.0 * e);
		float gz = (alt_en(p + vec2(0.0, e)) - alt_en(p - vec2(0.0, e))) / (2.0 * e);
		vec3 n = normalize(vec3(-gx, 1.0, -gz));
		vec3 L = normalize(vec3(-0.55, 0.78, -0.42));
		float luz = clamp(1.0 + (dot(n, L) - L.y) * 1.35, 0.45, 1.5);
		float pend = 1.0 - n.y;
		float prof = mar - h;
		float grad = length(vec2(gx, gz)) + 0.02;
		float costa_px = abs(h - mar) / grad * escala;
		// octava de la textura: el trozo de 5 casillas se agranda mientras ocupe menos de ~150 px
		float oct_f = log2(max(escala / tex_base, 1.0) / 150.0);
		float oct = min(floor(oct_f), 0.0);
		float ff = oct_f < 0.0 ? smoothstep(0.0, 1.0, oct_f - floor(oct_f)) : 0.0;
		vec3 col;
		if (prof > 0.0) {
			vec3 poca = vec3(0.30, 0.58, 0.74);
			vec3 honda = vec3(0.10, 0.22, 0.42);
			col = mix(poca, honda, clamp(prof / 9.0, 0.0, 1.0));
			float onda = sin(p.x * 0.9 + sin(p.y * 0.7) * 1.5) * sin(p.y * 0.8 + sin(p.x * 0.6) * 1.3);
			col *= 0.965 + 0.035 * onda;
			float fondo_v = 1.0 - smoothstep(0.0, 1.8, prof);
			if (fondo_v > 0.01) {
				col = mix(col, muestra(t_tierra, p, oct, ff) * c_tierra * 0.95, fondo_v * 0.55);
			}
			col = mix(col, vec3(0.88, 0.95, 0.97), (1.0 - smoothstep(0.0, 0.5, prof)) * 0.42);
		} else {
			float r = smoothstep(0.28, 0.68, pend);
			float ruido = sin(p.x * 0.37) * sin(p.y * 0.31) + 0.5 * sin(p.x * 0.83 + p.y * 0.71);
			float s = smoothstep(nieve_h - 3.0, nieve_h + 3.0, h + ruido * 1.6) * (1.0 - smoothstep(0.14, 0.34, pend));
			s *= clamp(0.55 + 0.6 * (0.5 + 0.5 * ruido), 0.0, 1.0);
			float orilla = 1.0 - smoothstep(mar + 0.1, mar + 1.6, h);
			float parche = 0.5 + 0.5 * sin(p.x * 0.13 + sin(p.y * 0.21) * 2.0) * sin(p.y * 0.17 + sin(p.x * 0.19) * 2.0);
			float t = clamp(orilla + parche * parche * 0.28 * smoothstep(0.06, 0.2, pend), 0.0, 1.0);
			vec4 a = vec4((1.0 - t) * (1.0 - r) * (1.0 - s), t * (1.0 - r) * (1.0 - s), r * (1.0 - s * 0.45), s);
			a /= max(a.x + a.y + a.z + a.w, 0.0001);
			vec4 w = a;
			if (hay_capas > 0.5) {
				vec4 cp = texture(d_capas, (p + 0.5) / dim);
				float ps = cp.r + cp.g + cp.b + cp.a;
				if (ps > 0.002 && ps < 1.5) {
					w = mix(a, cp / ps, clamp(ps, 0.0, 1.0));
				}
			}
			float cima = nieve_h < 50000.0 ? smoothstep(nieve_h - 14.0, nieve_h + 2.0, h + ruido * 2.0) : 1.0;
			float ladera = smoothstep(0.16, 0.42, pend);
			float pierde = w.w * clamp(max(ladera, 1.0 - cima), 0.0, 1.0);
			w.w -= pierde;
			w.z += pierde;
			col = vec3(0.0);
			if (w.x > 0.01) { col += muestra(t_hierba, p, oct, ff) * c_hierba * w.x; }
			if (w.y > 0.01) { col += muestra(t_tierra, p, oct, ff) * c_tierra * w.y; }
			if (w.z > 0.01) { col += muestra(t_roca, p, oct, ff) * c_roca * w.z; }
			if (w.w > 0.01) { col += muestra(t_nieve, p, oct, ff) * c_nieve * w.w; }
			col *= 0.92 + 0.16 * (0.5 + 0.5 * sin(p.x * 0.05 + sin(p.y * 0.07) * 1.7) * sin(p.y * 0.045));
			// bosque: copas redondas con luz de arriba a la izquierda
			float dn = texture(d_masc, (p + 0.5) / dim).r;
			if (dn > 0.08) {
				float tam = 1.9;
				vec2 c0 = floor(p / tam);
				float mejor = 0.0;
				vec3 verde = vec3(0.0);
				float lit = 0.0;
				for (int j = -1; j <= 1; j++) {
					for (int i = -1; i <= 1; i++) {
						vec2 cc = c0 + vec2(float(i), float(j));
						float h1 = hash(cc);
						float h2 = hash(cc + 17.3);
						float h3 = hash(cc + 41.7);
						if (h1 < dn * 1.15) {
							vec2 ctr = (cc + 0.2 + 0.6 * vec2(h2, h3)) * tam;
							float rr = tam * (0.42 + 0.26 * hash(cc + 7.1));
							vec2 d = (p - ctr) / rr;
							float q = dot(d, d);
							if (q < 1.0) {
								float alto = sqrt(1.0 - q) * rr + h2 * 0.15;
								if (alto > mejor) {
									mejor = alto;
									vec3 nn = vec3(d, sqrt(1.0 - q));
									lit = clamp(dot(nn, normalize(vec3(-0.5, -0.45, 0.75))), 0.0, 1.0);
									vec3 oscuro = mix(vec3(0.10, 0.25, 0.12), vec3(0.14, 0.27, 0.10), h3);
									vec3 claro = mix(vec3(0.28, 0.50, 0.21), vec3(0.38, 0.55, 0.20), h2);
									verde = mix(oscuro, claro, lit);
								}
							}
						}
					}
				}
				float fino = smoothstep(2.2, 6.0, escala * tam);
				vec3 medio = mix(col, vec3(0.16, 0.34, 0.15) * (0.85 + 0.3 * luz), clamp(dn * 0.8, 0.0, 0.8));
				vec3 conv = mejor > 0.0 ? verde * (0.8 + 0.3 * luz) : col * (1.0 - 0.28 * dn);
				col = mix(medio, conv, fino);
			}
		}
		col *= luz;
		// línea de costa fina
		col = mix(col, vec3(0.10, 0.09, 0.07), (1.0 - smoothstep(0.35, 1.1, costa_px)) * 0.55);
		COLOR = vec4(col, 1.0);
	}
}
"""

var modelo: PM = null
var escala := 1.0              ## píxeles de pantalla por casilla (valor actual, suavizado hacia el destino)
var origen := Vector2.ZERO     ## dónde cae la casilla (0,0) en este control
var radio := 10.0              ## radio del pincel (casillas)
var dureza := 0.7
var color_cursor := Color("e0c48a")
var cursor_activo := true
var trazo: Array = []          ## trazo en curso (ríos, caminos, acantilados), en casillas
var trazo_color := Color("8fd0ff")
var circulo_previo: Array = [] ## [centro Vector2, radio] para el lago mientras se arrastra
var rect_previo := Rect2()     ## rectángulo de la aldea mientras se arrastra
var camara_pos := Vector2(-1, -1)
var camara_yaw := 0.0
var mostrar_camara := false
var suavizado := true          ## false en las pruebas: la cámara llega al destino de golpe

var _raton := Vector2(-1, -1)
var _dentro := false
var _paneando := false
var _pulsado := 0
var _espacio := false
var _obj_escala := 1.0
var _obj_origen := Vector2.ZERO
var _ajustado := true          ## true mientras el mapa está encuadrado entero (al cambiar de vista se vuelve a encuadrar)
var _tam_previo := Vector2.ZERO

var _cont: SubViewportContainer
var _vp: SubViewport
var _rect: ColorRect
var _mat: ShaderMaterial
var _fijo: Control
var _sup: Control
var _t_alt: ImageTexture
var _t_capas: ImageTexture
var _t_masc: ImageTexture
var _img_alt: Image
var _img_capas: Image
var _img_masc: Image
var _hay_capas := false
var _firma_mat := ""
var _pedir_render := true
var _pedir_fijo := true
var _t_blanca: ImageTexture
var _modelos_estado := ""


class Capa extends Control:
	var dibujo: Callable

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		if dibujo.is_valid():
			dibujo.call(self)


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK
	_cont = SubViewportContainer.new()
	_cont.stretch = true
	_cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cont.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_cont)
	_vp = SubViewport.new()
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.handle_input_locally = false
	_vp.disable_3d = true
	_vp.msaa_2d = Viewport.MSAA_DISABLED
	_cont.add_child(_vp)
	_rect = ColorRect.new()
	_rect.color = Color.BLACK
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vp.add_child(_rect)
	var sh := Shader.new()
	sh.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_rect.material = _mat
	_fijo = Capa.new()
	_fijo.dibujo = _dibujar_fijo
	add_child(_fijo)
	_sup = Capa.new()
	_sup.dibujo = _dibujar_sup
	add_child(_sup)
	var im := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	im.fill(Color.WHITE)
	_t_blanca = ImageTexture.create_from_image(im)
	set_process(true)


# ------------------------------------------------------------------ datos
func poner_modelo(m: PM) -> void:
	modelo = m
	var n := m.w1 * (m.alto + 1)
	_img_alt = Image.create_from_data(m.w1, m.alto + 1, false, Image.FORMAT_RF, m.alt.to_byte_array())
	_t_alt = ImageTexture.create_from_image(_img_alt)
	var cap := m.capas
	_hay_capas = not cap.is_empty()
	if not _hay_capas:
		cap = PackedByteArray()
		cap.resize(4)
	_img_capas = Image.create_from_data(m.w1 if _hay_capas else 1, (m.alto + 1) if _hay_capas else 1, false, Image.FORMAT_RGBA8, cap)
	_t_capas = ImageTexture.create_from_image(_img_capas)
	_img_masc = Image.create_from_data(m.w1, m.alto + 1, false, Image.FORMAT_R8, m.masc)
	_t_masc = ImageTexture.create_from_image(_img_masc)
	_mat.set_shader_parameter("d_alt", _t_alt)
	_mat.set_shader_parameter("d_capas", _t_capas)
	_mat.set_shader_parameter("d_masc", _t_masc)
	_mat.set_shader_parameter("dim", Vector2(m.w1, m.alto + 1))
	_firma_mat = ""
	_actualizar_materiales()
	m.sucio_alt = false
	m.sucio_capas = false
	m.sucio_masc = false
	_ajustado = true
	encajar(false)
	_pedir_render = true
	_pedir_fijo = true


## Busca las texturas de las 4 capas en el paquete de recursos (la misma que usa el terreno 3D).
func _actualizar_materiales() -> void:
	if modelo == null:
		return
	var firma := str(modelo.capas_mat.hash())
	if firma == _firma_mat:
		return
	_firma_mat = firma
	var rec := PM._recursos()
	var colores := [Color(0.27, 0.42, 0.17), Color(0.43, 0.33, 0.22), Color(0.48, 0.46, 0.43), Color(0.93, 0.95, 0.98)]
	for i in 4:
		var clave: String = T.CLAVES_CAPA[i]
		var tex: Texture2D = null
		var id := str(modelo.capas_mat.get(clave, ""))
		if rec != null and id != "" and rec.has_method("material"):
			var mat = rec.call("material", id)
			if mat is BaseMaterial3D:
				tex = (mat as BaseMaterial3D).albedo_texture
		_mat.set_shader_parameter("t_" + clave, tex if tex != null else _t_blanca)
		_mat.set_shader_parameter("c_" + clave, Color.WHITE if tex != null else colores[i])
	_pedir_render = true


## Sube a la GPU lo que cambió desde la última vez (alturas, texturas pintadas, árboles) y pide redibujar el mapa.
## Cuesta solo copiar los arrays cambiados; no recorre el mapa.
func actualizar() -> void:
	if modelo == null or _t_alt == null:
		return
	if modelo.sucio_alt:
		modelo.sucio_alt = false
		_img_alt.set_data(modelo.w1, modelo.alto + 1, false, Image.FORMAT_RF, modelo.alt.to_byte_array())
		_t_alt.update(_img_alt)
		_mat.set_shader_parameter("mar", modelo.mar)
		_mat.set_shader_parameter("nieve_h", modelo.nieve)
	if modelo.sucio_capas:
		modelo.sucio_capas = false
		var hay := not modelo.capas.is_empty()
		if hay:
			_img_capas.set_data(modelo.w1, modelo.alto + 1, false, Image.FORMAT_RGBA8, modelo.capas)
			if hay != _hay_capas or _img_capas.get_width() != _t_capas.get_width():
				_t_capas = ImageTexture.create_from_image(_img_capas)
				_mat.set_shader_parameter("d_capas", _t_capas)
			else:
				_t_capas.update(_img_capas)
		_hay_capas = hay
		_mat.set_shader_parameter("hay_capas", 1.0 if hay else 0.0)
	if modelo.sucio_masc:
		modelo.sucio_masc = false
		_img_masc.set_data(modelo.w1, modelo.alto + 1, false, Image.FORMAT_R8, modelo.masc)
		_t_masc.update(_img_masc)
	_actualizar_materiales()
	_pedir_render = true
	_pedir_fijo = true


func refrescar_fijo() -> void:
	_pedir_fijo = true


func _process(dt: float) -> void:
	if modelo == null:
		return
	if (_obj_escala != escala or _obj_origen != origen):
		if suavizado:
			var k := 1.0 - exp(-dt * SUAVIZADO)
			escala = lerpf(escala, _obj_escala, k)
			origen = origen.lerp(_obj_origen, k)
			if absf(escala - _obj_escala) < _obj_escala * 0.0015 and origen.distance_to(_obj_origen) < 0.3:
				escala = _obj_escala
				origen = _obj_origen
		else:
			escala = _obj_escala
			origen = _obj_origen
		_pedir_render = true
		_pedir_fijo = true
		vista_cambiada.emit()
	if _pedir_render and is_visible_in_tree():
		_pedir_render = false
		_mat.set_shader_parameter("escala", escala)
		_mat.set_shader_parameter("origen", origen)
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _pedir_fijo and is_visible_in_tree():
		_pedir_fijo = false
		_fijo.queue_redraw()
		_sup.queue_redraw()


# ------------------------------------------------------------------ cámara 2D
func _mapa_px() -> Vector2:
	return Vector2(modelo.ancho, modelo.alto) * _obj_escala


## Encuadra el mapa entero (con animación suave salvo que animar sea false).
func encajar(animar: bool = true) -> void:
	if modelo == null or size.x < 10:
		return
	_obj_escala = minf(size.x / float(modelo.ancho + 1), size.y / float(modelo.alto + 1)) * 0.96
	_obj_origen = (size - Vector2(modelo.ancho, modelo.alto) * _obj_escala) * 0.5
	_ajustado = true
	if not animar or not suavizado:
		escala = _obj_escala
		origen = _obj_origen
	_pedir_render = true
	_pedir_fijo = true
	vista_cambiada.emit()


## El mapa nunca puede quedar fuera de la pantalla: siempre se ve al menos un trozo grande de él.
func _limitar_destino() -> void:
	if modelo == null:
		return
	var min_fit := minf(size.x / float(modelo.ancho + 1), size.y / float(modelo.alto + 1)) * 0.96
	_obj_escala = clampf(_obj_escala, min_fit * 0.45, ESCALA_MAX)
	var mp := _mapa_px()
	var mx := minf(MARGEN_MIN, minf(mp.x, size.x) * 0.5)
	var my := minf(MARGEN_MIN, minf(mp.y, size.y) * 0.5)
	_obj_origen.x = clampf(_obj_origen.x, mx - mp.x, size.x - mx)
	_obj_origen.y = clampf(_obj_origen.y, my - mp.y, size.y - my)


func a_mundo(p: Vector2) -> Vector2:
	return (p - origen) / escala


func a_pantalla(c: Vector2) -> Vector2:
	return origen + c * escala


## Centra la vista en una casilla (suave).
func centrar_en(c: Vector2) -> void:
	_obj_origen = size * 0.5 - c * _obj_escala
	_ajustado = false
	_limitar_destino()
	_pedir_render = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		if modelo != null and size.x > 10:
			if _ajustado or _tam_previo.x < 10:
				encajar(true)
			else:
				# se conserva el punto que había en el centro, sin saltos
				var c_vista := (_tam_previo * 0.5 - _obj_origen) / _obj_escala
				_obj_origen = size * 0.5 - c_vista * _obj_escala
				_limitar_destino()
				if not suavizado:
					origen = _obj_origen
				_pedir_render = true
				_pedir_fijo = true
		_tam_previo = size
	elif what == NOTIFICATION_VISIBILITY_CHANGED:
		_pedir_render = true
		_pedir_fijo = true
	elif what == NOTIFICATION_MOUSE_EXIT:
		_dentro = false
		_sup.queue_redraw()


func _gui_input(ev: InputEvent) -> void:
	if modelo == null:
		return
	if ev is InputEventMouseButton:
		var b := ev as InputEventMouseButton
		_raton = b.position
		if b.button_index == MOUSE_BUTTON_WHEEL_UP or b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if b.pressed:
				_zoom(1.2 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2, b.position)
			accept_event()
			return
		if b.button_index == MOUSE_BUTTON_MIDDLE:
			_paneando = b.pressed
			if b.pressed and b.double_click:
				centrar_en(a_mundo_destino(b.position))
			accept_event()
			return
		if b.button_index == MOUSE_BUTTON_LEFT or b.button_index == MOUSE_BUTTON_RIGHT:
			if b.pressed:
				grab_focus()
				if b.double_click and b.alt_pressed and b.button_index == MOUSE_BUTTON_LEFT:
					centrar_en(a_mundo_destino(b.position))
				elif _espacio or Input.is_key_pressed(KEY_SPACE):
					_paneando = true
					_pulsado = 0
				else:
					_pulsado = b.button_index
					pincel.emit(0, a_mundo(b.position), b.button_index)
			else:
				if _paneando and b.button_index == MOUSE_BUTTON_LEFT:
					_paneando = false
				elif _pulsado == b.button_index:
					_pulsado = 0
					pincel.emit(2, a_mundo(b.position), b.button_index)
			accept_event()
	elif ev is InputEventMouseMotion:
		var mo := ev as InputEventMouseMotion
		_raton = mo.position
		_dentro = true
		if _paneando:
			# arrastre directo (sin retraso): el destino y lo actual se mueven juntos
			_obj_origen += mo.relative
			_ajustado = false
			_limitar_destino()
			origen = _obj_origen
			escala = _obj_escala
			_pedir_render = true
			_pedir_fijo = true
			vista_cambiada.emit()
		elif _pulsado != 0:
			pincel.emit(1, a_mundo(mo.position), _pulsado)
		else:
			pincel.emit(3, a_mundo(mo.position), 0)
		_sup.queue_redraw()


func a_mundo_destino(p: Vector2) -> Vector2:
	return (p - _obj_origen) / _obj_escala


## Zoom hacia el cursor: la casilla que hay bajo el cursor sigue bajo el cursor.
func _zoom(f: float, centro: Vector2) -> void:
	var antes := a_mundo_destino(centro)
	_obj_escala *= f
	_limitar_destino()
	_obj_origen = centro - antes * _obj_escala
	_ajustado = false
	_limitar_destino()
	if not suavizado:
		escala = _obj_escala
		origen = _obj_origen
	_pedir_render = true
	_pedir_fijo = true


# ------------------------------------------------------------------ dibujo
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0f0a06"))
	_sup.queue_redraw()


func _dibujar_fijo(c: Control) -> void:
	if modelo == null:
		return
	var r := Rect2(origen, Vector2(modelo.ancho, modelo.alto) * escala)
	c.draw_rect(r, Estilo.LATON_OSCURO, false, 2.0)
	# cuadrícula cada 32 casillas
	if escala * 32.0 >= 26.0:
		var col := Color(0, 0, 0, 0.16)
		var paso := 32 if escala * 32.0 < 120.0 else 16
		var x := 0
		while x <= modelo.ancho:
			c.draw_line(a_pantalla(Vector2(x, 0)), a_pantalla(Vector2(x, modelo.alto)), col, 1.0)
			x += paso
		var z := 0
		while z <= modelo.alto:
			c.draw_line(a_pantalla(Vector2(0, z)), a_pantalla(Vector2(modelo.ancho, z)), col, 1.0)
			z += paso
	_dibujar_dispersion(c)
	# ríos
	for rio: Dictionary in modelo.rios:
		var ps: Array = rio.get("puntos", [])
		var ws: Array = rio.get("anchos", [])
		if ps.size() < 2:
			continue
		var linea := PackedVector2Array()
		for p: Array in ps:
			linea.append(a_pantalla(Vector2(float(p[0]), float(p[1]))))
		var ancho_px := maxf(2.0, (float(ws[0]) if not ws.is_empty() else 3.0) * escala * 0.8)
		c.draw_polyline(linea, Color("0e2a45", 0.85), ancho_px + 2.0, true)
		c.draw_polyline(linea, T.COLOR_RIO, ancho_px, true)
	for l: Dictionary in modelo.lagos:
		var pp: Array = l.get("pos", [0, 0, 0])
		var cp := a_pantalla(Vector2(float(pp[0]), float(pp[2])))
		c.draw_circle(cp, float(l.get("r", 4.0)) * escala, T.COLOR_LAGO)
		c.draw_arc(cp, float(l.get("r", 4.0)) * escala, 0.0, TAU, 40, Color("0e2a45", 0.8), 1.5, true)
	for cam: Dictionary in modelo.caminos:
		var ps2: Array = cam.get("puntos", [])
		if ps2.size() < 2:
			continue
		var l2 := PackedVector2Array()
		for p: Array in ps2:
			l2.append(a_pantalla(Vector2(float(p[0]), float(p[1]))))
		c.draw_polyline(l2, Color("4a3720", 0.9), maxf(1.5, float(cam.get("ancho", 2.0)) * escala * 0.6), true)
	for lg: Dictionary in modelo.lugares:
		var pl: Array = lg.get("pos", [0, 0])
		var cpl := a_pantalla(Vector2(float(pl[0]), float(pl[1])))
		c.draw_rect(Rect2(cpl - Vector2(4, 4), Vector2(8, 8)), Estilo.VINO)
		c.draw_rect(Rect2(cpl - Vector2(4, 4), Vector2(8, 8)), Estilo.LATON_CLARO, false, 1.5)


## Hierba alta y arbustos (grano verde oscuro) y rocas (grano gris) esparcidos con el pincel de Vida.
func _dibujar_dispersion(c: Control) -> void:
	var total := 0
	for id: String in modelo.disp:
		total += (modelo.disp[id] as PackedFloat32Array).size() / 6
	if total == 0:
		return
	var paso := maxi(1, ceili(float(total) / 5000.0))
	var vista := Rect2(Vector2(-8, -8), size + Vector2(16, 16))
	for id: String in modelo.disp:
		var roca := id.begins_with("roca") or id.contains("rock") or id.contains("boulder") or id.contains("stone")
		var a: PackedFloat32Array = modelo.disp[id]
		var col_a := Color(0.36, 0.35, 0.34, 0.95) if roca else Color(0.09, 0.27, 0.10, 0.85)
		var col_b := Color(0.60, 0.59, 0.57, 0.9) if roca else Color(0.20, 0.42, 0.15, 0.8)
		var i := 0
		while i < a.size():
			var q := a_pantalla(Vector2(a[i], a[i + 1]))
			if vista.has_point(q):
				var t := maxf(1.6, a[i + 3] * escala * (0.55 if roca else 0.4)) * (1.0 + 0.3 * float(paso > 1))
				c.draw_rect(Rect2(q - Vector2(t, t) * 0.5, Vector2(t, t)), col_a)
				c.draw_rect(Rect2(q - Vector2(t, t) * 0.5, Vector2(t * 0.55, t * 0.55)), col_b)
			i += 6 * paso


func _dibujar_sup(c: Control) -> void:
	if modelo == null:
		return
	if trazo.size() >= 2:
		var lt := PackedVector2Array()
		for p: Vector2 in trazo:
			lt.append(a_pantalla(p))
		c.draw_polyline(lt, trazo_color, 3.0, true)
	if circulo_previo.size() == 2:
		c.draw_arc(a_pantalla(circulo_previo[0]), float(circulo_previo[1]) * escala, 0.0, TAU, 48, trazo_color, 2.5, true)
	if rect_previo.size.x > 0.0:
		c.draw_rect(Rect2(a_pantalla(rect_previo.position), rect_previo.size * escala), trazo_color, false, 2.5)
	if mostrar_camara and camara_pos.x >= 0.0:
		var cc := a_pantalla(camara_pos)
		var dir := Vector2(sin(camara_yaw), cos(camara_yaw))
		c.draw_line(cc, cc - dir * 26.0, Color.WHITE, 2.0)
		c.draw_circle(cc, 5.0, Estilo.VINO)
		c.draw_arc(cc, 5.0, 0.0, TAU, 16, Color.WHITE, 1.5)
	if cursor_activo and _dentro and not _paneando:
		var rp := radio * escala
		c.draw_arc(_raton, rp, 0.0, TAU, 56, Color(0, 0, 0, 0.7), 4.0, true)
		c.draw_arc(_raton, rp, 0.0, TAU, 56, color_cursor, 2.0, true)
		c.draw_arc(_raton, rp * clampf(dureza * 0.9, 0.05, 1.0), 0.0, TAU, 40, Color(color_cursor, 0.5), 1.0, true)
		c.draw_circle(_raton, 2.0, color_cursor)
	# regla de escala
	var largo_c := 32.0
	while largo_c * escala < 70.0:
		largo_c *= 2.0
	var y := size.y - 18.0
	var x0 := 14.0
	c.draw_line(Vector2(x0, y), Vector2(x0 + largo_c * escala, y), Color(0, 0, 0, 0.8), 5.0)
	c.draw_line(Vector2(x0, y), Vector2(x0 + largo_c * escala, y), Estilo.PERGAMINO, 2.0)
	var metros := largo_c * 1.5
	var txt := "%d casillas (%s)" % [int(largo_c), ("%d m" % int(metros)) if metros < 1000.0 else ("%.1f km" % (metros / 1000.0))]
	c.draw_string(Estilo.fuente_ui, Vector2(x0, y - 6.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Estilo.PERGAMINO)
