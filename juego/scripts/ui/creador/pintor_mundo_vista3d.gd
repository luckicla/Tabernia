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

var foco := Vector3(64, 0, 64)  ## punto SOBRE el terreno alrededor del que orbita la cámara (valor actual)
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
var _o_foco := Vector3(64, 0, 64)   ## destinos de la cámara: lo actual se acerca a ellos con suavizado
var _o_yaw := 0.6
var _o_elev := 0.85
var _o_dist := 120.0
var _anillo_viejo := false
var _radio_base := 240.0
var _radio_act := 240.0
var suavizado := true               ## false en las pruebas: la cámara llega al destino de golpe

const ELEV_MIN := 0.17              ## 10 grados: nunca rasante
const ELEV_MAX := 1.48              ## 85 grados: nunca del todo vertical (sin cruzar el eje)
const DIST_MIN := 6.0
const FOV := 60.0
const SUAV := 13.0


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
	_radio_base = [240.0, minf(maxd * 1.0, 560.0), minf(maxd * 1.15, 900.0)][clampi(cal, 0, 2)]
	_radio_act = _radio_base
	terreno.poner_radio_vista(_radio_base)
	m.vincular(terreno)
	cam = Camera3D.new()
	cam.name = "CamaraPintor"
	cam.near = 0.5
	cam.far = 6000.0
	cam.fov = FOV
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
	encuadrar_todo(false)
	set_process(true)


func activa(v: bool) -> void:
	if vp != null:
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if v else SubViewport.UPDATE_DISABLED


func pos_camara() -> Vector3:
	return cam.global_position if cam != null else Vector3.ZERO


func _dist_max() -> float:
	return float(maxi(modelo.ancho, modelo.alto)) * 1.7 + 80.0


func _limitar_destinos() -> void:
	_o_foco.x = clampf(_o_foco.x, 0.0, float(modelo.ancho))
	_o_foco.z = clampf(_o_foco.z, 0.0, float(modelo.alto))
	_o_elev = clampf(_o_elev, ELEV_MIN, ELEV_MAX)
	_o_dist = clampf(_o_dist, DIST_MIN, _dist_max())


## Pone la cámara según foco, yaw, elev y dist (valores actuales). El punto de mira siempre está sobre el terreno y la cámara
## nunca queda dentro de él ni con una loma delante: si el rayo foco-cámara roza el suelo, se sube el ángulo lo justo.
func _aplicar_camara() -> void:
	if cam == null or modelo == null:
		return
	foco.x = clampf(foco.x, 0.0, float(modelo.ancho))
	foco.z = clampf(foco.z, 0.0, float(modelo.alto))
	foco.y = modelo.alt_en(foco.x, foco.z)
	elev = clampf(elev, ELEV_MIN, ELEV_MAX)
	dist = clampf(dist, DIST_MIN, _dist_max())
	var e := elev
	var p := Vector3.ZERO
	for _i in 12:
		var dir := Vector3(sin(yaw) * cos(e), sin(e), cos(yaw) * cos(e))
		p = foco + dir * dist
		if _despejado(p) or e >= ELEV_MAX:
			break
		e = minf(e + 0.05, ELEV_MAX)
	cam.look_at_from_position(p, foco + Vector3(0, 0.4, 0), Vector3.UP)
	_ajustar_radio_vista(p)
	_anillo_viejo = true
	camara_movida.emit()


## Con la cámara lejos (mapa entero) el terreno se carga hasta la esquina más lejana (los chunks lejanos van con LOD basto);
## de cerca vuelve al radio de la calidad elegida.
func _ajustar_radio_vista(p: Vector3) -> void:
	if terreno == null:
		return
	var lejos := 0.0
	for esq: Vector2 in [Vector2(0, 0), Vector2(modelo.ancho, 0), Vector2(0, modelo.alto), Vector2(modelo.ancho, modelo.alto)]:
		lejos = maxf(lejos, Vector2(p.x, p.z).distance_to(esq))
	var necesito := maxf(_radio_base, sqrt(lejos * lejos + p.y * p.y) * 1.08)
	necesito = minf(necesito, maxf(_radio_base, Vector2(modelo.ancho, modelo.alto).length() * 1.6 + 60.0))
	if absf(necesito - _radio_act) > _radio_act * 0.08 or (necesito <= _radio_base and _radio_act > _radio_base):
		_radio_act = necesito
		terreno.poner_radio_vista(necesito)


## true si la cámara y el rayo hasta el foco quedan por encima del terreno con holgura.
func _despejado(p: Vector3) -> bool:
	for t: float in [0.25, 0.5, 0.75, 1.0]:
		var q := foco.lerp(p, t)
		if q.y < modelo.alt_en(q.x, q.z) + (1.6 if t >= 1.0 else 0.6):
			return false
	return true


## Encuadra el mapa entero desde arriba en diagonal.
func encuadrar_todo(animar: bool = true) -> void:
	if modelo == null:
		return
	_o_foco = Vector3(modelo.ancho * 0.5, 0.0, modelo.alto * 0.5)
	_o_yaw = 0.62
	_o_elev = 0.9
	var radio_mapa := 0.5 * Vector2(modelo.ancho, modelo.alto).length()
	var aspecto := 1.6
	if vp != null and vp.size.y > 0:
		aspecto = float(vp.size.x) / float(vp.size.y)
	var mitad_v := deg_to_rad(FOV) * 0.5
	var mitad := minf(mitad_v, atan(tan(mitad_v) * aspecto))
	_o_dist = radio_mapa * 0.7 / tan(mitad)
	_limitar_destinos()
	# se aleja hasta que las cuatro esquinas del mapa caben en la pantalla (con un margen del 4 %)
	if cam != null and vp != null and vp.size.x > 8:
		var area := Rect2(Vector2(vp.size) * 0.04, Vector2(vp.size) * 0.92)
		var ant := [foco, yaw, elev, dist]
		for _i in 40:
			foco = _o_foco
			yaw = _o_yaw
			elev = _o_elev
			dist = _o_dist
			_aplicar_camara()
			var cabe := true
			for esq: Vector2 in [Vector2(0, 0), Vector2(modelo.ancho, 0), Vector2(0, modelo.alto), Vector2(modelo.ancho, modelo.alto)]:
				var pe := Vector3(esq.x, modelo.alt_en(esq.x, esq.y), esq.y)
				if cam.is_position_behind(pe) or not area.has_point(cam.unproject_position(pe)):
					cabe = false
			if cabe:
				break
			_o_dist *= 1.06
			_limitar_destinos()
		if animar and suavizado:
			foco = ant[0]
			yaw = ant[1]
			elev = ant[2]
			dist = ant[3]
			_aplicar_camara()
		else:
			saltar_a_destino()
		return
	if not animar or not suavizado:
		saltar_a_destino()


func saltar_a_destino() -> void:
	foco = _o_foco
	yaw = _o_yaw
	elev = _o_elev
	dist = _o_dist
	_aplicar_camara()


## Cámara a ras de suelo, mirando hacia yaw_grados (para capturas y pruebas). Es una vista libre: el siguiente gesto la devuelve a la órbita.
func camara_suelo(pos: Vector2, yaw_grados: float, altura: float = 2.2) -> void:
	var h := modelo.alt_en(pos.x, pos.y)
	cam.global_position = Vector3(pos.x, h + altura, pos.y)
	var a := deg_to_rad(yaw_grados)
	cam.look_at(cam.global_position + Vector3(sin(a), -0.08, cos(a)) * 10.0, Vector3.UP)
	_o_foco = Vector3(pos.x + sin(a) * 10.0, 0.0, pos.y + cos(a) * 10.0)
	_o_yaw = a + PI
	_o_dist = 10.0
	foco = _o_foco
	yaw = _o_yaw
	dist = _o_dist


func camara_aire(centro: Vector2, distancia: float, yaw_grados: float = 35.0, elevacion_grados: float = 52.0) -> void:
	_o_foco = Vector3(centro.x, 0, centro.y)
	_o_dist = distancia
	_o_yaw = deg_to_rad(yaw_grados)
	_o_elev = deg_to_rad(elevacion_grados)
	_limitar_destinos()
	saltar_a_destino()


## Mueve el foco por el suelo en dirección relativa a la vista (adelante = mirar). Aplica a destino y a lo actual.
func _mover_foco(d: Vector2, inmediato: bool) -> void:
	_o_foco.x += d.x
	_o_foco.z += d.y
	_limitar_destinos()
	if inmediato:
		foco.x = _o_foco.x
		foco.z = _o_foco.z
		_aplicar_camara()


func _delante() -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw))


func _process(dt: float) -> void:
	if cam == null or not is_visible_in_tree():
		return
	if _dentro and not _giro and _pulsado == 0 and not Input.is_key_pressed(KEY_CTRL):
		var mov := Vector2.ZERO
		if Input.is_key_pressed(KEY_W):
			mov.y -= 1.0
		if Input.is_key_pressed(KEY_S):
			mov.y += 1.0
		if Input.is_key_pressed(KEY_A):
			mov.x -= 1.0
		if Input.is_key_pressed(KEY_D):
			mov.x += 1.0
		if mov != Vector2.ZERO:
			var v := 0.7 * dist * dt * (2.5 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
			var f := _delante()
			var r := Vector2(-f.y, f.x)
			_mover_foco((f * -mov.y + r * mov.x) * v, false)
	var cambia := foco.distance_squared_to(_o_foco) > 1e-6 or absf(angle_difference(yaw, _o_yaw)) > 1e-5 \
		or absf(elev - _o_elev) > 1e-5 or absf(dist - _o_dist) > 1e-4 * dist
	if cambia:
		if suavizado:
			var k := 1.0 - exp(-dt * SUAV)
			foco = foco.lerp(_o_foco, k)
			yaw = lerp_angle(yaw, _o_yaw, k)
			elev = lerpf(elev, _o_elev, k)
			dist = exp(lerpf(log(dist), log(_o_dist), k))
			if foco.distance_to(_o_foco) < 0.02 and absf(angle_difference(yaw, _o_yaw)) < 0.0004 and absf(elev - _o_elev) < 0.0004 and absf(dist - _o_dist) < 0.002 * dist:
				saltar_a_destino()
				return
		else:
			foco = _o_foco
			yaw = _o_yaw
			elev = _o_elev
			dist = _o_dist
		_aplicar_camara()
	elif _anillo_viejo:
		_anillo_viejo = false
		if _dentro and _giro == false and not _paneo:
			var p: Variant = _suelo_en(_raton)
			if p != null:
				_pos_cursor = p
				actualizar_anillo()


func _zoom(arriba: bool, pos: Vector2) -> void:
	var f := 0.84 if arriba else 1.0 / 0.84
	var nd := clampf(_o_dist * f, DIST_MIN, _dist_max())
	if is_equal_approx(nd, _o_dist):
		return
	# acercar o alejar hacia el punto del suelo que hay bajo el cursor
	var hit: Variant = _suelo_en(pos)
	if hit != null:
		var pp := hit as Vector3
		var t := nd / _o_dist
		_o_foco.x = pp.x + (_o_foco.x - pp.x) * t
		_o_foco.z = pp.z + (_o_foco.z - pp.z) * t
	_o_dist = nd
	_limitar_destinos()
	if not suavizado:
		saltar_a_destino()


func _gui_input(ev: InputEvent) -> void:
	if cam == null:
		return
	if ev is InputEventMouseButton:
		var b := ev as InputEventMouseButton
		_raton = b.position
		if b.button_index == MOUSE_BUTTON_WHEEL_UP or b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if b.pressed:
				_zoom(b.button_index == MOUSE_BUTTON_WHEEL_UP, b.position)
			accept_event()
			return
		if b.button_index == MOUSE_BUTTON_MIDDLE:
			# central: girar; Mayús + central: desplazar. El derecho es del pincel (quita)
			_paneo = b.pressed and b.shift_pressed
			_giro = b.pressed and not b.shift_pressed
			if b.pressed and b.double_click:
				_centrar_en_cursor(b.position)
			accept_event()
			return
		if b.button_index == MOUSE_BUTTON_LEFT or b.button_index == MOUSE_BUTTON_RIGHT:
			if b.pressed and _pulsado == 0:
				grab_focus()
				if b.double_click and b.alt_pressed:
					_centrar_en_cursor(b.position)
					accept_event()
					return
				_pulsado = b.button_index
				var p: Variant = _suelo_en(b.position)
				if p != null:
					pincel.emit(0, Vector2((p as Vector3).x, (p as Vector3).z), b.button_index)
			elif not b.pressed and _pulsado == b.button_index:
				_pulsado = 0
				var p2: Variant = _suelo_en(b.position)
				var q: Vector2 = Vector2(_pos_cursor.x, _pos_cursor.z) if p2 == null else Vector2((p2 as Vector3).x, (p2 as Vector3).z)
				pincel.emit(2, q, b.button_index)
			accept_event()
	elif ev is InputEventMouseMotion:
		var mo := ev as InputEventMouseMotion
		_raton = mo.position
		_dentro = true
		if _giro:
			# giro sin roll: solo yaw y pitch, con el pitch limitado
			_o_yaw -= mo.relative.x * 0.005
			_o_elev = clampf(_o_elev + mo.relative.y * 0.004, ELEV_MIN, ELEV_MAX)
			yaw = _o_yaw
			elev = _o_elev
			_aplicar_camara()
		elif _paneo:
			var alto_px := maxf(float(vp.size.y) if vp != null else size.y, 100.0)
			var s := 2.0 * dist * tan(deg_to_rad(FOV) * 0.5) / alto_px
			var f := _delante()
			var r := Vector2(-f.y, f.x)
			_mover_foco((r * -mo.relative.x + f * mo.relative.y / maxf(sin(elev), 0.35)) * s, true)
		else:
			var p: Variant = _suelo_en(mo.position)
			if p != null:
				_pos_cursor = p
				actualizar_anillo()
				if _pulsado != 0:
					pincel.emit(1, Vector2((p as Vector3).x, (p as Vector3).z), _pulsado)
				else:
					pincel.emit(3, Vector2((p as Vector3).x, (p as Vector3).z), 0)


func _centrar_en_cursor(pos: Vector2) -> void:
	var hit: Variant = _suelo_en(pos)
	if hit == null:
		return
	_o_foco = Vector3((hit as Vector3).x, 0.0, (hit as Vector3).z)
	_limitar_destinos()
	if not suavizado:
		saltar_a_destino()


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
	malla.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arr)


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
		if veg.bosque.get("limpio", []) != modelo.limpio and modelo.bosque_v2.is_empty():
			veg.bosque["limpio"] = modelo.limpio.duplicate(true)
			veg.actualizar_limpio()
		veg.actualizar_mascara(modelo.masc, rect)
		return
	datos["bosque"] = modelo.a_datos_bosque()
	mundo._parte_bosque()


func aplicar_hora(h: float) -> void:
	if mundo != null:
		mundo.fijar_hora(h)
