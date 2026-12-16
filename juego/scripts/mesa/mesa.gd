extends Node3D
## Mesa 3D: suelo con fondo y cuadrícula, fichas, cámara, niebla y marcas. Casilla = 1 unidad; la casilla c tiene su centro en (c.x+0.5, 0, c.y+0.5).

signal casilla_pulsada(c: Vector2i, boton: int)
signal ficha_pulsada(id: String)
## Clic derecho (sin arrastrar) sobre una ficha: sus propiedades, con cualquier herramienta.
signal ficha_derecho(id: String, c: Vector2i)
signal ficha_movida(id: String, c: Vector2i)
signal ficha_encima(id: String)
signal marca_creada(d: Dictionary)
signal marca_quitar_pedida(d: Dictionary)   ## clic derecho sobre una plantilla o un dibujo
signal ping_creado(c: Vector2)
signal niebla_cambiada(reveladas: PackedByteArray)
signal herramienta_cambiada(nombre: String)
## Mi ficha anda (primera y tercera persona): como mucho 10 veces por segundo. Al soltar sale ficha_movida.
signal ficha_andando(id: String, pos: Vector3)
## La selección múltiple ha cambiado (ids de fichas).
signal seleccion_cambiada(ids: Array)
## El gizmo ha terminado de mover, girar o escalar algo del mundo (no fichas): {tipo, uid, indice, nodo, antes}.
signal gizmo_terminado(info: Dictionary)
## El master ha pulsado un árbol o una roca del bosque con Mover, Girar o Escalar.
signal planta_elegida(planta: Dictionary)
## Supr con un objeto del mapa elegido.
signal gizmo_borrar(uid: String)
## Una ficha cambia de tamaño con el gizmo.
signal ficha_escalada(id: String, tam: float)
signal mundo_cambiado()   ## el mundo (terreno, suelos, objetos) ha cambiado o ha terminado de cargarse

const CamaraMesa := preload("res://scripts/mesa/camara.gd")
const FichaMesa := preload("res://scripts/mesa/ficha.gd")
const NieblaMesa := preload("res://scripts/mesa/niebla.gd")
const MarcasMesa := preload("res://scripts/mesa/marcas.gd")
const CuadriculaMesa := preload("res://scripts/mesa/cuadricula.gd")
const RUTA_GIZMO := "res://scripts/comun/gizmo.gd"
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
		if herramienta == "gizmo" and v != "gizmo":
			gizmo_elegir({})
			_poner_marcas_luces(false)
		herramienta = v
		if v == "gizmo":
			_poner_marcas_luces(es_master)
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
## Criaturas en la mesa de este cliente: true = modelo 3D animado, false = imagen/miniatura (sin cargar modelos). Siempre sobre su ficha.
var criaturas_3d: bool = true:
	set(v):
		criaturas_3d = v
		for f: FichaMesa in fichas.values():
			f.criaturas_3d = v
## El Mundo construido (mundo.gd): se detecta solo al añadirlo como hijo; también se puede asignar.
var mundo: Node = null

var fichas: Dictionary = {}
var cuadricula: CuadriculaMesa = CuadriculaMesa.new()
## Cuadrícula visible (tecla G o botón). Dibuja sobre el terreno y los objetos; en mapas planos es la del propio suelo.
var ver_cuadricula: bool = true:
	set(v):
		ver_cuadricula = v
		actualizar_cuadricula()
var grid_2d: bool = true
var grid_3d: bool = true
## Ajustes de las fichas (etiquetas, animación, daltonismo...): se guardan para las fichas que lleguen después.
var ajustes_fichas: Dictionary = {}
var opacidad_suelo: float = 0.35
## Selección múltiple (ids). El primero es el guía al "llevar aquí".
var multi: Array = []
var gizmo: Node = null
var _gz_obj: Dictionary = {}
var _gz_proxy: Node3D = null
var _luces_marca: Array = []
var _rect_ini: Vector2 = Vector2.ZERO
var _rect_activo: bool = false
var _rect_ui: Panel = null
var _capa_rect: CanvasLayer = null
var _grupo_arr: bool = false
var _grupo_orig: Dictionary = {}   # id -> posición al empezar a arrastrar
var _arr_y: float = NAN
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
	cuadricula.superficie = Callable(self, "superficie")
	cuadricula.altura_terreno = Callable(self, "_altura")
	add_child(cuadricula)
	_capa_rect = CanvasLayer.new()
	_capa_rect.layer = 3
	add_child(_capa_rect)
	_rect_ui = Panel.new()
	_rect_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect_ui.visible = false
	var sbr := StyleBoxFlat.new()
	sbr.bg_color = Color(0.79, 0.65, 0.42, 0.18)
	sbr.border_color = Color(0.88, 0.77, 0.54, 0.9)
	sbr.set_border_width_all(1)
	_rect_ui.add_theme_stylebox_override("panel", sbr)
	_capa_rect.add_child(_rect_ui)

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


## Pone la cuadrícula (la de los objetos y el terreno y la del suelo plano) según el interruptor, la vista y si hay mundo.
func actualizar_cuadricula() -> void:
	var vis_modo: bool = grid_2d if modo == "cenital" else grid_3d
	var ver: bool = ver_cuadricula and vis_modo
	cuadricula.activa = ver and _con_mundo()
	_mat_suelo.set_shader_parameter("opacidad_rejilla", opacidad_suelo if ver else 0.0)


## ¿Hay terreno con alturas ya cargadas? (si el mundo no usa terreno, siempre true).
func terreno_listo() -> bool:
	if mundo == null or not is_instance_valid(mundo):
		return true
	var d: Variant = mundo.get("datos")
	if typeof(d) != TYPE_DICTIONARY or not bool(((d as Dictionary).get("terreno", {}) as Dictionary).get("activo", false)):
		return true
	var tr: Variant = mundo.get("_terreno")
	return tr != null and is_instance_valid(tr) and (tr as Object).get("alturas") is PackedFloat32Array and not ((tr as Object).get("alturas") as PackedFloat32Array).is_empty()


## Vuelve a apoyar cada ficha en la superficie que tiene debajo (el terreno puede terminar de cargarse después de poner las fichas).
func recolocar_fichas() -> void:
	for f: FichaMesa in fichas.values():
		if f == _arr or _grupo_arr or _andando:
			continue
		var hh: float = float(f.datos.get("h", NAN)) if f.datos.has("h") else NAN
		var y: float = f.centro_de(f.casilla, hh).y
		if absf(y - f.position.y) > 0.02 and not f._suave:
			f.mover_a(f.casilla, false, hh)


## Punto de aparición del master (casilla) o null. Solo lo ve el master: un anillo de latón en el suelo.
var _aparicion: MeshInstance3D = null


func poner_aparicion(c: Variant) -> void:
	if c == null or not es_master:
		if _aparicion != null:
			_aparicion.visible = false
		return
	if _aparicion == null:
		_aparicion = MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.outer_radius = 0.46
		tor.inner_radius = 0.36
		_aparicion.mesh = tor
		var mt := StandardMaterial3D.new()
		mt.albedo_color = Color("c9a56a")
		mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mt.no_depth_test = true
		mt.render_priority = 2
		_aparicion.material_override = mt
		_aparicion.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_aparicion.name = "PuntoAparicion"
		add_child(_aparicion)
	var cc: Vector2i = c as Vector2i
	_aparicion.position = Vector3(cc.x + 0.5, superficie(cc.x + 0.5, cc.y + 0.5) + 0.08, cc.y + 0.5)
	_aparicion.scale = Vector3(1.0, 0.3, 1.0)
	_aparicion.visible = true


## main.gd lo llama cuando cambia el mundo (objetos, terreno, muros): recalcula alturas de la cuadrícula.
func refrescar_mundo() -> void:
	cuadricula.hay_objetos = _hay_colisiones()
	cuadricula.invalidar_alturas()
	actualizar_cuadricula()


## Cambia el fondo del suelo sin recolocar la cámara.
func poner_fondo(fondo: Texture2D) -> void:
	_mat_suelo.set_shader_parameter("hay_fondo", fondo != null)
	if fondo != null:
		_mat_suelo.set_shader_parameter("fondo", fondo)


func aplicar_ajustes_fichas(d: Dictionary) -> void:
	ajustes_fichas = d
	for f: FichaMesa in fichas.values():
		_aplicar_ajustes_ficha(f)


func _aplicar_ajustes_ficha(f: FichaMesa) -> void:
	var d := ajustes_fichas
	if d.is_empty():
		return
	f.escala_etiquetas = float(d.get("escala_etiquetas", 1.0))
	f.ver_nombre = bool(d.get("ver_nombre", true))
	f.ver_barra = bool(d.get("ver_barra", true))
	f.ver_estados = bool(d.get("ver_estados", true))
	f.animar_movimiento = bool(d.get("animar_movimiento", true))
	f.contorno_hover = bool(d.get("contorno_hover", true))
	f.alto_contraste = bool(d.get("alto_contraste", false))
	f.poner_daltonismo(str(d.get("daltonismo", "ninguno")))


func _al_entrar_hijo(n: Node) -> void:
	if mundo == null and n.has_method("altura_en") and n.has_method("golpear"):
		mundo = n
		_suelo.position.y = -0.03   # el suelo pintado del mundo queda por encima (sin parpadeos)
		actualizar_cuadricula()


func _altura(x: float, z: float) -> float:
	if mundo != null and is_instance_valid(mundo):
		return float(mundo.call("altura_en", x, z))
	return 0.0


## ¿El mundo tiene algo (terreno, suelos, muros u objetos)? Si no, la mesa es el plano de siempre con su propia rejilla.
func _con_mundo() -> bool:
	if mundo == null or not is_instance_valid(mundo):
		return false
	var d: Variant = mundo.get("datos")
	if typeof(d) != TYPE_DICTIONARY:
		return false
	var m: Dictionary = d
	var t: Variant = m.get("terreno", {})
	return (typeof(t) == TYPE_DICTIONARY and bool((t as Dictionary).get("activo", false))) or not (m.get("suelos", {}) as Dictionary).is_empty() \
		or not (m.get("muros", []) as Array).is_empty() or not (m.get("objetos", []) as Array).is_empty()


var _t_firma: float = 0.0
var _firma: String = ""


func _firma_mundo() -> String:
	if mundo == null or not is_instance_valid(mundo):
		return ""
	var d: Variant = mundo.get("datos")
	if typeof(d) != TYPE_DICTIONARY:
		return ""
	var m: Dictionary = d
	var t: Variant = m.get("terreno", {})
	var act: bool = typeof(t) == TYPE_DICTIONARY and bool((t as Dictionary).get("activo", false))
	var listo: bool = false
	var tr: Variant = mundo.get("_terreno")
	if tr != null and is_instance_valid(tr) and (tr as Object).get("alturas") is PackedFloat32Array:
		listo = not ((tr as Object).get("alturas") as PackedFloat32Array).is_empty()
	return "%s|%d|%d|%d|%d|%s" % [act, (m.get("suelos", {}) as Dictionary).size(), (m.get("muros", []) as Array).size(), (m.get("objetos", []) as Array).size(), ancho * 1000 + alto, listo]


func _hay_colisiones() -> bool:
	if mundo == null or not is_instance_valid(mundo):
		return false
	var d: Variant = mundo.get("datos")
	if typeof(d) != TYPE_DICTIONARY:
		return false
	return not ((d as Dictionary).get("muros", []) as Array).is_empty() or not ((d as Dictionary).get("objetos", []) as Array).is_empty()


## Altura de la superficie sobre la que se apoya una ficha en (x, z): el terreno o lo más alto que haya (roca, mesa, puente...)
## hasta y_ref + 0,5 (con y_ref = NAN, hasta 1,6 casillas sobre el terreno: mesas, rocas, puentes, no tejados).
func superficie(x: float, z: float, y_ref: float = NAN) -> float:
	var t: float = _altura(x, z)
	if not _hay_colisiones() or not is_inside_tree():
		return t
	var top: float = (t + 1.6) if is_nan(y_ref) else y_ref + 0.5   # sin referencia: mesas, rocas y puentes, pero no los tejados
	if top <= t + 0.01:
		return t
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, top, z), Vector3(x, t - 0.2, z), CAPA_MUNDO)
	var r: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty():
		return t
	return maxf(t, (r["position"] as Vector3).y)


func _rayo_terreno(o: Vector3, n: Vector3) -> Variant:
	if mundo == null or not is_instance_valid(mundo):
		return null
	var t: Variant = mundo.get("_terreno")
	if t != null and is_instance_valid(t) and (t as Object).has_method("rayo"):
		return (t as Object).call("rayo", o, n, 900.0)
	return null


## Punto del mundo bajo el ratón: terreno, suelo y tapas de objetos (rocas, mesas, tejados), no el plano y = 0.
func punto_mundo(pos: Vector2) -> Variant:
	var o: Vector3 = camara.camara.project_ray_origin(pos)
	var n: Vector3 = camara.camara.project_ray_normal(pos)
	var mejor: Variant = null
	var mejor_t: float = INF
	if is_inside_tree() and _hay_colisiones():
		var excl: Array[RID] = []
		for _i in 5:
			var q := PhysicsRayQueryParameters3D.create(o, o + n * 900.0, CAPA_MUNDO)
			q.exclude = excl
			var r: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
			if r.is_empty():
				break
			if (r["normal"] as Vector3).y >= 0.5:
				mejor = r["position"]
				mejor_t = o.distance_to(r["position"])
				break
			excl.append(r["rid"])   # un lado de pared: se sigue hasta una superficie en la que se pueda estar
	var terr: Variant = _rayo_terreno(o, n)
	if terr != null:
		var dt: float = o.distance_to(terr as Vector3)
		if dt < mejor_t:
			mejor = terr
			mejor_t = dt
	if mejor == null:
		return camara.punto_suelo(pos)
	return mejor


func _process(delta: float) -> void:
	_t_firma += delta
	if _t_firma > 0.4:
		_t_firma = 0.0
		var fm: String = _firma_mundo()
		if fm != _firma:
			_firma = fm
			cuadricula.hay_objetos = _hay_colisiones()
			cuadricula.invalidar_alturas()
			actualizar_cuadricula()
			recolocar_fichas()
			mundo_cambiado.emit()
	var f: FichaMesa = fichas.get(mi_ficha)
	if f != null:
		match modo:
			"seguir":
				camara.objetivo = f.position
			"tercera":
				camara.objetivo = f.position + Vector3(0.0, CamaraMesa.ALTURA_HOMBRO * maxf(f.tam, 1.0), 0.0)
			"primera":
				camara.objetivo = f.ojos()
	if gizmo != null and is_instance_valid(gizmo):
		gizmo.solo_horizontal = modo == "cenital"
	if cuadricula.activa:
		var c3: Vector3 = camara.objetivo
		cuadricula.centrar(c3, maxf(camara.zoom * 1.05, 16.0) if camara.modo == "cenital" or camara.modo == "libre" or camara.modo == "seguir" else 22.0)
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
	c = _encajar_en_tierra(c, f.tam)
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
	_suelo.position = Vector3(ancho * 0.5, -0.03, alto * 0.5)
	_mat_suelo.set_shader_parameter("celdas", Vector2(ancho, alto))
	_mat_suelo.set_shader_parameter("hay_fondo", fondo != null)
	if fondo != null:
		_mat_suelo.set_shader_parameter("fondo", fondo)
	niebla.configurar(ancho, alto)
	cuadricula.ancho = ancho
	cuadricula.alto = alto
	cuadricula.invalidar()
	cuadricula.invalidar_alturas()
	actualizar_cuadricula()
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
	f.altura_fn = Callable(self, "superficie")
	f.estilo_ficha = estilo_ficha
	f.criaturas_3d = criaturas_3d
	f.orientar(camara.yaw())
	_aplicar_ajustes_ficha(f)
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


func textura_ficha(id: String, tex: Texture2D, real: bool = true) -> void:
	var f: FichaMesa = fichas.get(id)
	if f != null:
		f.poner_textura(tex, real)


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


func mover_ficha(id: String, c: Vector2i, h: float = NAN) -> void:
	var f: FichaMesa = fichas.get(id)
	if f == null or f == _arr or (id == mi_ficha and _andando):
		return
	f.mover_a(c, true, h)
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
	actualizar_cuadricula()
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
	f.resaltar(f.id == _encima, f.id == _sel or multi.has(f.id))


# ---------- entrada ----------

func _sobre_ui() -> bool:
	var h := get_viewport().gui_get_hovered_control()
	return h != null and h.mouse_filter != Control.MOUSE_FILTER_IGNORE and h.is_visible_in_tree()


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and _sobre_ui():
		return
	if ev is InputEventKey:
		var k := ev as InputEventKey
		if k.pressed and not k.echo and k.keycode == KEY_G and not k.ctrl_pressed and not k.alt_pressed and not k.shift_pressed:
			var foco := get_viewport().gui_get_focus_owner()
			if not (foco is LineEdit or foco is TextEdit or foco is SpinBox) and not (gizmo != null and is_instance_valid(gizmo) and gizmo.hay_objetivos()):
				ver_cuadricula = not ver_cuadricula
				get_viewport().set_input_as_handled()
				return
		if k.pressed and not k.echo and k.keycode == KEY_DELETE and es_master and herramienta == "gizmo" and str(_gz_obj.get("tipo", "")) == "objetos":
			var f2 := get_viewport().gui_get_focus_owner()
			if not (f2 is LineEdit or f2 is TextEdit or f2 is SpinBox):
				var uid := str(_gz_obj.get("uid", ""))
				gizmo_elegir({})
				gizmo_borrar.emit(uid)
				get_viewport().set_input_as_handled()
				return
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
			elif _der_ok and b.position.distance_to(_der_ini) < 8.0:
				_der_ok = false
				var fd: FichaMesa = _ficha_en(b.position)
				if fd != null:
					ficha_derecho.emit(fd.id, fd.casilla)
					return
				var p: Variant = punto_mundo(b.position)
				if p != null:
					if multi.is_empty() and herramienta in ["seleccionar", "dibujar", "circulo", "cono", "linea", "cubo"]:
						var dib: Dictionary = marcas.en_punto(Vector2((p as Vector3).x, (p as Vector3).z))
						if not dib.is_empty():
							marca_quitar_pedida.emit(dib)
							return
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
		var t: float = f.golpe_rayo(o, n)
		if t >= 0.0 and t < mejor_t:
			mejor = f
			mejor_t = t
	return mejor


func _color_marca() -> Color:
	var f: FichaMesa = fichas.get(mi_ficha)
	return f.color if f != null else Color("c9a56a")


func _dict_marca(tipo: String, pts: Array) -> Dictionary:
	return {"tipo": tipo, "puntos": pts, "color": "#" + _color_marca().to_html(false), "autor": mi_ficha}


func _cancelar() -> void:
	if _grupo_arr:
		for id in _grupo_orig:
			var g: FichaMesa = fichas.get(id)
			if g != null:
				g.mover_a(g.casilla, false, float(g.datos.get("h", NAN)) if g.datos.has("h") else NAN)
		_grupo_arr = false
		_grupo_orig.clear()
		_arr = null
	_rect_activo = false
	_rect_ui.visible = false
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
	var p: Variant = punto_mundo(pos)
	if herramienta == "gizmo":
		_pulsar_gizmo(pos, p)
		return
	if herramienta == "seleccionar":
		var f: FichaMesa = _ficha_en(pos)
		var ctrl: bool = Input.is_key_pressed(KEY_CTRL)
		var mayus: bool = Input.is_key_pressed(KEY_SHIFT)
		if f != null and (ctrl or mayus):
			# Mayús o Ctrl + clic: añade o quita de la selección múltiple.
			var nuevo: Array = multi.duplicate()
			if _sel != "" and nuevo.is_empty():
				nuevo.append(_sel)
			if nuevo.has(f.id):
				nuevo.erase(f.id)
			else:
				nuevo.append(f.id)
			seleccionar_varios(nuevo)
			return
		if f == null and mayus and not camara.caminando():
			_rect_activo = true
			_rect_ini = pos
			_rect_ui.position = pos
			_rect_ui.size = Vector2.ZERO
			_rect_ui.visible = true
			return
		if f != null:
			if multi.size() > 1 and multi.has(f.id):
				_clic_ficha = [f.id, pos, Time.get_ticks_msec()]
				if p != null and not camara.caminando():
					_empezar_grupo(f, p as Vector3)
				return
			if not multi.is_empty():
				seleccionar_varios([])
			seleccionar(f.id)
			_clic_ficha = [f.id, pos, Time.get_ticks_msec()]
			if p != null and not camara.caminando() and puede_mover.is_valid() and bool(puede_mover.call(f.id)):
				_arr = f
				_arr_origen = f.casilla
				_arr_off = f.position - (p as Vector3)
				_arr_off.y = 0.0
				_arr_y = (p as Vector3).y
		else:
			if not multi.is_empty():
				seleccionar_varios([])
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
	if _rect_activo:
		var r := Rect2(_rect_ini, pos - _rect_ini).abs()
		_rect_ui.position = r.position
		_rect_ui.size = r.size
		return
	var p: Variant = punto_mundo(pos)
	if _grupo_arr and _arr != null:
		if p != null:
			var q3: Vector3 = (p as Vector3) + _arr_off
			_arr_y = (p as Vector3).y
			var base: Vector3 = _grupo_orig[_arr.id]
			var d: Vector3 = Vector3(q3.x - base.x, 0.0, q3.z - base.z)
			for id in _grupo_orig:
				var g: FichaMesa = fichas.get(id)
				if g != null:
					var o: Vector3 = _grupo_orig[id]
					g.arrastrar_a(Vector3(o.x + d.x, _arr_y, o.z + d.z))
			_poner_cursor(_limitar(_arr.celda_de(_arr.position), _arr.tam), Color(1.0, 1.0, 1.0, 0.25))
		return
	if _arr != null:
		if p != null:
			_arr_y = (p as Vector3).y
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


## ¿La casilla c (para una ficha de tamaño t) está bajo el agua? Se mira el centro de la casilla.
func casilla_en_agua(c: Vector2i, t: float = 1.0) -> bool:
	if mundo == null or not is_instance_valid(mundo) or not mundo.has_method("es_agua"):
		return false
	return bool(mundo.call("es_agua", c.x + t * 0.5, c.y + t * 0.5))


## La casilla de tierra más cercana a c (en espiral, hasta `radio_max` casillas). Si c ya es tierra, es c. Si no hay tierra a la vista, c.
func tierra_cercana(c: Vector2i, t: float = 1.0, radio_max: int = 40) -> Vector2i:
	c = _limitar(c, t)
	if not casilla_en_agua(c, t):
		return c
	for r in range(1, radio_max + 1):
		var mejor: Vector2i = c
		var md: float = INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var cc: Vector2i = _limitar(c + Vector2i(dx, dy), t)
				if casilla_en_agua(cc, t):
					continue
				var d: float = Vector2(dx, dy).length()
				if d < md:
					md = d
					mejor = cc
		if md < INF:
			return mejor
	return c


## Al soltar una ficha: si la casilla es agua, la tierra más cercana (salvo con Alt: el master la quiere ahí a propósito).
func _encajar_en_tierra(c: Vector2i, t: float) -> Vector2i:
	if Input.is_key_pressed(KEY_ALT):
		return c
	return tierra_cercana(c, t)


func _limitar(c: Vector2i, t: float) -> Vector2i:
	var m: int = ceili(t)
	return Vector2i(clampi(c.x, 0, maxi(ancho - m, 0)), clampi(c.y, 0, maxi(alto - m, 0)))


## Altura a guardar de una ficha en la casilla c si la han dejado a la altura y_ref (NAN si es la del suelo, que no hace falta guardar).
func _altura_para(f: FichaMesa, c: Vector2i, y_ref: float) -> float:
	if is_nan(y_ref):
		return NAN
	var x: float = c.x + f.tam * 0.5
	var z: float = c.y + f.tam * 0.5
	var hh: float = superficie(x, z, y_ref)
	var auto: float = superficie(x, z, NAN)
	return NAN if absf(hh - auto) < 0.03 else hh


var _clic_ficha: Array = []      ## [id, posición, ms] de la ficha pulsada: su hoja se abre al soltar, y solo si no se ha movido


func _izq_soltado(pos: Vector2) -> void:
	if not _clic_ficha.is_empty():
		var cf := _clic_ficha
		_clic_ficha = []
		if (cf[1] as Vector2).distance_to(pos) < 5.0 and Time.get_ticks_msec() - int(cf[2]) < 350:
			ficha_pulsada.emit.call_deferred(str(cf[0]))
	if _rect_activo:
		_rect_activo = false
		_rect_ui.visible = false
		var r := Rect2(_rect_ini, pos - _rect_ini).abs()
		if r.size.length() > 6.0:
			var ids: Array = multi.duplicate() if (Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_SHIFT)) and not multi.is_empty() else []
			for f: FichaMesa in fichas.values():
				if f.visible and r.has_point(camara.camara.unproject_position(f.centro_picking())) and not ids.has(f.id):
					ids.append(f.id)
			seleccionar_varios(ids)
		return
	if _grupo_arr and _arr != null:
		var guia: FichaMesa = _arr
		_arr = null
		_grupo_arr = false
		_cursor.visible = false
		var dc: Vector2i = _limitar(guia.celda_de(guia.position), guia.tam) - _grupo_cel[guia.id]
		_mover_grupo(dc, _arr_y)
		_grupo_orig.clear()
		return
	if _arr != null:
		var f: FichaMesa = _arr
		_arr = null
		_cursor.visible = false
		var c: Vector2i = _encajar_en_tierra(_limitar(f.celda_de(f.position), f.tam), f.tam)
		var hh: float = _altura_para(f, c, _arr_y)
		f.mover_a(c, true, hh)
		_refrescar(f)
		if c != _arr_origen or not is_nan(hh):
			ficha_movida.emit(f.id, c)
		return
	if not _herr_activo:
		return
	_herr_activo = false
	var p: Variant = punto_mundo(pos)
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


# ---------- selección múltiple ----------

var _grupo_cel: Dictionary = {}   # id -> casilla al empezar a arrastrar el grupo


func seleccionar_varios(ids: Array) -> void:
	multi = ids.filter(func(i): return fichas.has(i))
	if multi.size() == 1:
		_sel = str(multi[0])
	for f: FichaMesa in fichas.values():
		_estilo(f)
	seleccion_cambiada.emit(multi.duplicate())


func _empezar_grupo(guia: FichaMesa, p: Vector3) -> void:
	_grupo_orig.clear()
	_grupo_cel.clear()
	for id in multi:
		var g: FichaMesa = fichas.get(id)
		if g != null and puede_mover.is_valid() and bool(puede_mover.call(id)):
			_grupo_orig[id] = g.position
			_grupo_cel[id] = g.casilla
	if not _grupo_orig.has(guia.id):
		_grupo_orig.clear()
		return
	_grupo_arr = true
	_arr = guia
	_arr_origen = guia.casilla
	_arr_off = guia.position - p
	_arr_off.y = 0.0
	_arr_y = p.y


## Mueve a toda la selección dc casillas conservando la formación (lo que se salga del mapa se queda en el borde).
func _mover_grupo(dc: Vector2i, y_ref: float) -> void:
	for id in _grupo_cel.keys():
		var g: FichaMesa = fichas.get(id)
		if g == null:
			continue
		var c: Vector2i = _encajar_en_tierra(_limitar((_grupo_cel[id] as Vector2i) + dc, g.tam), g.tam)
		var hh: float = _altura_para(g, c, y_ref)
		g.mover_a(c, true, hh)
		_refrescar(g)
		if c != _grupo_cel[id] or not is_nan(hh):
			ficha_movida.emit(id, c)


## "Llevar aquí": la ficha guía (la primera de la selección) va a la casilla c y las demás mantienen la formación.
func llevar_seleccion(c: Vector2i) -> void:
	if multi.is_empty():
		return
	var guia: FichaMesa = fichas.get(multi[0])
	if guia == null:
		return
	_grupo_cel.clear()
	for id in multi:
		var g: FichaMesa = fichas.get(id)
		if g != null and puede_mover.is_valid() and bool(puede_mover.call(id)):
			_grupo_cel[id] = g.casilla
	if not _grupo_cel.has(guia.id):
		return
	_mover_grupo(c - guia.casilla, NAN)
	_grupo_cel.clear()


# ---------- gizmo (scripts/comun/gizmo.gd, el mismo del creador) ----------

func _asegurar_gizmo() -> bool:
	if gizmo != null and is_instance_valid(gizmo):
		return true
	if not ResourceLoader.exists(RUTA_GIZMO):
		return false
	var G: Variant = load(RUTA_GIZMO)
	if G == null:
		return false
	gizmo = G.new()
	add_child(gizmo)   # el último hijo recibe la entrada antes que el resto de la mesa
	gizmo.terminado.connect(_al_gizmo_terminado)
	if gizmo.has_signal("arrastrando"):
		gizmo.arrastrando.connect(_al_gizmo_arrastrando)
	return true


func gizmo_modo(m: String) -> void:
	if _asegurar_gizmo():
		gizmo.modo = m


func gizmo_disponible() -> bool:
	return ResourceLoader.exists(RUTA_GIZMO)


func gizmo_seleccion() -> Dictionary:
	return _gz_obj


## Elige qué lleva el gizmo: {tipo: "ficha", id} o {tipo: "objetos"|"luces"|"imagenes"|"muros", uid, indice}. {} lo suelta.
func gizmo_elegir(obj: Dictionary) -> void:
	_gz_obj = {}
	if _gz_proxy != null:
		_gz_proxy.queue_free()
		_gz_proxy = null
	if not _asegurar_gizmo():
		return
	var nodo: Node3D = null
	match str(obj.get("tipo", "")):
		"ficha":
			nodo = fichas.get(str(obj.get("id", "")))
		"muros":
			var lista: Array = (mundo.get("datos") as Dictionary).get("muros", []) if mundo != null else []
			var i: int = int(obj.get("indice", -1))
			if i >= 0 and i < lista.size():
				var w: Dictionary = lista[i]
				var a: Array = w.get("a", [0, 0])
				var b: Array = w.get("b", [0, 0])
				_gz_proxy = Node3D.new()
				add_child(_gz_proxy)
				_gz_proxy.position = Vector3((float(a[0]) + float(b[0])) * 0.5, float(w.get("alto", 3.0)) / 1.5 * 0.5, (float(a[1]) + float(b[1])) * 0.5)
				nodo = _gz_proxy
		"objetos", "luces", "imagenes":
			if mundo != null:
				if str(obj.get("tipo")) == "objetos" and mundo.has_method("sacar_del_horneado"):
					mundo.call("sacar_del_horneado", str(obj.get("uid", "")))   # un objeto agrupado en el horneado se vuelve nodo propio
				nodo = mundo.call("nodo_de", str(obj.get("tipo")), str(obj.get("uid", "")))
	if nodo == null:
		gizmo.poner_objetivos([])
		return
	_gz_obj = obj.duplicate()
	_gz_obj["nodo"] = nodo
	gizmo.poner_objetivos([nodo])


func _al_gizmo_arrastrando(_nodos: Array) -> void:
	if str(_gz_obj.get("tipo", "")) == "ficha":
		var f: FichaMesa = fichas.get(str(_gz_obj.get("id", "")))
		if f != null:
			f.casilla_vis = f.celda_de(f.position)


func _al_gizmo_terminado(_nodos: Array, antes: Array) -> void:
	if _gz_obj.is_empty():
		return
	var info: Dictionary = _gz_obj.duplicate()
	info["antes"] = antes[0] if not antes.is_empty() else Transform3D.IDENTITY
	if str(info.get("tipo", "")) == "ficha":
		var f: FichaMesa = fichas.get(str(info.get("id", "")))
		if f == null:
			return
		var esc: float = f.scale.x
		f.scale = Vector3.ONE
		if absf(esc - 1.0) > 0.05:
			ficha_escalada.emit(f.id, clampf(snappedf(f.tam * esc, 0.5), 0.5, 8.0))
		var c: Vector2i = _limitar(f.celda_de(f.position), f.tam)
		var hh: float = _altura_para(f, c, f.position.y)
		f.mover_a(c, true, hh)
		_refrescar(f)
		ficha_movida.emit(f.id, c)
		return
	gizmo_terminado.emit(info)


## Marcas esféricas en las luces del mundo para poder elegirlas con el gizmo (solo con esa herramienta).
func _poner_marcas_luces(ver: bool) -> void:
	for m in _luces_marca:
		if is_instance_valid(m):
			m.queue_free()
	_luces_marca.clear()
	if not ver or mundo == null:
		return
	var luces: Array = (mundo.get("datos") as Dictionary).get("luces", [])
	for i in luces.size():
		var l: Dictionary = luces[i]
		var n: Node3D = mundo.call("nodo_de", "luces", str(l.get("uid", "")))
		if n == null:
			continue
		var mi := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.16
		sp.height = 0.32
		sp.radial_segments = 8
		sp.rings = 4
		mi.mesh = sp
		var mm := StandardMaterial3D.new()
		mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mm.albedo_color = Color(1.0, 0.85, 0.4)
		mm.no_depth_test = true
		mi.material_override = mm
		mi.position = n.position
		mi.set_meta("uid", str(l.get("uid", "")))
		mi.set_meta("indice", i)
		add_child(mi)
		_luces_marca.append(mi)


func _pulsar_gizmo(pos: Vector2, p: Variant) -> void:
	var o: Vector3 = camara.camara.project_ray_origin(pos)
	var n: Vector3 = camara.camara.project_ray_normal(pos)
	if es_master:
		var f: FichaMesa = _ficha_en(pos)
		if f != null:
			seleccionar(f.id)
			gizmo_elegir({"tipo": "ficha", "id": f.id})
			return
		# luces
		var mejor_d: float = 0.45
		var luz: Node3D = null
		for m: Node3D in _luces_marca:
			var t: float = (m.position - o).dot(n)
			if t > 0.0:
				var d: float = (o + n * t - m.position).length()
				if d < mejor_d:
					mejor_d = d
					luz = m
		if luz != null:
			gizmo_elegir({"tipo": "luces", "uid": str(luz.get_meta("uid")), "indice": int(luz.get_meta("indice"))})
			return
		if mundo != null and mundo.has_method("golpear"):
			var h: Dictionary = mundo.call("golpear", o, n)
			if not h.is_empty() and str(h.get("tipo", "")) == "hoja" and mundo.has_method("alternar_puerta"):
				mundo.call("alternar_puerta", int(h.get("indice", -1)))   # clic del master sobre una puerta: la abre o la cierra
				return
			if not h.is_empty() and str(h.get("tipo", "")) in ["objetos", "imagenes", "muros", "luces"]:
				gizmo_elegir({"tipo": str(h["tipo"]), "uid": str(h.get("uid", "")), "indice": int(h.get("indice", -1))})
				return
		if mundo != null and mundo.has_method("planta_en"):
			var pl: Dictionary = mundo.call("planta_en", o, n)
			if not pl.is_empty():
				planta_elegida.emit(pl)   # main la convierte en objeto y la deja con el gizmo
				return
	seleccionar("")
	gizmo_elegir({})
