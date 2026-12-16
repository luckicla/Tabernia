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
## El generador o el usuario cambió el tamaño del mapa (casillas): main.gd debe guardar datos["ancho"] y datos["alto"].
signal tamano_cambiado(ancho: int, alto: int)
## Se eligió una imagen del disco para el fondo 2D o el cielo: el llamante la sube y cambia datos[clave]["ref"].
signal subir_archivo(ruta: String, que: String)
## Aviso corto para el usuario (la interfaz lo muestra).
signal mensaje(texto: String)

const MundoScript := preload("res://scripts/mundo/mundo.gd")
const Prep := preload("res://scripts/preparacion.gd")
const AmbienteScript := preload("res://scripts/mundo/ambiente.gd")
const ExtrasScript := preload("res://scripts/ui/creador/extras.gd")
const Terra := preload("res://scripts/ui/creador/terraformar.gd")
const Poblado := preload("res://scripts/ui/creador/poblado.gd")
const TerrenoScript := preload("res://scripts/mundo/terreno.gd")

const HERRAMIENTAS := ["seleccionar", "suelo", "muro", "habitacion", "hueco", "objeto", "imagen", "luz", "calle", "interior",
	"terreno", "lago", "rio", "vegetacion", "poblado", "cueva", "niebla_zona"]
const TECLAS := {KEY_V: "seleccionar", KEY_F: "suelo", KEY_M: "muro", KEY_H: "habitacion", KEY_P: "hueco", KEY_O: "objeto", KEY_I: "imagen", KEY_L: "luz", KEY_C: "calle", KEY_N: "interior",
	KEY_B: "terreno", KEY_K: "vegetacion", KEY_J: "rio"}
const TIPOS_UID := ["objetos", "imagenes", "luces", "lagos", "zonas_niebla"]
const COL_X := Color(0.95, 0.3, 0.25)
const COL_Y := Color(0.4, 0.9, 0.4)
const COL_Z := Color(0.3, 0.55, 0.95)
const PALABRAS_LUZ := ["lampara", "lámpara", "lamp", "farol", "lantern", "vela", "candle", "antorcha", "torch", "brasero", "candelabro", "candelero", "candleholder", "chandelier", "candil", "chimenea", "hoguera"]
const COL_SEL := Color(0.98, 0.82, 0.42, 0.95)
const COL_OK := Color(0.45, 0.9, 0.5, 0.55)
const COL_MAL := Color(0.9, 0.3, 0.25, 0.55)
const COL_ESBOZO := Color(1.0, 1.0, 1.0, 0.8)
const MAX_DESHACER := 80
const CLAVES_AMBIENTE := ["hora", "interior", "niebla", "cielo", "clima", "preajuste", "color_cielo", "color_horizonte", "color_sol", "color_ambiente",
	"color_niebla", "nubes", "estrellas", "sol_energia", "ambiente_energia", "nieve_suelo", "relampagos", "ceniza", "particulas",
	"cielo_imagen", "cielo_rot", "cielo_energia", "musica", "volumen_musica", "fundido_musica"]

const SHADER_REJILLA := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec2 celdas = vec2(24.0, 16.0);
uniform vec4 color : source_color = vec4(0.95, 0.88, 0.7, 0.4);
uniform int hex = 0;
uniform float subdiv = 5.0;
float hex_dist(vec2 p) {
	p = abs(p);
	return max(dot(p, normalize(vec2(1.0, 1.7320508))), p.x);
}
void fragment() {
	vec2 g = UV * celdas;
	float l;
	float l5;
	if (hex == 1) {
		vec2 r = vec2(1.0, 1.7320508);
		vec2 h = r * 0.5;
		vec2 a = mod(g, r) - h;
		vec2 b = mod(g - h, r) - h;
		vec2 gv = dot(a, a) < dot(b, b) ? a : b;
		float d = 0.5 - hex_dist(gv);
		float w = max(fwidth(d), 0.0001);
		l = 1.0 - clamp(d / w, 0.0, 1.0);
		l5 = 0.0;
	} else {
		vec2 w = max(fwidth(g), vec2(0.0001));
		vec2 f = abs(fract(g - 0.5) - 0.5) / w;
		l = 1.0 - clamp(min(f.x, f.y), 0.0, 1.0);
		vec2 g5 = g / subdiv;
		vec2 w5 = max(fwidth(g5), vec2(0.0001));
		vec2 f5 = abs(fract(g5 - 0.5) - 0.5) / w5;
		l5 = 1.0 - clamp(min(f5.x, f5.y), 0.0, 1.0);
	}
	ALBEDO = color.rgb;
	ALPHA = max(l * color.a, l5 * min(color.a * 2.0, 0.9));
}
"""

# ---- estado público
var mundo: MundoScript = null
var datos: Dictionary = {}          ## el diccionario "mundo" de la escena (se edita en sitio)
var escena: Dictionary = {}         ## la escena completa (datos v2) a la que pertenece `datos`; la fija main.gd al abrir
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
## Al cambiar de tipo de hueco se cargan sus medidas por defecto (catalogo TIPOS_HUECO de mundo.gd); luego se pueden ajustar.
var p_hueco_tipo: String = "puerta":
	set(v):
		p_hueco_tipo = v
		var sp: Dictionary = MundoScript.TIPOS_HUECO.get(v, {})
		if not sp.is_empty():
			p_hueco_ancho = float(sp["ancho"])
			p_hueco_alto = float(sp["alto"])
var p_hueco_ancho: float = 1.0
var p_hueco_alto: float = 2.1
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
var p_interior_plantilla: String = "taberna"
var p_calle_tipo: String = "calle"  ## "calle" (empedrada) o "camino" (borde fundido con el terreno)
# terreno
var p_terr_modo: String = "subir"   ## subir, bajar, alisar, aplanar, ruido, erosion, terraza, acantilado, rampa, pintar
var p_terr_radio: float = 5.0
var p_terr_fuerza: float = 3.0
var p_terr_capa: int = 1            ## 0 hierba, 1 tierra, 2 roca, 3 nieve, -1 borrar pintura
var p_terr_paso: float = 1.5        ## altura del escalón (terraza)
var p_terr_altura: float = 3.0      ## altura del acantilado (negativa baja)
var p_terr_ancho: float = 4.0       ## ancho de la rampa y zona del acantilado
# agua
var p_rio_ancho: float = 3.0
var p_rio_prof: float = 0.9
var p_lago_radio: float = 6.0
var p_lago_prof: float = 1.2
var p_lago_color: String = "#1f5470"
# vegetación y rocas
var p_veg_modelos: Array = []
var p_veg_radio: float = 6.0
var p_veg_densidad: float = 0.25    ## instancias por casilla cuadrada
var p_veg_esc_min: float = 0.8
var p_veg_esc_max: float = 1.3
var p_veg_rot: bool = true
var p_veg_alinear: float = 0.0      ## 0 vertical, 1 alineado a la pendiente
var p_veg_pend_max: float = 0.9
var p_veg_borrar: bool = false
var p_veg_col: bool = true
# poblado, niebla, otros
var p_pob_densidad: float = 0.8
var p_niebla_color: String = "#d5dde6"
var p_niebla_densidad: float = 0.5
var p_niebla_alto: float = 3.0
var mostrar_rejilla: bool = true
var pegar_al_suelo: bool = true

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
var _pinta: bool = false
var _quitar: bool = false            ## trazo con el botón derecho: hace lo contrario de la herramienta (baja, borra...)
var _a_ini: Vector2 = Vector2.ZERO
var _ult_stamp: Vector2 = Vector2(-999, -999)
var _rio_pts: Array = []
var _terr_rect: Rect2i = Rect2i()
var _ult_t_terr: int = 0
var _rej_sucia: bool = true
var _rej_clave: String = ""
var _rejilla_t: MeshInstance3D = MeshInstance3D.new()
var _c_ini3: Vector3 = Vector3.ZERO
var _caja_ini: Vector2 = Vector2.ZERO
var _caja_activa: bool = false
var _caja_ctl: Control = null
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

	var mrt := StandardMaterial3D.new()
	mrt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mrt.vertex_color_use_as_albedo = true
	mrt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mrt.render_priority = 5
	_rejilla_t.material_override = mrt
	_rejilla_t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rejilla_t.extra_cull_margin = 4000.0
	add_child(_rejilla_t)
	gizmo_comun = Gizmo.new()
	gizmo_comun.auto_entrada = false
	gizmo_comun.arrastrando.connect(_gizmo_arrastrando)
	gizmo_comun.terminado.connect(_gizmo_terminado)
	add_child(gizmo_comun)
	var capa_caja := CanvasLayer.new()
	capa_caja.layer = 4
	add_child(capa_caja)
	_caja_ctl = Control.new()
	_caja_ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caja_ctl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_caja_ctl.draw.connect(func() -> void:
		if _caja_activa:
			var r := Rect2(_caja_ini, _mouse - _caja_ini).abs()
			_caja_ctl.draw_rect(r, Color(0.98, 0.82, 0.42, 0.14))
			_caja_ctl.draw_rect(r, Color(0.98, 0.82, 0.42, 0.9), false, 2.0))
	capa_caja.add_child(_caja_ctl)
	_mat_fant.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_fant.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_fant.albedo_color = COL_OK
	_mat_fant.cull_mode = BaseMaterial3D.CULL_DISABLED
	AjustesCreador.avisador.cambiado.connect(_al_ajuste)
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
	_post_construir()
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
	vista = str(AjustesCreador.v("cam_vista_inicial"))
	_poner_vista(vista)
	aplicar_ajustes()
	set_process(true)
	set_process_unhandled_input(true)
	set_process_unhandled_key_input(true)
	estado_cambiado.emit()


## La escena completa en formato estándar (datos v2 con "mundo"): lo que guarda la biblioteca de mapas y se importa a una campaña.
## Es la escena que pasó main.gd; sin ella (pruebas sueltas) se arma una escena vacía con este mundo.
func datos_escena() -> Dictionary:
	if not escena.is_empty() and escena.get("mundo") is Dictionary and is_same(escena["mundo"], datos):
		escena["ancho"] = ancho
		escena["alto"] = alto
		return escena
	var e: Dictionary = Prep.escena_vacia(ancho, alto)
	e["mundo"] = datos
	return e


## Miniatura de lo que se ve (Image) o null si no hay pantalla (modo headless).
func miniatura() -> Image:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return null
	var t := get_viewport().get_texture()
	var im: Image = t.get_image() if t != null else null
	return im if im != null and not im.is_empty() else null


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
	for k: String in ["muros", "huecos", "objetos", "imagenes", "luces", "caminos", "lagos", "zonas_niebla", "dispersion"]:
		if not datos.has(k): datos[k] = []
	if not datos.has("ambiente"):
		datos["ambiente"] = {"hora": 18.0, "cielo": "", "niebla": 0.0, "interior": false}
	for k: String in ["objetos", "imagenes", "luces", "lagos", "zonas_niebla"]:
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
	_aplicar_fondo2d()
	_rej_sucia = true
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
		_cam.fov = float(AjustesCreador.v("cam_fov"))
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
		_zoom2d = clampf(_zoom2d * factor, 3.0, maxf(float(AjustesCreador.v("cam_zoom_max")), 20.0))
		_aplicar_camara()
		var despues := _punto_suelo(mp)
		if antes.is_finite() and despues.is_finite():
			_objetivo += antes - despues
	else:
		_dist = clampf(_dist * factor, 2.0, maxf(float(AjustesCreador.v("cam_zoom_max")), 20.0))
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
	_post_construir()
	_emitir()


func _emitir() -> void:
	cambiado.emit(datos)
	estado_cambiado.emit()


# ================================================================== selección y propiedades
var _sel_set: Dictionary = {}   ## uid -> tipo: selección múltiple (incluye la principal)
var _sel_uid: String = ""
var _portapapeles: Array = []
var extras: Node = null
var gizmo_comun: Gizmo = null
var _en_gizmo_comun: bool = false


func _limpiar_sel() -> void:
	sel_tipo = ""
	sel_i = -1
	_sel_uid = ""
	_sel_set.clear()
	_actualizar_objetivos_gizmo()
	estado_cambiado.emit()


func seleccionar(tipo: String, i: int) -> void:
	sel_tipo = tipo
	sel_i = i
	_sel_set.clear()
	_sel_uid = ""
	var d := sel_dict()
	if tipo in TIPOS_UID and not d.is_empty():
		_sel_uid = str(d.get("uid", ""))
		_sel_set[_sel_uid] = tipo
	_actualizar_objetivos_gizmo()
	estado_cambiado.emit()


## Ctrl o Mayús + clic: añade o quita de la selección.
func alternar_en_seleccion(tipo: String, i: int) -> void:
	if not (tipo in TIPOS_UID):
		seleccionar(tipo, i)
		return
	var lista: Array = datos.get(tipo, [])
	if i < 0 or i >= lista.size():
		return
	var uid := str((lista[i] as Dictionary).get("uid", ""))
	if _sel_set.has(uid):
		_sel_set.erase(uid)
		if uid == _sel_uid:
			_sel_uid = ""
			sel_tipo = ""
			sel_i = -1
			for u: String in _sel_set:
				_sel_uid = u
				sel_tipo = str(_sel_set[u])
				sel_i = _indice_de(sel_tipo, u)
				break
	else:
		_sel_set[uid] = tipo
		_sel_uid = uid
		sel_tipo = tipo
		sel_i = i
	_actualizar_objetivos_gizmo()
	estado_cambiado.emit()


func seleccionar_lista(items: Array) -> void:
	_sel_set.clear()
	_sel_uid = ""
	sel_tipo = ""
	sel_i = -1
	for it: Array in items:
		var i := _indice_de(str(it[0]), str(it[1]))
		if i < 0:
			continue
		_sel_set[str(it[1])] = str(it[0])
		_sel_uid = str(it[1])
		sel_tipo = str(it[0])
		sel_i = i
	_actualizar_objetivos_gizmo()
	estado_cambiado.emit()


func seleccionar_todo() -> void:
	var items: Array = []
	for t: String in ["objetos", "imagenes", "luces"]:
		for d: Dictionary in datos.get(t, []):
			if not bool(d.get("bloq", false)) and not bool(d.get("ed_oculto", false)):
				items.append([t, str(d.get("uid", ""))])
	seleccionar_lista(items)


## [{"t": tipo, "i": indice, "d": diccionario}] de todo lo seleccionado (la principal la última).
func seleccion() -> Array:
	var r: Array = []
	for uid: String in _sel_set:
		var t := str(_sel_set[uid])
		var i := _indice_de(t, uid)
		if i >= 0:
			r.append({"t": t, "i": i, "d": (datos[t] as Array)[i]})
	if r.is_empty() and sel_tipo != "":
		var d := sel_dict()
		if not d.is_empty():
			r.append({"t": sel_tipo, "i": sel_i, "d": d})
	return r


func num_seleccion() -> int:
	return seleccion().size()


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


func _reindexar_sel() -> void:
	if _sel_uid != "" and sel_tipo in TIPOS_UID:
		sel_i = _indice_de(sel_tipo, _sel_uid)
		if sel_i < 0:
			_limpiar_sel()


func get_prop(clave: String) -> Variant:
	var d := sel_dict()
	if CLAVES_AMBIENTE.has(clave):
		return (datos["ambiente"] as Dictionary).get(clave)
	if d.is_empty():
		return null
	match clave:
		"y": return float((d.get("pos", [0, 0, 0]) as Array)[1])
		"ancho", "alto", "zocalo":
			if sel_tipo == "huecos":
				return float(MundoScript.spec_hueco(d)[clave])   # lo guardado o, si falta, lo del catalogo del tipo
			if clave == "ancho":
				return float(d["tam"][0]) if sel_tipo == "imagenes" else float(d.get("ancho", 1.0))
			if clave == "alto":
				return float(d["tam"][1]) if sel_tipo == "imagenes" else float(d.get("alto", 3.0))
			return d.get(clave)
		"rotx", "rotz": return float(d.get(clave, 0.0))
		"esc3x": return float((d.get("esc3", [1, 1, 1]) as Array)[0])
		"esc3y": return float((d.get("esc3", [1, 1, 1]) as Array)[1])
		"esc3z": return float((d.get("esc3", [1, 1, 1]) as Array)[2])
		"px", "pz": return float((d.get("pos", [0, 0, 0]) as Array)[0 if clave == "px" else 2])
	return d.get(clave)


## Copia un preajuste de cielo (ambiente.gd PREAJUSTES) en el ambiente de la escena.
func aplicar_preajuste(id: String) -> void:
	_antes("amb_preajuste")
	var a := datos["ambiente"] as Dictionary
	AmbienteScript.volcar_preajuste(a, id)
	_actualizar_ambiente()
	_emitir()
	estado_cambiado.emit()


## Aplica de golpe varios valores del ambiente (ventana "Cielo y clima"): quita las claves de `quitar`, mezcla `cambios` y refresca. Un solo paso de deshacer.
func aplicar_ambiente(cambios: Dictionary, quitar: Array = []) -> void:
	_antes("amb_multi")
	var a := datos["ambiente"] as Dictionary
	for k: Variant in quitar:
		a.erase(k)
	a.merge(cambios, true)
	_actualizar_ambiente()
	_emitir()
	estado_cambiado.emit()


## Borra los colores y valores personalizados del cielo: vuelve a depender solo de la hora.
func restablecer_cielo() -> void:
	_antes("amb_restablecer")
	AmbienteScript.quitar_personalizado(datos["ambiente"] as Dictionary)
	for k: String in ["cielo_imagen", "cielo_rot", "cielo_energia"]:
		(datos["ambiente"] as Dictionary).erase(k)
	_actualizar_ambiente()
	_emitir()
	estado_cambiado.emit()


func set_prop(clave: String, valor: Variant) -> void:
	if CLAVES_AMBIENTE.has(clave):
		_antes("amb_" + clave)
		(datos["ambiente"] as Dictionary)[clave] = valor
		_actualizar_ambiente()
		_emitir()
		return
	var objetivos := seleccion().filter(func(e: Dictionary) -> bool: return e["t"] == sel_tipo)
	if objetivos.is_empty():
		return
	_antes(sel_tipo + str(sel_i) + clave)
	for e: Dictionary in objetivos:
		_poner_prop(str(e["t"]), int(e["i"]), e["d"], clave, valor)
	_emitir()


func _poner_prop(tipo: String, i: int, d: Dictionary, clave: String, valor: Variant) -> void:
	var rapido := false
	match clave:
		"y":
			var p: Array = d["pos"]
			p[1] = float(valor)
			rapido = tipo != "luces"
		"px", "pz":
			var p2: Array = d["pos"]
			p2[0 if clave == "px" else 2] = float(valor)
			rapido = tipo != "luces"
		"ancho", "alto":
			if tipo == "imagenes":
				var t: Array = d["tam"]
				t[0 if clave == "ancho" else 1] = float(valor)
			else:
				d[clave] = float(valor)
		"tipo":
			d[clave] = valor
			if tipo == "huecos":
				# Otro tipo de hueco: sus medidas por defecto (ancho, alto y zocalo).
				var sph: Dictionary = MundoScript.TIPOS_HUECO.get(str(valor), {})
				if not sph.is_empty():
					d["ancho"] = float(sph["ancho"])
					d["alto"] = float(sph["alto"])
					d.erase("zocalo")
		"esc3x", "esc3y", "esc3z":
			var e3: Array = d.get("esc3", [1.0, 1.0, 1.0])
			e3[["esc3x", "esc3y", "esc3z"].find(clave)] = float(valor)
			d["esc3"] = e3
			rapido = true
		"rot", "esc", "rotx", "rotz":
			d[clave] = float(valor)
			rapido = tipo == "objetos" or (clave == "rot" and tipo == "imagenes")
		_:
			d[clave] = valor
			rapido = tipo == "objetos" and clave in ["oculto", "ed_oculto"]
	_refrescar_item(tipo, i, rapido)


func _refrescar_sel(rapido: bool = false) -> void:
	_refrescar_item(sel_tipo, sel_i, rapido)


func _refrescar_item(tipo: String, i: int, rapido: bool = false) -> void:
	match tipo:
		"objetos", "imagenes", "luces":
			if rapido:
				mundo.refrescar_item(tipo, i)
			else:
				mundo.actualizar_parte(tipo, i)
			_post_item(tipo, i)
		"lagos", "zonas_niebla":
			if extras != null:
				extras.actualizar_item(tipo, i)
		"muros", "huecos":
			mundo.actualizar_parte("muros")
	if tipo in TIPOS_UID and _sel_set.has(str((datos[tipo] as Array)[i].get("uid", ""))):
		_actualizar_objetivos_gizmo()


## Transformación completa (giro en X y Z, escala por eje), ocultar en el editor y luces unidas a su objeto.
func _post_item(tipo: String, i: int) -> void:
	var lista: Array = datos.get(tipo, [])
	if i < 0 or i >= lista.size():
		return
	var d: Dictionary = lista[i]
	if tipo == "luces" and extras != null:
		extras.luz_especial(d)
	var n := mundo.nodo_de(tipo, str(d.get("uid", "")))
	if n == null:
		return
	if tipo == "objetos":
		var e3 := _v3o(d.get("esc3"), Vector3.ONE)
		n.rotation_degrees = Vector3(float(d.get("rotx", 0.0)), float(d.get("rot", 0.0)), float(d.get("rotz", 0.0)))
		n.scale = e3 * float(d.get("esc", 1.0))
		_sync_hijas(d)
	if bool(d.get("ed_oculto", false)):
		n.visible = false
	elif tipo != "objetos":
		n.visible = true


func _v3o(a: Variant, def: Vector3) -> Vector3:
	if a is Array and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return def


## Luces unidas a un objeto (lámparas, velas...): se mueven con él.
func _sync_hijas(obj: Dictionary) -> void:
	var uid := str(obj.get("uid", ""))
	var luces: Array = datos.get("luces", [])
	var p := _v3(obj.get("pos"))
	var esc := float(obj.get("esc", 1.0))
	var cambio := false
	for k in luces.size():
		var l: Dictionary = luces[k]
		if str(l.get("padre", "")) != uid:
			continue
		var off := _v3o(l.get("off"), Vector3(0, 1.0, 0)) * esc
		var rot := Basis(Vector3.UP, deg_to_rad(float(obj.get("rot", 0.0))))
		var q := p + rot * off
		l["pos"] = [q.x, q.y, q.z]
		var nl := mundo.nodo_de("luces", str(l.get("uid", "")))
		if nl != null:
			nl.position = q
		cambio = true
	if cambio:
		pass


func _clima_extras() -> void:
	var am: Dictionary = datos["ambiente"]
	extras.poner_clima(str(am.get("clima", "despejado")), bool(am.get("particulas", true)), bool(am.get("interior", false)))


func _actualizar_ambiente() -> void:
	mundo.actualizar_parte("ambiente")
	if extras != null:
		_clima_extras()
	_aplicar_cielo_imagen()
	_aplicar_fondo2d()


# ------------------------------------------------------------------ copiar, pegar, duplicar y borrar
func _con_hijas(sel: Array) -> Array:
	var res: Array = []
	var uids: Dictionary = {}
	for e: Dictionary in sel:
		if e["t"] == "objetos":
			uids[str((e["d"] as Dictionary).get("uid", ""))] = true
	for e: Dictionary in sel:
		res.append({"t": e["t"], "d": (e["d"] as Dictionary).duplicate(true)})
	for l: Dictionary in datos.get("luces", []):
		if uids.has(str(l.get("padre", ""))) and not _sel_set.has(str(l.get("uid", ""))):
			res.append({"t": "luces", "d": l.duplicate(true)})
	return res


func copiar() -> void:
	var sel := seleccion().filter(func(e: Dictionary) -> bool: return e["t"] in TIPOS_UID)
	_portapapeles = _con_hijas(sel)
	if not _portapapeles.is_empty():
		mensaje.emit("%d elementos copiados." % sel.size())


func cortar() -> void:
	copiar()
	borrar()


func hay_portapapeles() -> bool:
	return not _portapapeles.is_empty()


## Pega en `destino` (o junto al original si no se da). Devuelve cuántos elementos.
func pegar(destino: Variant = null) -> int:
	if _portapapeles.is_empty():
		return 0
	var c := Vector3.ZERO
	var n := 0
	for e: Dictionary in _portapapeles:
		var p := _v3(e["d"].get("pos"))
		c += p
		n += 1
	c /= maxf(n, 1)
	var delta := Vector3(0.6, 0.0, 0.6)
	var dest: Vector3 = destino if destino is Vector3 else c + delta
	_antes()
	var mapa: Dictionary = {}   # uid viejo -> nuevo
	var nuevos: Array = []
	for e: Dictionary in _portapapeles:
		var d: Dictionary = (e["d"] as Dictionary).duplicate(true)
		var t := str(e["t"])
		var viejo := str(d.get("uid", ""))
		d["uid"] = _uid(t.substr(0, 1))
		mapa[viejo] = d["uid"]
		var p := _v3(d.get("pos"))
		var q := p - c + dest
		if destino is Vector3 and t != "luces":
			q.y = p.y - c.y + (destino as Vector3).y + (c.y if false else 0.0)
		d["pos"] = [q.x, q.y, q.z]
		(datos[t] as Array).append(d)
		nuevos.append([t, str(d["uid"])])
	for l: Dictionary in datos["luces"]:
		if mapa.has(str(l.get("padre", ""))):
			l["padre"] = mapa[str(l["padre"])]
	mundo.actualizar_parte("objetos")
	mundo.actualizar_parte("imagenes")
	mundo.actualizar_parte("luces")
	_post_todo()
	if extras != null:
		extras.reconstruir_lagos()
		extras.reconstruir_niebla()
	seleccionar_lista(nuevos.filter(func(it: Array) -> bool: return it[0] != "luces" or true))
	_emitir()
	return n


func duplicar() -> void:
	var d := sel_dict()
	if d.is_empty() or sel_tipo == "huecos":
		return
	if sel_tipo == "muros":
		_antes()
		var c: Dictionary = d.duplicate(true)
		for k: String in ["a", "b"]:
			c[k] = [float(c[k][0]) + 1.0, float(c[k][1]) + 1.0]
		(datos["muros"] as Array).append(c)
		sel_i = (datos["muros"] as Array).size() - 1
		mundo.actualizar_parte("muros")
		_emitir()
		return
	var guardado := _portapapeles
	copiar()
	pegar()
	_portapapeles = guardado


func borrar() -> void:
	var sel := seleccion()
	if sel.is_empty():
		return
	_antes()
	if sel_tipo in ["muros", "huecos"]:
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
		mundo.actualizar_parte("muros")
		_emitir()
		return
	var fuera: Dictionary = {}
	for e: Dictionary in sel:
		fuera[str((e["d"] as Dictionary).get("uid", ""))] = e["t"]
	var tocados: Dictionary = {}
	for t: String in TIPOS_UID:
		var lista: Array = datos.get(t, [])
		var nueva: Array = []
		for d: Dictionary in lista:
			var uid := str(d.get("uid", ""))
			if fuera.has(uid) or (t == "luces" and fuera.has(str(d.get("padre", "")))):
				tocados[t] = true
				continue
			nueva.append(d)
		datos[t] = nueva
	_limpiar_sel()
	for t: String in tocados:
		if t in ["objetos", "imagenes", "luces"]:
			mundo.actualizar_parte(t)
			_post_todo()
		elif extras != null:
			extras.actualizar_item(t, 0)
	_emitir()


## Borra un elemento por tipo e índice (ventana de capas).
func borrar_item(tipo: String, i: int) -> void:
	if tipo in TIPOS_UID:
		var lista: Array = datos.get(tipo, [])
		if i >= 0 and i < lista.size():
			seleccionar(tipo, i)
	else:
		seleccionar(tipo, i)
	borrar()


func bloquear_item(tipo: String, i: int, v: bool) -> void:
	var lista: Array = datos.get(tipo, [])
	if i < 0 or i >= lista.size():
		return
	_antes("bloq")
	(lista[i] as Dictionary)["bloq"] = v
	_emitir()


func ocultar_item(tipo: String, i: int, v: bool) -> void:
	var lista: Array = datos.get(tipo, [])
	if i < 0 or i >= lista.size():
		return
	_antes("ocu")
	(lista[i] as Dictionary)["ed_oculto"] = v
	if v and tipo in TIPOS_UID:
		_sel_set.erase(str((lista[i] as Dictionary).get("uid", "")))
	_refrescar_item(tipo, i, true)
	if tipo in ["lagos", "zonas_niebla"] and extras != null:
		extras.actualizar_item(tipo, i)
	_emitir()


## Tras reconstruir listas en mundo: vuelve a aplicar giros y ocultaciones del editor a todo.
func _post_todo() -> void:
	for t: String in ["objetos", "imagenes", "luces"]:
		var lista: Array = datos.get(t, [])
		for i in lista.size():
			_post_item(t, i)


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
	hs.append({"muro": muro_i, "t": t, "tipo": p_hueco_tipo, "ancho": p_hueco_ancho, "alto": p_hueco_alto, "abierta": false})


func _largo_muro(i: int) -> float:
	var w: Dictionary = (datos["muros"] as Array)[i]
	return Vector2(float(w["a"][0]), float(w["a"][1])).distance_to(Vector2(float(w["b"][0]), float(w["b"][1])))


# ================================================================== entrada
## true si el ratón está sobre un control de la interfaz que recoge el ratón (la rueda y los clics no son del mapa).
func _sobre_ui() -> bool:
	if not is_inside_tree():
		return false
	var h := get_viewport().gui_get_hovered_control()
	return h != null and h.mouse_filter != Control.MOUSE_FILTER_IGNORE and h.is_visible_in_tree()


func _unhandled_input(ev: InputEvent) -> void:
	if not activo:
		return
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		var es_rueda := mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]
		if (es_rueda or mb.pressed) and _sobre_ui():
			return   # la interfaz manda: ni zoom ni clic en el mapa de detrás
		_boton(ev)
	elif ev is InputEventMouseMotion:
		_movimiento(ev)


## Herramientas de pincel: con el botón derecho quitan mientras se arrastra. Las demás quitan con un clic derecho (_clic_derecho).
const DERECHO_QUITA := ["terreno", "vegetacion", "suelo"]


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
			if ev.pressed and herramienta in DERECHO_QUITA and not _izq:
				_quitar = true         # trazo de quitar: la cámara ni se entera
				_izq = true
				_izq_pulsado(ev)
			elif not ev.pressed and _quitar:
				_izq = false
				_izq_soltado(ev)
				_quitar = false
			elif ev.pressed:
				_der = true
				_der_mov = false
				_der_ini = ev.position
			else:
				_der = false
				if not _der_mov:
					_clic_derecho(ev.position)
		MOUSE_BUTTON_LEFT:
			if _quitar:
				return
			if ev.pressed:
				_izq = true
				_izq_pulsado(ev)
			else:
				_izq = false
				_izq_soltado(ev)


func _movimiento(ev: InputEventMouseMotion) -> void:
	_mouse = ev.position
	if (_medio and (vista == "2d" or ev.shift_pressed)) or (_der and vista == "2d"):
		if _der and ev.position.distance_to(_der_ini) > 5.0:
			_der_mov = true
		if _medio or _der_mov:
			_paneo(ev.relative)
		return
	if (_der or _medio) and vista == "3d":
		if _der and ev.position.distance_to(_der_ini) > 5.0:
			_der_mov = true
		if _der_mov or _medio:
			var sens := 0.006 * float(AjustesCreador.v("cam_sensibilidad"))
			_yaw -= ev.relative.x * sens
			_pitch = clampf(_pitch + ev.relative.y * sens * (-1.0 if bool(AjustesCreador.v("cam_invertir_y")) else 1.0), 0.12, 1.5)
			_aplicar_camara()
		return
	_actualizar_hover()
	if _izq:
		_izq_arrastrado(ev)


func _actualizar_hover() -> void:
	var p := _punto_mundo(_mouse)
	_hover_ok = p.is_finite()
	if _hover_ok:
		_hover = p
		_hover_pos = Vector3(p.x, mundo.altura_en(p.x, p.z), p.z)
		if (herramienta == "objeto" or _arr_id != "") and vista == "3d":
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
		(datos["caminos"] as Array).append({"puntos": _calle_pts.duplicate(true), "mat": p_calle_mat, "ancho": p_calle_ancho * MundoScript.M2U,
			"calle": p_calle_tipo == "calle"})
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


## Quita el río que pasa más cerca del cursor (el cauce tallado se queda: se rellena subiendo el terreno).
func _quitar_rio_cercano() -> void:
	var t := terreno()
	if t == null or not _hover_ok:
		return
	var rs: Array = (t.get("rios") as Array).duplicate(true)
	var q := Vector2(_hover.x, _hover.z)
	var mejor := -1
	var md := 4.0
	for k in rs.size():
		for p: Array in (rs[k] as Dictionary).get("puntos", []):
			var d := q.distance_to(Vector2(float(p[0]), float(p[1])))
			if d < md:
				md = d
				mejor = k
	if mejor < 0:
		return
	_antes()
	rs.remove_at(mejor)
	t.call("poner_rios", rs)
	sync_terreno()
	mundo._avisar_zonas(false)
	if extras != null:
		extras.reconstruir_dispersion()


## Lo que hay bajo el ratón: [tipo, índice] de un objeto, imagen, luz, hueco, lago o muro; [] si no hay nada.
func _bajo_raton(mp: Vector2) -> Array:
	var h: Dictionary = mundo.golpear(_cam.project_ray_origin(mp), _cam.project_ray_normal(mp))
	if not h.is_empty() and h["tipo"] in ["objetos", "imagenes", "luces"]:
		var i := _indice_de(h["tipo"], h["uid"])
		if i >= 0:
			return [h["tipo"], i]
	# las luces son pequeñas: vale acercarse en pantalla
	var ls: Array = datos.get("luces", [])
	var mejor := -1
	var md := 26.0
	for k in ls.size():
		var pl: Array = (ls[k] as Dictionary).get("pos", [0, 0, 0])
		var v := Vector3(float(pl[0]), float(pl[1]), float(pl[2]))
		if not _cam.is_position_behind(v):
			var d := _cam.unproject_position(v).distance_to(mp)
			if d < md:
				md = d
				mejor = k
	if mejor >= 0:
		return ["luces", mejor]
	if _hover_ok:
		for k in (datos["huecos"] as Array).size():
			if _pos_hueco(datos["huecos"][k]).distance_to(Vector3(_hover.x, 0, _hover.z)) < maxf(float(datos["huecos"][k]["ancho"]) * MundoScript.M2U * 0.5, 0.3):
				return ["huecos", k]
		var m := _muro_cercano(_hover, 0.4)
		if not m.is_empty():
			return ["muros", int(m["i"])]
	return []


## Árbol o roca del bosque bajo el ratón: pasa a ser un objeto normal y queda seleccionado. Se puede deshacer.
func elegir_planta(mp: Vector2) -> bool:
	var h: Dictionary = mundo.planta_en(_cam.project_ray_origin(mp), _cam.project_ray_normal(mp))
	if h.is_empty():
		return false
	if extras != null:
		extras.guardar_dispersion()
	_antes()
	var i: int = mundo.planta_a_objeto(h, _uid("o"))
	_emitir()
	seleccionar("objetos", i)
	return true


## Clic derecho sobre algo del mapa: lo elige y pide abrir sus ajustes (la ventana Propiedades).
signal editar_pedido


func _clic_derecho(_mp: Vector2) -> void:
	if herramienta in ["seleccionar", "objeto", "imagen", "luz"]:
		var q := _bajo_raton(_mp)
		if not q.is_empty():
			if herramienta != "seleccionar":
				elegir_herramienta("seleccionar")
			seleccionar(str(q[0]), int(q[1]))
			editar_pedido.emit()
			return
		if herramienta == "seleccionar" and elegir_planta(_mp):
			editar_pedido.emit()
			return
	match herramienta:
		"calle":
			if not _calle_pts.is_empty():
				_terminar_calle()
			elif _hover_ok:
				_quitar_calle_cercana()
		"muro", "habitacion":
			if _muro_activo:
				_muro_activo = false
			elif _hover_ok:
				var m := _muro_cercano(_hover, 0.6)
				if not m.is_empty():
					seleccionar("muros", int(m["i"]))
					borrar()
		"rio":
			if not _rio_pts.is_empty():
				terminar_rio()
			else:
				_quitar_rio_cercano()
		"lago", "niebla_zona":
			var clave := "lagos" if herramienta == "lago" else "zonas_niebla"
			var lista: Array = datos.get(clave, [])
			for k in lista.size():
				var pp: Array = (lista[k] as Dictionary).get("pos", [0, 0, 0])
				if _hover_ok and Vector2(_hover.x - float(pp[0]), _hover.z - float(pp[2])).length() <= float((lista[k] as Dictionary).get("r", 3.0)):
					seleccionar(clave, k)
					borrar()
					break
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
	var shift := ev.shift_pressed or _quitar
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
			elif (datos.get("muros", []) as Array).is_empty():
				mensaje.emit("No hay ningún muro. Las puertas y ventanas se abren en un muro: dibuja uno primero con la herramienta Muro.")
			else:
				mensaje.emit("Haz clic justo encima de un muro para abrir el hueco.")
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
		"terreno":
			_terreno_pulsado()
		"vegetacion":
			_antes()
			_pinta = true
			_ult_stamp = Vector2(_hover.x, _hover.z)
			_veg_estampar(_ult_stamp, shift or p_veg_borrar)
		"lago", "niebla_zona", "poblado":
			_c_ini3 = _hover
			_arrastre_suelo = true
		"rio":
			if ev.double_click:
				terminar_rio()
			else:
				var pr := _ajustar(Vector3(_hover.x, 0.0, _hover.z))
				if _rio_pts.is_empty() or Vector2(_rio_pts[_rio_pts.size() - 1][0], _rio_pts[_rio_pts.size() - 1][1]).distance_to(Vector2(pr.x, pr.z)) > 0.5:
					_rio_pts.append([pr.x, pr.z])
		"cueva":
			crear_cueva(_hover_pos)
		"seleccionar":
			_pulsar_seleccion(ev)


func _izq_arrastrado(ev: InputEventMouseMotion) -> void:
	match herramienta:
		"suelo":
			if _arrastre_suelo and p_suelo_modo == "pincel" and _hover_ok:
				if _poner_celdas(_celdas_pincel(_celda(_hover)), "" if _borrando else p_suelo_mat):
					mundo.actualizar_parte("suelos")
		"vegetacion":
			if _pinta and _hover_ok and Vector2(_hover.x, _hover.z).distance_to(_ult_stamp) > maxf(p_veg_radio * 0.45, 0.8):
				_ult_stamp = Vector2(_hover.x, _hover.z)
				_veg_estampar(_ult_stamp, ev.shift_pressed or _quitar or p_veg_borrar)
		"seleccionar":
			if gizmo_comun != null and gizmo_comun.esta_arrastrando():
				gizmo_comun.arrastrar(ev.position, ev.alt_pressed, ev.shift_pressed, ev.ctrl_pressed)
			elif not _gz.is_empty():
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
		"terreno":
			_terreno_soltado()
			_terreno_arrastre_fin()
		"vegetacion":
			if _pinta:
				_pinta = false
				if extras != null:
					extras.guardar_dispersion()
				_emitir()
		"lago", "niebla_zona", "poblado":
			if _arrastre_suelo and _hover_ok:
				var a2 := Vector2(_c_ini3.x, _c_ini3.z)
				var b2 := Vector2(_hover.x, _hover.z)
				if herramienta == "poblado":
					generar_poblado(Rect2(a2, b2 - a2).abs())
				else:
					var r2 := a2.distance_to(b2)
					if r2 < 1.5:
						r2 = p_lago_radio if herramienta == "lago" else p_lago_radio
					if herramienta == "lago":
						crear_lago(a2, r2)
					else:
						crear_zona_niebla(a2, r2)
			_arrastre_suelo = false
		"seleccionar":
			if _caja_activa:
				_terminar_caja(_ev.ctrl_pressed or _ev.shift_pressed)
			elif gizmo_comun != null and gizmo_comun.esta_arrastrando():
				_cambio_gz = gizmo_comun.soltar()
				if not _cambio_gz and not _undo.is_empty():
					_undo.pop_back()
				else:
					_emitir()
				_cambio_gz = false
			elif not _gz.is_empty():
				if _cambio_gz:
					_emitir()
				else:
					if not _undo.is_empty():
						_undo.pop_back()
				_gz = {}
				_cambio_gz = false


# ================================================================== selección con ratón y gizmo
func _pulsar_seleccion(ev: InputEventMouseButton) -> void:
	if gizmo_comun != null and gizmo_comun.hay_objetivos():
		gizmo_comun.solo_horizontal = vista == "2d"
		if gizmo_comun.pulsar(ev.position):
			_antes()
			_cambio_gz = false
			return
	var hit := _gizmo_hit(ev.position)
	if hit != "":
		_empezar_gizmo(hit)
		return
	var o := _cam.project_ray_origin(ev.position)
	var h: Dictionary = mundo.golpear(o, _cam.project_ray_normal(ev.position))
	var multi := ev.ctrl_pressed or ev.shift_pressed
	if not h.is_empty() and h["tipo"] in ["objetos", "imagenes", "luces"]:
		var i := _indice_de(h["tipo"], h["uid"])
		if i >= 0:
			var d: Dictionary = (datos[h["tipo"]] as Array)[i]
			if not bool(d.get("bloq", false)) and not bool(d.get("ed_oculto", false)):
				if multi:
					alternar_en_seleccion(h["tipo"], i)
					return
				if not _sel_set.has(str(d.get("uid", ""))):
					seleccionar(h["tipo"], i)
				# arrastrar con el cuerpo: mover libre en el plano
				if gizmo_comun != null and gizmo_comun.hay_objetivos():
					gizmo_comun.modo = "mover"
					gizmo_comun.solo_horizontal = vista == "2d"
					if gizmo_comun.pulsar_asa("c", ev.position):
						_antes()
						_cambio_gz = false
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
	# nada debajo: empieza el rectángulo de selección
	_caja_ini = ev.position
	_caja_activa = true


func _terminar_caja(sumar: bool) -> void:
	_caja_activa = false
	if _caja_ctl != null:
		_caja_ctl.queue_redraw()
	var r := Rect2(_caja_ini, _mouse - _caja_ini).abs()
	if r.size.length() < 5.0:
		if not sumar:
			_limpiar_sel()
			elegir_planta(_mouse)
		return
	var items: Array = []
	if sumar:
		for uid: String in _sel_set:
			items.append([_sel_set[uid], uid])
	for t: String in ["objetos", "imagenes", "luces"]:
		for d: Dictionary in datos.get(t, []):
			if bool(d.get("bloq", false)) or bool(d.get("ed_oculto", false)):
				continue
			var p := _v3(d.get("pos"))
			if _cam.is_position_behind(p):
				continue
			if r.has_point(_cam.unproject_position(p)):
				items.append([t, str(d.get("uid", ""))])
	seleccionar_lista(items)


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
	if not (sel_tipo in ["muros", "huecos"]) or sel_dict().is_empty():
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


# ================================================================== ajustes del creador (se aplican al momento)
func _al_ajuste(clave: String) -> void:
	aplicar_ajustes()


func aplicar_ajustes() -> void:
	var A := AjustesCreador
	ajuste = float(A.v("encaje"))
	mostrar_rejilla = bool(A.v("rejilla_mostrar"))
	var c := Color.html(str(A.v("rejilla_color")))
	c.a = float(A.v("rejilla_opacidad"))
	_mat_rej.set_shader_parameter("color", c)
	_mat_rej.set_shader_parameter("hex", 1 if str(A.v("rejilla_tipo")) == "hexagonal" else 0)
	_mat_rej.set_shader_parameter("subdiv", float(A.v("rejilla_subdiv")))
	var tam := maxf(float(A.v("rejilla_tam")), 0.25)
	_mat_rej.set_shader_parameter("celdas", Vector2(ancho / tam, alto / tam))
	_rejilla.visible = mostrar_rejilla
	if _rejilla_t.material_override != null:
		(_rejilla_t.material_override as StandardMaterial3D).albedo_color = Color(c.r, c.g, c.b, clampf(c.a * 2.0, 0.1, 1.0))
	if gizmo_comun != null:
		gizmo_comun.largo_px = float(A.v("gizmo_tam"))
		gizmo_comun.encaje = float(A.v("gizmo_paso_mover"))
		gizmo_comun.paso_rotar = float(A.v("gizmo_paso_rotar"))
		gizmo_comun.paso_escalar = float(A.v("gizmo_paso_escalar"))
		gizmo_comun.espacio_local = bool(A.v("gizmo_local"))
	_cam.fov = float(A.v("cam_fov"))
	_cam.far = maxf(float(A.v("rend_distancia")), 50.0)
	_dist = minf(_dist, float(A.v("cam_zoom_max")))
	var vp := get_viewport()
	if vp != null:
		RenderingServer.set_debug_generate_wireframes(bool(A.v("ver_wireframe")))
		vp.debug_draw = Viewport.DEBUG_DRAW_WIREFRAME if bool(A.v("ver_wireframe")) else Viewport.DEBUG_DRAW_DISABLED
	if extras != null:
		extras.mostrar_colisiones(bool(A.v("ver_colisiones")))
		extras.mostrar_zonas(bool(A.v("ver_zonas")))
	_luz_ed.shadow_enabled = bool(A.v("rend_sombras"))
	var t := terreno()
	if t != null:
		t.call("set_calidad", int(A.v("rend_calidad")))
	_rej_sucia = true
	if activo:
		_aplicar_camara()
		_post_todo()


# ================================================================== arrastrar un objeto del catálogo hasta el mapa
## El ItemList del catálogo da {"tipo": "objeto_catalogo", "id"} (Godot get_drag_data). Mientras dura el arrastre se ve el fantasma
## sobre el suelo, el terreno o la superficie de debajo, con encaje (Alt = libre); R o la rueda lo giran; al soltar (Godot avisa con
## NOTIFICATION_DRAG_END) se crea y queda seleccionado con el gizmo, con deshacer. Soltar sobre una ventana cancela.
var _arr_id: String = ""
var _arr_rot: float = 0.0
var _arr_fant: Node3D = null


func arrastre_activo() -> bool:
	return _arr_id != ""


func _tick_arrastre() -> void:
	var d: Variant = get_viewport().gui_get_drag_data() if get_viewport().gui_is_dragging() else null
	if typeof(d) == TYPE_DICTIONARY and (d as Dictionary).get("tipo", "") == "objeto_catalogo":
		if _arr_id == "":
			iniciar_arrastre(str((d as Dictionary).get("id", "")))
		_mouse = _ult_mov
		_mover_arrastre()
	elif _arr_id != "" and not get_viewport().gui_is_dragging():
		_cancelar_arrastre()


func iniciar_arrastre(id: String) -> void:
	_cancelar_arrastre()
	if id == "" or mundo == null:
		return
	_arr_id = id
	_arr_rot = p_modelo_rot
	_arr_fant = mundo.crear_modelo(id)
	if _arr_fant != null:
		_tinte(_arr_fant)
		add_child(_arr_fant)
		_arr_fant.visible = false


## Pone el fantasma bajo el ratón (_mouse). Devuelve false si el cursor está sobre una ventana o fuera del mapa.
func _mover_arrastre() -> bool:
	if _arr_id == "":
		return false
	var libre := not _sobre_ui_arrastre()
	if libre:
		_actualizar_hover()
		libre = _hover_ok
	if _arr_fant != null:
		_arr_fant.visible = libre
		if libre:
			_arr_fant.position = _hover_pos
			_arr_fant.rotation_degrees.y = _arr_rot
			_arr_fant.scale = Vector3.ONE * p_modelo_esc
	return libre


func _sobre_ui_arrastre() -> bool:
	if get_viewport().gui_is_dragging():
		return _sobre_ui()
	for v: Ventana in Ventana.todas():
		if v.esta_abierta() and v.get_global_rect().has_point(_mouse):
			return true
	return false


func soltar_arrastre() -> int:
	var idx := -1
	if _arr_id != "" and _mover_arrastre():
		var id := _arr_id
		var rot := _arr_rot
		var rot_ant := p_modelo_rot
		p_modelo_rot = rot
		idx = crear_objeto(id, Input.is_key_pressed(KEY_ALT), _hover_pos)
		p_modelo_rot = rot_ant
	_cancelar_arrastre()
	return idx


func _cancelar_arrastre() -> void:
	_arr_id = ""
	if _arr_fant != null:
		_arr_fant.queue_free()
		_arr_fant = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and _arr_id != "":
		_mouse = _ult_mov
		soltar_arrastre()


var _ult_mov := Vector2.ZERO     ## última posición del ratón vista en un evento (fiable también con ratón simulado)


func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		_ult_mov = (ev as InputEventMouseMotion).position
	elif ev is InputEventMouseButton:
		_ult_mov = (ev as InputEventMouseButton).position
	if _arr_id == "" or not activo:
		return
	if ev is InputEventKey and (ev as InputEventKey).pressed and (ev as InputEventKey).keycode == KEY_R:
		_arr_rot = fposmod(_arr_rot + 15.0, 360.0)
		get_viewport().set_input_as_handled()
	elif ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_arr_rot = fposmod(_arr_rot + (15.0 if (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_UP else -15.0), 360.0)
		get_viewport().set_input_as_handled()


# ================================================================== objetos del catálogo (un clic)
func terreno() -> Node:
	return mundo.get("_terreno") if mundo != null else null


func hay_terreno() -> bool:
	return terreno() != null


func _punto_mundo(mp: Vector2) -> Vector3:
	var t := terreno()
	if t != null:
		var o := _cam.project_ray_origin(mp)
		var d := _cam.project_ray_normal(mp)
		var r: Variant = t.call("rayo", o, d, 900.0)
		if r is Vector3:
			return r
	return _punto_suelo(mp)


## Punto delante de la cámara (3D) o centro de la vista (2D), sobre el terreno.
func _punto_creacion() -> Vector3:
	var vp := get_viewport().get_visible_rect().size
	var centro := Vector2((vp.x + margen_izq) * 0.5, vp.y * 0.5)
	var p := _objetivo
	if vista == "3d":
		var q := _punto_mundo(centro)
		if q.is_finite() and q.distance_to(_cam.global_position) < _dist * 2.0:
			p = q
	p.y = mundo.altura_en(p.x, p.z) if pegar_al_suelo else 0.0
	return p


func _es_lampara(id: String) -> bool:
	var rec := get_node_or_null("/root/Recursos")
	var txt := id.to_lower()
	if rec != null and rec.has_method("datos_modelo"):
		txt += " " + str((rec.call("datos_modelo", id) as Dictionary).get("nombre", "")).to_lower()
		if not (rec.call("luz_modelo", id) as Dictionary).is_empty():
			return false   # mundo.gd ya le pone su llama
	for w: String in PALABRAS_LUZ:
		if txt.contains(w):
			return true
	return false


## Crea el objeto del catálogo delante de la cámara, ya seleccionado con el gizmo. Las lámparas traen su luz.
func crear_objeto(id: String, libre: bool = false, en: Variant = null) -> int:
	if id == "" or mundo == null:
		return -1
	_antes()
	var p := _punto_creacion()
	if en is Vector3:
		p = en
	elif not libre and ajuste > 0.0:
		p.x = roundf(p.x / ajuste) * ajuste
		p.z = roundf(p.z / ajuste) * ajuste
		p.y = mundo.altura_en(p.x, p.z) if pegar_al_suelo else 0.0
	# varios clics seguidos no se apilan en el mismo punto (no al soltar en un punto elegido)
	for o: Dictionary in datos["objetos"]:
		if en is Vector3:
			break
		var q := _v3(o.get("pos"))
		if Vector2(q.x - p.x, q.z - p.z).length() < 0.25:
			p.x += 0.7
			p.z += 0.7
			p.y = mundo.altura_en(p.x, p.z) if pegar_al_suelo else 0.0
	var d := {"uid": _uid("o"), "modelo": id, "pos": [p.x, p.y, p.z], "rot": fposmod(p_modelo_rot, 360.0), "esc": 1.0, "oculto": false}
	(datos["objetos"] as Array).append(d)
	var idx := (datos["objetos"] as Array).size() - 1
	mundo.actualizar_parte("objetos", idx)
	if _es_lampara(id):
		var nodo := mundo.nodo_de("objetos", str(d["uid"]))
		var alto_m := 1.0
		if nodo != null and nodo.has_meta("aabb"):
			alto_m = maxf((nodo.get_meta("aabb") as AABB).size.y * 0.9, 0.3)
		(datos["luces"] as Array).append({"uid": _uid("l"), "pos": [p.x, p.y + alto_m, p.z], "color": "#ffb36b", "energia": 1.4,
			"radio": 5.0, "parpadeo": true, "padre": d["uid"], "off": [0.0, alto_m, 0.0]})
		mundo.actualizar_parte("luces")
		_post_todo()
	_post_item("objetos", idx)
	if herramienta != "seleccionar":
		elegir_herramienta("seleccionar")
	seleccionar("objetos", idx)
	elegir_gizmo("mover")
	_emitir()
	return idx


func crear_luz(tipo: String = "puntual") -> int:
	_antes()
	var p := _punto_creacion()
	var d := {"uid": _uid("l"), "pos": [p.x, p.y + 1.6, p.z], "color": p_luz_color, "energia": p_luz_energia, "radio": p_luz_radio,
		"parpadeo": p_luz_parpadeo, "tipo": tipo, "sombras": false}
	(datos["luces"] as Array).append(d)
	mundo.actualizar_parte("luces", (datos["luces"] as Array).size() - 1)
	var idx := (datos["luces"] as Array).size() - 1
	_post_item("luces", idx)
	seleccionar("luces", idx)
	_emitir()
	return idx


# ================================================================== terreno, agua, vegetación y poblado
func crear_terreno(altura: float = 0.0, agua: float = -0.5) -> void:
	if hay_terreno():
		return
	_antes()
	var n := (ancho + 1) * (alto + 1)
	var arr := PackedFloat32Array()
	arr.resize(n)
	arr.fill(altura)
	var d := {"activo": true, "res": 1, "fmt": 2, "ancho": ancho, "alto": alto, "agua": agua, "nieve": 100000.0, "rios": [], "capas": ""}
	d.merge(TerrenoScript.comprimir_alturas(arr))
	datos["terreno"] = d
	mundo.actualizar_parte("terreno")
	_post_construir_parcial()
	_emitir()


## Guarda en los datos lo que hay en el nodo del terreno (tras cada trazo).
func sync_terreno() -> void:
	var t := terreno()
	if t == null:
		return
	datos["terreno"] = t.call("a_dict")
	_rej_sucia = true
	_emitir()


func poner_nivel_agua(n: float) -> void:
	var t := terreno()
	if t == null:
		return
	_antes("agua")
	t.call("poner_nivel_agua", n)
	sync_terreno()


func _terreno_continuo(dt: float) -> void:
	var t := terreno()
	if t == null or not _pinta or not _hover_ok:
		return
	var c := Vector3(_hover.x, 0, _hover.z)
	var c2 := Vector2(c.x, c.z)
	var rc := Rect2i()
	var modo_t := p_terr_modo
	if _quitar:
		modo_t = str({"subir": "bajar", "bajar": "subir", "ruido": "alisar", "terraza": "alisar"}.get(p_terr_modo, p_terr_modo))
	match modo_t:
		"subir", "bajar", "alisar", "aplanar":
			t.call("pincel", modo_t, c, p_terr_radio, p_terr_fuerza, 0, dt)
		"pintar":
			t.call("pincel", "pintar", c, p_terr_radio, clampf(p_terr_fuerza * 0.25, 0.1, 3.0), -1 if _quitar else p_terr_capa, dt)
		"ruido":
			rc = Terra.ruido(t, c2, p_terr_radio, p_terr_fuerza * 0.3, 7, dt)
		"erosion":
			if Time.get_ticks_msec() - _ult_t_terr > 90:
				rc = Terra.erosion(t, c2, p_terr_radio, 0.6)
				_ult_t_terr = Time.get_ticks_msec()
		"terraza":
			if Time.get_ticks_msec() - _ult_t_terr > 120:
				rc = Terra.terraza(t, c2, p_terr_radio, p_terr_paso, clampf(p_terr_fuerza * 0.25, 0.1, 1.0))
				_ult_t_terr = Time.get_ticks_msec()
		_:
			return
	var r := Rect2i(Vector2i(floori(c.x - p_terr_radio), floori(c.z - p_terr_radio)), Vector2i(ceili(p_terr_radio * 2.0) + 1, ceili(p_terr_radio * 2.0) + 1))
	_terr_rect = r if _terr_rect.size == Vector2i.ZERO else _terr_rect.merge(r)
	_rej_sucia = true


func _terreno_soltado() -> void:
	var t := terreno()
	if t == null:
		return
	if _pinta:
		t.call("fin_trazo")
		_pinta = false
		sync_terreno()
		if extras != null and _terr_rect.size != Vector2i.ZERO:
			extras.marcar_zona(_terr_rect)
		_terr_rect = Rect2i()


func _terreno_pulsado() -> void:
	var t := terreno()
	if t == null:
		mensaje.emit("Primero crea el terreno (ventana Terreno).")
		return
	if not _hover_ok:
		return
	_antes()
	if p_terr_modo in ["acantilado", "rampa"]:
		_a_ini = Vector2(_hover.x, _hover.z)
		_arrastre_suelo = true
		return
	_pinta = true
	t.call("iniciar_trazo", Vector3(_hover.x, 0, _hover.z))


func _terreno_arrastre_fin() -> void:
	var t := terreno()
	if t == null or not _arrastre_suelo:
		return
	_arrastre_suelo = false
	var b := Vector2(_hover.x, _hover.z)
	if b.distance_to(_a_ini) < 1.5:
		return
	var rc: Rect2i
	if p_terr_modo == "acantilado":
		rc = Terra.acantilado(t, _a_ini, b, -p_terr_altura if _quitar else p_terr_altura, maxf(p_terr_ancho, 2.0))
	else:
		rc = Terra.rampa(t, _a_ini, b, maxf(p_terr_ancho, 1.0))
	sync_terreno()
	if extras != null:
		extras.marcar_zona(rc)


## Dispersión con pincel: n instancias por pulsación, repartidas en el disco, respetando pendiente y agua.
func _veg_estampar(c: Vector2, borrar_: bool) -> void:
	if borrar_:
		if sel_tipo != "":
			_limpiar_sel()
		mundo.limpiar_zona(c, p_veg_radio)
		return
	if extras == null:
		return
	var modelos: Array = p_veg_modelos
	if modelos.is_empty():
		mensaje.emit("Elige uno o más modelos en la ventana Vegetación.")
		return
	var t := terreno()
	var n := clampi(int(p_veg_densidad * PI * p_veg_radio * p_veg_radio), 1, 300)
	var por_modelo: Dictionary = {}
	for i in n:
		var ang := randf() * TAU
		var dist := p_veg_radio * sqrt(randf())
		var x := c.x + cos(ang) * dist
		var z := c.y + sin(ang) * dist
		if x < 0.0 or z < 0.0 or x > ancho or z > alto:
			continue
		var nx := 0.0
		var nz := 0.0
		if t != null:
			if mundo.altura_en(x, z) < float(t.get("nivel_agua")) + 0.05:
				continue
			if Terra.pendiente(t, x, z) > p_veg_pend_max:
				continue
			var nor: Vector3 = t.call("normal_en", x, z)
			nx = nor.x * p_veg_alinear
			nz = nor.z * p_veg_alinear
		var m := str(modelos[randi() % modelos.size()])
		if not por_modelo.has(m):
			por_modelo[m] = PackedFloat32Array()
		var a: PackedFloat32Array = por_modelo[m]
		a.append_array(PackedFloat32Array([x, z, randf() * 360.0 if p_veg_rot else 0.0, randf_range(p_veg_esc_min, maxf(p_veg_esc_max, p_veg_esc_min)), nx, nz]))
		por_modelo[m] = a
	for m: String in por_modelo:
		extras.agregar(m, por_modelo[m], p_veg_col)


func terminar_rio() -> void:
	var t := terreno()
	if _rio_pts.size() >= 2 and t != null:
		_antes()
		var r := Terra.rio(t, _rio_pts, p_rio_ancho, p_rio_prof)
		if not r.is_empty():
			var lista: Array = (t.get("rios") as Array).duplicate(true)
			lista.append(r)
			t.call("poner_rios", lista)
			sync_terreno()
			mundo._avisar_zonas(false)
			if extras != null:
				extras.reconstruir_dispersion()
	elif _rio_pts.size() >= 2:
		mensaje.emit("Primero crea el terreno (ventana Terreno).")
	_rio_pts.clear()


func crear_lago(c: Vector2, r: float) -> void:
	_antes()
	var t := terreno()
	var nivel := -0.1
	if t != null:
		nivel = mundo.altura_en(c.x, c.y) - 0.15
		var rc := Terra.lago(t, c, r, nivel, p_lago_prof)
		sync_terreno()
		if extras != null:
			extras.marcar_zona(rc)
	(datos["lagos"] as Array).append({"uid": _uid("g"), "pos": [c.x, nivel, c.y], "r": r, "color": p_lago_color})
	if extras != null:
		extras.reconstruir_lagos()
	_emitir()


func crear_zona_niebla(c: Vector2, r: float) -> void:
	_antes()
	var y := mundo.altura_en(c.x, c.y)
	(datos["zonas_niebla"] as Array).append({"uid": _uid("n"), "pos": [c.x, y + p_niebla_alto * 0.4, c.y], "r": r, "alto": p_niebla_alto,
		"color": p_niebla_color, "densidad": p_niebla_densidad})
	if extras != null:
		extras.reconstruir_niebla()
	_emitir()


func generar_poblado(rect: Rect2) -> Dictionary:
	if rect.size.x < 8.0 or rect.size.y < 8.0:
		mensaje.emit("El poblado necesita un área de al menos 8 x 8 casillas.")
		return {}
	_antes()
	var t := terreno()
	if t != null:
		var rc := Terra.aplanar_area(t, rect, 3.0)
		sync_terreno()
		if extras != null:
			extras.marcar_zona(rc)
	var r := Poblado.generar(rect, randi(), mundo, {"densidad": p_pob_densidad})
	var cat: Array = mundo.catalogo_materiales("camino")
	var mat := p_calle_mat if p_calle_mat != "" else (str((cat[0] as Dictionary).get("id", "")) if not cat.is_empty() else "")
	for o: Dictionary in r["objetos"]:
		o["uid"] = _uid("o")
		o["oculto"] = false
		var p := _v3(o.get("pos"))
		o["pos"] = [p.x, mundo.altura_en(p.x, p.z), p.z]
		(datos["objetos"] as Array).append(o)
	for l: Dictionary in r["luces"]:
		l["uid"] = _uid("l")
		var p2 := _v3(l.get("pos"))
		l["pos"] = [p2.x, mundo.altura_en(p2.x, p2.z) + 2.1, p2.z]
		(datos["luces"] as Array).append(l)
	for c: Dictionary in r["caminos"]:
		c["mat"] = mat
		c["ancho"] = float(c["ancho"])
		(datos["caminos"] as Array).append(c)
	mundo.actualizar_parte("caminos")
	mundo.actualizar_parte("objetos")
	mundo.actualizar_parte("luces")
	_post_todo()
	_reconstruir_extras()
	_emitir()
	return r


## Entrada de cueva: tres rocas formando un arco y una escena interior enlazada (plantilla cueva).
func crear_cueva(p: Vector3) -> void:
	_antes()
	var rocas: Array = []
	for cat: String in ["naturaleza", "exterior", "decoracion"]:
		for e: Variant in mundo.catalogo_modelos(cat):
			var txt := (str((e as Dictionary).get("id", "")) + " " + str((e as Dictionary).get("nombre", ""))).to_lower()
			if txt.contains("roca") or txt.contains("rock") or txt.contains("stone") or txt.contains("piedra") or txt.contains("boulder"):
				rocas.append(str((e as Dictionary).get("id", "")))
	var id := str(rocas[0]) if not rocas.is_empty() else "roca"
	var specs := [[-1.6, 0.0, 2.0], [1.6, 0.0, 2.0], [0.0, 1.9, 2.4]]
	for s: Array in specs:
		var x: float = p.x + s[0]
		var z: float = p.z
		(datos["objetos"] as Array).append({"uid": _uid("o"), "modelo": id, "pos": [x, mundo.altura_en(x, z) + float(s[1]), z],
			"rot": randf() * 360.0, "esc": float(s[2]), "oculto": false})
	mundo.actualizar_parte("objetos")
	_post_todo()
	_emitir()
	crear_interior.emit([[floori(p.x), floori(p.z)]], "cueva")


func _reconstruir_extras() -> void:
	if extras != null:
		extras.construir(mundo, datos, true)


# ================================================================== fondo 2D con iluminación, cielo propio y rejilla sobre el terreno
const SHADER_BASE := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 tinte : source_color = vec4(1.0);
void fragment() {
	ALBEDO = texture(tex, UV).rgb * tinte.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
"""


func fondo2d() -> Dictionary:
	return datos.get("fondo2d", {})


func set_fondo2d(tipo: String, ref: String = "") -> void:
	_antes("fondo2d")
	datos["fondo2d"] = {"tipo": tipo, "ref": ref, "luz": bool(fondo2d().get("luz", true)), "en_3d": bool(fondo2d().get("en_3d", false))}
	_aplicar_fondo2d()
	_emitir()


func set_fondo2d_opcion(clave: String, v: Variant) -> void:
	_antes("fondo2d_" + clave)
	if not datos.has("fondo2d"):
		datos["fondo2d"] = {"tipo": "ninguno", "ref": "", "luz": true, "en_3d": false}
	(datos["fondo2d"] as Dictionary)[clave] = v
	_aplicar_fondo2d()
	_emitir()


## Color y energía del ambiente y del sol según la hora (para teñir el fondo 2D).
static func luz_de_hora(h: float) -> Dictionary:
	var s := sin((fposmod(h, 24.0) - 6.0) / 12.0 * PI)
	var dia := smoothstep(-0.12, 0.35, s)
	var amb := Color(0.10, 0.13, 0.28).lerp(Color(0.86, 0.89, 0.96), dia)
	var sol := Color(1.0, 0.55, 0.3).lerp(Color(1.0, 0.97, 0.9), clampf(s * 1.6, 0.0, 1.0))
	var crep := clampf(1.0 - absf(s) / 0.3, 0.0, 1.0)
	amb = amb.lerp(Color(1.0, 0.62, 0.38), crep * 0.35)
	return {"amb": amb, "amb_e": lerpf(0.38, 0.75, dia), "sol": sol, "sol_e": dia * 0.8}


func _aplicar_fondo2d() -> void:
	var f := fondo2d()
	var tipo := str(f.get("tipo", "ninguno"))
	var mat: Material = (_base.get_meta("mat_base") as Material) if _base.has_meta("mat_base") else null
	if mat == null:
		var sb := StandardMaterial3D.new()
		sb.albedo_color = Color(0.17, 0.13, 0.09)
		sb.roughness = 1.0
		_base.set_meta("mat_base", sb)
		mat = sb
	var usar := tipo != "ninguno" and str(f.get("ref", "")) != "" and (vista == "2d" or bool(f.get("en_3d", false)))
	if usar:
		var tex: Texture2D = mundo.textura(str(f["ref"]))
		if tex != null:
			var sm := StandardMaterial3D.new()
			sm.albedo_texture = tex
			sm.roughness = 1.0
			sm.metallic_specular = 0.0
			sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			_base.material_override = sm
		else:
			_base.material_override = mat
	else:
		_base.material_override = mat
	# iluminación realista sobre el fondo: la hora tiñe el ambiente y el sol del editor; las luces colocadas hacen el resto
	var con_luz := usar and bool(f.get("luz", true)) and vista == "2d"
	if con_luz:
		var hv := float((datos["ambiente"] as Dictionary).get("hora", 18.0))
		var l := luz_de_hora(hv)
		_env2d.ambient_light_color = l["amb"]
		_env2d.ambient_light_energy = l["amb_e"]
		_luz_ed.light_color = l["sol"]
		_luz_ed.light_energy = l["sol_e"]
		_luz_ed.rotation_degrees = Vector3(-62, 25, 0)
	else:
		_env2d.ambient_light_color = Color(1, 1, 1)
		_env2d.ambient_light_energy = 0.55
		_luz_ed.light_color = Color(1, 1, 1)
		_luz_ed.light_energy = 0.7
		_luz_ed.rotation_degrees = Vector3(-70, 20, 0)


var _cielo_cache: Dictionary = {}


## Cielo propio: imagen panorámica (equirrectangular) o HDRI del disco guardada en ambiente["cielo_imagen"].
func _aplicar_cielo_imagen() -> void:
	var a := datos["ambiente"] as Dictionary
	var ruta := str(a.get("cielo_imagen", ""))
	if ruta == "" or mundo == null or mundo.entorno == null:
		return
	var tex: Texture2D = _cielo_cache.get(ruta)
	if tex == null:
		var im := Image.new()
		if im.load(ruta.trim_prefix("file://")) != OK:
			return
		if im.get_width() > 4096:
			im.resize(4096, maxi(im.get_height() * 4096 / im.get_width(), 2), Image.INTERPOLATE_BILINEAR)
		if im.get_format() in [Image.FORMAT_RGBE9995, Image.FORMAT_RGBF, Image.FORMAT_RGBAF]:
			im.convert(Image.FORMAT_RGBAH)
		elif im.get_format() != Image.FORMAT_RGBA8:
			im.convert(Image.FORMAT_RGBA8)
		tex = ImageTexture.create_from_image(im)
		_cielo_cache[ruta] = tex
	var sm := PanoramaSkyMaterial.new()
	sm.panorama = tex
	sm.energy_multiplier = float(a.get("cielo_energia", 1.0))
	var sky := Sky.new()
	sky.sky_material = sm
	var e: Environment = mundo.entorno
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.sky_rotation = Vector3(0, deg_to_rad(float(a.get("cielo_rot", 0.0))), 0)


func set_cielo_imagen(ruta: String) -> bool:
	var im := Image.new()
	if ruta != "" and im.load(ruta) != OK:
		mensaje.emit("No se pudo abrir la imagen del cielo.")
		return false
	_antes("cielo_imagen")
	(datos["ambiente"] as Dictionary)["cielo_imagen"] = ruta
	if ruta == "":
		(datos["ambiente"] as Dictionary).erase("cielo_imagen")
	_actualizar_ambiente()
	if ruta != "":
		subir_archivo.emit(ruta, "cielo")
	_emitir()
	return true


# rejilla pegada al terreno (líneas muestreadas sobre la altura)
func _actualizar_rejilla() -> void:
	var t := terreno()
	var conterreno := t != null and mostrar_rejilla
	_rejilla.visible = mostrar_rejilla and t == null
	_rejilla_t.visible = conterreno
	if not conterreno:
		return
	var span := (_zoom2d * 1.1 if vista == "2d" else clampf(_dist * 1.2, 20.0, 90.0))
	var paso := 1 if span <= 45.0 else (5 if span <= 250.0 else 25)
	var cx := int(roundf(_objetivo.x / paso)) * paso
	var cz := int(roundf(_objetivo.z / paso)) * paso
	var clave := "%d,%d,%d,%d,%s" % [cx, cz, paso, int(span), vista]
	if clave == _rej_clave and not _rej_sucia:
		return
	_rej_clave = clave
	_rej_sucia = false
	var r := int(ceil(span / paso)) * paso
	var x0 := maxi(cx - r, 0)
	var x1 := mini(cx + r, ancho)
	var z0 := maxi(cz - r, 0)
	var z1 := mini(cz + r, alto)
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var base := Color(0.96, 0.9, 0.72, 0.30)
	var fuerte := Color(0.96, 0.9, 0.72, 0.75)
	var muestra := 1.0 if span <= 60.0 else 2.0
	for x in range(x0 - x0 % paso if x0 % paso != 0 else x0, x1 + 1, paso):
		if x < 0 or x > ancho:
			continue
		var col := fuerte if (x % (paso * 5) == 0) else base
		var z := float(z0)
		while z < z1:
			var z2 := minf(z + muestra, float(z1))
			v.append(Vector3(x, mundo.altura_en(x, z) + 0.05, z))
			v.append(Vector3(x, mundo.altura_en(x, z2) + 0.05, z2))
			c.append(col)
			c.append(col)
			z = z2
	for z in range(z0 - z0 % paso if z0 % paso != 0 else z0, z1 + 1, paso):
		if z < 0 or z > alto:
			continue
		var col2 := fuerte if (z % (paso * 5) == 0) else base
		var x := float(x0)
		while x < x1:
			var x2 := minf(x + muestra, float(x1))
			v.append(Vector3(x, mundo.altura_en(x, z) + 0.05, z))
			v.append(Vector3(x2, mundo.altura_en(x2, z) + 0.05, z))
			c.append(col2)
			c.append(col2)
			x = x2
	var am := _rejilla_t.mesh as ArrayMesh
	if am == null:
		am = ArrayMesh.new()
		_rejilla_t.mesh = am
	am.clear_surfaces()
	if v.size() > 0:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_COLOR] = c
		am.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arr)


## Cambia el tamaño del mapa (casillas). El terreno existente se recorta o se extiende con su último valor.
func cambiar_tamano(nuevo_ancho: int, nuevo_alto: int) -> void:
	ancho = nuevo_ancho
	alto = nuevo_alto
	var pm := PlaneMesh.new()
	pm.size = Vector2(ancho, alto)
	_base.mesh = pm
	_base.position = Vector3(ancho * 0.5, -0.02, alto * 0.5)
	var pr := PlaneMesh.new()
	pr.size = Vector2(ancho, alto)
	_rejilla.mesh = pr
	_rejilla.position = Vector3(ancho * 0.5, 0.03, alto * 0.5)
	_mat_rej.set_shader_parameter("celdas", Vector2(ancho, alto))
	mundo.ancho = ancho
	mundo.alto = alto
	_rej_sucia = true
	tamano_cambiado.emit(ancho, alto)


## Tras construir el mundo de nuevo (abrir, deshacer, plantillas, generar): extras, giros y fondo.
func _post_construir() -> void:
	if extras == null:
		extras = ExtrasScript.new()
		mundo.extras_editor = extras
		add_child(extras)
	for k: String in ["lagos", "zonas_niebla", "dispersion"]:
		if not datos.has(k):
			datos[k] = []
	extras.construir(mundo, datos, true)
	_post_todo()
	_actualizar_objetivos_gizmo()
	_aplicar_cielo_imagen()
	_aplicar_fondo2d()
	_clima_extras()
	_rej_sucia = true


func _post_construir_parcial() -> void:
	if extras != null:
		extras.construir(mundo, datos, true)
	_rej_sucia = true


# ================================================================== gizmo común
func elegir_gizmo(m: String) -> void:
	gizmo = m
	if gizmo_comun != null:
		gizmo_comun.modo = {"mover": "mover", "girar": "rotar", "escalar": "escalar"}.get(m, "mover")
	estado_cambiado.emit()


func _nodo_de_sel(tipo: String, d: Dictionary) -> Node3D:
	var uid := str(d.get("uid", ""))
	if tipo in ["objetos", "imagenes", "luces"]:
		return mundo.nodo_de(tipo, uid)
	if extras != null:
		return extras.nodo_de(tipo, uid)
	return null


func _actualizar_objetivos_gizmo() -> void:
	if gizmo_comun == null or mundo == null:
		return
	var nodos: Array = []
	if not (sel_tipo in ["muros", "huecos"]):
		for e: Dictionary in seleccion():
			var n := _nodo_de_sel(str(e["t"]), e["d"])
			if n != null:
				nodos.append(n)
	gizmo_comun.poner_objetivos(nodos)


func _gizmo_arrastrando(_nodos: Array) -> void:
	_nodos_a_datos(false)
	_cambio_gz = true
	estado_cambiado.emit()


func _gizmo_terminado(_nodos: Array, _antes_x: Array) -> void:
	_nodos_a_datos(true)
	_cambio_gz = true


## Pasa lo que hizo el gizmo en los nodos a los datos (pos, rot, rotx, rotz, esc, esc3, radio, tamaño).
func _nodos_a_datos(final: bool) -> void:
	for e: Dictionary in seleccion():
		var t := str(e["t"])
		var d: Dictionary = e["d"]
		var n := _nodo_de_sel(t, d)
		if n == null:
			continue
		var p := n.position
		d["pos"] = [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)]
		var re := n.rotation_degrees
		match t:
			"objetos":
				d["rot"] = snappedf(fposmod(re.y, 360.0), 0.01)
				if absf(re.x) > 0.01 or absf(re.z) > 0.01 or d.has("rotx") or d.has("rotz"):
					d["rotx"] = snappedf(re.x, 0.01)
					d["rotz"] = snappedf(re.z, 0.01)
				var sc := n.scale
				var base := maxf(absf(sc.y), 0.01)
				d["esc"] = snappedf(base, 0.001)
				var e3 := [snappedf(sc.x / base, 0.001), 1.0, snappedf(sc.z / base, 0.001)]
				if absf(e3[0] - 1.0) < 0.002 and absf(e3[2] - 1.0) < 0.002:
					d.erase("esc3")
				else:
					d["esc3"] = e3
				_sync_hijas(d)
			"imagenes":
				d["rot"] = snappedf(fposmod(re.y, 360.0), 0.01)
				if final and absf(n.scale.x - 1.0) > 0.001:
					var tam: Array = d["tam"]
					d["tam"] = [maxf(float(tam[0]) * n.scale.x, 0.2), float(tam[1]) * n.scale.x]
			"luces":
				if final and absf(n.scale.x - 1.0) > 0.001:
					d["radio"] = clampf(float(d.get("radio", 6.0)) * n.scale.x, 0.5, 60.0)
			"lagos":
				if final and absf(n.scale.x - 1.0) > 0.001:
					d["r"] = maxf(float(d.get("r", 4.0)) * n.scale.x, 0.5)
			"zonas_niebla":
				if final and absf(n.scale.x - 1.0) > 0.001:
					d["r"] = maxf(float(d.get("r", 4.0)) * n.scale.x, 0.5)
					d["alto"] = maxf(float(d.get("alto", 3.0)) * n.scale.y, 0.3)
	if final:
		for e: Dictionary in seleccion():
			var t2 := str(e["t"])
			if t2 in ["imagenes", "luces"]:
				mundo.actualizar_parte(t2, int(e["i"]))
				_post_item(t2, int(e["i"]))
			elif t2 in ["lagos", "zonas_niebla"] and extras != null:
				extras.actualizar_item(t2, int(e["i"]))
		_actualizar_objetivos_gizmo()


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
			KEY_C: copiar()
			KEY_X: cortar()
			KEY_V:
				if hay_portapapeles():
					pegar(Vector3(_hover_pos.x, _hover_pos.y, _hover_pos.z) if _hover_ok else null)
			KEY_A: seleccionar_todo()
			_: return
		get_viewport().set_input_as_handled()
		return
	var usado := true
	match k.keycode:
		KEY_TAB: alternar_vista()
		KEY_ESCAPE:
			if gizmo_comun != null and gizmo_comun.esta_arrastrando():
				gizmo_comun.cancelar()
				_nodos_a_datos(true)
				if not _undo.is_empty():
					_undo.pop_back()
			elif not _rio_pts.is_empty() or not _calle_pts.is_empty():
				_rio_pts.clear()
				_calle_pts.clear()
			elif _muro_activo or not _gz.is_empty():
				_cancelar()
			elif herramienta != "seleccionar":
				elegir_herramienta("seleccionar")
			else:
				_limpiar_sel()
		KEY_ENTER, KEY_KP_ENTER:
			if herramienta == "calle":
				_terminar_calle()
			elif herramienta == "rio":
				terminar_rio()
		KEY_DELETE, KEY_BACKSPACE: borrar()
		KEY_R:
			if herramienta in ["objeto", "imagen"]:
				_girar_con_rueda(-15.0 if k.shift_pressed else 15.0)
			else:
				elegir_gizmo("girar")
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
			var mapa_t := AjustesCreador.mapa_teclas()
			if mapa_t.has(k.keycode):
				elegir_herramienta(mapa_t[k.keycode])
			else:
				usado = false
	if usado:
		get_viewport().set_input_as_handled()


func _empujar(dir: Vector3, k: InputEventKey) -> void:
	var sel := seleccion()
	if sel.is_empty():
		return
	var paso := 0.1 if k.shift_pressed else (ajuste if ajuste > 0.0 else 0.25)
	if sel_tipo in ["muros"]:
		paso = 1.0
	if vista == "3d" and dir.y == 0.0:
		var q := roundi(_yaw / (PI * 0.5))
		dir = dir.rotated(Vector3.UP, -q * PI * 0.5)
	_antes("empujar")
	if sel_tipo in ["muros", "huecos"]:
		var d := sel_dict()
		var d0 := d.duplicate(true)
		_gz = {"modo": "c", "centro": gizmo_centro()}
		_aplicar_mover(d, d0, dir * paso, true)
		_gz = {}
	else:
		for e: Dictionary in sel:
			var dd: Dictionary = e["d"]
			var p0 := _v3(dd.get("pos")) + dir * paso
			dd["pos"] = [p0.x, p0.y, p0.z]
			_refrescar_item(str(e["t"]), int(e["i"]), e["t"] != "luces")
			if e["t"] == "objetos":
				_sync_hijas(dd)
	_emitir()


func _process(dt: float) -> void:
	if not activo:
		return
	_tick_arrastre()
	if extras != null:
		extras.seguir_clima(_cam)
	var foco := get_viewport().gui_get_focus_owner()
	if not (foco is LineEdit or foco is SpinBox or foco is TextEdit):
		var v := Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)), float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
		if v != Vector2.ZERO and not Input.is_key_pressed(KEY_CTRL):
			var vel := (_zoom2d if vista == "2d" else _dist) * 0.9 * dt * float(AjustesCreador.v("cam_velocidad"))
			if vista == "2d":
				_objetivo += Vector3(v.x, 0, v.y) * vel
			else:
				var der := _cam.global_transform.basis.x
				var fre := Vector3(-_cam.global_transform.basis.z.x, 0, -_cam.global_transform.basis.z.z).normalized()
				_objetivo += (der * v.x - fre * v.y) * vel
			_aplicar_camara()
	_terreno_continuo(dt)
	_actualizar_rejilla()
	if _caja_activa and _caja_ctl != null:
		_caja_ctl.queue_redraw()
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
		"terreno", "vegetacion":
			var rad := p_terr_radio if herramienta == "terreno" else p_veg_radio
			var col_b := COL_OK
			if herramienta == "vegetacion" and (p_veg_borrar or _quitar or Input.is_key_pressed(KEY_SHIFT)):
				col_b = COL_MAL
			if herramienta == "terreno" and _quitar:
				col_b = COL_MAL
			if herramienta == "terreno" and p_terr_modo in ["acantilado", "rampa"]:
				if _arrastre_suelo:
					_linea(Vector3(_a_ini.x, mundo.altura_en(_a_ini.x, _a_ini.y) + 0.2, _a_ini.y), Vector3(h.x, h.y + 0.2, h.z), COL_ESBOZO, 5.0)
				_punta(Vector3(h.x, h.y + 0.2, h.z), 12.0 * _px_en(h), col_b)
			else:
				_circulo_suelo(Vector2(h.x, h.z), rad, col_b, 3.0)
				_circulo_suelo(Vector2(h.x, h.z), rad * 0.5, Color(col_b, 0.35), 2.0)
		"lago", "niebla_zona":
			var rl := p_lago_radio
			if _arrastre_suelo:
				rl = Vector2(_c_ini3.x, _c_ini3.z).distance_to(Vector2(h.x, h.z))
				_circulo_suelo(Vector2(_c_ini3.x, _c_ini3.z), rl, COL_OK, 3.0)
			else:
				_circulo_suelo(Vector2(h.x, h.z), rl, Color(COL_OK, 0.6), 2.0)
		"poblado":
			if _arrastre_suelo:
				var ra := Rect2(Vector2(_c_ini3.x, _c_ini3.z), Vector2(h.x - _c_ini3.x, h.z - _c_ini3.z)).abs()
				_rect_suelo(ra.position.x, ra.position.y, ra.end.x, ra.end.y, COL_OK, true, h.y + 0.3)
			else:
				_punta(Vector3(h.x, h.y + 0.2, h.z), 14.0 * _px_en(h), COL_OK)
		"rio":
			var ant2 := Vector3.INF
			for pt: Array in _rio_pts:
				var cur3 := Vector3(float(pt[0]), mundo.altura_en(float(pt[0]), float(pt[1])) + 0.2, float(pt[1]))
				_punta(cur3, 10.0 * _px_en(cur3), COL_OK)
				if ant2 != Vector3.INF:
					_linea(ant2, cur3, Color(0.4, 0.7, 1.0, 0.9), 5.0)
				ant2 = cur3
			if ant2 != Vector3.INF:
				_linea(ant2, Vector3(h.x, h.y + 0.2, h.z), Color(0.4, 0.7, 1.0, 0.45), 4.0)
			_punta(Vector3(h.x, h.y + 0.2, h.z), 12.0 * _px_en(h), COL_OK)
		"cueva":
			_punta(Vector3(h.x, h.y + 0.2, h.z), 16.0 * _px_en(h), COL_OK)
		"imagen", "objeto":
			if _fantasma == null and herramienta == "imagen":
				_punta(Vector3(h.x, 0.08, h.z), 12.0 * _px_en(h), COL_MAL)


func _dibujar_seleccion() -> void:
	for e: Dictionary in seleccion():
		_dibujar_sel_item(str(e["t"]), e["d"], e["d"] == sel_dict())
	var d := sel_dict()
	if d.is_empty() or not (sel_tipo in ["muros", "huecos"]):
		return
	var c := gizmo_centro()
	var L := 90.0 * _px_en(c)
	var cg := Vector3(c.x, 0.12, c.z)
	_linea(cg, cg + Vector3(L, 0, 0), COL_X, 4.0)
	_punta(cg + Vector3(L, 0, 0), 12.0 * _px_en(c), COL_X)
	_linea(cg, cg + Vector3(0, 0, L), COL_Z, 4.0)
	_punta(cg + Vector3(0, 0, L), 12.0 * _px_en(c), COL_Z)
	_punta(cg, 12.0 * _px_en(c), Color(1, 1, 1, 0.9))


func _dibujar_sel_item(tipo: String, d: Dictionary, _principal: bool) -> void:
	match tipo:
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
			var c := _v3(d.get("pos"))
			_circulo(Vector3(c.x, c.y, c.z), float(d.get("radio", 6.0)), Color(COL_SEL, 0.5), 2.0)
			_punta(c, 14.0 * _px_en(c), COL_SEL)
		"lagos", "zonas_niebla":
			var c2 := _v3(d.get("pos"))
			_circulo(Vector3(c2.x, c2.y + 0.1, c2.z), float(d.get("r", 4.0)), COL_SEL, 3.0)


func _circulo_suelo(c: Vector2, r: float, col: Color, px: float = 2.0) -> void:
	var prev := Vector3.INF
	for i in 49:
		var a := TAU * float(i) / 48.0
		var x := c.x + cos(a) * r
		var z := c.y + sin(a) * r
		var p := Vector3(x, mundo.altura_en(x, z) + 0.12, z)
		if prev != Vector3.INF:
			_linea(prev, p, col, px)
		prev = p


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
## Mete en el mapa un mundo generado (resultado de Generador): terreno, caminos, bosque y lugares. Se puede deshacer.
func aplicar_generado(res: Dictionary) -> void:
	_antes("generar")
	datos["terreno"] = res.get("terreno", {})
	datos["caminos"] = res.get("caminos", [])
	datos["bosque"] = res.get("bosque", {})
	datos["lugares"] = res.get("lugares", [])
	datos.erase("dispersion")
	mundo.construir(datos, ancho, alto)
	_limpiar_sel()
	_post_construir()
	_emitir()
	_encuadrar()
	_aplicar_camara()
	estado_cambiado.emit()


## Lo que hace el Pintor de mundos al aplicar: `m` es el diccionario "mundo" ya pintado (normalmente el mismo `datos`, editado en sitio).
func aplicar_pintado(m: Dictionary) -> void:
	_antes("pintor")
	if not is_same(m, datos):
		datos.clear()
		datos.merge(m, true)
	datos.erase("horneado")
	mundo.construir(datos, ancho, alto)
	_limpiar_sel()
	_post_construir()
	_emitir()
	_encuadrar()
	_aplicar_camara()
	estado_cambiado.emit()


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


## Calle empedrada que sigue los puntos [[x, z], ...] (en casillas).
func _t_calle(m: Dictionary, pts: Array, ancho_m: float = 4.5, _acera: bool = false) -> void:
	(m["caminos"] as Array).append({"puntos": pts, "mat": "", "ancho": ancho_m * MundoScript.M2U, "calle": true})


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
