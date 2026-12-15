extends Node3D
## Mesa 3D: suelo con fondo y cuadrícula, fichas, cámara, niebla y marcas. Casilla = 1 unidad; la casilla c tiene su centro en (c.x+0.5, 0, c.y+0.5).

signal casilla_pulsada(c: Vector2i, boton: int)
signal ficha_pulsada(id: String)
signal ficha_movida(id: String, c: Vector2i)
signal ficha_encima(id: String)
signal marca_creada(d: Dictionary)
signal ping_creado(c: Vector2)
signal niebla_cambiada(reveladas: PackedByteArray)
signal herramienta_cambiada(nombre: String)
## Mi ficha anda (primera y tercera persona): como mucho 10 veces por segundo. Al soltar sale ficha_movida.
signal ficha_andando(id: String, pos: Vector3)

const CamaraMesa := preload("res://scripts/mesa/camara.gd")
const FichaMesa := preload("res://scripts/mesa/ficha.gd")
const NieblaMesa := preload("res://scripts/mesa/niebla.gd")
const MarcasMesa := preload("res://scripts/mesa/marcas.gd")
const CAPA_MUNDO: int = 4          ## colisiones de muros y objetos que crea mundo.gd
const VEL_ANDAR: float = 2.4       ## casillas por segundo (3,6 m/s)
const VEL_CORRER: float = 4.6
const RADIO_CUERPO: float = 0.2
const ALTO_CUERPO: float = 1.1

const SHADER_SUELO := """
shader_type spatial;
uniform sampler2D fondo : source_color, filter_linear_mipmap, repeat_disable;
uniform bool hay_fondo = false;
uniform vec2 celdas = vec2(24.0, 16.0);
uniform vec4 base : source_color = vec4(0.227, 0.173, 0.11, 1.0);
uniform vec4 tinta : source_color = vec4(0.169, 0.106, 0.055, 1.0);
uniform float opacidad_rejilla = 0.35;
void fragment() {
	vec3 t = texture(fondo, UV).rgb;
	vec3 c = hay_fondo ? t : base.rgb;
	vec2 g = UV * celdas;
	vec2 w = max(fwidth(g), vec2(0.0001));
	vec2 f = abs(fract(g - 0.5) - 0.5) / w;
	float linea = 1.0 - clamp(min(f.x, f.y), 0.0, 1.0);
	vec3 col = mix(c, tinta.rgb, linea * opacidad_rejilla);
	vec2 e = min(g, celdas - g);
	float borde = 1.0 - smoothstep(0.0, 0.07, min(e.x, e.y));
	col = mix(col, vec3(0.012, 0.007, 0.003), borde);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
"""

var ancho: int = 24
var alto: int = 16
var casilla_m: float = 1.5:
	set(v):
		casilla_m = v
		marcas.casilla_m = v
var es_master: bool = false:
	set(v):
		es_master = v
		niebla.vista_master = v
		_refrescar_todas()
var puede_mover: Callable = func(_id: String) -> bool: return false
var mi_ficha: String = "":
	set(v):
		mi_ficha = v
		_refrescar_todas()
var herramienta: String = "seleccionar":
	set(v):
		if v == herramienta:
			return
		_cancelar()
		if herramienta == "medir":
			marcas.quitar_regla()
		herramienta = v
		herramienta_cambiada.emit(v)
var modo: String = "cenital"
## El master puede bloquear el movimiento libre (WASD en primera y tercera persona). El master siempre puede andar.
var movimiento_libre: bool = true
## Cómo ve cada jugador las fichas en su cliente: "standee", "incrustado" o "ambos".
var estilo_ficha: String = "ambos":
	set(v):
		if not ["standee", "incrustado", "ambos"].has(v):
			return
		estilo_ficha = v
		for f: FichaMesa in fichas.values():
			f.estilo_ficha = v
## El Mundo construido (mundo.gd): se detecta solo al añadirlo como hijo; también se puede asignar.
var mundo: Node = null

var fichas: Dictionary = {}
var camara: CamaraMesa = CamaraMesa.new()
var niebla: NieblaMesa = NieblaMesa.new()
var marcas: MarcasMesa = MarcasMesa.new()

var _suelo: MeshInstance3D = MeshInstance3D.new()
var _mat_suelo: ShaderMaterial = ShaderMaterial.new()
var _nodo_fichas: Node3D = Node3D.new()
var _cursor: MeshInstance3D = MeshInstance3D.new()
var _mat_cursor: StandardMaterial3D = StandardMaterial3D.new()

var _sel: String = ""
var _encima: String = ""
var _arr: FichaMesa = null
var _arr_off: Vector3 = Vector3.ZERO
var _arr_origen: Vector2i = Vector2i.ZERO
var _herr_activo: bool = false
var _ini: Vector2 = Vector2.ZERO
var _trazo: Array = []
var _niebla_cambio: bool = false
var _ultima_celda: Vector2i = Vector2i(-1, -1)
var _der_ini: Vector2 = Vector2.ZERO
var _der_ok: bool = false
var _cuerpo: CharacterBody3D = CharacterBody3D.new()
var _andando: bool = false
var _se_movio: bool = false
var _ocioso: float = 0.0
var _t_emit: float = 0.0
var _ult_emit: Vector3 = Vector3.ZERO
var _origen_paseo: Vector2i = Vector2i.ZERO
var _y_paseo: float = 0.0
var _yaw_vis: float = 99.0


func _init() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0d0805")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.56, 0.5)
	env.ambient_light_energy = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var luz := DirectionalLight3D.new()
	luz.light_color = Color(1.0, 0.9, 0.74)
	luz.light_energy = 0.8
	luz.shadow_enabled = false
	luz.rotation_degrees = Vector3(-62.0, -35.0, 0.0)
	add_child(luz)

	var sh := Shader.new()
	sh.code = SHADER_SUELO
	_mat_suelo.shader = sh
	_suelo.material_override = _mat_suelo
	add_child(_suelo)
	add_child(niebla)
	add_child(marcas)
	add_child(_nodo_fichas)

	_mat_cursor.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_cursor.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_cursor.albedo_color = Color(1.0, 1.0, 1.0, 0.25)
	_mat_cursor.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_cursor.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_mat_cursor.render_priority = 2
	var qc := QuadMesh.new()
	qc.size = Vector2(1.0, 1.0)
	_cursor.mesh = qc
	_cursor.material_override = _mat_cursor
	_cursor.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_cursor.visible = false
	add_child(_cursor)

	_cuerpo.collision_layer = 0
	_cuerpo.collision_mask = CAPA_MUNDO
	_cuerpo.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var cap := CapsuleShape3D.new()
	cap.radius = RADIO_CUERPO
	cap.height = ALTO_CUERPO
	var cs := CollisionShape3D.new()
	cs.shape = cap
	_cuerpo.add_child(cs)
	add_child(_cuerpo)
	camara.altura_fn = Callable(self, "_altura")
	add_child(camara)
	configurar(24, 16, null)
	modo_camara("cenital")
	child_entered_tree.connect(_al_entrar_hijo)


func _al_entrar_hijo(n: Node) -> void:
	if mundo == null and n.has_method("altura_en") and n.has_method("golpear"):
		mundo = n
		_suelo.position.y = -0.03   # el suelo pintado del mundo queda por encima (sin parpadeos)


func _altura(x: float, z: float) -> float:
	if mundo != null and is_instance_valid(mundo):
		return float(mundo.call("altura_en", x, z))
	return 0.0


func _process(_delta: float) -> void:
	var f: FichaMesa = fichas.get(mi_ficha)
	if f != null:
		match modo:
			"seguir":
				camara.objetivo = f.position
			"tercera":
				camara.objetivo = f.position + Vector3(0.0, CamaraMesa.ALTURA_HOMBRO * maxf(f.tam, 1.0), 0.0)
			"primera":
				camara.objetivo = f.ojos()
	var yaw: float = camara.yaw()
	if absf(yaw - _yaw_vis) > 0.004:
		_yaw_vis = yaw
		for g: FichaMesa in fichas.values():
			g.orientar(yaw)


## Posición de la vista en casillas (para "forzar cámara").
func centro_vista() -> Vector2:
	return Vector2(camara.objetivo.x, camara.objetivo.z)


# ---------- andar por el mapa (primera y tercera persona) ----------

func _teclas() -> Vector2:
	var foco := get_viewport().gui_get_focus_owner()
	if foco is LineEdit or foco is TextEdit or foco is SpinBox:
		return Vector2.ZERO
	var d := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): d.y += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): d.y -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): d.x += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): d.x -= 1.0
	return d


func _puede_andar() -> bool:
	if not (movimiento_libre or es_master):
		return false
	return puede_mover.is_valid() and bool(puede_mover.call(mi_ficha))


func _physics_process(dt: float) -> void:
	if not camara.caminando():
		return
	var f: FichaMesa = fichas.get(mi_ficha)
	if f == null or _arr != null:
		return
	var d: Vector2 = _teclas() if _puede_andar() else Vector2.ZERO
	if d == Vector2.ZERO:
		if _andando:
			_ocioso += dt
			if _ocioso > 0.28:
				_soltar_paseo(f)
		return
	_ocioso = 0.0
	if not _andando:
		_andando = true
		_se_movio = false
		_origen_paseo = f.casilla
		_y_paseo = f.position.y
		_t_emit = 0.1
		_ult_emit = Vector3(INF, 0.0, 0.0)
		f.poner_pos(f.position)
	var dir: Vector3 = (camara.adelante() * d.y + camara.derecha() * d.x).normalized()
	var vel: float = VEL_CORRER if Input.is_key_pressed(KEY_SHIFT) else VEL_ANDAR
	_cuerpo.global_position = Vector3(f.position.x, _y_paseo + ALTO_CUERPO * 0.5 + 0.02, f.position.z)
	_cuerpo.velocity = dir * vel
	_cuerpo.move_and_slide()
	var p: Vector3 = _cuerpo.global_position
	var m: float = RADIO_CUERPO + 0.05
	var x: float = clampf(p.x, m, float(ancho) - m)
	var z: float = clampf(p.z, m, float(alto) - m)
	_y_paseo = lerpf(_y_paseo, _altura(x, z), 1.0 - exp(-18.0 * dt))
	f.poner_pos(Vector3(x, _y_paseo, z))
	_t_emit += dt
	if _t_emit >= 0.1 and f.position.distance_to(_ult_emit) > 0.01:
		_t_emit = 0.0
		_ult_emit = f.position
		_se_movio = true
		ficha_andando.emit(f.id, f.position)


func _soltar_paseo(f: FichaMesa) -> void:
	_andando = false
	_ocioso = 0.0
	var c: Vector2i = _celda_libre(_limitar(f.celda_de(f.position), f.tam), f)
	f.mover_a(c, true)
	_refrescar(f)
	if _se_movio or c != _origen_paseo:
		ficha_movida.emit(f.id, c)
	_se_movio = false


func _libre_en(c: Vector2i, f: FichaMesa) -> bool:
	if mundo == null or not is_inside_tree():
		return true
	var cap := CapsuleShape3D.new()
	cap.radius = RADIO_CUERPO
	cap.height = ALTO_CUERPO
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = CAPA_MUNDO
	var centro: Vector3 = f.centro_de(c)
	q.transform = Transform3D(Basis.IDENTITY, centro + Vector3(0.0, ALTO_CUERPO * 0.5 + 0.05, 0.0))
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## La casilla más cercana a la posición actual en la que cabe la ficha (no dentro de un mueble o un muro).
func _celda_libre(c: Vector2i, f: FichaMesa) -> Vector2i:
	if _libre_en(c, f):
		return c
	var mejor: Vector2i = f.casilla
	var md: float = INF
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var cc := _limitar(c + Vector2i(dx, dy), f.tam)
			var dd: float = f.centro_de(cc).distance_to(f.position)
			if dd < md and _libre_en(cc, f):
				md = dd
				mejor = cc
	return mejor


# ---------- API: escena ----------

func configurar(p_ancho: int, p_alto: int, fondo: Texture2D) -> void:
	ancho = maxi(p_ancho, 1)
	alto = maxi(p_alto, 1)
	var pm := PlaneMesh.new()
	pm.size = Vector2(ancho, alto)
	_suelo.mesh = pm
	_suelo.position = Vector3(ancho * 0.5, -0.03 if mundo != null else 0.0, alto * 0.5)
	_mat_suelo.set_shader_parameter("celdas", Vector2(ancho, alto))
	_mat_suelo.set_shader_parameter("hay_fondo", fondo != null)
	if fondo != null:
		_mat_suelo.set_shader_parameter("fondo", fondo)
	niebla.configurar(ancho, alto)
	camara.encuadrar(ancho, alto)
	_refrescar_todas()


func poner_ficha(id: String, datos: Dictionary) -> void:
	if fichas.has(id):
		actualizar_ficha(id, datos)
		return
	var f := FichaMesa.new(id)
	_nodo_fichas.add_child(f)
	fichas[id] = f
	f.plano = modo == "cenital"
	f.altura_fn = Callable(self, "_altura")
	f.estilo_ficha = estilo_ficha
	f.orientar(camara.yaw())
	f.aplicar(datos, false)
	_refrescar(f)


func actualizar_ficha(id: String, datos: Dictionary) -> void:
	var f: FichaMesa = fichas.get(id)
	if f == null:
		poner_ficha(id, datos)
		return
	f.aplicar(datos, f != _arr)
	if f == _arr:
		f.arrastrar_a(f.position)
	_refrescar(f)


func textura_ficha(id: String, tex: Texture2D) -> void:
	var f: FichaMesa = fichas.get(id)
	if f != null:
		f.poner_textura(tex)


func textura_figura(id: String, tex: Texture2D) -> void:
	var f: FichaMesa = fichas.get(id)
	if f != null:
		f.poner_figura(tex)


## Movimiento suave de otra ficha que está andando (llega por la red con ficha_andando).
func mover_ficha_suave(id: String, pos: Vector3) -> void:
	var f: FichaMesa = fichas.get(id)
	if f == null or f == _arr or (id == mi_ficha and _andando):
		return
	var antes: Vector2i = f.casilla_vis
	f.ir_suave(pos)
	if f.casilla_vis != antes:
		_refrescar(f)


func quitar_ficha(id: String) -> void:
	var f: FichaMesa = fichas.get(id)
	if f == null:
		return
	if f == _arr:
		_arr = null
		_cursor.visible = false
	fichas.erase(id)
	f.queue_free()
	if _sel == id:
		_sel = ""
	if _encima == id:
		_encima = ""
		ficha_encima.emit("")


func mover_ficha(id: String, c: Vector2i) -> void:
	var f: FichaMesa = fichas.get(id)
	if f == null or f == _arr or (id == mi_ficha and _andando):
		return
	f.mover_a(c, true)
	_refrescar(f)


func seleccionar(id: String) -> void:
	_sel = id
	for f: FichaMesa in fichas.values():
		_estilo(f)


# ---------- API: cámara ----------

func modo_camara(m: String) -> void:
	if m == "iso":
		m = "libre"
	if not CamaraMesa.MODOS.has(m):
		return
	var antes: String = modo
	if _andando:
		var fa: FichaMesa = fichas.get(mi_ficha)
		if fa != null:
			_soltar_paseo(fa)
	modo = m
	var mia: FichaMesa = fichas.get(mi_ficha)
	if mia != null and (antes == "tercera" or antes == "primera") and not (m == "tercera" or m == "primera"):
		camara.objetivo = Vector3(mia.position.x, 0.0, mia.position.z)
	camara.poner_modo(m)
	for f: FichaMesa in fichas.values():
		f.poner_plano(m == "cenital")
	_refrescar_todas()


func mirar(c: Vector2i) -> void:
	camara.objetivo = Vector3(c.x + 0.5, 0.0, c.y + 0.5)


# ---------- API: marcas y niebla ----------

func poner_marca(d: Dictionary) -> void:
	marcas.agregar(d)


func borrar_marcas() -> void:
	marcas.borrar()


func mostrar_ping(c: Vector2, color: Variant = Color.WHITE) -> void:
	var col: Color = color if color is Color else Color.from_string(str(color), Color.WHITE)
	marcas.ping(c, col)


func poner_niebla(activa: bool, reveladas: PackedByteArray) -> void:
	niebla.poner(activa, reveladas)
	_refrescar_todas()


# ---------- visibilidad y estilo de fichas ----------

func _refrescar_todas() -> void:
	for f: FichaMesa in fichas.values():
		_refrescar(f)


func _refrescar(f: FichaMesa) -> void:
	var vis: bool = true
	var alfa: float = 1.0
	if bool(f.datos.get("oculto", false)):
		if es_master or f.id == mi_ficha:
			alfa = 0.45
		else:
			vis = false
	f.primera_persona = modo == "primera" and f.id == mi_ficha
	if not es_master and f.id != mi_ficha and not niebla.esta_revelada(f.casilla_vis):
		vis = false
	f.poner_visibilidad(vis, alfa)
	_estilo(f)


func _estilo(f: FichaMesa) -> void:
	f.resaltar(f.id == _encima, f.id == _sel)


# ---------- entrada ----------

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		if k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
			_cancelar()
			herramienta = "seleccionar"
	elif ev is InputEventMouseButton:
		var b := ev as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_RIGHT:
			if camara.caminando():
				return
			if b.pressed:
				_der_ini = b.position
				_der_ok = true
			elif _der_ok and b.position.distance_to(_der_ini) < 5.0:
				_der_ok = false
				var p: Variant = camara.punto_suelo(b.position)
				if p != null:
					casilla_pulsada.emit(_celda(p as Vector3), MOUSE_BUTTON_RIGHT)
		elif b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				if b.alt_pressed and (modo == "libre" or modo == "seguir"):
					return
				if camara.capturado:
					return
				_izq_pulsado(b.position)
			else:
				_izq_soltado(b.position)
	elif ev is InputEventMouseMotion:
		_movimiento((ev as InputEventMouseMotion).position)


func _celda(p: Vector3) -> Vector2i:
	return Vector2i(clampi(floori(p.x), 0, ancho - 1), clampi(floori(p.z), 0, alto - 1))


func _snap(p: Vector3) -> Vector2:
	var c: Vector2i = _celda(p)
	return Vector2(c.x + 0.5, c.y + 0.5)


func _libre(p: Vector3) -> Vector2:
	return Vector2(clampf(p.x, 0.0, ancho), clampf(p.z, 0.0, alto))


func _ficha_en(pos: Vector2) -> FichaMesa:
	var o: Vector3 = camara.camara.project_ray_origin(pos)
	var n: Vector3 = camara.camara.project_ray_normal(pos)
	var mejor: FichaMesa = null
	var mejor_t: float = INF
	for f: FichaMesa in fichas.values():
		if not f.visible:
			continue
		var c: Vector3 = f.centro_picking()
		var t: float = (c - o).dot(n)
		if t < 0.0:
			continue
		if (o + n * t - c).length() <= f.radio_picking() and t < mejor_t:
			mejor = f
			mejor_t = t
	return mejor


func _color_marca() -> Color:
	var f: FichaMesa = fichas.get(mi_ficha)
	return f.color if f != null else Color("c9a56a")


func _dict_marca(tipo: String, pts: Array) -> Dictionary:
	return {"tipo": tipo, "puntos": pts, "color": "#" + _color_marca().to_html(false), "autor": mi_ficha}


func _cancelar() -> void:
	if _arr != null:
		_arr.mover_a(_arr_origen, true)
		_arr = null
	_herr_activo = false
	_trazo.clear()
	_niebla_cambio = false
	marcas.quitar_previa()
	_cursor.visible = false


func _poner_cursor(c: Vector2i, col: Color) -> void:
	_cursor.position = Vector3(c.x + 0.5, 0.05, c.y + 0.5)
	_mat_cursor.albedo_color = col
	_cursor.visible = true


func _izq_pulsado(pos: Vector2) -> void:
	var p: Variant = camara.punto_suelo(pos)
	if herramienta == "seleccionar":
		var f: FichaMesa = _ficha_en(pos)
		if f != null:
			seleccionar(f.id)
			ficha_pulsada.emit(f.id)
			if p != null and not camara.caminando() and puede_mover.is_valid() and bool(puede_mover.call(f.id)):
				_arr = f
				_arr_origen = f.casilla
				_arr_off = f.position - (p as Vector3)
				_arr_off.y = 0.0
		else:
			seleccionar("")
			if p != null:
				casilla_pulsada.emit(_celda(p as Vector3), MOUSE_BUTTON_LEFT)
		return
	if p == null:
		return
	var q: Vector3 = p as Vector3
	match herramienta:
		"medir":
			_ini = _snap(q)
			_herr_activo = true
			marcas.mostrar_regla(_ini, _ini)
		"circulo", "cono", "linea", "cubo":
			_ini = _snap(q)
			_herr_activo = true
		"dibujar":
			var l: Vector2 = _libre(q)
			_trazo = [[l.x, l.y]]
			_herr_activo = true
		"ping":
			var l2: Vector2 = _libre(q)
			ping_creado.emit(l2)
			marcas.ping(l2, _color_marca())
		"niebla_revelar", "niebla_tapar":
			if es_master:
				_herr_activo = true
				_niebla_cambio = false
				_ultima_celda = Vector2i(-1, -1)
				_pintar(q)
		"enemigo":
			casilla_pulsada.emit(_celda(q), MOUSE_BUTTON_LEFT)


func _pintar(p: Vector3) -> void:
	var c: Vector2i = _celda(p)
	if c == _ultima_celda:
		return
	_ultima_celda = c
	if niebla.pintar(c, herramienta == "niebla_revelar"):
		_niebla_cambio = true
		_refrescar_todas()


func _movimiento(pos: Vector2) -> void:
	var p: Variant = camara.punto_suelo(pos)
	if _arr != null:
		if p != null:
			_arr.arrastrar_a((p as Vector3) + _arr_off)
			var c: Vector2i = _arr.celda_de(_arr.position)
			_poner_cursor(_limitar(c, _arr.tam), Color(1.0, 1.0, 1.0, 0.25))
		return
	if _herr_activo and p != null:
		var q: Vector3 = p as Vector3
		match herramienta:
			"medir":
				marcas.mostrar_regla(_ini, _snap(q))
			"circulo", "cono", "linea", "cubo":
				var e: Vector2 = _snap(q)
				marcas.mostrar_previa(_dict_marca(herramienta, [[_ini.x, _ini.y], [e.x, e.y]]))
			"dibujar":
				var l: Vector2 = _libre(q)
				var ult: Array = _trazo[_trazo.size() - 1]
				if Vector2(ult[0], ult[1]).distance_to(l) > 0.2 and _trazo.size() < 400:
					_trazo.append([snappedf(l.x, 0.01), snappedf(l.y, 0.01)])
					marcas.mostrar_previa(_dict_marca("trazo", _trazo))
			"niebla_revelar", "niebla_tapar":
				_pintar(q)
	if p != null:
		var qq: Vector3 = p as Vector3
		if herramienta == "niebla_revelar" or herramienta == "niebla_tapar" or herramienta == "enemigo":
			_poner_cursor(_celda(qq), Color(1.0, 1.0, 1.0, 0.2))
		elif not _herr_activo:
			_cursor.visible = false
	# resaltado al pasar el ratón
	var f: FichaMesa = _ficha_en(pos) if herramienta == "seleccionar" else null
	var id: String = f.id if f != null else ""
	if id != _encima:
		var viejo: FichaMesa = fichas.get(_encima)
		_encima = id
		if viejo != null:
			_estilo(viejo)
		if f != null:
			_estilo(f)
		ficha_encima.emit(id)


func _limitar(c: Vector2i, t: float) -> Vector2i:
	var m: int = ceili(t)
	return Vector2i(clampi(c.x, 0, maxi(ancho - m, 0)), clampi(c.y, 0, maxi(alto - m, 0)))


func _izq_soltado(pos: Vector2) -> void:
	if _arr != null:
		var f: FichaMesa = _arr
		_arr = null
		_cursor.visible = false
		var c: Vector2i = _limitar(f.celda_de(f.position), f.tam)
		f.mover_a(c, true)
		_refrescar(f)
		if c != _arr_origen:
			ficha_movida.emit(f.id, c)
		return
	if not _herr_activo:
		return
	_herr_activo = false
	var p: Variant = camara.punto_suelo(pos)
	match herramienta:
		"circulo", "cono", "linea", "cubo":
			marcas.quitar_previa()
			if p != null:
				var e: Vector2 = _snap(p as Vector3)
				if e.distance_to(_ini) >= 0.5:
					var d: Dictionary = _dict_marca(herramienta, [[_ini.x, _ini.y], [e.x, e.y]])
					marcas.agregar(d)
					marca_creada.emit(d)
		"dibujar":
			marcas.quitar_previa()
			if _trazo.size() >= 2:
				var d2: Dictionary = _dict_marca("trazo", _trazo.duplicate(true))
				marcas.agregar(d2)
				marca_creada.emit(d2)
			_trazo.clear()
		"niebla_revelar", "niebla_tapar":
			if _niebla_cambio:
				_niebla_cambio = false
				niebla_cambiada.emit(niebla.reveladas.duplicate())
