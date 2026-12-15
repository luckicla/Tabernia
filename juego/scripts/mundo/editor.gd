extends Node3D
## Modo construcción del master: vista 2D cenital con cuadrícula y vista 3D libre (Tab).
## Herramientas: seleccionar, suelo, muro, habitacion, hueco, objeto, imagen, luz. El panel (ui/editor_panel.gd) la maneja.
## Edita el diccionario "mundo" (PLAN.md, API del constructor) y emite cambiado(mundo) tras cada cambio.

signal cambiado(mundo: Dictionary)
signal subir_imagen(ruta: String, uid: String)  ## el llamante sube el archivo y cambia "url" del elemento
signal herramienta_cambiada(nombre: String)
signal estado_cambiado()                         ## selección, vista, deshacer... para refrescar el panel
signal salir_pedido()
## "Crear interior aquí": casillas [[x,y],...] elegidas (o la de la selección) y la plantilla (taberna, mazmorra, casa, cueva o torre).
## Quien escucha (main.gd) crea la escena nueva con esa plantilla y el enlace de ida y vuelta (datos["enlaces"]).
signal crear_interior(casillas: Array, plantilla: String)

const MundoScript := preload("res://scripts/mundo/mundo.gd")
const AmbienteScript := preload("res://scripts/mundo/ambiente.gd")

const HERRAMIENTAS := ["seleccionar", "suelo", "muro", "habitacion", "hueco", "objeto", "imagen", "luz", "calle", "interior"]
const TECLAS := {KEY_V: "seleccionar", KEY_F: "suelo", KEY_M: "muro", KEY_H: "habitacion", KEY_P: "hueco", KEY_O: "objeto", KEY_I: "imagen", KEY_L: "luz", KEY_C: "calle", KEY_N: "interior"}
const COL_SEL := Color(0.98, 0.82, 0.42, 0.95)
const COL_OK := Color(0.45, 0.9, 0.5, 0.55)
const COL_MAL := Color(0.9, 0.3, 0.25, 0.55)
const COL_ESBOZO := Color(1.0, 1.0, 1.0, 0.8)
const MAX_DESHACER := 80
const CLAVES_AMBIENTE := ["hora", "interior", "niebla", "cielo", "clima", "preajuste", "color_cielo", "color_horizonte", "color_sol", "color_ambiente",
	"color_niebla", "nubes", "estrellas", "sol_energia", "ambiente_energia", "nieve_suelo", "relampagos", "ceniza"]

const SHADER_REJILLA := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec2 celdas = vec2(24.0, 16.0);
uniform vec4 color : source_color = vec4(0.95, 0.88, 0.7, 0.4);
void fragment() {
	vec2 g = UV * celdas;
	vec2 w = max(fwidth(g), vec2(0.0001));
	vec2 f = abs(fract(g - 0.5) - 0.5) / w;
	float l = 1.0 - clamp(min(f.x, f.y), 0.0, 1.0);
	vec2 g5 = g / 5.0;
	vec2 w5 = max(fwidth(g5), vec2(0.0001));
	vec2 f5 = abs(fract(g5 - 0.5) - 0.5) / w5;
	float l5 = 1.0 - clamp(min(f5.x, f5.y), 0.0, 1.0);
	ALBEDO = color.rgb;
	ALPHA = max(l * color.a, l5 * 0.8);
}
"""

# ---- estado público
var mundo: MundoScript = null
var datos: Dictionary = {}
var activo: bool = false
var vista: String = "2d"
var herramienta: String = "seleccionar"
var gizmo: String = "mover"
var ajuste: float = 0.5
var ancho: int = 24
var alto: int = 16
var luz_editor: bool = true
var margen_izq: float = 0.0:   ## píxeles tapados por el panel: la vista 2D se centra en el resto
	set(v):
		margen_izq = v
		if activo:
			_aplicar_camara()

# ---- parámetros de herramientas (el panel los cambia)
var p_suelo_mat: String = "suelo_madera"
var p_suelo_modo: String = "pincel"
var p_suelo_radio: int = 1
var p_muro_mat: String = "muro_piedra"
var p_muro_alto: float = 3.0
var p_muro_grosor: float = 0.3
var p_hueco_tipo: String = "puerta"
var p_hueco_ancho: float = 1.2
var p_modelo_id: String = ""
var p_modelo_rot: float = 0.0
var p_modelo_esc: float = 1.0
var p_img_ruta: String = ""
var p_img_modo: String = "suelo"
var p_luz_color: String = "#ffb070"
var p_luz_energia: float = 1.5
var p_luz_radio: float = 6.0
var p_luz_parpadeo: bool = true
var p_calle_mat: String = ""        ## material de la categoría "camino" ("" = el primero)
var p_calle_ancho: float = 4.5      ## metros
var p_calle_acera: bool = true
var p_interior_plantilla: String = "taberna"

# ---- selección
var sel_tipo: String = ""
var sel_i: int = -1

# ---- interno
var _cam: Camera3D = Camera3D.new()
var _env2d: Environment = Environment.new()
var _luz_ed: DirectionalLight3D = DirectionalLight3D.new()
var _base: MeshInstance3D = MeshInstance3D.new()
var _rejilla: MeshInstance3D = MeshInstance3D.new()
var _mat_rej: ShaderMaterial = ShaderMaterial.new()
var _overlay: MeshInstance3D = MeshInstance3D.new()
var _ov_v: PackedVector3Array = PackedVector3Array()
var _ov_c: PackedColorArray = PackedColorArray()
var _fantasma: Node3D = null
var _mat_fant: StandardMaterial3D = StandardMaterial3D.new()
var _tex_img: Texture2D = null
var _prev_cam: Camera3D = null
var _objetivo: Vector3 = Vector3(12, 0, 8)
var _zoom2d: float = 20.0
var _yaw: float = 0.6
var _pitch: float = 0.85
var _dist: float = 24.0
var _hover: Vector3 = Vector3.ZERO
var _hover_ok: bool = false
var _hover_pos: Vector3 = Vector3.ZERO   # posición de colocación (puede estar sobre un objeto)
var _mouse: Vector2 = Vector2.ZERO
var _undo: Array = []
var _redo: Array = []
var _ult_clave: String = ""
var _ult_t: int = 0
var _izq: bool = false
var _der: bool = false
var _der_ini: Vector2 = Vector2.ZERO
var _der_mov: bool = false
var _medio: bool = false
var _c_ini: Vector2i = Vector2i.ZERO
var _arrastre_suelo: bool = false
var _borrando: bool = false
var _muro_activo: bool = false
var _muro_ult: Vector2 = Vector2.ZERO
var _muro_ini_arrastre: bool = false
var _gz: Dictionary = {}
var _cambio_gz: bool = false
var _calle_pts: Array = []   # puntos de la calle que se está trazando (esquinas de media casilla)


func _init() -> void:
	top_level = true
	name = "EditorMundo"
	_cam.near = 0.1
	_cam.far = 400.0
	add_child(_cam)

	_env2d.background_mode = Environment.BG_COLOR
	_env2d.background_color = Color(0.09, 0.07, 0.055)
	_env2d.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env2d.ambient_light_color = Color(1, 1, 1)
	_env2d.ambient_light_energy = 0.55

	_luz_ed.rotation_degrees = Vector3(-70, 20, 0)
	_luz_ed.light_energy = 0.7
	add_child(_luz_ed)

	var shb := StandardMaterial3D.new()
	shb.albedo_color = Color(0.17, 0.13, 0.09)
	shb.roughness = 1.0
	_base.material_override = shb
	add_child(_base)
	var sh := Shader.new()
	sh.code = SHADER_REJILLA
	_mat_rej.shader = sh
	_rejilla.material_override = _mat_rej
	_rejilla.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rejilla)

	var mo := StandardMaterial3D.new()
	mo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mo.vertex_color_use_as_albedo = true
	mo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mo.no_depth_test = true
	mo.cull_mode = BaseMaterial3D.CULL_DISABLED
	mo.render_priority = 20
	_overlay.material_override = mo
	_overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_overlay.extra_cull_margin = 4000.0
	add_child(_overlay)

	_mat_fant.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_fant.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_fant.albedo_color = COL_OK
	_mat_fant.cull_mode = BaseMaterial3D.CULL_DISABLED
	set_process(false)
	set_process_unhandled_input(false)
	set_process_unhandled_key_input(false)
	visible = false


# ================================================================== abrir y cerrar
## m: diccionario "mundo" (se edita en sitio). nodo_mundo: el Mundo ya presente en la mesa (si no, se crea uno propio).
func abrir(m: Dictionary, nodo_mundo: Node3D = null, p_ancho: int = 24, p_alto: int = 16) -> void:
	datos = m
	ancho = p_ancho
	alto = p_alto
	_normalizar()
	if nodo_mundo != null:
		mundo = nodo_mundo as MundoScript
	elif mundo == null:
		mundo = MundoScript.new()
		add_child(mundo)
	if p_modelo_id == "":
		_inicializar_parametros()
	mundo.editando = true
	mundo.construir(datos, ancho, alto)
	_undo.clear()
	_redo.clear()
	_limpiar_sel()
	var pm := PlaneMesh.new()
	pm.size = Vector2(ancho, alto)
	_base.mesh = pm
	_base.position = Vector3(ancho * 0.5, -0.02, alto * 0.5)
	var pr := PlaneMesh.new()
	pr.size = Vector2(ancho, alto)
	_rejilla.mesh = pr
	_rejilla.position = Vector3(ancho * 0.5, 0.03, alto * 0.5)
	_mat_rej.set_shader_parameter("celdas", Vector2(ancho, alto))
	visible = true
	activo = true
	_prev_cam = get_viewport().get_camera_3d()
	_cam.current = true
	_encuadrar()
	_poner_vista(vista)
	set_process(true)
	set_process_unhandled_input(true)
	set_process_unhandled_key_input(true)
	estado_cambiado.emit()


func cerrar() -> void:
	if not activo:
		return
	activo = false
	_quitar_fantasma()
	if mundo != null:
		mundo.editando = false
	if _prev_cam != null and is_instance_valid(_prev_cam):
		_prev_cam.current = true
	visible = false
	set_process(false)
	set_process_unhandled_input(false)
	set_process_unhandled_key_input(false)
	estado_cambiado.emit()


func _normalizar() -> void:
	if not datos.has("suelos"): datos["suelos"] = {}
	for k: String in ["muros", "huecos", "objetos", "imagenes", "luces", "caminos"]:
		if not datos.has(k): datos[k] = []
	if not datos.has("ambiente"):
		datos["ambiente"] = {"hora": 18.0, "cielo": "", "niebla": 0.0, "interior": false}
	for k: String in ["objetos", "imagenes", "luces"]:
		for d: Dictionary in datos[k]:
			if not d.has("uid") or str(d["uid"]) == "":
				d["uid"] = _uid(k.substr(0, 1))


func _uid(prefijo: String) -> String:
	return mundo.nuevo_uid(prefijo) if mundo != null else "%s%d" % [prefijo, randi()]


func _inicializar_parametros() -> void:
	var ms: Array = mundo.catalogo_materiales("suelo")
	if not ms.is_empty():
		p_suelo_mat = str((ms[0] as Dictionary).get("id", p_suelo_mat))
	var mm: Array = mundo.catalogo_materiales("muro")
	if not mm.is_empty():
		p_muro_mat = str((mm[0] as Dictionary).get("id", p_muro_mat))
	var cats: Array = mundo.categorias_modelos()
	if not cats.is_empty():
		var mo: Array = mundo.catalogo_modelos(str(cats[0]))
		if not mo.is_empty():
			p_modelo_id = str((mo[0] as Dictionary).get("id", ""))


# ================================================================== vista y cámara
func alternar_vista() -> void:
	_poner_vista("3d" if vista == "2d" else "2d")


func _poner_vista(v: String) -> void:
	vista = v
	_cam.environment = _env2d if v == "2d" else null
	_luz_ed.visible = v == "2d" or luz_editor
	_aplicar_camara()
	estado_cambiado.emit()


func _encuadrar() -> void:
	_objetivo = Vector3(ancho * 0.5, 0, alto * 0.5)
	var asp := 1.6
	var vp := get_viewport()
	if vp != null and vp.get_visible_rect().size.y > 0:
		asp = vp.get_visible_rect().size.x / vp.get_visible_rect().size.y
	_zoom2d = maxf(alto * 1.15, ancho * 1.15 / asp)
	_dist = maxf(ancho, alto) * 1.1


func _aplicar_camara() -> void:
	if vista == "2d":
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam.size = _zoom2d
		_cam.h_offset = -margen_izq * 0.5 * _px_en(_objetivo)
		_cam.position = _objetivo + Vector3(0, 100, 0)
		_cam.rotation_degrees = Vector3(-90, 0, 0)
	else:
		_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		_cam.h_offset = 0.0
		_cam.fov = 60.0
		var dir := Vector3(cos(_pitch) * sin(_yaw), sin(_pitch), cos(_pitch) * cos(_yaw))
		_cam.position = _objetivo + dir * _dist
		_cam.look_at(_objetivo, Vector3.UP)


func _px_en(p: Vector3) -> float:
	var h := maxf(get_viewport().get_visible_rect().size.y, 1.0)
	if vista == "2d":
		return _zoom2d / h
	var prof := maxf((p - _cam.global_position).dot(-_cam.global_transform.basis.z), 0.1)
	return prof * 2.0 * tan(deg_to_rad(_cam.fov * 0.5)) / h


func _punto_suelo(mp: Vector2, y: float = 0.0) -> Vector3:
	var o := _cam.project_ray_origin(mp)
	var d := _cam.project_ray_normal(mp)
	if absf(d.y) < 0.00001:
		return Vector3(INF, INF, INF)
	var t := (y - o.y) / d.y
	if t < 0.0:
		return Vector3(INF, INF, INF)
	return o + d * t


func _zoom(factor: float, mp: Vector2) -> void:
	if vista == "2d":
		var antes := _punto_suelo(mp)
		_zoom2d = clampf(_zoom2d * factor, 3.0, 140.0)
		_aplicar_camara()
		var despues := _punto_suelo(mp)
		if antes.is_finite() and despues.is_finite():
			_objetivo += antes - despues
	else:
		_dist = clampf(_dist * factor, 2.0, 160.0)
	_aplicar_camara()


func _paneo(delta_px: Vector2) -> void:
	var s := _px_en(_objetivo)
	if vista == "2d":
		_objetivo += Vector3(-delta_px.x * s, 0, -delta_px.y * s)
	else:
		var der := _cam.global_transform.basis.x
		var fre := Vector3(-_cam.global_transform.basis.z.x, 0, -_cam.global_transform.basis.z.z).normalized()
		_objetivo += -der * delta_px.x * s + fre * delta_px.y * s
	_objetivo.x = clampf(_objetivo.x, -10.0, ancho + 10.0)
	_objetivo.z = clampf(_objetivo.z, -10.0, alto + 10.0)
	_aplicar_camara()


# ================================================================== herramientas y parámetros públicos
func elegir_herramienta(h: String) -> void:
	if not HERRAMIENTAS.has(h) or h == herramienta:
		return
	_cancelar()
	herramienta = h
	_actualizar_fantasma()
	herramienta_cambiada.emit(h)
	estado_cambiado.emit()


func elegir_gizmo(m: String) -> void:
	gizmo = m
	estado_cambiado.emit()


func elegir_modelo(id: String) -> void:
	p_modelo_id = id
	if herramienta != "objeto":
		elegir_herramienta("objeto")
	else:
		_actualizar_fantasma()


## Prepara una imagen del disco para colocarla (y pasa a la herramienta imagen).
func elegir_imagen(ruta: String) -> bool:
	var t := mundo.textura(ruta)
	if t == null:
		push_warning("Editor: no se puede cargar la imagen " + ruta)
		return false
	p_img_ruta = ruta
	_tex_img = t
	if herramienta != "imagen":
		elegir_herramienta("imagen")
	else:
		_actualizar_fantasma()
	estado_cambiado.emit()
	return true


func refrescar_fantasma() -> void:
	_actualizar_fantasma()


func _cancelar() -> void:
	_calle_pts.clear()
	_muro_activo = false
	_arrastre_suelo = false
	_gz = {}
	_izq = false


# ================================================================== deshacer / rehacer
func _snap() -> Dictionary:
	return datos.duplicate(true)


func _antes(clave: String = "") -> void:
	var ahora := Time.get_ticks_msec()
	if clave != "" and clave == _ult_clave and ahora - _ult_t < 800:
		_ult_t = ahora
		return
	_ult_clave = clave
	_ult_t = ahora
	_undo.append(_snap())
	if _undo.size() > MAX_DESHACER:
		_undo.pop_front()
	_redo.clear()
	estado_cambiado.emit()


func puede_deshacer() -> bool:
	return not _undo.is_empty()


func puede_rehacer() -> bool:
	return not _redo.is_empty()


func deshacer() -> void:
	if _undo.is_empty():
		return
	_redo.append(_snap())
	_restaurar(_undo.pop_back())


func rehacer() -> void:
	if _redo.is_empty():
		return
	_undo.append(_snap())
	_restaurar(_redo.pop_back())


func _restaurar(s: Dictionary) -> void:
	datos.clear()
	datos.merge(s, true)
	_normalizar()
	_ult_clave = ""
	mundo.construir(datos, ancho, alto)
	_limpiar_sel()
	_emitir()


func _emitir() -> void:
	cambiado.emit(datos)
	estado_cambiado.emit()


# ================================================================== selección y propiedades
func _limpiar_sel() -> void:
	sel_tipo = ""
	sel_i = -1
	estado_cambiado.emit()


func seleccionar(tipo: String, i: int) -> void:
	sel_tipo = tipo
	sel_i = i
	estado_cambiado.emit()


func sel_dict() -> Dictionary:
	if sel_tipo == "":
		return {}
	var lista: Array = datos.get(sel_tipo, [])
	if sel_i < 0 or sel_i >= lista.size():
		return {}
	return lista[sel_i]


func _indice_de(tipo: String, uid: String) -> int:
	var lista: Array = datos.get(tipo, [])
	for i in lista.size():
		if str((lista[i] as Dictionary).get("uid", "")) == uid:
			return i
	return -1


func get_prop(clave: String) -> Variant:
	var d := sel_dict()
	if CLAVES_AMBIENTE.has(clave):
		return (datos["ambiente"] as Dictionary).get(clave)
	if d.is_empty():
		return null
	match clave:
		"y": return float((d.get("pos", [0, 0, 0]) as Array)[1])
		"ancho": return float(d["tam"][0]) if sel_tipo == "imagenes" else float(d.get("ancho", 1.0))
		"alto": return float(d["tam"][1]) if sel_tipo == "imagenes" else float(d.get("alto", 3.0))
	return d.get(clave)


## Copia un preajuste de cielo (ambiente.gd PREAJUSTES) en el ambiente de la escena.
func aplicar_preajuste(id: String) -> void:
	_antes("amb_preajuste")
	var a := datos["ambiente"] as Dictionary
	AmbienteScript.volcar_preajuste(a, id)
	mundo.actualizar_parte("ambiente")
	_emitir()
	estado_cambiado.emit()


## Borra los colores y valores personalizados del cielo: vuelve a depender solo de la hora.
func restablecer_cielo() -> void:
	_antes("amb_restablecer")
	AmbienteScript.quitar_personalizado(datos["ambiente"] as Dictionary)
	mundo.actualizar_parte("ambiente")
	_emitir()
	estado_cambiado.emit()


func set_prop(clave: String, valor: Variant) -> void:
	if CLAVES_AMBIENTE.has(clave):
		_antes("amb_" + clave)
		(datos["ambiente"] as Dictionary)[clave] = valor
		mundo.actualizar_parte("ambiente")
		_emitir()
		return
	var d := sel_dict()
	if d.is_empty():
		return
	_antes(sel_tipo + str(sel_i) + clave)
	var rapido := false
	match clave:
		"y":
			var p: Array = d["pos"]
			p[1] = float(valor)
			rapido = sel_tipo != "luces"
		"ancho", "alto":
			if sel_tipo == "imagenes":
				var t: Array = d["tam"]
				t[0 if clave == "ancho" else 1] = float(valor)
			else:
				d[clave] = float(valor)
		"rot", "esc":
			d[clave] = float(valor)
			rapido = sel_tipo == "objetos" or (clave == "rot" and sel_tipo == "imagenes")
		_:
			d[clave] = valor
			rapido = sel_tipo == "objetos" and clave == "oculto"
	_refrescar_sel(rapido)
	_emitir()


func _refrescar_sel(rapido: bool = false) -> void:
	match sel_tipo:
		"objetos", "imagenes", "luces":
			if rapido:
				mundo.refrescar_item(sel_tipo, sel_i)
			else:
				mundo.actualizar_parte(sel_tipo, sel_i)
		"muros", "huecos":
			mundo.actualizar_parte("muros")


func duplicar() -> void:
	var d := sel_dict()
	if d.is_empty() or sel_tipo == "huecos":
		return
	_antes()
	var c: Dictionary = d.duplicate(true)
	if sel_tipo == "muros":
		for k: String in ["a", "b"]:
			c[k] = [float(c[k][0]) + 1.0, float(c[k][1]) + 1.0]
		(datos["muros"] as Array).append(c)
		sel_i = (datos["muros"] as Array).size() - 1
		mundo.actualizar_parte("muros")
	else:
		c["uid"] = _uid(sel_tipo.substr(0, 1))
		var p: Array = c["pos"]
		p[0] = float(p[0]) + 0.5
		p[2] = float(p[2]) + 0.5
		(datos[sel_tipo] as Array).append(c)
		sel_i = (datos[sel_tipo] as Array).size() - 1
		mundo.actualizar_parte(sel_tipo, sel_i)
	_emitir()


func borrar() -> void:
	var d := sel_dict()
	if d.is_empty():
		return
	_antes()
	var t := sel_tipo
	var i := sel_i
	(datos[t] as Array).remove_at(i)
	if t == "muros":
		var nuevos: Array = []
		for h: Dictionary in datos["huecos"]:
			var mi := int(h["muro"])
			if mi == i:
				continue
			if mi > i:
				h["muro"] = mi - 1
			nuevos.append(h)
		datos["huecos"] = nuevos
	_limpiar_sel()
	mundo.actualizar_parte("muros" if t in ["muros", "huecos"] else t)
	_emitir()


# ================================================================== suelos, muros y huecos (datos)
func _en_mundo(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < ancho and c.y < alto


func _poner_celdas(celdas: Array, mat: String) -> bool:
	var cambio := false
	var s: Dictionary = datos["suelos"]
	for c: Vector2i in celdas:
		if not _en_mundo(c):
			continue
		var k := "%d,%d" % [c.x, c.y]
		if mat == "":
			cambio = s.erase(k) or cambio
		elif str(s.get(k, "")) != mat:
			s[k] = mat
			cambio = true
	return cambio


func _celdas_rect(a: Vector2i, b: Vector2i) -> Array:
	var r: Array = []
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			r.append(Vector2i(x, y))
	return r


func _celdas_pincel(c: Vector2i) -> Array:
	var n := maxi(p_suelo_radio, 1)
	var o := (n - 1) / 2
	return _celdas_rect(c - Vector2i(o, o), c + Vector2i(n - 1 - o, n - 1 - o))


func _bordes_muros() -> Dictionary:
	var b: Dictionary = {}
	for w: Dictionary in datos["muros"]:
		var a: Array = w["a"]
		var e: Array = w["b"]
		var ax := roundi(float(a[0]))
		var ay := roundi(float(a[1]))
		var bx := roundi(float(e[0]))
		var by := roundi(float(e[1]))
		if ay == by and absf(float(a[1]) - float(e[1])) < 0.01:
			for x in range(mini(ax, bx), maxi(ax, bx)):
				b["h%d,%d" % [x, ay]] = true
		elif ax == bx and absf(float(a[0]) - float(e[0])) < 0.01:
			for y in range(mini(ay, by), maxi(ay, by)):
				b["v%d,%d" % [ax, y]] = true
	return b


func _rellenar(c: Vector2i, mat: String) -> bool:
	if not _en_mundo(c):
		return false
	var s: Dictionary = datos["suelos"]
	var objetivo := str(s.get("%d,%d" % [c.x, c.y], ""))
	if objetivo == mat:
		return false
	var bordes := _bordes_muros()
	var vistos: Dictionary = {}
	var cola: Array = [c]
	var res: Array = []
	vistos[c] = true
	while not cola.is_empty() and res.size() < 6000:
		var p: Vector2i = cola.pop_back()
		res.append(p)
		var vec := [
			[Vector2i(p.x + 1, p.y), "v%d,%d" % [p.x + 1, p.y]], [Vector2i(p.x - 1, p.y), "v%d,%d" % [p.x, p.y]],
			[Vector2i(p.x, p.y + 1), "h%d,%d" % [p.x, p.y + 1]], [Vector2i(p.x, p.y - 1), "h%d,%d" % [p.x, p.y]]]
		for e: Array in vec:
			var q: Vector2i = e[0]
			if vistos.has(q) or not _en_mundo(q) or bordes.has(e[1]):
				continue
			if str(s.get("%d,%d" % [q.x, q.y], "")) != objetivo:
				continue
			vistos[q] = true
			cola.append(q)
	return _poner_celdas(res, mat)


func _añadir_muro(a: Vector2, b: Vector2) -> bool:
	if a.distance_to(b) < 0.01:
		return false
	for w: Dictionary in datos["muros"]:
		var wa := Vector2(float(w["a"][0]), float(w["a"][1]))
		var wb := Vector2(float(w["b"][0]), float(w["b"][1]))
		if (wa.is_equal_approx(a) and wb.is_equal_approx(b)) or (wa.is_equal_approx(b) and wb.is_equal_approx(a)):
			return false
	(datos["muros"] as Array).append({"a": [a.x, a.y], "b": [b.x, b.y], "mat": p_muro_mat, "alto": p_muro_alto, "grosor": p_muro_grosor})
	return true


func _esquina(p: Vector3, fino: bool = false) -> Vector2:
	var paso := 0.5 if fino else 1.0
	return Vector2(clampf(roundf(p.x / paso) * paso, 0.0, ancho), clampf(roundf(p.z / paso) * paso, 0.0, alto))


func _restringir(desde: Vector2, a: Vector2, libre: bool) -> Vector2:
	if libre:
		return a
	var d := a - desde
	return Vector2(a.x, desde.y) if absf(d.x) >= absf(d.y) else Vector2(desde.x, a.y)


func _muro_cercano(p: Vector3, maxd: float) -> Dictionary:
	var mejor: Dictionary = {}
	var md := maxd
	var muros: Array = datos["muros"]
	for i in muros.size():
		var a := Vector2(float(muros[i]["a"][0]), float(muros[i]["a"][1]))
		var b := Vector2(float(muros[i]["b"][0]), float(muros[i]["b"][1]))
		var q := Vector2(p.x, p.z)
		var ab := b - a
		var l2 := ab.length_squared()
		if l2 < 0.0001:
			continue
		var t := clampf((q - a).dot(ab) / l2, 0.0, 1.0)
		var dd := q.distance_to(a + ab * t)
		if dd < md:
			md = dd
			mejor = {"i": i, "t": t, "largo": sqrt(l2), "d": dd}
	return mejor


func _pos_hueco(h: Dictionary) -> Vector3:
	var w: Dictionary = (datos["muros"] as Array)[int(h["muro"])]
	var a := Vector2(float(w["a"][0]), float(w["a"][1]))
	var b := Vector2(float(w["b"][0]), float(w["b"][1]))
	var p := a.lerp(b, float(h["t"]))
	return Vector3(p.x, 0, p.y)


func _t_hueco(muro: Dictionary, ancho_m: float) -> float:
	var largo: float = muro["largo"]
	var hw := ancho_m * MundoScript.M2U * 0.5
	var s: float = float(muro["t"]) * largo
	if ajuste > 0.0 and not Input.is_key_pressed(KEY_ALT):
		s = roundf(s / ajuste) * ajuste
	return clampf(s, hw, maxf(hw, largo - hw)) / largo


func _añadir_hueco(muro_i: int, t: float) -> void:
	var hs: Array = datos["huecos"]
	var largo := _largo_muro(muro_i)
	var hw := p_hueco_ancho * MundoScript.M2U * 0.5
	for k in range(hs.size() - 1, -1, -1):
		var h: Dictionary = hs[k]
		if int(h["muro"]) == muro_i and absf(float(h["t"]) - t) * largo < hw + float(h["ancho"]) * MundoScript.M2U * 0.5:
			hs.remove_at(k)
	hs.append({"muro": muro_i, "t": t, "tipo": p_hueco_tipo, "ancho": p_hueco_ancho, "abierta": false})


func _largo_muro(i: int) -> float:
	var w: Dictionary = (datos["muros"] as Array)[i]
	return Vector2(float(w["a"][0]), float(w["a"][1])).distance_to(Vector2(float(w["b"][0]), float(w["b"][1])))


# ================================================================== entrada
func _unhandled_input(ev: InputEvent) -> void:
	if not activo:
		return
	if ev is InputEventMouseButton:
		_boton(ev)
	elif ev is InputEventMouseMotion:
		_movimiento(ev)


func _boton(ev: InputEventMouseButton) -> void:
	_mouse = ev.position
	match ev.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if not ev.pressed:
				return
			var arriba := ev.button_index == MOUSE_BUTTON_WHEEL_UP
			if ev.shift_pressed and (herramienta in ["objeto", "imagen"] or sel_tipo != ""):
				_girar_con_rueda(15.0 if arriba else -15.0)
			else:
				_zoom(0.88 if arriba else 1.14, ev.position)
		MOUSE_BUTTON_MIDDLE:
			_medio = ev.pressed
		MOUSE_BUTTON_RIGHT:
			if ev.pressed:
				_der = true
				_der_mov = false
				_der_ini = ev.position
			else:
				_der = false
				if not _der_mov:
					_clic_derecho(ev.position)
		MOUSE_BUTTON_LEFT:
			if ev.pressed:
				_izq = true
				_izq_pulsado(ev)
			else:
				_izq = false
				_izq_soltado(ev)


func _movimiento(ev: InputEventMouseMotion) -> void:
	_mouse = ev.position
	if _medio or (_der and vista == "2d"):
		if _der and ev.position.distance_to(_der_ini) > 5.0:
			_der_mov = true
		if _medio or _der_mov:
			_paneo(ev.relative)
		return
	if _der and vista == "3d":
		if ev.position.distance_to(_der_ini) > 5.0:
			_der_mov = true
		if _der_mov:
			_yaw -= ev.relative.x * 0.006
			_pitch = clampf(_pitch + ev.relative.y * 0.006, 0.12, 1.5)
			_aplicar_camara()
		return
	_actualizar_hover()
	if _izq:
		_izq_arrastrado(ev)


func _actualizar_hover() -> void:
	var p := _punto_suelo(_mouse)
	_hover_ok = p.is_finite()
	if _hover_ok:
		_hover = p
		_hover_pos = Vector3(p.x, mundo.altura_en(p.x, p.z), p.z)
		if herramienta == "objeto" and vista == "3d":
			var o := _cam.project_ray_origin(_mouse)
			var h: Dictionary = mundo.golpear(o, _cam.project_ray_normal(_mouse))
			if not h.is_empty() and h["tipo"] == "objetos" and (h["normal"] as Vector3).y > 0.6:
				_hover_pos = Vector3(p.x, (h["pos"] as Vector3).y, p.z)
		_hover_pos = _ajustar(_hover_pos)
	_mover_fantasma()


func _ajustar(v: Vector3) -> Vector3:
	if ajuste <= 0.0 or Input.is_key_pressed(KEY_ALT):
		return v
	return Vector3(roundf(v.x / ajuste) * ajuste, v.y, roundf(v.z / ajuste) * ajuste)


func _celda(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x), floori(p.z))


## Cierra la calle que se está trazando (mínimo dos puntos) y la añade como camino con adoquín.
func _terminar_calle() -> void:
	if _calle_pts.size() >= 2:
		_antes()
		var cat: Array = mundo.catalogo_materiales("camino")
		var mat := p_calle_mat
		if mat == "" and not cat.is_empty():
			mat = str((cat[0] as Dictionary).get("id", ""))
		(datos["caminos"] as Array).append({"puntos": _calle_pts.duplicate(true), "mat": mat, "ancho": p_calle_ancho * MundoScript.M2U,
			"calle": true, "acera": p_calle_acera})
		mundo.actualizar_parte("caminos")
		_emitir()
	_calle_pts.clear()


func _quitar_calle_cercana() -> void:
	var lista: Array = datos["caminos"]
	var mejor := -1
	var md := 1.6
	var q := Vector2(_hover.x, _hover.z)
	for k in lista.size():
		var c: Dictionary = lista[k]
		if not bool(c.get("calle", false)):
			continue
		var pts: Array = c["puntos"]
		for j in pts.size() - 1:
			var cp := Geometry2D.get_closest_point_to_segment(q, Vector2(pts[j][0], pts[j][1]), Vector2(pts[j + 1][0], pts[j + 1][1]))
			var dd := q.distance_to(cp)
			if dd < md:
				md = dd
				mejor = k
	if mejor >= 0:
		_antes()
		lista.remove_at(mejor)
		mundo.actualizar_parte("caminos")
		_emitir()


func _clic_derecho(_mp: Vector2) -> void:
	match herramienta:
		"calle":
			if not _calle_pts.is_empty():
				_terminar_calle()
			elif _hover_ok:
				_quitar_calle_cercana()
		"muro":
			_muro_activo = false
		"suelo":
			if _hover_ok:
				_antes()
				if _poner_celdas(_celdas_pincel(_celda(_hover)), ""):
					mundo.actualizar_parte("suelos")
					_emitir()
		"hueco":
			if _hover_ok:
				var hs: Array = datos["huecos"]
				var mejor := -1
				var md := 0.8
				for k in hs.size():
					var dd := _pos_hueco(hs[k]).distance_to(Vector3(_hover.x, 0, _hover.z))
					if dd < md:
						md = dd
						mejor = k
				if mejor >= 0:
					_antes()
					hs.remove_at(mejor)
					mundo.actualizar_parte("muros")
					_emitir()
		_:
			if sel_tipo != "":
				_limpiar_sel()


func _girar_con_rueda(grados: float) -> void:
	if herramienta in ["objeto", "imagen"]:
		p_modelo_rot = fposmod(p_modelo_rot + grados, 360.0)
		_mover_fantasma()
		estado_cambiado.emit()
	elif sel_tipo in ["objetos", "imagenes"]:
		set_prop("rot", fposmod(float(get_prop("rot") if get_prop("rot") != null else 0.0) + grados, 360.0))


func _izq_pulsado(ev: InputEventMouseButton) -> void:
	_actualizar_hover()
	if not _hover_ok and herramienta != "seleccionar":
		return
	var shift := ev.shift_pressed
	match herramienta:
		"suelo":
			_antes()
			_borrando = shift
			var mat := "" if shift else p_suelo_mat
			var c := _celda(_hover)
			match p_suelo_modo:
				"pincel":
					_arrastre_suelo = true
					if _poner_celdas(_celdas_pincel(c), mat):
						mundo.actualizar_parte("suelos")
				"rectangulo":
					_arrastre_suelo = true
					_c_ini = c
				"relleno":
					if _rellenar(c, mat):
						mundo.actualizar_parte("suelos")
						_emitir()
		"muro":
			if ev.double_click:
				_muro_activo = false
				return
			var e := _esquina(_hover, Input.is_key_pressed(KEY_CTRL))
			if _muro_activo:
				var f := _restringir(_muro_ult, e, Input.is_key_pressed(KEY_ALT))
				_antes()
				if _añadir_muro(_muro_ult, f):
					mundo.actualizar_parte("muros")
					_emitir()
				_muro_ult = f
				_muro_ini_arrastre = false
			else:
				_muro_activo = true
				_muro_ult = e
				_muro_ini_arrastre = true
		"habitacion":
			_arrastre_suelo = true
			_c_ini = Vector2i(roundi(_esquina(_hover).x), roundi(_esquina(_hover).y))
		"interior":
			_arrastre_suelo = true
			_c_ini = _celda(_hover)
		"hueco":
			var m := _muro_cercano(_hover, 0.7)
			if not m.is_empty():
				_antes()
				_añadir_hueco(int(m["i"]), _t_hueco(m, p_hueco_ancho))
				mundo.actualizar_parte("muros")
				_emitir()
		"objeto":
			if p_modelo_id != "":
				_antes()
				(datos["objetos"] as Array).append({"uid": _uid("o"), "modelo": p_modelo_id, "pos": [_hover_pos.x, _hover_pos.y, _hover_pos.z],
					"rot": p_modelo_rot, "esc": p_modelo_esc, "oculto": false})
				mundo.actualizar_parte("objetos", (datos["objetos"] as Array).size() - 1)
				_emitir()
		"imagen":
			if _tex_img != null and p_img_ruta != "":
				_antes()
				var uid := _uid("i")
				var tam := _tam_imagen()
				var yy := _hover_pos.y + (0.0 if p_img_modo != "cartel" else tam.y * 0.5 + 0.3)
				(datos["imagenes"] as Array).append({"uid": uid, "url": p_img_ruta, "modo": p_img_modo, "pos": [_hover_pos.x, yy, _hover_pos.z],
					"rot": p_modelo_rot, "tam": [tam.x, tam.y]})
				mundo.actualizar_parte("imagenes", (datos["imagenes"] as Array).size() - 1)
				_emitir()
				subir_imagen.emit(p_img_ruta, uid)
		"calle":
			if ev.double_click:
				_terminar_calle()
			else:
				var pc := _ajustar(Vector3(_hover.x, 0.0, _hover.z))
				var pc2 := [snappedf(pc.x, 0.25), snappedf(pc.z, 0.25)]
				if _calle_pts.is_empty() or Vector2(_calle_pts[_calle_pts.size() - 1][0], _calle_pts[_calle_pts.size() - 1][1]).distance_to(Vector2(pc2[0], pc2[1])) > 0.2:
					_calle_pts.append(pc2)
		"luz":
			_antes()
			(datos["luces"] as Array).append({"uid": _uid("l"), "pos": [_hover_pos.x, maxf(_hover_pos.y, 0.0) + 1.4, _hover_pos.z], "color": p_luz_color,
				"energia": p_luz_energia, "radio": p_luz_radio, "parpadeo": p_luz_parpadeo})
			mundo.actualizar_parte("luces", (datos["luces"] as Array).size() - 1)
			_emitir()
		"seleccionar":
			_pulsar_seleccion(ev)


func _izq_arrastrado(ev: InputEventMouseMotion) -> void:
	match herramienta:
		"suelo":
			if _arrastre_suelo and p_suelo_modo == "pincel" and _hover_ok:
				if _poner_celdas(_celdas_pincel(_celda(_hover)), "" if _borrando else p_suelo_mat):
					mundo.actualizar_parte("suelos")
		"seleccionar":
			if not _gz.is_empty():
				_arrastrar_gizmo(ev.alt_pressed, ev.shift_pressed)


func _izq_soltado(_ev: InputEventMouseButton) -> void:
	match herramienta:
		"suelo":
			if _arrastre_suelo and p_suelo_modo == "rectangulo" and _hover_ok:
				if _poner_celdas(_celdas_rect(_c_ini, _celda(_hover)), "" if _borrando else p_suelo_mat):
					mundo.actualizar_parte("suelos")
			_arrastre_suelo = false
			_emitir()
		"interior":
			if _arrastre_suelo and _hover_ok:
				crear_interior_aqui(_celdas_rect(_c_ini, _celda(_hover)))
			_arrastre_suelo = false
		"habitacion":
			if _arrastre_suelo and _hover_ok:
				var e := _esquina(_hover)
				var a := Vector2i(mini(_c_ini.x, roundi(e.x)), mini(_c_ini.y, roundi(e.y)))
				var b := Vector2i(maxi(_c_ini.x, roundi(e.x)), maxi(_c_ini.y, roundi(e.y)))
				if b.x > a.x and b.y > a.y:
					_antes()
					_poner_celdas(_celdas_rect(a, b - Vector2i(1, 1)), p_suelo_mat)
					var ma := Vector2(a); var mb := Vector2(b)
					_añadir_muro(Vector2(ma.x, ma.y), Vector2(mb.x, ma.y))
					_añadir_muro(Vector2(mb.x, ma.y), Vector2(mb.x, mb.y))
					_añadir_muro(Vector2(ma.x, mb.y), Vector2(mb.x, mb.y))
					_añadir_muro(Vector2(ma.x, ma.y), Vector2(ma.x, mb.y))
					mundo.actualizar_parte("suelos")
					mundo.actualizar_parte("muros")
					_emitir()
			_arrastre_suelo = false
		"muro":
			if _muro_ini_arrastre and _muro_activo and _hover_ok:
				var e2 := _restringir(_muro_ult, _esquina(_hover, Input.is_key_pressed(KEY_CTRL)), Input.is_key_pressed(KEY_ALT))
				if e2.distance_to(_muro_ult) > 0.4:
					_antes()
					if _añadir_muro(_muro_ult, e2):
						mundo.actualizar_parte("muros")
						_emitir()
					_muro_ult = e2
			_muro_ini_arrastre = false
		"seleccionar":
			if not _gz.is_empty():
				if _cambio_gz:
					_emitir()
				else:
					if not _undo.is_empty():
						_undo.pop_back()
				_gz = {}
				_cambio_gz = false


# ================================================================== selección con ratón y gizmo
func _pulsar_seleccion(ev: InputEventMouseButton) -> void:
	var hit := _gizmo_hit(ev.position)
	if hit != "":
		_empezar_gizmo(hit)
		return
	var o := _cam.project_ray_origin(ev.position)
	var h: Dictionary = mundo.golpear(o, _cam.project_ray_normal(ev.position))
	if not h.is_empty() and h["tipo"] in ["objetos", "imagenes", "luces"]:
		var i := _indice_de(h["tipo"], h["uid"])
		if i >= 0:
			seleccionar(h["tipo"], i)
			if h["tipo"] != "luces":
				_empezar_gizmo("c")
			return
	if _hover_ok:
		var hs: Array = datos["huecos"]
		for k in hs.size():
			var hw := maxf(float(hs[k]["ancho"]) * MundoScript.M2U * 0.5, 0.3)
			if _pos_hueco(hs[k]).distance_to(Vector3(_hover.x, 0, _hover.z)) < hw:
				seleccionar("huecos", k)
				return
		var m := _muro_cercano(_hover, 0.4)
		if not m.is_empty():
			seleccionar("muros", int(m["i"]))
			return
	_limpiar_sel()


func gizmo_centro() -> Vector3:
	var d := sel_dict()
	if d.is_empty():
		return Vector3.ZERO
	match sel_tipo:
		"muros":
			var a := Vector3(float(d["a"][0]), 0, float(d["a"][1]))
			var b := Vector3(float(d["b"][0]), 0, float(d["b"][1]))
			return (a + b) * 0.5
		"huecos":
			return _pos_hueco(d)
	return _v3(d.get("pos"))


func _v3(a: Variant) -> Vector3:
	if a is Array and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


func _proy(p: Vector3) -> Vector2:
	return _cam.unproject_position(p)


func _dist_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.001:
		return p.distance_to(a)
	return p.distance_to(a + ab * clampf((p - a).dot(ab) / l2, 0.0, 1.0))


func _gizmo_hit(mp: Vector2) -> String:
	if sel_tipo == "" or sel_dict().is_empty():
		return ""
	var c := gizmo_centro()
	var L := 90.0 * _px_en(c)
	match gizmo:
		"mover":
			if mp.distance_to(_proy(c)) < 13.0:
				return "c"
			var ejes := {"x": Vector3(L, 0, 0), "z": Vector3(0, 0, L)}
			if vista == "3d":
				ejes["y"] = Vector3(0, L, 0)
			for k: String in ejes:
				if _dist_seg(mp, _proy(c), _proy(c + (ejes[k] as Vector3))) < 9.0:
					return k
		"girar":
			if sel_tipo in ["objetos", "imagenes"]:
				var g := _punto_suelo(mp, c.y)
				if g.is_finite() and absf(g.distance_to(c) - L * 0.8) < 11.0 * _px_en(c):
					return "giro"
		"escalar":
			if sel_tipo in ["objetos", "imagenes", "luces"] and mp.distance_to(_proy(c + Vector3(L, 0, 0))) < 14.0:
				return "esc"
	return ""


func _rayo_eje(mp: Vector2, p0: Vector3, dir: Vector3) -> float:
	var o := _cam.project_ray_origin(mp)
	var r := _cam.project_ray_normal(mp)
	var w0 := p0 - o
	var b := dir.dot(r)
	var d := dir.dot(w0)
	var e := r.dot(w0)
	var den := 1.0 - b * b
	if absf(den) < 0.0001:
		return NAN
	return (b * e - d) / den


func _empezar_gizmo(modo: String) -> void:
	var d := sel_dict()
	if d.is_empty():
		return
	var c := gizmo_centro()
	_antes()
	_cambio_gz = false
	_gz = {"modo": modo, "centro": c, "datos0": d.duplicate(true), "mp0": _mouse}
	match modo:
		"c", "x", "z", "y":
			if modo == "c":
				var g := _punto_suelo(_mouse, c.y)
				_gz["hit0"] = g if g.is_finite() else c
			else:
				var dir := {"x": Vector3.RIGHT, "z": Vector3.BACK, "y": Vector3.UP}[modo] as Vector3
				_gz["dir"] = dir
				_gz["t0"] = _rayo_eje(_mouse, c, dir)
		"giro":
			var g2 := _punto_suelo(_mouse, c.y)
			_gz["ang0"] = atan2(g2.z - c.z, g2.x - c.x) if g2.is_finite() else 0.0
		"esc":
			var g3 := _punto_suelo(_mouse, c.y)
			_gz["dist0"] = maxf(g3.distance_to(c), 0.05) if g3.is_finite() else 1.0


func _arrastrar_gizmo(libre: bool, fino: bool) -> void:
	var d := sel_dict()
	if d.is_empty():
		return
	var d0: Dictionary = _gz["datos0"]
	var c: Vector3 = _gz["centro"]
	var modo: String = _gz["modo"]
	match modo:
		"c", "x", "z", "y":
			var delta := Vector3.ZERO
			if modo == "c":
				var g := _punto_suelo(_mouse, c.y)
				if not g.is_finite():
					return
				delta = g - (_gz["hit0"] as Vector3)
			else:
				var t := _rayo_eje(_mouse, c, _gz["dir"])
				if is_nan(t) or is_nan(float(_gz["t0"])):
					return
				delta = (_gz["dir"] as Vector3) * (t - float(_gz["t0"]))
			_aplicar_mover(d, d0, delta, libre or fino)
			_cambio_gz = true
		"giro":
			var g2 := _punto_suelo(_mouse, c.y)
			if not g2.is_finite():
				return
			var ang := atan2(g2.z - c.z, g2.x - c.x)
			var grados := float(d0.get("rot", 0.0)) - rad_to_deg(ang - float(_gz["ang0"]))
			if not libre:
				grados = roundf(grados / 15.0) * 15.0
			d["rot"] = fposmod(grados, 360.0)
			_refrescar_sel(true)
			_cambio_gz = true
		"esc":
			var g3 := _punto_suelo(_mouse, c.y)
			if not g3.is_finite():
				return
			var f := g3.distance_to(c) / float(_gz["dist0"])
			match sel_tipo:
				"objetos":
					d["esc"] = clampf(snappedf(float(d0.get("esc", 1.0)) * f, 0.05), 0.1, 10.0)
					_refrescar_sel(true)
				"imagenes":
					var t0: Array = d0["tam"]
					d["tam"] = [maxf(snappedf(float(t0[0]) * f, 0.1), 0.2), maxf(snappedf(float(t0[1]) * f, 0.1), 0.0)]
					_refrescar_sel(false)
				"luces":
					d["radio"] = clampf(snappedf(float(d0.get("radio", 6.0)) * f, 0.25), 0.5, 40.0)
					_refrescar_sel(false)
			_cambio_gz = true
	estado_cambiado.emit()


func _aplicar_mover(d: Dictionary, d0: Dictionary, delta: Vector3, libre: bool) -> void:
	match sel_tipo:
		"muros":
			var dx := roundf(delta.x)
			var dz := roundf(delta.z)
			if _gz["modo"] == "x": dz = 0.0
			if _gz["modo"] == "z": dx = 0.0
			d["a"] = [float(d0["a"][0]) + dx, float(d0["a"][1]) + dz]
			d["b"] = [float(d0["b"][0]) + dx, float(d0["b"][1]) + dz]
			mundo.actualizar_parte("muros")
		"huecos":
			var w: Dictionary = (datos["muros"] as Array)[int(d["muro"])]
			var a := Vector2(float(w["a"][0]), float(w["a"][1]))
			var b := Vector2(float(w["b"][0]), float(w["b"][1]))
			var q := Vector2((_gz["centro"] as Vector3).x + delta.x, (_gz["centro"] as Vector3).z + delta.z)
			var ab := b - a
			var s := clampf((q - a).dot(ab) / ab.length_squared(), 0.0, 1.0) * ab.length()
			if not libre and ajuste > 0.0:
				s = roundf(s / ajuste) * ajuste
			var hw := float(d["ancho"]) * MundoScript.M2U * 0.5
			d["t"] = clampf(s, hw, maxf(hw, ab.length() - hw)) / ab.length()
			mundo.actualizar_parte("muros")
		_:
			var p0 := _v3(d0.get("pos"))
			var n := p0 + delta
			if not libre and ajuste > 0.0:
				n.x = roundf(n.x / ajuste) * ajuste
				n.z = roundf(n.z / ajuste) * ajuste
				if _gz["modo"] == "y":
					n.y = roundf(n.y / 0.25) * 0.25
			d["pos"] = [n.x, n.y, n.z]
			mundo.refrescar_item(sel_tipo, sel_i) if sel_tipo != "luces" else mundo.actualizar_parte("luces", sel_i)


# ================================================================== teclado
func _unhandled_key_input(ev: InputEvent) -> void:
	if not activo:
		return
	var k := ev as InputEventKey
	if k == null or not k.pressed:
		return
	if k.echo and not (k.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_PAGEUP, KEY_PAGEDOWN]):
		return
	var ctrl := k.ctrl_pressed or k.meta_pressed
	if ctrl:
		match k.keycode:
			KEY_Z:
				if k.shift_pressed: rehacer()
				else: deshacer()
			KEY_Y: rehacer()
			KEY_D: duplicar()
			_: return
		get_viewport().set_input_as_handled()
		return
	var usado := true
	match k.keycode:
		KEY_TAB: alternar_vista()
		KEY_ESCAPE:
			if _muro_activo or not _gz.is_empty():
				_cancelar()
			elif herramienta != "seleccionar":
				elegir_herramienta("seleccionar")
			else:
				_limpiar_sel()
		KEY_ENTER, KEY_KP_ENTER:
			if herramienta == "calle":
				_terminar_calle()
		KEY_DELETE, KEY_BACKSPACE: borrar()
		KEY_R: _girar_con_rueda(-15.0 if k.shift_pressed else 15.0)
		KEY_G: elegir_gizmo("mover")
		KEY_T: elegir_gizmo("girar")
		KEY_E: elegir_gizmo("escalar")
		KEY_LEFT: _empujar(Vector3(-1, 0, 0), k)
		KEY_RIGHT: _empujar(Vector3(1, 0, 0), k)
		KEY_UP: _empujar(Vector3(0, 0, -1), k)
		KEY_DOWN: _empujar(Vector3(0, 0, 1), k)
		KEY_PAGEUP: _empujar(Vector3(0, 1, 0), k)
		KEY_PAGEDOWN: _empujar(Vector3(0, -1, 0), k)
		_:
			if TECLAS.has(k.keycode):
				elegir_herramienta(TECLAS[k.keycode])
			else:
				usado = false
	if usado:
		get_viewport().set_input_as_handled()


func _empujar(dir: Vector3, k: InputEventKey) -> void:
	var d := sel_dict()
	if d.is_empty():
		return
	var paso := 0.1 if k.shift_pressed else (ajuste if ajuste > 0.0 else 0.25)
	if sel_tipo in ["muros"]:
		paso = 1.0
	if vista == "3d" and dir.y == 0.0:
		var q := roundi(_yaw / (PI * 0.5))
		dir = dir.rotated(Vector3.UP, -q * PI * 0.5)
	_antes("empujar")
	var d0 := d.duplicate(true)
	_gz = {"modo": "c", "centro": gizmo_centro()}
	_aplicar_mover(d, d0, dir * paso, true)
	if sel_tipo in ["objetos", "imagenes", "luces"]:
		var p0 := _v3(d0["pos"]) + dir * paso
		d["pos"] = [p0.x, p0.y, p0.z]
		mundo.refrescar_item(sel_tipo, sel_i) if sel_tipo != "luces" else mundo.actualizar_parte("luces", sel_i)
	_gz = {}
	_emitir()


func _process(dt: float) -> void:
	if not activo:
		return
	var foco := get_viewport().gui_get_focus_owner()
	if not (foco is LineEdit or foco is SpinBox or foco is TextEdit):
		var v := Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)), float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
		if v != Vector2.ZERO and not Input.is_key_pressed(KEY_CTRL):
			var vel := (_zoom2d if vista == "2d" else _dist) * 0.9 * dt
			if vista == "2d":
				_objetivo += Vector3(v.x, 0, v.y) * vel
			else:
				var der := _cam.global_transform.basis.x
				var fre := Vector3(-_cam.global_transform.basis.z.x, 0, -_cam.global_transform.basis.z.z).normalized()
				_objetivo += (der * v.x - fre * v.y) * vel
			_aplicar_camara()
	_dibujar_overlay()


# ================================================================== fantasmas
func _quitar_fantasma() -> void:
	if _fantasma != null:
		_fantasma.queue_free()
		_fantasma = null


func _tinte(n: Node) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_override = _mat_fant
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for h in n.get_children():
		_tinte(h)


func _tam_imagen() -> Vector2:
	var asp := 1.0
	if _tex_img != null and _tex_img.get_width() > 0:
		asp = float(_tex_img.get_height()) / float(_tex_img.get_width())
	var w := {"suelo": 3.0, "cartel": 1.5, "standee": 1.0}.get(p_img_modo, 2.0) as float
	return Vector2(w, w * asp)


func _actualizar_fantasma() -> void:
	_quitar_fantasma()
	if not activo:
		return
	match herramienta:
		"objeto":
			if p_modelo_id != "":
				_fantasma = mundo.crear_modelo(p_modelo_id)
				_tinte(_fantasma)
		"imagen":
			if _tex_img != null:
				_fantasma = Node3D.new()
				var mi := MeshInstance3D.new()
				var q := QuadMesh.new()
				q.size = _tam_imagen()
				mi.mesh = q
				var m := StandardMaterial3D.new()
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.albedo_texture = _tex_img
				m.albedo_color = Color(1, 1, 1, 0.6)
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
				mi.material_override = m
				if p_img_modo == "suelo":
					mi.rotation_degrees = Vector3(-90, 0, 0)
					mi.position.y = 0.02
				else:
					mi.position.y = q.size.y * 0.5 + (0.3 if p_img_modo == "cartel" else 0.0)
				_fantasma.add_child(mi)
		"luz":
			var mi2 := MeshInstance3D.new()
			var sp := SphereMesh.new()
			sp.radius = 0.15
			sp.height = 0.3
			mi2.mesh = sp
			mi2.material_override = _mat_fant
			mi2.position.y = 1.4
			_fantasma = Node3D.new()
			_fantasma.add_child(mi2)
	if _fantasma != null:
		add_child(_fantasma)
		_mover_fantasma()


func _mover_fantasma() -> void:
	if _fantasma == null:
		return
	_fantasma.visible = _hover_ok
	_fantasma.position = _hover_pos
	_fantasma.rotation_degrees.y = p_modelo_rot if herramienta != "luz" else 0.0
	if herramienta == "objeto":
		_fantasma.scale = Vector3.ONE * p_modelo_esc


# ================================================================== dibujo del overlay (formas funcionales)
func _tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	_ov_v.append(a); _ov_v.append(b); _ov_v.append(c)
	_ov_c.append(col); _ov_c.append(col); _ov_c.append(col)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(a, b, c, col)
	_tri(a, c, d, col)


func _linea(a: Vector3, b: Vector3, col: Color, px: float = 2.0) -> void:
	var m := (a + b) * 0.5
	var w := px * _px_en(m) * 0.5
	var adelante := -_cam.global_transform.basis.z
	var lado := (b - a).cross(adelante)
	if lado.length_squared() < 1e-10:
		lado = (b - a).cross(Vector3.UP)
		if lado.length_squared() < 1e-10:
			return
	lado = lado.normalized() * w
	_quad(a - lado, a + lado, b + lado, b - lado, col)


func _rect_suelo(x0: float, z0: float, x1: float, z1: float, col: Color, relleno: bool = true, y: float = 0.06) -> void:
	if relleno:
		_quad(Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Color(col, col.a * 0.45))
	var p := [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)]
	for i in 4:
		_linea(p[i], p[(i + 1) % 4], col, 2.0)


func _circulo(c: Vector3, r: float, col: Color, px: float = 2.0) -> void:
	var prev := c + Vector3(r, 0, 0)
	for i in range(1, 49):
		var a := TAU * float(i) / 48.0
		var p := c + Vector3(cos(a) * r, 0, sin(a) * r)
		_linea(prev, p, col, px)
		prev = p


func _caja_alambre(xf: Transform3D, bb: AABB, col: Color) -> void:
	var p: Array = []
	for i in 8:
		p.append(xf * (bb.position + Vector3(bb.size.x * float(i & 1), bb.size.y * float((i >> 1) & 1), bb.size.z * float((i >> 2) & 1))))
	for e: Array in [[0, 1], [1, 3], [3, 2], [2, 0], [4, 5], [5, 7], [7, 6], [6, 4], [0, 4], [1, 5], [2, 6], [3, 7]]:
		_linea(p[e[0]], p[e[1]], col, 2.0)


func _punta(p: Vector3, tam: float, col: Color) -> void:
	var h := tam * 0.5
	_quad(p + Vector3(-h, 0, -h), p + Vector3(h, 0, -h), p + Vector3(h, 0, h), p + Vector3(-h, 0, h), col)
	if vista == "3d":
		_quad(p + Vector3(-h, -h, 0), p + Vector3(h, -h, 0), p + Vector3(h, h, 0), p + Vector3(-h, h, 0), col)


func _dibujar_overlay() -> void:
	_ov_v.clear()
	_ov_c.clear()
	if _hover_ok:
		_dibujar_herramienta()
	_dibujar_seleccion()
	var am := _overlay.mesh as ArrayMesh
	if am == null:
		am = ArrayMesh.new()
		_overlay.mesh = am
	am.clear_surfaces()
	if _ov_v.size() > 0:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _ov_v
		arr[Mesh.ARRAY_COLOR] = _ov_c
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


func _dibujar_herramienta() -> void:
	var h := _hover
	match herramienta:
		"suelo":
			var col := COL_MAL if _borrando or Input.is_key_pressed(KEY_SHIFT) else COL_OK
			if p_suelo_modo == "rectangulo" and _arrastre_suelo:
				var a := _celda(h)
				_rect_suelo(float(mini(a.x, _c_ini.x)), float(mini(a.y, _c_ini.y)), float(maxi(a.x, _c_ini.x) + 1), float(maxi(a.y, _c_ini.y) + 1), col)
			elif p_suelo_modo == "relleno":
				var c := _celda(h)
				_rect_suelo(float(c.x), float(c.y), c.x + 1.0, c.y + 1.0, col)
			else:
				var n := maxi(p_suelo_radio, 1)
				var o := (n - 1) / 2
				var c2 := _celda(h) - Vector2i(o, o)
				_rect_suelo(float(c2.x), float(c2.y), float(c2.x + n), float(c2.y + n), col)
		"muro":
			var e := _esquina(h, Input.is_key_pressed(KEY_CTRL))
			if _muro_activo:
				var f := _restringir(_muro_ult, e, Input.is_key_pressed(KEY_ALT))
				_linea(Vector3(_muro_ult.x, 0.08, _muro_ult.y), Vector3(f.x, 0.08, f.y), COL_ESBOZO, 5.0)
				_punta(Vector3(f.x, 0.08, f.y), 12.0 * _px_en(h), COL_OK)
			else:
				_punta(Vector3(e.x, 0.08, e.y), 12.0 * _px_en(h), COL_OK)
		"interior":
			var a3 := _celda(h)
			if _arrastre_suelo:
				_rect_suelo(float(mini(a3.x, _c_ini.x)), float(mini(a3.y, _c_ini.y)), float(maxi(a3.x, _c_ini.x) + 1), float(maxi(a3.y, _c_ini.y) + 1), COL_SEL)
			else:
				_rect_suelo(float(a3.x), float(a3.y), a3.x + 1.0, a3.y + 1.0, COL_SEL)
		"habitacion":
			var e2 := _esquina(h)
			if _arrastre_suelo:
				_rect_suelo(minf(float(_c_ini.x), e2.x), minf(float(_c_ini.y), e2.y), maxf(float(_c_ini.x), e2.x), maxf(float(_c_ini.y), e2.y), COL_OK)
			else:
				_punta(Vector3(e2.x, 0.08, e2.y), 12.0 * _px_en(h), COL_OK)
		"hueco":
			var m := _muro_cercano(h, 0.7)
			if not m.is_empty():
				var w: Dictionary = (datos["muros"] as Array)[int(m["i"])]
				var a2 := Vector2(float(w["a"][0]), float(w["a"][1]))
				var b2 := Vector2(float(w["b"][0]), float(w["b"][1]))
				var t := _t_hueco(m, p_hueco_ancho)
				var c3 := a2.lerp(b2, t)
				var dir := (b2 - a2).normalized() * p_hueco_ancho * MundoScript.M2U * 0.5
				_linea(Vector3(c3.x - dir.x, 0.1, c3.y - dir.y), Vector3(c3.x + dir.x, 0.1, c3.y + dir.y), COL_OK, 9.0)
		"calle":
			var pe := _ajustar(Vector3(h.x, 0.0, h.z))
			for pt: Array in _calle_pts:
				var cur := Vector3(float(pt[0]), 0.09, float(pt[1]))
				_punta(cur, 10.0 * _px_en(cur), COL_OK)
			var ant := Vector3.INF
			for pt: Array in _calle_pts:
				var cur2 := Vector3(float(pt[0]), 0.09, float(pt[1]))
				if ant != Vector3.INF:
					_linea(ant, cur2, COL_ESBOZO, 5.0)
				ant = cur2
			if ant != Vector3.INF:
				_linea(ant, Vector3(pe.x, 0.09, pe.z), Color(COL_ESBOZO, 0.45), 4.0)
			_punta(Vector3(pe.x, 0.09, pe.z), 12.0 * _px_en(h), COL_OK)
		"imagen", "objeto":
			if _fantasma == null and herramienta == "imagen":
				_punta(Vector3(h.x, 0.08, h.z), 12.0 * _px_en(h), COL_MAL)


func _dibujar_seleccion() -> void:
	var d := sel_dict()
	if d.is_empty():
		return
	var c := gizmo_centro()
	match sel_tipo:
		"muros":
			var a := Vector3(float(d["a"][0]), 0.1, float(d["a"][1]))
			var b := Vector3(float(d["b"][0]), 0.1, float(d["b"][1]))
			_linea(a, b, COL_SEL, 6.0)
		"huecos":
			var w: Dictionary = (datos["muros"] as Array)[int(d["muro"])]
			var a2 := Vector2(float(w["a"][0]), float(w["a"][1]))
			var b2 := Vector2(float(w["b"][0]), float(w["b"][1]))
			var dir := (b2 - a2).normalized() * float(d["ancho"]) * MundoScript.M2U * 0.5
			var m := _pos_hueco(d)
			_linea(Vector3(m.x - dir.x, 0.1, m.z - dir.y), Vector3(m.x + dir.x, 0.1, m.z + dir.y), COL_SEL, 9.0)
		"objetos":
			var n := mundo.nodo_de("objetos", str(d.get("uid", "")))
			if n != null and n.has_meta("aabb"):
				_caja_alambre(n.global_transform, n.get_meta("aabb"), COL_SEL)
		"imagenes":
			var n2 := mundo.nodo_de("imagenes", str(d.get("uid", "")))
			if n2 != null:
				for h in n2.get_children():
					if h is MeshInstance3D and (h as MeshInstance3D).mesh != null:
						_caja_alambre((h as MeshInstance3D).global_transform, (h as MeshInstance3D).mesh.get_aabb(), COL_SEL)
		"luces":
			_circulo(Vector3(c.x, 0.1, c.z), float(d.get("radio", 6.0)), Color(COL_SEL, 0.5), 2.0)
			_punta(c, 14.0 * _px_en(c), COL_SEL)
	# gizmo
	var L := 90.0 * _px_en(c)
	var cg := c if sel_tipo != "muros" and sel_tipo != "huecos" else Vector3(c.x, 0.12, c.z)
	match gizmo:
		"mover":
			_linea(cg, cg + Vector3(L, 0, 0), Color(0.95, 0.3, 0.25), 4.0)
			_punta(cg + Vector3(L, 0, 0), 12.0 * _px_en(c), Color(0.95, 0.3, 0.25))
			_linea(cg, cg + Vector3(0, 0, L), Color(0.3, 0.55, 0.95), 4.0)
			_punta(cg + Vector3(0, 0, L), 12.0 * _px_en(c), Color(0.3, 0.55, 0.95))
			if vista == "3d":
				_linea(cg, cg + Vector3(0, L, 0), Color(0.4, 0.9, 0.4), 4.0)
				_punta(cg + Vector3(0, L, 0), 12.0 * _px_en(c), Color(0.4, 0.9, 0.4))
			_punta(cg, 12.0 * _px_en(c), Color(1, 1, 1, 0.9))
		"girar":
			if sel_tipo in ["objetos", "imagenes"]:
				_circulo(cg, L * 0.8, Color(0.95, 0.8, 0.35), 4.0)
		"escalar":
			if sel_tipo in ["objetos", "imagenes", "luces"]:
				_linea(cg, cg + Vector3(L, 0, 0), Color(0.95, 0.8, 0.35), 3.0)
				_punta(cg + Vector3(L, 0, 0), 16.0 * _px_en(c), Color(0.95, 0.8, 0.35))


# ================================================================== interiores
## Emite crear_interior con las casillas dadas; sin casillas usa la de lo seleccionado (objeto, luz, imagen) o la que mira el ratón.
func crear_interior_aqui(casillas: Array = [], plantilla: String = "") -> void:
	var cs: Array = []
	for c: Variant in casillas:
		cs.append([(c as Vector2i).x, (c as Vector2i).y] if c is Vector2i else [int((c as Array)[0]), int((c as Array)[1])])
	if cs.is_empty():
		var d := sel_dict()
		if not d.is_empty() and d.has("pos"):
			var p := _v3(d.get("pos"))
			cs.append([floori(p.x), floori(p.z)])
		elif _hover_ok:
			var c2 := _celda(_hover)
			cs.append([c2.x, c2.y])
	if cs.is_empty():
		return
	crear_interior.emit(cs, plantilla if plantilla != "" else p_interior_plantilla)


# ================================================================== plantillas
func aplicar_plantilla(nombre: String) -> void:
	var m := _crear_plantilla(nombre)
	if m.is_empty():
		return
	_antes()
	datos.clear()
	datos.merge(m, true)
	_normalizar()
	mundo.construir(datos, ancho, alto)
	_limpiar_sel()
	_emitir()
	_encuadrar()
	_aplicar_camara()


func _mat_id(cat: String, palabras: Array, defecto: String) -> String:
	for e: Variant in mundo.catalogo_materiales(cat):
		var s := (str((e as Dictionary).get("id", "")) + " " + str((e as Dictionary).get("nombre", ""))).to_lower()
		for p: String in palabras:
			if s.contains(p):
				return str((e as Dictionary).get("id", defecto))
	return defecto


func _modelo_id(cat: String, palabras: Array, defecto: String) -> String:
	for e: Variant in mundo.catalogo_modelos(cat):
		var s := (str((e as Dictionary).get("id", "")) + " " + str((e as Dictionary).get("nombre", ""))).to_lower()
		for p: String in palabras:
			if s.contains(p):
				return str((e as Dictionary).get("id", defecto))
	return defecto


func _t_suelo(m: Dictionary, x0: int, y0: int, x1: int, y1: int, mat: String) -> void:
	for y in range(y0, y1):
		for x in range(x0, x1):
			(m["suelos"] as Dictionary)["%d,%d" % [x, y]] = mat


## Cuatro muros (arriba, derecha, abajo, izquierda) = índices base..base+3.
func _t_cuarto(m: Dictionary, x0: int, y0: int, x1: int, y1: int, mat: String) -> int:
	var base := (m["muros"] as Array).size()
	for s: Array in [[x0, y0, x1, y0], [x1, y0, x1, y1], [x0, y1, x1, y1], [x0, y0, x0, y1]]:
		(m["muros"] as Array).append({"a": [s[0], s[1]], "b": [s[2], s[3]], "mat": mat, "alto": 3.0, "grosor": 0.3})
	return base


func _t_muro(m: Dictionary, x0: int, y0: int, x1: int, y1: int, mat: String) -> int:
	(m["muros"] as Array).append({"a": [x0, y0], "b": [x1, y1], "mat": mat, "alto": 3.0, "grosor": 0.3})
	return (m["muros"] as Array).size() - 1


func _tp_hueco(m: Dictionary, muro: int, pos: float, tipo: String, ancho_m: float) -> void:
	var w: Dictionary = (m["muros"] as Array)[muro]
	var a: Array = w["a"]
	var b: Array = w["b"]
	var t := (pos - float(a[0])) / (float(b[0]) - float(a[0])) if float(b[0]) != float(a[0]) else (pos - float(a[1])) / (float(b[1]) - float(a[1]))
	(m["huecos"] as Array).append({"muro": muro, "t": t, "tipo": tipo, "ancho": ancho_m, "abierta": false})


func _t_obj(m: Dictionary, cat: String, palabras: Array, defecto: String, x: float, z: float, rot: float = 0.0, esc: float = 1.0) -> void:
	(m["objetos"] as Array).append({"uid": _uid("o"), "modelo": _modelo_id(cat, palabras, defecto), "pos": [x, 0.0, z], "rot": rot, "esc": esc, "oculto": false})


func _t_luz(m: Dictionary, x: float, y: float, z: float, col: String, energia: float, radio: float, parpadeo: bool = true) -> void:
	(m["luces"] as Array).append({"uid": _uid("l"), "pos": [x, y, z], "color": col, "energia": energia, "radio": radio, "parpadeo": parpadeo})


## Edificio con fachada (cuatro muros altos con material de fachada, suelo de madera, puerta y ventanas hacia la calle).
## lado: hacia dónde da la puerta ("n", "e", "s", "w").
func _t_fachada(m: Dictionary, x0: int, y0: int, x1: int, y1: int, mat: String, lado: String = "s", alto: float = 4.5) -> int:
	_t_suelo(m, x0, y0, x1, y1, _mat_id("suelo", ["madera", "wood", "plank"], "suelo_madera"))
	var b := _t_cuarto(m, x0, y0, x1, y1, mat)
	for k in 4:
		((m["muros"] as Array)[b + k] as Dictionary)["alto"] = alto
	var horiz := lado == "n" or lado == "s"
	var idx: int = {"n": 0, "e": 1, "s": 2, "w": 3}[lado]
	var a0 := float(x0) if horiz else float(y0)
	var a1 := float(x1) if horiz else float(y1)
	_tp_hueco(m, b + idx, (a0 + a1) * 0.5, "puerta", 1.3)
	if a1 - a0 >= 5.0:
		_tp_hueco(m, b + idx, a0 + 1.3, "ventana", 1.1)
		_tp_hueco(m, b + idx, a1 - 1.3, "ventana", 1.1)
	return b


## Calle adoquinada que sigue los puntos [[x, z], ...] (en casillas) con aceras elevadas opcionales.
func _t_calle(m: Dictionary, pts: Array, ancho_m: float = 4.5, acera: bool = true) -> void:
	(m["caminos"] as Array).append({"puntos": pts, "mat": _mat_id("camino", ["adoqu", "cobble"], "camino_adoquin"),
		"ancho": ancho_m * MundoScript.M2U, "calle": true, "acera": acera})


func _crear_plantilla(nombre: String) -> Dictionary:
	var m := {"suelos": {}, "muros": [], "huecos": [], "objetos": [], "imagenes": [], "luces": [], "caminos": [], "ambiente": {"hora": 21.0, "cielo": "", "niebla": 0.0, "interior": true}}
	var madera := _mat_id("suelo", ["madera", "wood", "plank"], "suelo_madera")
	var losa := _mat_id("suelo", ["piedra", "stone", "paving", "losa"], "suelo_piedra")
	var m_piedra := _mat_id("muro", ["piedra", "stone", "rock"], "muro_piedra")
	var m_ladr := _mat_id("muro", ["ladrill", "brick"], "muro_ladrillo")
	var m_mad := _mat_id("muro", ["madera", "wood", "plank"], "muro_madera")
	match nombre:
		"taberna":
			_t_suelo(m, 3, 3, 21, 13, madera)
			var b := _t_cuarto(m, 3, 3, 21, 13, m_ladr)
			_tp_hueco(m, b + 2, 12.0, "puerta", 1.5)
			for x in [7.0, 12.0, 17.0]:
				_tp_hueco(m, b, x, "ventana", 1.2)
			_tp_hueco(m, b + 3, 8.0, "ventana", 1.2)
			for x in [5.0, 6.5, 8.0, 9.5]:
				_t_obj(m, "muebles", ["mesa", "table"], "mesa", x, 5.5)
			for x in [4.5, 6.0, 7.5, 9.0]:
				_t_obj(m, "contenedores", ["barril", "barrel"], "barril", x, 3.8)
			for p: Array in [[10.5, 9.5], [15.0, 9.5], [17.5, 6.0], [7.0, 10.5]]:
				_t_obj(m, "muebles", ["mesa", "table"], "mesa", p[0], p[1])
				for o: Array in [[-1.0, 0.0, 90.0], [1.0, 0.0, -90.0], [0.0, -0.9, 180.0], [0.0, 0.9, 0.0]]:
					_t_obj(m, "muebles", ["silla", "chair", "stool", "taburete"], "silla", float(p[0]) + float(o[0]), float(p[1]) + float(o[1]), o[2])
			_t_obj(m, "decoracion", ["chimenea", "fireplace"], "chimenea", 20.3, 8.0, -90.0)
			_t_obj(m, "contenedores", ["cofre", "chest", "crate", "caja"], "cofre", 4.0, 11.5)
			_t_luz(m, 19.8, 1.0, 8.0, "#ff8a3c", 3.0, 8.0)
			for p2: Array in [[5.0, 3.5], [12.0, 3.5], [19.0, 3.5], [3.5, 12.0]]:
				_t_luz(m, p2[0], 1.4, p2[1], "#ffb070", 1.4, 5.5)
			m["ambiente"] = {"hora": 21.0, "cielo": "", "niebla": 0.0, "interior": true}
		"mazmorra":
			_t_suelo(m, 3, 3, 10, 9, losa)
			_t_suelo(m, 10, 5, 14, 7, losa)
			_t_suelo(m, 14, 4, 21, 12, losa)
			var a := _t_cuarto(m, 3, 3, 10, 9, m_piedra)
			var c := _t_cuarto(m, 14, 4, 21, 12, m_piedra)
			_t_muro(m, 10, 5, 14, 5, m_piedra)
			_t_muro(m, 10, 7, 14, 7, m_piedra)
			_tp_hueco(m, a + 1, 6.0, "arco", 1.8)
			_tp_hueco(m, c + 3, 6.0, "arco", 1.8)
			_tp_hueco(m, a + 2, 5.0, "puerta", 1.2)
			_t_obj(m, "contenedores", ["cofre", "chest"], "cofre", 19.5, 5.2, 180.0)
			_t_obj(m, "contenedores", ["barril", "barrel"], "barril", 4.0, 4.0)
			_t_obj(m, "contenedores", ["caja", "crate"], "caja", 4.9, 4.0)
			for p: Array in [[16.0, 6.0], [16.0, 10.0], [19.0, 6.0], [19.0, 10.0]]:
				_t_obj(m, "decoracion", ["columna", "pillar", "column"], "columna", p[0], p[1])
			_t_luz(m, 3.4, 1.4, 6.0, "#ff9a4a", 1.6, 5.5)
			_t_luz(m, 12.0, 1.3, 5.3, "#ff9a4a", 1.4, 4.5)
			_t_luz(m, 14.4, 1.4, 11.0, "#ff9a4a", 1.6, 6.0)
			_t_luz(m, 20.5, 1.4, 8.0, "#ff9a4a", 1.6, 6.0)
			m["ambiente"] = {"hora": 0.0, "cielo": "", "niebla": 0.1, "interior": true}
		"cueva":
			var roca := _mat_id("suelo", ["roca", "rock", "tierra", "dirt", "piedra", "stone"], "suelo_piedra")
			var m_roca := _mat_id("muro", ["roca", "rock", "piedra", "stone"], "muro_piedra")
			_t_suelo(m, 4, 5, 11, 12, roca)
			_t_suelo(m, 11, 7, 15, 10, roca)
			_t_suelo(m, 15, 4, 21, 11, roca)
			_t_suelo(m, 8, 2, 12, 5, roca)
			for s2: Array in [[4, 5, 8, 5], [8, 2, 12, 2], [12, 2, 12, 7], [11, 7, 15, 7], [15, 7, 15, 4], [15, 4, 21, 4], [21, 4, 21, 11], [15, 11, 21, 11], [15, 11, 15, 10], [11, 10, 15, 10], [11, 12, 11, 10], [4, 12, 11, 12], [4, 5, 4, 12], [8, 5, 8, 2]]:
				_t_muro(m, s2[0], s2[1], s2[2], s2[3], m_roca)
			_t_obj(m, "naturaleza", ["roca", "rock", "stone"], "roca", 6.0, 9.0)
			_t_obj(m, "naturaleza", ["roca", "rock", "stone"], "roca", 18.5, 9.5, 40.0)
			_t_obj(m, "decoracion", ["hueso", "bone", "skull", "calavera"], "huesos", 9.5, 4.0)
			_t_obj(m, "contenedores", ["cofre", "chest"], "cofre", 20.0, 5.0, 180.0)
			_t_luz(m, 6.0, 1.2, 8.0, "#ff9a4a", 1.4, 5.5)
			_t_luz(m, 13.0, 1.2, 8.5, "#7fa0ff", 0.8, 4.5)
			_t_luz(m, 18.0, 1.4, 7.0, "#ff9a4a", 1.4, 6.0)
			m["ambiente"] = {"hora": 0.0, "cielo": "", "niebla": 0.18, "interior": true}
		"torre":
			var losa2 := _mat_id("suelo", ["piedra", "stone", "paving", "losa"], "suelo_piedra")
			var m_p2 := _mat_id("muro", ["piedra", "stone", "rock"], "muro_piedra")
			_t_suelo(m, 8, 4, 16, 12, losa2)
			var t0 := _t_cuarto(m, 8, 4, 16, 12, m_p2)
			_tp_hueco(m, t0 + 2, 12.0, "puerta", 1.4)
			_tp_hueco(m, t0, 12.0, "ventana", 1.0)
			_tp_hueco(m, t0 + 1, 8.0, "ventana", 1.0)
			_tp_hueco(m, t0 + 3, 8.0, "ventana", 1.0)
			_t_muro(m, 12, 4, 12, 8, m_p2)
			_t_obj(m, "muebles", ["estanter", "shelf", "cabinet"], "estanteria", 15.4, 6.0, -90.0)
			_t_obj(m, "muebles", ["mesa", "table"], "mesa", 10.0, 6.0)
			_t_obj(m, "muebles", ["cama", "bed"], "cama", 10.0, 10.5)
			_t_obj(m, "contenedores", ["cofre", "chest"], "cofre", 14.5, 11.0, 180.0)
			_t_obj(m, "decoracion", ["columna", "pillar", "column"], "columna", 14.0, 8.0)
			_t_luz(m, 10.0, 1.5, 6.0, "#ffd9a0", 1.6, 5.5)
			_t_luz(m, 14.5, 1.5, 10.0, "#ff9a4a", 1.4, 5.5)
			m["ambiente"] = {"hora": 22.0, "cielo": "", "niebla": 0.0, "interior": true}
		"casa":
			_t_suelo(m, 6, 4, 18, 12, madera)
			var h := _t_cuarto(m, 6, 4, 18, 12, m_mad)
			var tab := _t_muro(m, 12, 4, 12, 12, m_mad)
			_tp_hueco(m, tab, 9.0, "puerta", 1.0)
			_tp_hueco(m, h + 2, 9.0, "puerta", 1.2)
			_tp_hueco(m, h, 9.0, "ventana", 1.2)
			_tp_hueco(m, h, 15.0, "ventana", 1.2)
			_tp_hueco(m, h + 1, 8.0, "ventana", 1.2)
			_t_obj(m, "muebles", ["cama", "bed"], "cama", 16.4, 5.5)
			_t_obj(m, "muebles", ["estanter", "shelf", "cabinet"], "estanteria", 17.4, 10.8, -90.0)
			_t_obj(m, "contenedores", ["cofre", "chest"], "cofre", 13.0, 11.3)
			_t_obj(m, "muebles", ["mesa", "table"], "mesa", 8.5, 7.0)
			for o: Array in [[-1.0, 0.0, 90.0], [1.0, 0.0, -90.0], [0.0, -0.9, 180.0], [0.0, 0.9, 0.0]]:
				_t_obj(m, "muebles", ["silla", "chair", "stool"], "silla", 8.5 + float(o[0]), 7.0 + float(o[1]), o[2])
			_t_obj(m, "decoracion", ["chimenea", "fireplace"], "chimenea", 7.0, 11.4, 0.0)
			_t_luz(m, 7.0, 0.9, 11.2, "#ff8a3c", 2.0, 6.0)
			_t_luz(m, 15.0, 1.6, 8.0, "#ffd9a0", 1.0, 5.0, false)
			m["ambiente"] = {"hora": 16.0, "cielo": "", "niebla": 0.0, "interior": false}
		"calle_aldea":
			var pasto := _mat_id("terreno", ["grass", "hierba"], "suelo_hierba")
			var fachada := _mat_id("muro", ["ladrill", "brick", "blocks", "wall", "piedra"], "muro_ladrillo")
			_t_suelo(m, 0, 0, 24, 16, pasto)
			_t_calle(m, [[0.0, 8.5], [7.0, 8.5], [12.0, 8.0], [17.0, 8.5], [24.0, 8.5]])
			for e: Array in [[1, 2, 7, 6, "s"], [8, 2, 14, 6, "s"], [15, 2, 22, 6, "s"], [1, 11, 6, 15, "n"], [7, 11, 13, 15, "n"], [14, 11, 23, 15, "n"]]:
				_t_fachada(m, e[0], e[1], e[2], e[3], fachada, e[4])
			for p: Array in [[3.0, 0.8], [11.0, 0.8], [19.0, 0.8], [5.0, 15.5], [16.0, 15.6]]:
				_t_obj(m, "naturaleza", ["arbol_comun", "roble", "arbol"], "arbol", p[0], p[1])
			for p: Array in [[7.4, 6.2], [14.4, 6.2], [6.4, 10.8], [13.4, 10.8]]:
				_t_obj(m, "contenedores", ["barrel", "barril"], "barril", p[0], p[1])
			for x in [4.0, 11.0, 19.0]:
				_t_luz(m, x, 2.0, 6.5, "#ffb070", 1.6, 6.0)
			for x in [3.0, 10.0, 18.0]:
				_t_luz(m, x, 2.0, 10.6, "#ffb070", 1.6, 6.0)
			m["ambiente"] = {"hora": 17.5, "cielo": "", "niebla": 0.1, "interior": false, "clima": "despejado"}
		"plaza":
			var pasto2 := _mat_id("terreno", ["grass", "hierba"], "suelo_hierba")
			var adoq := _mat_id("camino", ["cobble", "adoqu"], "suelo_adoquin")
			var fach2 := _mat_id("muro", ["ladrill", "brick", "blocks", "wall", "piedra"], "muro_ladrillo")
			_t_suelo(m, 0, 0, 24, 16, pasto2)
			_t_suelo(m, 8, 4, 16, 12, adoq)
			_t_calle(m, [[0.0, 8.0], [8.0, 8.0]])
			_t_calle(m, [[16.0, 8.0], [24.0, 8.0]])
			_t_calle(m, [[12.0, 0.0], [12.0, 4.0]])
			_t_calle(m, [[12.0, 12.0], [12.0, 16.0]])
			for e: Array in [[2, 0, 9, 3, "s"], [15, 0, 22, 3, "s"], [2, 13, 9, 16, "n"], [15, 13, 22, 16, "n"], [1, 4, 6, 6, "s"], [18, 10, 23, 12, "n"]]:
				_t_fachada(m, e[0], e[1], e[2], e[3], fach2, e[4])
			_t_obj(m, "decoracion", ["gothic_statue", "estatua", "statue"], "estatua", 12.0, 8.0, 0.0, 1.4)
			for p: Array in [[10.0, 6.0], [14.0, 6.0], [10.0, 10.0], [14.0, 10.0]]:
				_t_obj(m, "luces", ["lantern_01", "farol", "lantern"], "antorcha", p[0], p[1])
				_t_luz(m, p[0], 1.6, p[1], "#ffb070", 1.5, 6.5)
			for p: Array in [[8.6, 4.6], [15.4, 4.6], [8.6, 11.4], [15.4, 11.4]]:
				_t_obj(m, "naturaleza", ["arbol_comun", "roble", "arbol"], "arbol", p[0], p[1])
			for p: Array in [[9.0, 8.0], [15.0, 8.0]]:
				_t_obj(m, "contenedores", ["barrel", "barril"], "barril", p[0], p[1])
			m["ambiente"] = {"hora": 18.0, "cielo": "", "niebla": 0.1, "interior": false, "clima": "despejado"}
		_:
			return {}
	return m
