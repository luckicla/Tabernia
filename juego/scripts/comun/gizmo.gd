class_name Gizmo
extends Node3D
## Gizmo general (mover, rotar, escalar) con ejes X, Y y Z, igual en el creador y en la partida. No depende del editor.
## Uso:   var g := Gizmo.new(); add_child(g); g.poner_objetivos([nodo_a, nodo_b]); g.modo = "mover"
##   Movimiento LIBRE y continuo por defecto. Manteniendo Ctrl se encaja: al mover a `encaje` (casilla, media, cuarto o 0,1),
##   al rotar a `paso_rotar` (15 grados) y al escalar a `paso_escalar` (0,1).   g.espacio_local = false
## Mover: flechas en los ejes, cuadrados planos (XZ verde, XY azul, YZ rojo: el color del eje perpendicular) y cuadrado central
##   (libre por el plano de la pantalla). En el 2D cenital el cuadrado XZ es el principal.
## Señales: arrastrando(nodos) en cada movimiento, terminado(nodos, antes: Array[Transform3D]) al soltar (para deshacer y sincronizar).
## Teclas (si auto_entrada): G mover, R rotar, E escalar, Esc suelta los objetivos.
## Sin auto_entrada, quien lo use reenvía los eventos con pulsar(pos) / arrastrar(pos, alt, mayus, ctrl) / soltar().

signal arrastrando(nodos: Array)
signal terminado(nodos: Array, antes: Array)
signal modo_cambiado(modo: String)

const COL := {"x": Color(0.95, 0.3, 0.25), "y": Color(0.4, 0.9, 0.4), "z": Color(0.3, 0.55, 0.95)}
const EJES := {"x": Vector3.RIGHT, "y": Vector3.UP, "z": Vector3.BACK}

var modo: String = "mover":
	set(v):
		modo = v
		modo_cambiado.emit(v)
var encaje: float = 1.0             ## paso del encaje al mover (solo con Ctrl); 0 = sin encaje ni con Ctrl
var espacio_local: bool = false
var auto_entrada: bool = true
var largo_px: float = 90.0
var paso_rotar: float = 15.0
var paso_escalar: float = 0.1
var solo_horizontal: bool = false   ## vista cenital: sin eje Y ni anillos X y Z
var objetivos: Array = []

var _malla := MeshInstance3D.new()
var _ov_v := PackedVector3Array()
var _ov_c := PackedColorArray()
var _agarre: String = ""
var _antes: Array = []
var _centro0 := Vector3.ZERO
var _base0 := Basis.IDENTITY
var _ini: Dictionary = {}
var _cambio := false
var _hover: String = ""
const PLANOS := {"px": ["y", "z"], "py": ["x", "z"], "pz": ["x", "y"]}   # asa -> ejes que recorre (px: plano YZ, py: plano XZ, pz: plano XY)


func _init() -> void:
	name = "Gizmo"
	top_level = true
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = 30
	_malla.material_override = m
	_malla.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_malla.extra_cull_margin = 4000.0
	add_child(_malla)


func poner_objetivos(nodos: Array) -> void:
	objetivos = nodos.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n is Node3D)
	_agarre = ""


func hay_objetivos() -> bool:
	objetivos = objetivos.filter(func(n: Variant) -> bool: return is_instance_valid(n))
	return not objetivos.is_empty()


func soltar_objetivos() -> void:
	objetivos.clear()
	_agarre = ""


func centro() -> Vector3:
	var c := Vector3.ZERO
	for n: Node3D in objetivos:
		c += n.global_position
	return c / maxf(objetivos.size(), 1)


func _base() -> Basis:
	if espacio_local and objetivos.size() == 1:
		return (objetivos[0] as Node3D).global_transform.basis.orthonormalized()
	return Basis.IDENTITY


func _cam() -> Camera3D:
	return get_viewport().get_camera_3d() if is_inside_tree() else null


func _px(p: Vector3) -> float:
	var cam := _cam()
	if cam == null:
		return 0.01
	var h := maxf(get_viewport().get_visible_rect().size.y, 1.0)
	if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		return cam.size / h
	var prof := maxf((p - cam.global_position).dot(-cam.global_transform.basis.z), 0.1)
	return prof * 2.0 * tan(deg_to_rad(cam.fov * 0.5)) / h


func _vertical() -> bool:
	var cam := _cam()
	return cam != null and cam.projection == Camera3D.PROJECTION_ORTHOGONAL and absf(cam.global_transform.basis.z.y) > 0.95


func _eje(k: String) -> Vector3:
	return _base() * (EJES[k] as Vector3)


func _ejes_visibles() -> Array:
	return ["x", "z"] if (solo_horizontal or _vertical()) else ["x", "y", "z"]


func _planos_visibles() -> Array:
	return ["py"] if (solo_horizontal or _vertical()) else ["py", "pz", "px"]


## Esquinas en pantalla del cuadrado plano `pk`: junto al centro, entre sus dos ejes.
func _esquinas_plano(c: Vector3, pk: String, L: float) -> Array:
	var a := _eje(PLANOS[pk][0] as String)
	var b := _eje(PLANOS[pk][1] as String)
	var cam := _cam()
	# el cuadrado se pone del lado de cada eje que mira a la cámara, como en Unity
	if cam != null:
		var haz := -cam.global_transform.basis.z
		if cam.projection != Camera3D.PROJECTION_ORTHOGONAL:
			haz = (c - cam.global_position).normalized()
		if a.dot(haz) > 0.0 and absf(a.dot(haz)) > 0.05:
			a = -a
		if b.dot(haz) > 0.0 and absf(b.dot(haz)) > 0.05:
			b = -b
	if solo_horizontal or _vertical():
		a = _eje(PLANOS[pk][0] as String)
		b = _eje(PLANOS[pk][1] as String)
	var i0 := L * 0.28
	var i1 := L * 0.56
	return [c + a * i0 + b * i0, c + a * i1 + b * i0, c + a * i1 + b * i1, c + a * i0 + b * i1]


func _poli_plano(c: Vector3, pk: String, L: float) -> PackedVector2Array:
	var r := PackedVector2Array()
	for q: Vector3 in _esquinas_plano(c, pk, L):
		r.append(_proy(q))
	return r


func _proy(p: Vector3) -> Vector2:
	return _cam().unproject_position(p)


func _dist_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.001:
		return p.distance_to(a)
	return p.distance_to(a + ab * clampf((p - a).dot(ab) / l2, 0.0, 1.0))


func _anillo(c: Vector3, k: String, r: float) -> PackedVector3Array:
	var res := PackedVector3Array()
	var e := _eje(k)
	var u := e.cross(Vector3.UP if absf(e.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := e.cross(u)
	for i in 49:
		var a := TAU * float(i) / 48.0
		res.append(c + (u * cos(a) + v * sin(a)) * r)
	return res


## Devuelve qué asa hay bajo el ratón: "", "c", "x", "y", "z" (mover), "rx", "ry", "rz" (rotar), "eu", "ex", "ey", "ez" (escalar).
func asa_en(mp: Vector2) -> String:
	if not hay_objetivos() or _cam() == null:
		return ""
	var c := centro()
	var L := largo_px * _px(c)
	match modo:
		"mover":
			if mp.distance_to(_proy(c)) < 13.0:
				return "c"
			for pk: String in _planos_visibles():
				if Geometry2D.is_point_in_polygon(mp, _poli_plano(c, pk, L)):
					return pk
			for k: String in _ejes_visibles():
				if _dist_seg(mp, _proy(c), _proy(c + _eje(k) * (L + 22.0 * _px(c)))) < 11.0:
					return k
		"rotar":
			for k: String in _ejes_visibles():
				var pts := _anillo(c, k, L * 0.8)
				for i in pts.size() - 1:
					if _dist_seg(mp, _proy(pts[i]), _proy(pts[i + 1])) < 8.0:
						return "r" + k
		"escalar":
			if mp.distance_to(_proy(c)) < 13.0:
				return "eu"
			for k: String in _ejes_visibles():
				if mp.distance_to(_proy(c + _eje(k) * L)) < 13.0:
					return "e" + k
	return ""


func _rayo_eje(mp: Vector2, p0: Vector3, dir: Vector3) -> float:
	var cam := _cam()
	var o := cam.project_ray_origin(mp)
	var r := cam.project_ray_normal(mp)
	var w0 := p0 - o
	var b := dir.dot(r)
	var d := dir.dot(w0)
	var e := r.dot(w0)
	var den := 1.0 - b * b
	if absf(den) < 0.0001:
		return NAN
	return (b * e - d) / den


func _en_plano(mp: Vector2, c: Vector3, n: Vector3) -> Vector3:
	var cam := _cam()
	var o := cam.project_ray_origin(mp)
	var d := cam.project_ray_normal(mp)
	var den := n.dot(d)
	if absf(den) < 0.0001:
		return Vector3(INF, INF, INF)
	var t := n.dot(c - o) / den
	if t < 0.0:
		return Vector3(INF, INF, INF)
	return o + d * t


func _ang(v: Vector3, k: String) -> float:
	# ángulo de v alrededor del eje k (en la base del gizmo)
	var l := _base().inverse() * v
	match k:
		"x": return atan2(l.z, l.y)
		"y": return atan2(l.x, l.z)
	return atan2(l.y, l.x)


## Empieza un arrastre si el ratón está sobre un asa. Devuelve true si lo cogió.
func pulsar(mp: Vector2) -> bool:
	return pulsar_asa(asa_en(mp), mp)


## Igual que pulsar pero con el asa ya decidida ("c" arrastra libre por el plano, por ejemplo al coger el propio objeto).
func pulsar_asa(a: String, mp: Vector2) -> bool:
	if a == "" or not hay_objetivos():
		return false
	_agarre = a
	_antes = []
	for n: Node3D in objetivos:
		_antes.append(n.transform)
	_centro0 = centro()
	_base0 = _base()
	_cambio = false
	_ini = {"mp": mp}
	if a == "c":
		var normal := _cam().global_transform.basis.z
		var cam := _cam()
		if cam.projection == Camera3D.PROJECTION_ORTHOGONAL or _vertical():
			normal = Vector3.UP
		_ini["normal"] = normal
		var g := _en_plano(mp, _centro0, normal)
		_ini["hit"] = g if g.is_finite() else _centro0
	elif a in PLANOS:
		var gp := _en_plano(mp, _centro0, _eje(a.substr(1)))
		_ini["normal"] = _eje(a.substr(1))
		_ini["hit"] = gp if gp.is_finite() else _centro0
	elif a in ["x", "y", "z"]:
		_ini["t"] = _rayo_eje(mp, _centro0, _eje(a))
	elif a.begins_with("r"):
		var k := a.substr(1)
		var g2 := _en_plano(mp, _centro0, _eje(k))
		_ini["ang"] = _ang(g2 - _centro0, k) if g2.is_finite() else 0.0
	elif a == "eu":
		_ini["dist"] = maxf(mp.distance_to(_proy(_centro0)), 10.0)
	elif a.begins_with("e"):
		_ini["t"] = _rayo_eje(mp, _centro0, _eje(a.substr(1)))
	return true


## Con Ctrl se encaja (a `encaje` al mover, `paso_rotar` al girar, `paso_escalar` al escalar); sin Ctrl todo es continuo.
## `alt` se conserva por compatibilidad: no hace nada. Mayús = fino (cuarto de paso).
func arrastrar(mp: Vector2, _alt: bool = false, mayus: bool = false, ctrl: bool = false) -> void:
	if _agarre == "" or objetivos.is_empty():
		return
	var paso := 0.0
	if ctrl:
		paso = encaje if _agarre in ["c", "x", "y", "z", "px", "py", "pz"] else 1.0
	var fino := mayus
	if _agarre in ["c", "x", "y", "z", "px", "py", "pz"]:
		var delta := Vector3.ZERO
		if _agarre == "c" or _agarre in PLANOS:
			var g := _en_plano(mp, _centro0, _ini["normal"])
			if not g.is_finite():
				return
			delta = g - (_ini["hit"] as Vector3)
		else:
			var t := _rayo_eje(mp, _centro0, _eje(_agarre))
			if is_nan(t) or is_nan(float(_ini["t"])):
				return
			delta = _eje(_agarre) * (t - float(_ini["t"]))
		var n := _centro0 + delta
		if paso > 0.0:
			var q := paso * (0.25 if fino else 1.0)
			var mover := _comp_movidas()
			for ci in 3:
				if mover[ci]:
					n[ci] = roundf(n[ci] / q) * q
			delta = n - _centro0
		for i in objetivos.size():
			var nodo: Node3D = objetivos[i]
			var x: Transform3D = _antes[i]
			nodo.global_transform = Transform3D(nodo.global_transform.basis, (nodo.get_parent() as Node3D).global_transform * x.origin + delta) if nodo.get_parent() is Node3D else Transform3D(nodo.global_transform.basis, x.origin + delta)
	elif _agarre.begins_with("r"):
		var k := _agarre.substr(1)
		var g2 := _en_plano(mp, _centro0, _eje(k))
		if not g2.is_finite():
			return
		var da := _ang(g2 - _centro0, k) - float(_ini["ang"])
		# en Godot el sentido de Y es el de la tabla de ángulos; x y z igual
		var grados := rad_to_deg(da)
		if ctrl:
			var q := 1.0 if fino else maxf(paso_rotar, 0.5)
			grados = roundf(grados / q) * q
		var rot := Basis(_eje(k), deg_to_rad(grados))
		for i in objetivos.size():
			var nodo2: Node3D = objetivos[i]
			var x2: Transform3D = _antes[i]
			var pad := nodo2.get_parent() as Node3D
			var mundo0: Transform3D = (pad.global_transform * x2) if pad != null else x2
			var nueva := Transform3D(rot * mundo0.basis, _centro0 + rot * (mundo0.origin - _centro0))
			nodo2.global_transform = nueva
	elif _agarre.begins_with("e"):
		var f := 1.0
		var fv := Vector3.ONE
		if _agarre == "eu":
			f = mp.distance_to(_proy(_centro0)) / float(_ini["dist"])
			fv = Vector3.ONE * f
		else:
			var k2 := _agarre.substr(1)
			var t2 := _rayo_eje(mp, _centro0, _eje(k2))
			var t0 := float(_ini["t"])
			if is_nan(t2) or is_nan(t0) or absf(t0) < 0.05:
				return
			f = t2 / t0
			fv = Vector3.ONE
			fv[["x", "y", "z"].find(k2)] = f
		f = maxf(f, 0.05)
		for i in objetivos.size():
			var nodo3: Node3D = objetivos[i]
			var x3: Transform3D = _antes[i]
			if _agarre == "eu":
				nodo3.scale = x3.basis.get_scale() * maxf(snappedf(f, paso_escalar) if ctrl else f, 0.05)
			elif objetivos.size() == 1:
				var comp := ["x", "y", "z"].find(_agarre.substr(1))
				var esc := x3.basis.get_scale()
				var k3 := f if not ctrl else maxf(snappedf(f, paso_escalar), 0.05)
				esc[comp] = esc[comp] * k3
				nodo3.scale = esc
			else:
				nodo3.scale = x3.basis.get_scale() * f
			if objetivos.size() > 1:
				nodo3.global_position = _centro0 + ((x3.origin if nodo3.get_parent() == null else (nodo3.get_parent() as Node3D).global_transform * x3.origin) - _centro0) * f
	_cambio = true
	arrastrando.emit(objetivos)


## Qué componentes (x, y, z) del mundo mueve el asa que se arrastra: las que se encajan con Ctrl.
func _comp_movidas() -> Array:
	var r := [false, false, false]
	if _agarre == "c":
		var nrm := _ini["normal"] as Vector3
		if nrm.y > 0.9:
			return [true, false, true]
		return [true, true, true]
	if _agarre in PLANOS:
		for k: String in PLANOS[_agarre]:
			if espacio_local:
				return [true, true, true]
			r[["x", "y", "z"].find(k)] = true
		return r
	if espacio_local:
		return [true, true, true]
	r[["x", "y", "z"].find(_agarre)] = true
	return r


## Devuelve true si el arrastre cambió algo.
func soltar() -> bool:
	if _agarre == "":
		return false
	_agarre = ""
	var cambio := _cambio
	if cambio:
		terminado.emit(objetivos, _antes)
	_cambio = false
	return cambio


func cancelar() -> void:
	if _agarre == "":
		return
	for i in objetivos.size():
		(objetivos[i] as Node3D).transform = _antes[i]
	_agarre = ""
	arrastrando.emit(objetivos)


func esta_arrastrando() -> bool:
	return _agarre != ""


# ------------------------------------------------------------------ entrada propia
func _unhandled_input(ev: InputEvent) -> void:
	if not auto_entrada or not hay_objetivos():
		return
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if (ev as InputEventMouseButton).pressed:
			if pulsar((ev as InputEventMouseButton).position):
				get_viewport().set_input_as_handled()
		else:
			soltar()
	elif ev is InputEventMouseMotion and _agarre != "":
		var m := ev as InputEventMouseMotion
		arrastrar(m.position, m.alt_pressed, m.shift_pressed, m.ctrl_pressed)
		get_viewport().set_input_as_handled()
	elif ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo:
		match (ev as InputEventKey).keycode:
			KEY_G: modo = "mover"
			KEY_R: modo = "rotar"
			KEY_E: modo = "escalar"
			KEY_ESCAPE:
				if _agarre != "":
					cancelar()
				else:
					soltar_objetivos()


# ------------------------------------------------------------------ dibujo
func _process(_dt: float) -> void:
	_ov_v.clear()
	_ov_c.clear()
	if hay_objetivos() and _cam() != null and visible:
		_hover = "" if _agarre != "" else asa_en(get_viewport().get_mouse_position())
		_dibujar()
	var am := _malla.mesh as ArrayMesh
	if am == null:
		am = ArrayMesh.new()
		_malla.mesh = am
	am.clear_surfaces()
	if _ov_v.size() > 0:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _ov_v
		arr[Mesh.ARRAY_COLOR] = _ov_c
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


## Color del eje `k`: amarillo si se arrastra el asa `asa`, más claro si el ratón está encima.
func _color_eje(k: String, asa: String, activo: String) -> Color:
	if activo == asa:
		return Color(1, 1, 0.5)
	if _hover == asa:
		return (COL[k] as Color).lightened(0.5)
	return COL[k]


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	for p: Vector3 in [a, b, c, a, c, d]:
		_ov_v.append(p)
		_ov_c.append(col)


func _linea(a: Vector3, b: Vector3, col: Color, px: float) -> void:
	var cam := _cam()
	var w := px * _px((a + b) * 0.5) * 0.5
	var lado := (b - a).cross(-cam.global_transform.basis.z)
	if lado.length_squared() < 1e-10:
		return
	lado = lado.normalized() * w
	_quad(a - lado, a + lado, b + lado, b - lado, col)


## Punta de flecha que mira a la cámara: triángulo a lo largo del eje, con un borde oscuro para que se lea en cualquier fondo.
func _flecha(base: Vector3, dir: Vector3, px: float, col: Color) -> void:
	var cam := _cam()
	var largo := px * _px(base)
	var ancho := largo * 0.55
	var lado := dir.cross(-cam.global_transform.basis.z)
	if lado.length_squared() < 1e-10:
		_cubo(base, px * 0.8, col)
		return
	lado = lado.normalized()
	var punta := base + dir * largo
	var borde := Color(0.08, 0.05, 0.02, 0.85)
	var e := 1.25
	for t in [[borde, e], [col, 1.0]]:
		var c: Color = t[0]
		var k: float = t[1]
		var a := base - dir * largo * 0.1 * (k - 1.0) * 4.0
		_ov_v.append(a - lado * ancho * k)
		_ov_c.append(c)
		_ov_v.append(base + dir * largo * (1.0 + (k - 1.0) * 0.6))
		_ov_c.append(c)
		_ov_v.append(a + lado * ancho * k)
		_ov_c.append(c)
	return


func _cubo(p: Vector3, px: float, col: Color) -> void:
	var cam := _cam()
	var h := px * _px(p) * 0.5
	var r := cam.global_transform.basis.x * h
	var u := cam.global_transform.basis.y * h
	_quad(p - r - u, p + r - u, p + r + u, p - r + u, col)


func _dibujar() -> void:
	var c := centro()
	var L := largo_px * _px(c)
	var activo := _agarre
	match modo:
		"mover":
			for pk: String in _planos_visibles():
				var perp: String = ["x", "y", "z"][["px", "py", "pz"].find(pk)]
				var cp: Color = COL[perp]
				var rel := 0.4
				if activo == pk:
					cp = Color(1, 1, 0.5)
					rel = 0.7
				elif _hover == pk:
					cp = cp.lightened(0.45)
					rel = 0.75
				var q := _esquinas_plano(c, pk, L)
				_quad(q[0], q[1], q[2], q[3], Color(cp, rel))
				for i in 4:
					_linea(q[i], q[(i + 1) % 4], Color(cp, 0.95), 2.0)
			for k: String in _ejes_visibles():
				var col: Color = _color_eje(k, k, activo)
				_linea(c, c + _eje(k) * L, col, 4.0)
				_flecha(c + _eje(k) * L, _eje(k), 22.0, col)
			_cubo(c, 12.0, Color(1, 1, 0.5, 0.95) if (activo == "c" or _hover == "c") else Color(1, 1, 1, 0.9))
		"rotar":
			for k: String in _ejes_visibles():
				var col2: Color = _color_eje(k, "r" + k, activo)
				var pts := _anillo(c, k, L * 0.8)
				for i in pts.size() - 1:
					_linea(pts[i], pts[i + 1], col2, 4.0)
		"escalar":
			for k: String in _ejes_visibles():
				var col3: Color = _color_eje(k, "e" + k, activo)
				_linea(c, c + _eje(k) * L, col3, 3.0)
				_cubo(c + _eje(k) * L, 14.0, col3)
			_cubo(c, 16.0, Color(1, 1, 1, 0.9))
