extends Node3D
## Cámara de la mesa. Modos: cenital (ortográfica), iso (ortográfica 45/35), libre y seguir (perspectiva orbital).
## Rueda = zoom, botón central = desplazar, derecho = desplazar (cenital/iso) o girar (libre/seguir), Alt + izquierdo = girar.

const MODOS: Array[String] = ["cenital", "iso", "libre", "seguir"]
const DIST_ORTO: float = 80.0

var modo: String = "iso"
var objetivo: Vector3 = Vector3.ZERO
var limites: Rect2 = Rect2(0.0, 0.0, 24.0, 16.0)
var zoom: float = 18.0
var zoom_min: float = 3.0
var zoom_max: float = 40.0
var camara: Camera3D = Camera3D.new()

var _obj_act: Vector3 = Vector3.ZERO
var _yaw_act: float = 0.0
var _pitch_act: float = 0.0
var _zoom_act: float = 18.0
var _yaw_dest: float = 0.0
var _pitch_dest: float = 0.0
var _yaw_libre: float = 0.52
var _pitch_libre: float = 0.96
var _paneando: bool = false
var _rotando: bool = false


func _init() -> void:
	camara.near = 0.1
	camara.far = 400.0
	camara.fov = 45.0
	add_child(camara)
	poner_modo("iso", true)


func _ready() -> void:
	camara.current = true


func _es_orto() -> bool:
	return modo == "cenital" or modo == "iso"


func _orbital() -> bool:
	return modo == "libre" or modo == "seguir"


func poner_modo(m: String, inmediato: bool = false) -> void:
	if not MODOS.has(m):
		return
	if _orbital():
		_yaw_libre = _yaw_dest
		_pitch_libre = _pitch_dest
	modo = m
	match m:
		"cenital":
			_yaw_dest = 0.0
			_pitch_dest = deg_to_rad(90.0)
		"iso":
			_yaw_dest = deg_to_rad(45.0)
			_pitch_dest = deg_to_rad(35.0)
		_:
			_yaw_dest = _yaw_libre
			_pitch_dest = _pitch_libre
	camara.projection = Camera3D.PROJECTION_ORTHOGONAL if _es_orto() else Camera3D.PROJECTION_PERSPECTIVE
	if inmediato:
		_yaw_act = _yaw_dest
		_pitch_act = _pitch_dest
		_obj_act = objetivo
		_zoom_act = zoom
	_aplicar()


func encuadrar(ancho: int, alto: int) -> void:
	limites = Rect2(0.0, 0.0, float(ancho), float(alto))
	objetivo = Vector3(ancho * 0.5, 0.0, alto * 0.5)
	zoom_max = maxf(float(maxi(ancho, alto)) * 1.4, 8.0)
	zoom = clampf(float(alto) + 3.0, zoom_min, zoom_max)
	_obj_act = objetivo
	_zoom_act = zoom
	_aplicar()


func punto_suelo(pos: Vector2) -> Variant:
	var o: Vector3 = camara.project_ray_origin(pos)
	var n: Vector3 = camara.project_ray_normal(pos)
	return Plane(Vector3.UP, 0.0).intersects_ray(o, n)


func _limitar() -> void:
	objetivo.x = clampf(objetivo.x, limites.position.x, limites.end.x)
	objetivo.z = clampf(objetivo.z, limites.position.y, limites.end.y)
	objetivo.y = 0.0


func _aplicar() -> void:
	var b := Basis.from_euler(Vector3(-_pitch_act, _yaw_act, 0.0), EULER_ORDER_YXZ)
	var d: float = DIST_ORTO if _es_orto() else _zoom_act * 1.4
	camara.transform = Transform3D(b, _obj_act + b * Vector3(0.0, 0.0, d))
	if _es_orto():
		camara.size = _zoom_act


func _process(delta: float) -> void:
	_teclado(delta)
	_limitar()
	var k: float = 1.0 - exp(-14.0 * delta)
	_obj_act = _obj_act.lerp(objetivo, k)
	_yaw_act = lerp_angle(_yaw_act, _yaw_dest, k)
	_pitch_act = lerpf(_pitch_act, _pitch_dest, k)
	_zoom_act = lerpf(_zoom_act, zoom, k)
	_aplicar()


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var b := ev as InputEventMouseButton
		match b.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if b.pressed:
					zoom = clampf(zoom * 0.9, zoom_min, zoom_max)
			MOUSE_BUTTON_WHEEL_DOWN:
				if b.pressed:
					zoom = clampf(zoom * 1.1, zoom_min, zoom_max)
			MOUSE_BUTTON_MIDDLE:
				_paneando = b.pressed and modo != "seguir"
			MOUSE_BUTTON_RIGHT:
				if _orbital():
					_rotando = b.pressed
				else:
					_paneando = b.pressed
			MOUSE_BUTTON_LEFT:
				_rotando = b.pressed and b.alt_pressed and _orbital()
	elif ev is InputEventMouseMotion:
		var m := ev as InputEventMouseMotion
		if _rotando and _orbital():
			_yaw_dest -= m.relative.x * 0.006
			_pitch_dest = clampf(_pitch_dest + m.relative.y * 0.006, deg_to_rad(20.0), deg_to_rad(85.0))
		elif _paneando:
			var a: Variant = punto_suelo(m.position - m.relative)
			var c: Variant = punto_suelo(m.position)
			if a != null and c != null:
				objetivo += (a as Vector3) - (c as Vector3)
				_limitar()
				_obj_act = objetivo
				_aplicar()


## Mover la cámara con WASD/flechas y girar con Q/E (en cualquier modo menos "seguir"), sin escribir en un campo de texto.
func _teclado(delta: float) -> void:
	if modo == "seguir" or get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit:
		return
	var d := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): d.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): d.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): d.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): d.x += 1.0
	var vel := zoom * 0.9 * (2.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
	if d != Vector2.ZERO:
		var yaw := _yaw_act if _orbital() or modo == "iso" else 0.0
		var v := Vector2(d.x, d.y).normalized().rotated(-yaw) * vel * delta
		objetivo += Vector3(v.x, 0.0, v.y)
		_limitar()
	if _orbital():
		if Input.is_key_pressed(KEY_Q): _yaw_libre -= 1.6 * delta; _yaw_dest = _yaw_libre
		if Input.is_key_pressed(KEY_E): _yaw_libre += 1.6 * delta; _yaw_dest = _yaw_libre
