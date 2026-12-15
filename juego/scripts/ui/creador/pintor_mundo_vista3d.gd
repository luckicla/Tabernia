extends Control
## Vista 3D del Pintor de mundos: un Mundo real (el mismo de la partida: cielo, agua, bosques, lagos) en su propio SubViewport,
## con cámara orbital (botón derecho girar, central mover, rueda zoom, WASD mover) y el cursor circular del pincel pegado al suelo.
## Emite pincel(estado, pos, boton) igual que la vista 2D (pos en casillas).

const PM := preload("res://scripts/mundo/pintor_mundo.gd")
const MUNDO := preload("res://scripts/mundo/mundo.gd")
const TERRENO := preload("res://scripts/mundo/terreno.gd")
const GEN := preload("res://scripts/mundo/generador.gd")

signal pincel(estado: int, pos: Vector2, boton: int)
signal camara_movida

var modelo: PM = null
var mundo: Node3D = null
var terreno: Node3D = null
var cam: Camera3D = null
var vp: SubViewport = null
var datos: Dictionary = {}

var foco := Vector3(64, 0, 64)
var dist := 120.0
var yaw := 0.6
var elev := 0.85            ## ángulo sobre el horizonte (rad)
var radio := 10.0
var dureza := 0.7
var color_cursor := Color("e0c48a")
var cursor_activo := true
var calidad := 1

var _anillo: MeshInstance3D
var _mat_anillo: StandardMaterial3D
var _raton := Vector2.ZERO
var _giro := false
var _paneo := false
var _pulsado := 0
var _pos_cursor := Vector3(-1, 0, -1)
var _dentro := false
var _veg_pendiente := false


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK


func montar(m: PM, cal: int = 1) -> void:
	modelo = m
	calidad = cal
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cont.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(cont)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.handle_input_locally = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_DISABLED
	cont.add_child(vp)
	mundo = MUNDO.new()
	mundo.name = "Mundo"
	vp.add_child(mundo)
	datos = {"ambiente": {"hora": 15.0, "cielo": "", "niebla": 0.0, "interior": false}, "lagos": [], "objetos": [], "luces": [], "caminos": []}
	mundo.construir(datos, m.ancho, m.alto)
	terreno = TERRENO.new()
	mundo._n_extra.add_child(terreno)
	mundo._terreno = terreno
	mundo._amb.set("terreno", terreno)
	terreno.set_calidad(cal)
	var maxd := float(maxi(m.ancho, m.alto))
	terreno.poner_radio_vista([240.0, minf(maxd * 1.0, 560.0), minf(maxd * 1.15, 900.0)][clampi(cal, 0, 2)])
	m.vincular(terreno)
	cam = Camera3D.new()
	cam.name = "CamaraPintor"
	cam.near = 0.3
	cam.far = 6000.0
	cam.fov = 60.0
	vp.add_child(cam)
	cam.current = true
	_mat_anillo = StandardMaterial3D.new()
	_mat_anillo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_anillo.no_depth_test = true
	_mat_anillo.vertex_color_use_as_albedo = true
	_mat_anillo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_anillo.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_anillo.render_priority = 100
	_anillo = MeshInstance3D.new()
	_anillo.material_override = _mat_anillo
	_anillo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_anillo.extra_cull_margin = 4000.0
	vp.add_child(_anillo)
	foco = Vector3(m.ancho * 0.5, 0.0, m.alto * 0.5)
	dist = maxf(float(maxi(m.ancho, m.alto)) * 0.7, 60.0)
	_aplicar_camara()
	set_process(true)


func activa(v: bool) -> void:
	if vp != null:
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if v else SubViewport.UPDATE_DISABLED


func pos_camara() -> Vector3:
	return cam.global_position if cam != null else Vector3.ZERO


func _aplicar_camara() -> void:
	if cam == null:
		return
	foco.x = clampf(foco.x, 0.0, float(modelo.ancho))
	foco.z = clampf(foco.z, 0.0, float(modelo.alto))
	foco.y = modelo.alt_en(foco.x, foco.z)
	elev = clampf(elev, 0.03, 1.5)
	dist = clampf(dist, 3.0, float(maxi(modelo.ancho, modelo.alto)) * 2.2 + 80.0)
	var dir := Vector3(sin(yaw) * cos(elev), sin(elev), cos(yaw) * cos(elev))
	var p := foco + dir * dist
	var suelo := modelo.alt_en(p.x, p.z) + 1.6
	if p.y < suelo:
		p.y = suelo
	cam.global_position = p
	cam.look_at(foco + Vector3(0, 0.5, 0), Vector3.UP)
	camara_movida.emit()


## Cámara en primer plano a ras de suelo, mirando hacia yaw_grados (para capturas y pruebas).
func camara_suelo(pos: Vector2, yaw_grados: float, altura: float = 2.2) -> void:
	var h := modelo.alt_en(pos.x, pos.y)
	cam.global_position = Vector3(pos.x, h + altura, pos.y)
	var a := deg_to_rad(yaw_grados)
	cam.look_at(cam.global_position + Vector3(sin(a), -0.08, cos(a)) * 10.0, Vector3.UP)


func camara_aire(centro: Vector2, distancia: float, yaw_grados: float = 35.0, elevacion_grados: float = 52.0) -> void:
	foco = Vector3(centro.x, 0, centro.y)
	dist = distancia
	yaw = deg_to_rad(yaw_grados)
	elev = deg_to_rad(elevacion_grados)
	_aplicar_camara()


func _process(dt: float) -> void:
	if cam == null or not is_visible_in_tree():
		return
	if _dentro and not _giro and _pulsado == 0:
		var mov := Vector2.ZERO
		if Input.is_key_pressed(KEY_W):
			mov.y -= 1.0
		if Input.is_key_pressed(KEY_S):
			mov.y += 1.0
		if Input.is_key_pressed(KEY_A):
			mov.x -= 1.0
		if Input.is_key_pressed(KEY_D):
			mov.x += 1.0
		if mov != Vector2.ZERO and not Input.is_key_pressed(KEY_CTRL):
			var v := 0.6 * dist * dt * (2.5 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
			var f := Vector2(-sin(yaw), -cos(yaw))
			var r := Vector2(-f.y, f.x)
			var d := (f * -mov.y + r * mov.x) * v
			foco.x += d.x
			foco.z += d.y
			_aplicar_camara()


func _gui_input(ev: InputEvent) -> void:
	if cam == null:
		return
	if ev is InputEventMouseButton:
		var b := ev as InputEventMouseButton
		_raton = b.position
		if b.button_index == MOUSE_BUTTON_WHEEL_UP or b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if b.pressed:
				dist *= 0.87 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.87
				_aplicar_camara()
			accept_event()
			return
		if b.button_index == MOUSE_BUTTON_RIGHT:
			_giro = b.pressed
			accept_event()
			return
		if b.button_index == MOUSE_BUTTON_MIDDLE:
			_paneo = b.pressed
			accept_event()
			return
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				grab_focus()
				_pulsado = MOUSE_BUTTON_LEFT
				var p: Variant = _suelo_en(b.position)
				if p != null:
					pincel.emit(0, Vector2((p as Vector3).x, (p as Vector3).z), MOUSE_BUTTON_LEFT)
			elif _pulsado == MOUSE_BUTTON_LEFT:
				_pulsado = 0
				var p2: Variant = _suelo_en(b.position)
				var q: Vector2 = Vector2(_pos_cursor.x, _pos_cursor.z) if p2 == null else Vector2((p2 as Vector3).x, (p2 as Vector3).z)
				pincel.emit(2, q, MOUSE_BUTTON_LEFT)
			accept_event()
	elif ev is InputEventMouseMotion:
		var mo := ev as InputEventMouseMotion
		_raton = mo.position
		_dentro = true
		if _giro:
			yaw -= mo.relative.x * 0.006
			elev = clampf(elev + mo.relative.y * 0.005, 0.03, 1.5)
			_aplicar_camara()
		elif _paneo:
			var f := Vector2(-sin(yaw), -cos(yaw))
			var r := Vector2(-f.y, f.x)
			var d := (r * -mo.relative.x + f * mo.relative.y) * dist * 0.0016
			foco.x += d.x
			foco.z += d.y
			_aplicar_camara()
		else:
			var p: Variant = _suelo_en(mo.position)
			if p != null:
				_pos_cursor = p
				actualizar_anillo()
				if _pulsado != 0:
					pincel.emit(1, Vector2((p as Vector3).x, (p as Vector3).z), _pulsado)
				else:
					pincel.emit(3, Vector2((p as Vector3).x, (p as Vector3).z), 0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_dentro = false
		if _anillo != null:
			_anillo.visible = false


func _suelo_en(pos: Vector2) -> Variant:
	var o := cam.project_ray_origin(pos)
	var d := cam.project_ray_normal(pos)
	return terreno.rayo(o, d, float(maxi(modelo.ancho, modelo.alto)) * 3.0 + 400.0)


## Pinta el cursor circular sobre el suelo (anillo del radio y anillo interior de la dureza).
func actualizar_anillo() -> void:
	if _anillo == null or terreno == null:
		return
	if not cursor_activo or not _dentro:
		_anillo.visible = false
		return
	_anillo.visible = true
	var ancho_l := clampf(cam.global_position.distance_to(_pos_cursor) * 0.0035, 0.12, 1.4)
	var malla := ArrayMesh.new()
	_anadir_anillo(malla, radio, ancho_l, color_cursor)
	_anadir_anillo(malla, radio * clampf(dureza * 0.9, 0.05, 1.0), ancho_l * 0.5, Color(color_cursor, 0.55))
	_anillo.mesh = malla


func _anadir_anillo(malla: ArrayMesh, r: float, w: float, col: Color) -> void:
	var n := 72
	var v := PackedVector3Array()
	var c := PackedColorArray()
	for i in n + 1:
		var a := TAU * float(i) / n
		for rr: float in [r - w * 0.5, r + w * 0.5]:
			var x := _pos_cursor.x + cos(a) * rr
			var z := _pos_cursor.z + sin(a) * rr
			var y: float = terreno.altura_en(clampf(x, 0.0, modelo.ancho), clampf(z, 0.0, modelo.alto)) + 0.25
			v.append(Vector3(x, y, z))
			c.append(col)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = c
	malla.add_surface_from_array(Mesh.PRIMITIVE_TRIANGLE_STRIP, arr)


# ------------------------------------------------------------------ vegetación, lagos y dispersión en vivo
## Datos de lagos y dispersión al día y reconstruidos (se llama con calma: es lo más caro).
func reconstruir_extras() -> void:
	if mundo == null:
		return
	datos["lagos"] = modelo.lagos.duplicate(true)
	var lista: Array = []
	const EXTRAS := preload("res://scripts/ui/creador/extras.gd")
	for id: String in modelo.disp:
		var a: PackedFloat32Array = modelo.disp[id]
		if not a.is_empty():
			lista.append({"modelo": id, "n": a.size() / 6, "d": EXTRAS.codificar(a), "col": false})
	datos["dispersion"] = lista
	datos["caminos"] = modelo.caminos.duplicate(true)
	datos["objetos"] = modelo.objetos.duplicate(true)
	datos["luces"] = modelo.luces.duplicate(true)
	datos["lugares"] = modelo.lugares.duplicate(true)
	mundo._construir_extras()
	mundo.actualizar_parte("caminos")
	mundo.actualizar_parte("objetos")
	mundo.actualizar_parte("luces")


## Crea la vegetación con la máscara actual (la primera vez) o solo avisa a los chunks tocados.
func actualizar_vegetacion(rect: Rect2i, forzar: bool = false) -> void:
	if mundo == null:
		return
	var veg: Node = mundo._bosque
	if veg != null and is_instance_valid(veg) and not forzar:
		veg.actualizar_mascara(modelo.masc, rect)
		return
	datos["bosque"] = modelo.a_datos_bosque()
	mundo._parte_bosque()


func aplicar_hora(h: float) -> void:
	if mundo != null:
		mundo.fijar_hora(h)
