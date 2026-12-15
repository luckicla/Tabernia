extends Node3D
## Cámara de la mesa. Modos:
##  cenital  vista 2D desde arriba (ortográfica), por defecto
##  libre    vista 3D orbital
##  seguir   orbital pegada a mi ficha
##  tercera  por detrás y encima de mi ficha, con colisión contra muros
##  primera  desde los ojos de mi ficha
## Rueda = zoom, botón central = desplazar, derecho = desplazar (cenital) o girar (libre/seguir), Alt + izquierdo = girar.
## En tercera y primera: ratón para mirar (capturado con clic derecho mantenido o con Alt como interruptor), Q/E giran con teclado.
## Todos los cambios de modo son transiciones suaves (también entre ortográfica y perspectiva).

const MODOS: Array[String] = ["cenital", "libre", "seguir", "tercera", "primera"]
const DIST_ORTO: float = 80.0
const CAPA_MUNDO: int = 4
const ALTURA_OJOS: float = 1.12   ## 1,7 m con 1 casilla = 1,5 m
const ALTURA_HOMBRO: float = 0.95

var modo: String = "cenital"
var objetivo: Vector3 = Vector3.ZERO
var limites: Rect2 = Rect2(0.0, 0.0, 24.0, 16.0)
var zoom: float = 18.0
var zoom_min: float = 3.0
var zoom_max: float = 40.0
var camara: Camera3D = Camera3D.new()
## Callable(x, z) -> float: altura del terreno, para que la cámara en tercera persona no se hunda.
var altura_fn: Callable = Callable()
var dist_tercera: float = 3.0
var capturado: bool = false
## Ajustes de la cámara (ventana Ajustes > Cámara).
var vel_factor: float = 1.0
var sens_factor: float = 1.0
var invertir_y: bool = false
var suavizado: float = 1.0
var fov_tercera: float = 62.0
var zoom_max_fijo: float = 0.0    ## 0 = según el tamaño del mapa

var _obj_act: Vector3 = Vector3.ZERO
var _yaw_act: float = 0.0
var _pitch_act: float = 0.0
var _zoom_act: float = 18.0
var _yaw_dest: float = 0.0
var _pitch_dest: float = 0.0
var _yaw_libre: float = 0.78
var _pitch_libre: float = 0.96
var _dist_act: float = DIST_ORTO
var _fov_act: float = 13.0
var _en_perspectiva: bool = false   # true mientras dura la transición desde/hacia ortográfica
var _trans: float = 0.0
var _col_dist: float = 99.0
var _paneando: bool = false
var _rotando: bool = false
var _latch: bool = false


func _init() -> void:
	camara.near = 0.05
	camara.far = 400.0
	camara.fov = 45.0
	add_child(camara)
	poner_modo("cenital", true)


func _ready() -> void:
	camara.current = true


func _exit_tree() -> void:
	_capturar(false)


func _es_orto() -> bool:
	return modo == "cenital"


func _orbital() -> bool:
	return modo == "libre" or modo == "seguir"


func caminando() -> bool:
	return modo == "tercera" or modo == "primera"


## Dirección horizontal hacia donde mira la cámara (y su derecha) para mover a la ficha.
func adelante() -> Vector3:
	return Vector3(-sin(_yaw_dest), 0.0, -cos(_yaw_dest))


func derecha() -> Vector3:
	return Vector3(cos(_yaw_dest), 0.0, -sin(_yaw_dest))


func yaw() -> float:
	return _yaw_act


func poner_modo(m: String, inmediato: bool = false) -> void:
	if m == "iso":
		m = "libre"
	if not MODOS.has(m):
		return
	var antes: String = modo
	if antes == "libre" or antes == "seguir":
		_yaw_libre = _yaw_dest
		_pitch_libre = _pitch_dest
	modo = m
	match m:
		"cenital":
			_yaw_dest = 0.0
			_pitch_dest = deg_to_rad(90.0)
		"libre", "seguir":
			_yaw_dest = _yaw_libre
			_pitch_dest = _pitch_libre
		"tercera":
			_pitch_dest = deg_to_rad(24.0) if antes != "primera" else clampf(_pitch_dest, -0.3, 1.2)
			if antes == "cenital" or antes == "libre" or antes == "seguir":
				_yaw_dest = _yaw_dest   # se conserva el giro actual: la cámara ya mira desde ahí
		"primera":
			_pitch_dest = 0.0 if antes != "tercera" else clampf(-_pitch_dest * 0.4, -0.5, 0.5)
	if not caminando():
		_latch = false
		_capturar(false)
	if antes != m:
		_trans = 0.9
		if antes == "cenital" and m != "cenital":
			_en_perspectiva = true
			_fov_act = _fov_equivalente()
			_dist_act = DIST_ORTO
		elif m == "cenital":
			_en_perspectiva = true
	if inmediato:
		_yaw_act = _yaw_dest
		_pitch_act = _pitch_dest
		_obj_act = objetivo
		_zoom_act = zoom
		_trans = 0.0
		_en_perspectiva = false
		_dist_act = _dist_objetivo()
		_fov_act = _fov_objetivo()
	_aplicar()


func encuadrar(ancho: int, alto: int) -> void:
	limites = Rect2(0.0, 0.0, float(ancho), float(alto))
	objetivo = Vector3(ancho * 0.5, 0.0, alto * 0.5)
	zoom_max = maxf(float(maxi(ancho, alto)) * 1.4, 8.0) if zoom_max_fijo <= 0.0 else zoom_max_fijo
	zoom = clampf(float(alto) + 3.0, zoom_min, zoom_max)
	_obj_act = objetivo
	_zoom_act = zoom
	_aplicar()


func punto_suelo(pos: Vector2) -> Variant:
	var o: Vector3 = camara.project_ray_origin(pos)
	var n: Vector3 = camara.project_ray_normal(pos)
	return Plane(Vector3.UP, 0.0).intersects_ray(o, n)


func _limitar() -> void:
	if caminando():
		return
	objetivo.x = clampf(objetivo.x, limites.position.x, limites.end.x)
	objetivo.z = clampf(objetivo.z, limites.position.y, limites.end.y)
	objetivo.y = 0.0


func _fov_equivalente() -> float:
	return rad_to_deg(2.0 * atan(_zoom_act / (2.0 * DIST_ORTO)))


func _dist_objetivo() -> float:
	match modo:
		"cenital": return DIST_ORTO
		"tercera": return dist_tercera
		"primera": return 0.0
	return _zoom_act * 1.4


func _fov_objetivo() -> float:
	match modo:
		"cenital": return _fov_equivalente()
		"tercera": return fov_tercera
		"primera": return 75.0
	return 45.0


func _aplicar() -> void:
	var b := Basis.from_euler(Vector3(-_pitch_act, _yaw_act, 0.0), EULER_ORDER_YXZ)
	var d: float = _dist_act
	if modo == "tercera" and is_inside_tree():
		d = _distancia_libre(b, d)
	var pos: Vector3 = _obj_act + b * Vector3(0.0, 0.0, d)
	if modo == "tercera" and altura_fn.is_valid():
		pos.y = maxf(pos.y, float(altura_fn.call(pos.x, pos.z)) + 0.25)
	camara.transform = Transform3D(b, pos)
	if _es_orto() and not _en_perspectiva:
		camara.projection = Camera3D.PROJECTION_ORTHOGONAL
		camara.size = _zoom_act
	else:
		camara.projection = Camera3D.PROJECTION_PERSPECTIVE
		camara.fov = clampf(_fov_act, 1.0, 120.0)


## Acorta la distancia de la cámara de tercera persona si hay un muro u objeto entre la ficha y la cámara.
func _distancia_libre(b: Basis, d: float) -> float:
	var desde: Vector3 = _obj_act
	var hacia: Vector3 = _obj_act + b * Vector3(0.0, 0.0, d + 0.25)
	var q := PhysicsRayQueryParameters3D.create(desde, hacia, CAPA_MUNDO)
	var r: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	var lim: float = d
	if not r.is_empty():
		lim = maxf(((r["position"] as Vector3) - desde).length() - 0.2, 0.15)
	lim = minf(lim, d)
	if lim < _col_dist:
		_col_dist = lim
	else:
		_col_dist = minf(lerpf(_col_dist, lim, 0.12), d)
	return _col_dist


func _process(delta: float) -> void:
	_teclado(delta)
	_limitar()
	if _trans > 0.0:
		_trans = maxf(_trans - delta, 0.0)
	var vel_t: float = (9.0 if _trans > 0.0 else 14.0) / maxf(suavizado, 0.2)
	var k: float = 1.0 - exp(-vel_t * delta)
	var k_obj: float = k
	var k_mirar: float = k
	if caminando():
		k_obj = k if _trans > 0.0 else 1.0 - exp(-40.0 * delta)
		k_mirar = k if _trans > 0.0 else 1.0 - exp(-45.0 * delta)
	_obj_act = _obj_act.lerp(objetivo, k_obj)
	_yaw_act = lerp_angle(_yaw_act, _yaw_dest, k_mirar)
	_pitch_act = lerpf(_pitch_act, _pitch_dest, k_mirar)
	_zoom_act = lerpf(_zoom_act, zoom, k)
	var d_obj: float = _dist_objetivo()
	var f_obj: float = _fov_objetivo()
	if _es_orto() and not _en_perspectiva:
		_dist_act = DIST_ORTO
		_fov_act = f_obj
	else:
		_dist_act = lerpf(_dist_act, d_obj, k)
		_fov_act = lerpf(_fov_act, f_obj, k)
		if _es_orto() and absf(_fov_act - f_obj) < 0.12 and absf(_dist_act - DIST_ORTO) < 0.6:
			_en_perspectiva = false
			_dist_act = DIST_ORTO
	_aplicar()


func _capturar(si: bool) -> void:
	if si == capturado:
		return
	capturado = si
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if si else Input.MOUSE_MODE_VISIBLE


## true si el ratón está sobre un elemento de la interfaz que lo recoge (la rueda y los clics no son del mapa).
func _sobre_ui() -> bool:
	if not is_inside_tree():
		return false
	var h := get_viewport().gui_get_hovered_control()
	return h != null and h.mouse_filter != Control.MOUSE_FILTER_IGNORE and h.is_visible_in_tree()


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and _sobre_ui():
		return
	if ev is InputEventKey:
		var k := ev as InputEventKey
		if caminando() and k.pressed and not k.echo:
			if k.keycode == KEY_ALT:
				_latch = not _latch
				_capturar(_latch)
			elif k.keycode == KEY_ESCAPE and capturado:
				_latch = false
				_capturar(false)
		return
	if ev is InputEventMouseButton:
		var b := ev as InputEventMouseButton
		match b.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if b.pressed:
					_rueda(0.9)
			MOUSE_BUTTON_WHEEL_DOWN:
				if b.pressed:
					_rueda(1.1)
			MOUSE_BUTTON_MIDDLE:
				_paneando = b.pressed and modo == "cenital"
			MOUSE_BUTTON_RIGHT:
				if caminando():
					_capturar(b.pressed or _latch)
				elif _orbital():
					_rotando = b.pressed
				else:
					_paneando = b.pressed
			MOUSE_BUTTON_LEFT:
				_rotando = b.pressed and b.alt_pressed and _orbital()
	elif ev is InputEventMouseMotion:
		var m := ev as InputEventMouseMotion
		if caminando():
			if capturado:
				_yaw_dest -= m.relative.x * 0.0028 * sens_factor
				var lo: float = deg_to_rad(-80.0) if modo == "primera" else deg_to_rad(-12.0)
				var hi: float = deg_to_rad(80.0) if modo == "primera" else deg_to_rad(72.0)
				_pitch_dest = clampf(_pitch_dest + m.relative.y * 0.0028 * sens_factor * (-1.0 if invertir_y else 1.0), lo, hi)
		elif _rotando and _orbital():
			_yaw_dest -= m.relative.x * 0.006 * sens_factor
			_pitch_dest = clampf(_pitch_dest + m.relative.y * 0.006 * sens_factor * (-1.0 if invertir_y else 1.0), deg_to_rad(20.0), deg_to_rad(85.0))
		elif _paneando:
			var a: Variant = punto_suelo(m.position - m.relative)
			var c: Variant = punto_suelo(m.position)
			if a != null and c != null:
				objetivo += (a as Vector3) - (c as Vector3)
				_limitar()
				_obj_act = objetivo
				_aplicar()


func _rueda(f: float) -> void:
	if modo == "tercera":
		dist_tercera = clampf(dist_tercera * f, 1.1, 7.0)
	elif modo != "primera":
		zoom = clampf(zoom * f, zoom_min, zoom_max)


## Mover la cámara con WASD/flechas y girar con Q/E (cenital y libre), sin escribir en un campo de texto.
## En tercera y primera WASD lo gestiona la mesa (mueve la ficha); aquí solo giran Q/E.
func _teclado(delta: float) -> void:
	var foco := get_viewport().gui_get_focus_owner()
	if foco is LineEdit or foco is TextEdit:
		return
	if caminando():
		if Input.is_key_pressed(KEY_Q): _yaw_dest += 1.8 * delta
		if Input.is_key_pressed(KEY_E): _yaw_dest -= 1.8 * delta
		return
	if modo == "seguir":
		return
	var d := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): d.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): d.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): d.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): d.x += 1.0
	var vel := zoom * 0.9 * vel_factor * (2.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
	if d != Vector2.ZERO:
		var yaw := _yaw_act if _orbital() else 0.0
		var v := Vector2(d.x, d.y).normalized().rotated(-yaw) * vel * delta
		objetivo += Vector3(v.x, 0.0, v.y)
		_limitar()
	if _orbital():
		if Input.is_key_pressed(KEY_Q): _yaw_libre -= 1.6 * delta; _yaw_dest = _yaw_libre
		if Input.is_key_pressed(KEY_E): _yaw_libre += 1.6 * delta; _yaw_dest = _yaw_libre
