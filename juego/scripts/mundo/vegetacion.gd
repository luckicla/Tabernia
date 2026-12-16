extends Node3D
## Vegetación (árboles y rocas) en streaming por chunks de 32 casillas, con MultiMesh por chunk:
##  - cerca (radio de árboles): los modelos reales de la categoría "naturaleza" de Recursos, con visibility_range;
##  - media distancia (radio de impostores): quads con billboard sobre un atlas capturado al vuelo en un SubViewport
##    (una vez por tipo de árbol); un solo MultiMesh por chunk con un shader propio;
##  - lejos: nada.
## La densidad y los radios dependen de la calidad (0 baja, 1 media, 2 alta).
## Los árboles de un chunk se generan en un hilo de fondo a partir de la semilla (formato "v":2, sin lista de árboles:
## mundos enormes) o se leen de la lista guardada (formato "v":1, mundos pequeños de antes).
## Uso: var v = VEG.new(); padre.add_child(v); v.iniciar(bosque, terreno, calidad, {"caminos": [...], "lugares": [...]})

signal listo   ## impostores capturados (o descartados) y streaming en marcha

const GEO := preload("res://scripts/mundo/geografia.gd")
const ESC_M := 0.6667   ## modelos en metros -> casillas (1 casilla = 1,5 m)
const TAM := 32
## Dónde crecen los árboles: nunca en pendientes mayores (altura por casilla) ni en la playa ni bajo el agua.
const PEND_MAX_ARBOL := 0.42
const ALT_MIN_ARBOL := 1.5
## Colisión simple (cilindro de tronco y esfera de roca) solo cerca del objetivo.
const COL_RADIO_ARBOL := 0.3
const COL_ALTO_ARBOL := 3.0
const COL_RADIO_ROCA := 0.8
const PALABRAS_ARBOL := ["tree", "arbol", "árbol", "pine", "pino", "spruce", "fir", "birch", "oak", "abeto", "roble", "conifer", "poplar", "willow", "maple", "beech"]
const PALABRAS_ROCA := ["rock", "roca", "boulder", "stone", "piedra", "cliff", "stump", "trunk", "tronco", "toc"]
## Esto no es un árbol en pie (se cuenta como roca/decoración aunque lleve "tree" en el nombre).
const NO_ARBOL := ["stump", "trunk", "tronco", "toc", "log"]
## Por calidad: radio de árboles reales, radio de impostores (casillas) y fracción de densidad que se conserva.
const R_ARBOL := [36.0, 100.0, 150.0]
const R_IMP := [90.0, 210.0, 360.0]
const DENSIDAD_CAL := [0.35, 0.78, 1.0]
const RADIO_COL_CAL := [14.0, 26.0, 30.0]
const CELDA_IMP := 128
const ZONAS := preload("res://scripts/mundo/zonas_libres.gd")
## Tamaño natural (metros, la dimensión mayor): las rocas sueltas quedan entre estos dos y los árboles low-poly, que vienen
## a 1,5 m, suben a esta altura. Los conjuntos de rocas (varias piezas o más de ROCA_FUERA) no se siembran.
const ROCA_MIN := 0.7
const ROCA_MAX := 3.0
const ROCA_FUERA := 4.6
const ARBOL_MIN := 4.5

const SHADER_IMPOSTOR := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_prepass_alpha;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 celdas = vec2(1.0, 1.0);
uniform float ini = 0.0;
uniform float fin = 1000.0;
varying vec4 cd;
varying float dist;
void vertex() {
	cd = INSTANCE_CUSTOM;
	vec3 centro = MODEL_MATRIX[3].xyz;
	float esc = length(MODEL_MATRIX[0].xyz);
	vec3 a = INV_VIEW_MATRIX[0].xyz;
	a.y = 0.0;
	a = normalize(a);
	float lado = cd.z * esc;
	vec3 pos = centro + a * VERTEX.x * lado + vec3(0.0, 1.0, 0.0) * VERTEX.y * lado;
	dist = length(pos - INV_VIEW_MATRIX[3].xyz);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(pos, 1.0);
}
void fragment() {
	vec2 uv = (cd.xy + UV) / celdas;
	vec4 c = texture(atlas, uv);
	// aparece poco a poco al alejarse de los árboles reales y desaparece al llegar al radio máximo
	float alfa_in = smoothstep(ini * 0.88, ini, dist);
	float alfa_out = 1.0 - smoothstep(fin * 0.8, fin, dist);
	float cota = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
	if (c.a < 0.5 || cota > alfa_in * alfa_out) {
		discard;
	}
	ALBEDO = c.rgb;
}
"""

## Un chunk de vegetación.
class VCh:
	var clave := Vector2i.ZERO
	var nodo: Node3D = null
	var cerca: bool = false      ## ya tiene los modelos reales
	var hecho: bool = false      ## ya tiene algo construido
	var version: int = 0
	var d: float = 0.0
	var items := PackedFloat32Array()   ## [x, z, giro, escala, azar, tipo] por elemento (para la colisión)

var terreno: Object = null
## Colisión de árboles y rocas cerca del objetivo del terreno (o de la cámara). Radio en casillas.
var colision_activa: bool = true
var radio_colision: float = 26.0
var calidad: int = 1 : set = set_calidad
var bosque: Dictionary = {}
var max_chunks_frame: int = 2
var max_hilos: int = 0
## Contadores para pruebas.
var instancias_cerca: int = 0
var instancias_impostor: int = 0
var total_construidos: int = 0
var ms_process_max: float = 0.0
var _ms_acum: float = 0.0
var _n_proc: int = 0

var _ids: Array = [[], []]            # [árboles, rocas]
var _partes: Dictionary = {}          # id -> [{"malla","xf"}]
var _imp: Dictionary = {}             # id -> {"col","fila","lado","y0"}
var _tex_atlas: ImageTexture = null
var _mat_imp: ShaderMaterial = null
var _chunks: Dictionary = {}
var _pend: Dictionary = {}
var _en_vuelo: Dictionary = {}
var _listos: Array = []
var _mutex := Mutex.new()
var _job_id: int = 0
var _ver_ctr: int = 1
var _v1: Dictionary = {}              # Vector2i -> PackedFloat32Array (formato v1)
var _zonas: RefCounted = ZONAS.new()    # caminos, ríos, edificios...: ahí no crece nada
var _limpio: RefCounted = ZONAS.new()   # lo que ha quitado el master (bosque["limpio"])
var _fac: Dictionary = {}             # id -> factor para que el modelo tenga un tamaño natural
var _medida: Dictionary = {}          # id -> tamaño del modelo en metros (Vector3)
var _comunes: Array = []
var _nevados: Array = []              # solo cerca de las cumbres
var _muertos: Array = []              # uno de cada 25
var _si: int = 1
var _cuerpo := RID()
var _forma_arbol := RID()
var _forma_roca := RID()
var _col_centro := Vector3(1e9, 0, 1e9)
var _col_sucia: bool = true
var _col_n: int = 0
var _ancho: int = 128
var _alto: int = 128
var _semilla: int = 1
var _umbral: float = 0.5
var _mascara := PackedByteArray()   ## formato v3: densidad de árboles pintada (0..255) por vértice; vacío = humedad (v2)
var _masc_w: int = 0
var _linea: float = 20.0
var _paso: float = 2.0
var _activo: bool = false     ## streaming en marcha (tras capturar los impostores)
var _valido: bool = false     ## hay modelos y datos de bosque
var _t_rev: float = 99.0
var _cam := Vector3.ZERO
var _cam_rev := Vector3(1e9, 0, 1e9)
var _sucios: Array = []
var _dt: float = 0.016


func iniciar(bosque_: Dictionary, terreno_: Object, calidad_: int = 1, extras: Dictionary = {}) -> void:
	bosque = bosque_
	terreno = terreno_
	calidad = clampi(calidad_, 0, 2)
	radio_colision = RADIO_COL_CAL[calidad]
	if bosque.is_empty() or terreno == null:
		return
	_ancho = int(bosque.get("ancho", terreno.ancho))
	_alto = int(bosque.get("alto", terreno.alto))
	_semilla = int(bosque.get("semilla", 1))
	_umbral = float(bosque.get("umbral", 0.5))
	_linea = float(bosque.get("linea", 20.0))
	_paso = float(bosque.get("paso", 2.0))
	_si = int(bosque.get("si", GEO.semilla_reducida(_semilla)))
	_leer_mascara()
	if not _cargar_modelos():
		return
	if int(bosque.get("v", 1)) == 1:
		_indexar_v1()
	_crear_zonas(extras)
	actualizar_limpio()
	if terreno.has_signal("zona_cambiada"):
		terreno.zona_cambiada.connect(_al_cambiar_zona)
	_valido = true
	await _capturar_impostores()
	_activo = true
	listo.emit()


func set_calidad(c: int) -> void:
	radio_colision = RADIO_COL_CAL[clampi(c, 0, 2)]
	calidad = clampi(c, 0, 2)
	_t_rev = 99.0
	if _mat_imp != null:
		_mat_imp.set_shader_parameter("ini", R_ARBOL[calidad])
		_mat_imp.set_shader_parameter("fin", R_IMP[calidad])
	# los chunks ya hechos se rehacen con la densidad nueva
	for k in _chunks:
		(_chunks[k] as VCh).hecho = false
		(_chunks[k] as VCh).cerca = false


func stats() -> Dictionary:
	return {"chunks": _chunks.size(), "pendientes": _pend.size(), "en_vuelo": _en_vuelo.size(),
		"cerca": instancias_cerca, "impostores": instancias_impostor, "tipos": _ids[0].size(), "construidos": total_construidos,
		"con_impostor": _imp.size()}


## Hay modelos de naturaleza y datos de bosque (si no, este nodo no hace nada).
func disponible() -> bool:
	return _valido


## Los impostores ya están capturados y el streaming funciona.
func activo() -> bool:
	return _activo


func esta_listo() -> bool:
	if not _valido:
		return true
	return _activo and _pend.is_empty() and _en_vuelo.is_empty() and _listos.is_empty()


# ----------------------------------------------------------------------------------------------
# Modelos y datos
# ----------------------------------------------------------------------------------------------

static func _recursos() -> Node:
	var arbol := Engine.get_main_loop() as SceneTree
	return arbol.root.get_node_or_null("Recursos") if arbol else null


static func clasificar(lista: Array, palabras: Array) -> Array:
	var r: Array = []
	for e in lista:
		var txt := (str(e.get("id", "")) + " " + str(e.get("nombre", ""))).to_lower()
		for p in palabras:
			if txt.contains(p):
				r.append(str(e.get("id", "")))
				break
	return r


static func _recoger_partes(n: Node, xf: Transform3D, partes: Array) -> void:
	var local := xf
	if n is Node3D:
		local = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and partes.size() < 8:
		partes.append({"malla": (n as MeshInstance3D).mesh, "xf": local})
	for h in n.get_children():
		_recoger_partes(h, local, partes)


func _cargar_modelos() -> bool:
	var rec := _recursos()
	if rec == null or not rec.has_method("modelos") or not rec.has_method("modelo"):
		return false
	var lista = rec.call("modelos", "naturaleza")
	if not (lista is Array) or lista.is_empty():
		return false
	var arboles: Array = []
	for id in clasificar(lista, PALABRAS_ARBOL):
		var malo := false
		for np in NO_ARBOL:
			if str(id).to_lower().contains(np):
				malo = true
		if not malo:
			arboles.append(id)
	var ids := [arboles, clasificar(lista, PALABRAS_ROCA)]
	for t in 2:
		var filtrados: Array = []
		for id in ids[t]:
			var escena = rec.call("modelo", id)
			if escena is PackedScene:
				var inst := (escena as PackedScene).instantiate()
				var partes: Array = []
				_recoger_partes(inst, Transform3D.IDENTITY, partes)
				inst.free()
				if not partes.is_empty() and _medir(id, partes, t == 1):
					_partes[id] = partes
					filtrados.append(id)
		ids[t] = filtrados
	# los árboles low-poly solo se usan si el paquete no trae otros: mezclados quedan como juguetes
	var lowpoly := {}
	for e in lista:
		if str(e.get("estilo", "")) == "lowpoly":
			lowpoly[str(e.get("id", ""))] = true
	var buenos: Array = ids[0].filter(func(id: String) -> bool: return not lowpoly.has(id))
	if buenos.size() >= 3:
		ids[0] = buenos
	_ids = ids
	for id: String in ids[0]:
		if id.contains("nevad"):
			_nevados.append(id)
		elif id.contains("muerto"):
			_muertos.append(id)
		else:
			_comunes.append(id)
	if _comunes.is_empty():
		_comunes = ids[0]
	return not (_ids[0].is_empty() and _ids[1].is_empty())


## Apunta la medida y el factor de escala del modelo. Devuelve false si no sirve para sembrarlo suelto.
func _medir(id: String, partes: Array, roca: bool) -> bool:
	var bb := AABB()
	for i in partes.size():
		var b: AABB = (partes[i]["xf"] as Transform3D) * (partes[i]["malla"] as Mesh).get_aabb()
		bb = b if i == 0 else bb.merge(b)
	_medida[id] = bb.size
	var lado := maxf(bb.size.y, maxf(bb.size.x, bb.size.z))
	if lado < 0.001:
		return false
	if roca:
		if partes.size() > 2 or lado > ROCA_FUERA:
			return false
		_fac[id] = clampf(lado, ROCA_MIN, ROCA_MAX) / lado
	else:
		_fac[id] = maxf(ARBOL_MIN / maxf(bb.size.y, 0.01), 1.0)
	return true


## Modelo que le toca a un elemento según su azar (0..1) y la altura del terreno.
func _id_de(tipo: int, azar: float, y: float) -> String:
	var lista: Array = _ids[1]
	if tipo != 1:
		lista = _comunes
		if y > _linea * 0.7 and not _nevados.is_empty():
			lista = _nevados
		elif azar < 0.04 and not _muertos.is_empty():
			lista = _muertos
			azar /= 0.04
	return str(lista[mini(int(azar * lista.size()), lista.size() - 1)]) if not lista.is_empty() else ""


func _indexar_v1() -> void:
	var datos := Marshalls.base64_to_raw(str(bosque.get("datos", ""))).to_float32_array()
	for i in range(0, datos.size() - 5, 6):
		var clave := Vector2i(int(datos[i] / TAM), int(datos[i + 1] / TAM))
		if not _v1.has(clave):
			_v1[clave] = PackedFloat32Array()
		(_v1[clave] as PackedFloat32Array).append_array(datos.slice(i, i + 6))


## Zonas donde no crece nada: lugares, caminos, ríos, edificios, muros, suelos pintados y lo que haya limpiado el master.
func _crear_zonas(extras: Dictionary) -> void:
	var z := ZONAS.new()
	z.lugares(extras.get("lugares", []))
	z.caminos(extras.get("caminos", []), 1.0)
	z.circulos(extras.get("edificios", []))
	z.muros(extras.get("muros", []), 0.9)
	z.suelos(extras.get("suelos", {}))
	if terreno != null:
		z.rios(terreno.rios, 3.0)
	_zonas = z


## Han cambiado caminos, edificios, muros o suelos: solo se rehacen los chunks afectados.
func actualizar_zonas(extras: Dictionary) -> void:
	if not _valido:
		return
	var antes := _zonas
	_crear_zonas(extras)
	_ensuciar(antes.diferencias(_zonas))


## Vuelve a leer bosque["limpio"] ([[x, z, r], ...]): círculos donde el master ha quitado los árboles y rocas.
func actualizar_limpio() -> void:
	var antes := _limpio
	_limpio = ZONAS.new()
	_limpio.circulos(bosque.get("limpio", []))
	if _valido:
		_ensuciar(antes.diferencias(_limpio))


func _ensuciar(claves: Array) -> void:
	for k: Vector2i in claves:
		if _chunks.has(k) and not _sucios.has(k):
			_sucios.append(k)
	if not claves.is_empty():
		_t_rev = 99.0


## Añade un círculo a la lista "limpio" de un bosque sin dejarla crecer con círculos que ya están dentro de otros.
static func anadir_limpio(b: Dictionary, x: float, z: float, r: float) -> void:
	var lista: Array = []
	for c: Array in b.get("limpio", []):
		var d := Vector2(float(c[0]) - x, float(c[1]) - z).length()
		if d + r <= float(c[2]) + 0.01:
			return
		if d + float(c[2]) > r + 0.01:
			lista.append(c)
	lista.append([snappedf(x, 0.001), snappedf(z, 0.001), snappedf(r, 0.01)])
	b["limpio"] = lista


## Árbol o roca que toca el rayo, o {}: {"d", "x", "z", "y", "modelo", "rot" (grados), "esc"} (listo para un objeto del mapa).
func elegir(o: Vector3, n: Vector3, largo: float) -> Dictionary:
	var mejor := {}
	var md := largo
	var fin := o + n * largo
	for k: Vector2i in _chunks:
		var v: VCh = _chunks[k]
		if v.items.is_empty() or not v.cerca:
			continue
		var caja := AABB(Vector3(k.x * TAM - 3.0, -200.0, k.y * TAM - 3.0), Vector3(TAM + 6.0, 600.0, TAM + 6.0))
		if not caja.has_point(o) and caja.intersects_segment(o, fin) == null:
			continue
		var it := v.items
		for i in range(0, it.size() - 5, 6):
			var y: float = terreno.altura_en(it[i], it[i + 1]) - 0.06
			var id := _id_de(int(it[i + 5]), it[i + 4], y)
			if id == "":
				continue
			var esc: float = it[i + 3] * float(_fac.get(id, 1.0))
			var t: Vector3 = (_medida.get(id, Vector3.ONE) as Vector3) * esc * ESC_M
			var pie := Vector3(it[i], y, it[i + 1])
			var par := Geometry3D.get_closest_points_between_segments(o, fin, pie, pie + Vector3(0, t.y * 0.92, 0))
			if par[0].distance_to(par[1]) > maxf(maxf(t.x, t.z) * (0.45 if int(it[i + 5]) == 1 else 0.3), 0.3):
				continue
			var d := o.distance_to(par[0])
			if d < md:
				md = d
				mejor = {"d": d, "x": it[i], "z": it[i + 1], "y": y, "modelo": id, "rot": fposmod(rad_to_deg(it[i + 2]), 360.0), "esc": esc}
	return mejor


func _hume(x: float, z: float) -> float:
	return GEO.humedad(_si, _ancho, _alto, x, z)


## Formato v3 (Pintor de mundos): bosque["mascara_z"] = densidad de árboles por vértice, zstd + base64.
func _leer_mascara() -> void:
	_mascara = PackedByteArray()
	if bosque.has("mascara_z"):
		var bruto := Marshalls.base64_to_raw(str(bosque["mascara_z"]))
		_mascara = bruto.decompress(int(bosque.get("mascara_n", 0)), FileAccess.COMPRESSION_ZSTD)
		_masc_w = int(bosque.get("mw", _ancho + 1))
		if _mascara.size() != _masc_w * (_alto + 1):
			_mascara = PackedByteArray()


## El Pintor cambia la máscara en vivo: se rehacen los chunks de la zona (r en casillas).
func actualizar_mascara(m: PackedByteArray, r: Rect2i) -> void:
	_mascara = m
	_masc_w = _ancho + 1
	_al_cambiar_zona(r)


func _masc_en(x: float, z: float) -> float:
	var fx := clampf(x, 0.0, float(_ancho) - 0.001)
	var fz := clampf(z, 0.0, float(_alto) - 0.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var k := iz * _masc_w + ix
	var a := lerpf(float(_mascara[k]), float(_mascara[k + 1]), tx)
	var b := lerpf(float(_mascara[k + _masc_w]), float(_mascara[k + _masc_w + 1]), tx)
	return lerpf(a, b, tz) / 255.0


func _pend_en(x: float, z: float) -> float:
	var gx: float = terreno.altura_en(x + 1.0, z) - terreno.altura_en(x - 1.0, z)
	var gz: float = terreno.altura_en(x, z + 1.0) - terreno.altura_en(x, z - 1.0)
	return sqrt(gx * gx + gz * gz) * 0.5


# ----------------------------------------------------------------------------------------------
# Impostores: una captura por tipo de árbol, hecha una vez en un SubViewport
# ----------------------------------------------------------------------------------------------

func _capturar_impostores() -> void:
	if DisplayServer.get_name() == "headless" or _ids[0].is_empty():
		return
	var ids: Array = _ids[0]
	var n := ids.size()
	var cols := ceili(sqrt(float(n)))
	var filas := ceili(float(n) / cols)
	var atlas := Image.create(cols * CELDA_IMP, filas * CELDA_IMP, true, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	var rec := _recursos()
	var vistas: Array = []
	for i in n:
		var id: String = ids[i]
		var partes: Array = _partes[id]
		var mn := Vector3(1e9, 1e9, 1e9)
		var mx := Vector3(-1e9, -1e9, -1e9)
		for p in partes:
			var bb := (p["xf"] as Transform3D) * (p["malla"] as Mesh).get_aabb()
			mn = mn.min(bb.position)
			mx = mx.max(bb.end)
		var alto_m := mx.y - mn.y
		var ext := maxf(maxf(absf(mn.x), absf(mx.x)), maxf(absf(mn.z), absf(mx.z)))
		var lado := maxf(alto_m, 2.0 * ext) * 1.08
		if lado <= 0.001:
			continue
		var sv := SubViewport.new()
		sv.size = Vector2i(CELDA_IMP, CELDA_IMP)
		sv.transparent_bg = true
		sv.own_world_3d = true
		sv.msaa_3d = Viewport.MSAA_4X
		sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(sv)
		var env := Environment.new()
		env.background_mode = Environment.BG_CLEAR_COLOR
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.78, 0.84, 0.95)
		env.ambient_light_energy = 0.75
		var we := WorldEnvironment.new()
		we.environment = env
		sv.add_child(we)
		var sol := DirectionalLight3D.new()
		sol.rotation_degrees = Vector3(-42, -35, 0)
		sol.light_energy = 1.1
		sol.light_color = Color(1.0, 0.96, 0.88)
		sv.add_child(sol)
		var escena = rec.call("modelo", id)
		var modelo := (escena as PackedScene).instantiate()
		sv.add_child(modelo)
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = lado
		cam.near = 0.05
		cam.far = lado * 40.0
		sv.add_child(cam)
		var cy := mn.y + lado * 0.5
		cam.position = Vector3(0, cy, lado * 10.0)
		cam.look_at(Vector3(0, cy, 0))
		vistas.append({"sv": sv, "i": i, "id": id, "lado": lado, "y0": mn.y})
	for _f in 3:
		await RenderingServer.frame_post_draw
	for v in vistas:
		var img: Image = (v["sv"] as SubViewport).get_texture().get_image()
		if img != null and not img.is_empty():
			img.convert(Image.FORMAT_RGBA8)
			var i: int = v["i"]
			atlas.blit_rect(img, Rect2i(0, 0, CELDA_IMP, CELDA_IMP), Vector2i((i % cols) * CELDA_IMP, (i / cols) * CELDA_IMP))
			_imp[v["id"]] = {"col": i % cols, "fila": i / cols, "lado": float(v["lado"]) * ESC_M, "y0": float(v["y0"])}
		(v["sv"] as SubViewport).queue_free()
	if _imp.is_empty():
		return
	atlas.generate_mipmaps()
	_tex_atlas = ImageTexture.create_from_image(atlas)
	var sh := Shader.new()
	sh.code = SHADER_IMPOSTOR
	_mat_imp = ShaderMaterial.new()
	_mat_imp.shader = sh
	_mat_imp.set_shader_parameter("atlas", _tex_atlas)
	_mat_imp.set_shader_parameter("celdas", Vector2(cols, filas))
	_mat_imp.set_shader_parameter("ini", R_ARBOL[calidad])
	_mat_imp.set_shader_parameter("fin", R_IMP[calidad])


## Guarda el atlas de impostores en un PNG (para revisarlo a ojo).
func guardar_atlas(ruta: String) -> void:
	if _tex_atlas != null:
		_tex_atlas.get_image().save_png(ruta)


# ----------------------------------------------------------------------------------------------
# Streaming
# ----------------------------------------------------------------------------------------------

func _pos_carga() -> Vector3:
	if terreno != null and terreno.has_method("_pos_carga"):
		return terreno.call("_pos_carga")
	return Vector3.ZERO


func _hilos_max() -> int:
	return max_hilos if max_hilos > 0 else clampi(OS.get_processor_count() - 1, 1, 2)


func _dist_chunk(cx: int, cz: int, p: Vector3) -> float:
	var x0 := float(cx * TAM)
	var z0 := float(cz * TAM)
	var dx := maxf(maxf(x0 - p.x, p.x - (x0 + TAM)), 0.0)
	var dz := maxf(maxf(z0 - p.z, p.z - (z0 + TAM)), 0.0)
	return sqrt(dx * dx + dz * dz)


func _al_cambiar_zona(r: Rect2i) -> void:
	for cz in range(maxi(0, floori(r.position.y / float(TAM))), floori((r.end.y) / float(TAM)) + 1):
		for cx in range(maxi(0, floori(r.position.x / float(TAM))), floori((r.end.x) / float(TAM)) + 1):
			var k := Vector2i(cx, cz)
			if _chunks.has(k) and not _sucios.has(k):
				_sucios.append(k)


func _revisar(cam: Vector3) -> void:
	_t_rev = 0.0
	_cam_rev = cam
	var r_imp: float = R_IMP[calidad]
	var r_cerca: float = R_ARBOL[calidad] + 16.0
	var nx := ceili(float(_ancho) / TAM)
	var nz := ceili(float(_alto) / TAM)
	var cx0 := maxi(0, floori((cam.x - r_imp) / TAM))
	var cx1 := mini(nx - 1, floori((cam.x + r_imp) / TAM))
	var cz0 := maxi(0, floori((cam.z - r_imp) / TAM))
	var cz1 := mini(nz - 1, floori((cam.z + r_imp) / TAM))
	for cz in range(cz0, cz1 + 1):
		for cx in range(cx0, cx1 + 1):
			var k := Vector2i(cx, cz)
			if _chunks.has(k):
				continue
			if _dist_chunk(cx, cz, cam) <= r_imp:
				var v := VCh.new()
				v.clave = k
				v.version = _ver_ctr
				_ver_ctr += 1
				_chunks[k] = v
	var quitar: Array = []
	for k in _chunks:
		var v: VCh = _chunks[k]
		v.d = _dist_chunk(k.x, k.y, cam)
		if v.d > r_imp + TAM:
			quitar.append(k)
			continue
		if not v.hecho or (not v.cerca and v.d <= r_cerca):
			_pend[k] = true
	for k in quitar:
		var v: VCh = _chunks[k]
		_chunks.erase(k)
		_pend.erase(k)
		_liberar(v)
	for k in _sucios:
		var v: VCh = _chunks.get(k)
		if v != null:
			v.version += 1000000
			v.hecho = false
			_pend[k] = true
	_sucios.clear()


func _liberar(v: VCh) -> void:
	v.version = -1
	if v.nodo != null:
		_cuenta(v.nodo, -1)
		v.nodo.queue_free()
		v.nodo = null


func _cuenta(nodo: Node, signo: int) -> void:
	for h in nodo.get_children():
		var mmi := h as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null:
			continue
		if mmi.has_meta("imp"):
			instancias_impostor += signo * mmi.multimesh.instance_count
		else:
			instancias_cerca += signo * mmi.multimesh.instance_count


func _process(dt: float) -> void:
	if not _activo or terreno == null or not is_inside_tree():
		return
	var t_ini := Time.get_ticks_usec()
	_process_interno(dt)
	var ms := (Time.get_ticks_usec() - t_ini) / 1000.0
	ms_process_max = maxf(ms_process_max, ms)
	_ms_acum += ms
	_n_proc += 1


func ms_process_medio() -> float:
	return _ms_acum / maxf(_n_proc, 1)


func reiniciar_medidas() -> void:
	ms_process_max = 0.0
	_ms_acum = 0.0
	_n_proc = 0


func _process_interno(dt: float) -> void:
	var cam: Vector3 = _pos_carga()
	_cam = cam
	_dt = dt
	_t_rev += dt
	if _t_rev > 0.5 or (cam - _cam_rev).length() > 12.0:
		_revisar(cam)
	var maxh := maxi(_hilos_max() * 2, 3)
	while _en_vuelo.size() < maxh and not _pend.is_empty():
		var mejor := Vector2i.ZERO
		var md := 1e30
		var hay := false
		for k in _pend:
			if _en_vuelo.has(k):
				continue
			var v: VCh = _chunks.get(k)
			if v == null:
				continue
			if v.d < md:
				md = v.d
				mejor = k
				hay = true
		if not hay:
			break
		_pend.erase(mejor)
		var vc: VCh = _chunks[mejor]
		_job_id += 1
		var job := {"id": _job_id, "clave": mejor, "version": vc.version,
			"cerca": vc.d <= R_ARBOL[calidad] + 16.0, "res": null, "cal": calidad, "zonas": _zonas, "limpio": _limpio}
		_en_vuelo[mejor] = job
		job["tarea"] = WorkerThreadPool.add_task(_trabajo.bind(job), false, "vegetacion_chunk")
	_recoger()
	if colision_activa:
		_actualizar_colision(cam)


func _exit_tree() -> void:
	_liberar_colision()
	for k in _en_vuelo:
		var job: Dictionary = _en_vuelo[k]
		if job.has("tarea"):
			WorkerThreadPool.wait_for_task_completion(job["tarea"])
	_en_vuelo.clear()


## Construye de golpe todo lo que toca alrededor de la cámara (sin hilos). Bloquea: pruebas y capturas.
func cargar_ahora() -> void:
	if not _activo:
		return
	for k in _en_vuelo:
		var j: Dictionary = _en_vuelo[k]
		if j.has("tarea"):
			WorkerThreadPool.wait_for_task_completion(j["tarea"])
	_en_vuelo.clear()
	_cam = _pos_carga()
	_revisar(_cam)
	_recoger(true)
	var claves := _pend.keys()
	_pend.clear()
	for k in claves:
		var vc: VCh = _chunks.get(k)
		if vc == null:
			continue
		var job := {"id": 0, "clave": k, "version": vc.version, "cerca": vc.d <= R_ARBOL[calidad] + 16.0, "res": null, "cal": calidad, "zonas": _zonas, "limpio": _limpio}
		_trabajo(job)
	_recoger(true)
	if colision_activa:
		_col_sucia = true
		_actualizar_colision(_cam)


## Colisión simple de árboles (cilindro de tronco) y rocas (esfera) a menos de radio_colision casillas del objetivo,
## con un único cuerpo estático del servidor de física (sin nodos). Se rehace al moverse o al llegar chunks nuevos.
func _actualizar_colision(pos: Vector3) -> void:
	if not is_inside_tree():
		return
	if not _cuerpo.is_valid():
		var espacio := get_world_3d().space
		_cuerpo = PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(_cuerpo, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_set_space(_cuerpo, espacio)
		_forma_arbol = PhysicsServer3D.cylinder_shape_create()
		PhysicsServer3D.shape_set_data(_forma_arbol, {"radius": COL_RADIO_ARBOL, "height": COL_ALTO_ARBOL})
		_forma_roca = PhysicsServer3D.sphere_shape_create()
		PhysicsServer3D.shape_set_data(_forma_roca, COL_RADIO_ROCA)
	if not _col_sucia and (pos - _col_centro).length() < 3.0:
		return
	_col_sucia = false
	_col_centro = pos
	PhysicsServer3D.body_set_state(_cuerpo, PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
	PhysicsServer3D.body_clear_shapes(_cuerpo)
	var r2 := radio_colision * radio_colision
	var n := 0
	for k in _chunks:
		var v: VCh = _chunks[k]
		if v.items.is_empty() or _dist_chunk(k.x, k.y, pos) > radio_colision:
			continue
		var it := v.items
		for i in range(0, it.size() - 5, 6):
			var dx := it[i] - pos.x
			var dz := it[i + 1] - pos.z
			if dx * dx + dz * dz > r2:
				continue
			var y: float = terreno.altura_en(it[i], it[i + 1])
			if int(it[i + 5]) == 1:
				PhysicsServer3D.body_add_shape(_cuerpo, _forma_roca, Transform3D(Basis.IDENTITY, Vector3(it[i], y + COL_RADIO_ROCA * 0.3, it[i + 1])))
			else:
				PhysicsServer3D.body_add_shape(_cuerpo, _forma_arbol, Transform3D(Basis.IDENTITY, Vector3(it[i], y + COL_ALTO_ARBOL * 0.5, it[i + 1])))
			n += 1
	_col_n = n


func _liberar_colision() -> void:
	if _cuerpo.is_valid():
		PhysicsServer3D.free_rid(_cuerpo)
		_cuerpo = RID()
	if _forma_arbol.is_valid():
		PhysicsServer3D.free_rid(_forma_arbol)
		_forma_arbol = RID()
	if _forma_roca.is_valid():
		PhysicsServer3D.free_rid(_forma_roca)
		_forma_roca = RID()


func colision_stats() -> Dictionary:
	return {"formas": _col_n, "radio": radio_colision}


func _recoger(todo: bool = false) -> void:
	var t0 := Time.get_ticks_usec()
	var aplicados := 0
	var factor := clampi(int(_dt / 0.033) + 1, 1, 6)
	while true:
		_mutex.lock()
		var job: Variant = null
		if not _listos.is_empty():
			job = _listos.pop_front()
		_mutex.unlock()
		if job == null:
			break
		if job.has("tarea"):
			WorkerThreadPool.wait_for_task_completion(job["tarea"])
		var k: Vector2i = job["clave"]
		var ej: Variant = _en_vuelo.get(k)
		if ej != null and int(ej["id"]) == int(job["id"]):
			_en_vuelo.erase(k)
		var v: VCh = _chunks.get(k)
		if v != null and v.version == job["version"] and int(job["cal"]) == calidad:
			_aplicar(v, job)
			aplicados += 1
		elif v != null:
			_pend[k] = true
		if not todo and (aplicados >= max_chunks_frame * factor or Time.get_ticks_usec() - t0 > 3000 * factor):
			break


func _aplicar(v: VCh, job: Dictionary) -> void:
	var res: Dictionary = job["res"]
	if v.nodo != null:
		_cuenta(v.nodo, -1)
		v.nodo.queue_free()
	var nodo := Node3D.new()
	nodo.name = "V_%d_%d" % [v.clave.x, v.clave.y]
	add_child(nodo)
	v.nodo = nodo
	var sombra := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if calidad >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var near: Dictionary = res["near"]
	for id in near:
		var bufs: Array = near[id]
		var partes: Array = _partes[id]
		for j in bufs.size():
			var buf: PackedFloat32Array = bufs[j]
			if buf.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = partes[j]["malla"]
			mm.instance_count = buf.size() / 12
			mm.buffer = buf
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.visibility_range_end = R_ARBOL[calidad] + 26.0
			mi.cast_shadow = sombra
			nodo.add_child(mi)
	var imp: PackedFloat32Array = res["imp"]
	if not imp.is_empty() and _mat_imp != null:
		var mmi := MultiMesh.new()
		mmi.transform_format = MultiMesh.TRANSFORM_3D
		mmi.use_custom_data = true
		var quad := QuadMesh.new()
		quad.size = Vector2(1, 1)
		quad.center_offset = Vector3(0, 0.5, 0)
		quad.material = _mat_imp
		mmi.mesh = quad
		mmi.instance_count = imp.size() / 16
		mmi.buffer = imp
		var mi2 := MultiMeshInstance3D.new()
		mi2.multimesh = mmi
		mi2.visibility_range_begin = maxf(R_ARBOL[calidad] - 40.0, 0.0)
		mi2.visibility_range_end = R_IMP[calidad] + 30.0
		mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi2.set_meta("imp", true)
		nodo.add_child(mi2)
	_cuenta(nodo, 1)
	v.hecho = true
	v.cerca = bool(job["cerca"])
	v.items = res.get("items", PackedFloat32Array())
	_col_sucia = true
	total_construidos += 1


# ----------------------------------------------------------------------------------------------
# Trabajo en hilo: items del chunk -> búferes de MultiMesh
# ----------------------------------------------------------------------------------------------

func _trabajo(job: Dictionary) -> void:
	var k: Vector2i = job["clave"]
	var items: PackedFloat32Array
	if int(bosque.get("v", 1)) == 1:
		items = _v1.get(k, PackedFloat32Array())
	else:
		items = _generar_items(k.x, k.y, int(job["cal"]))
	items = _quitar_zonas(items, job["zonas"], job["limpio"])
	job["res"] = _buffers(items, bool(job["cerca"]), k)
	_mutex.lock()
	_listos.append(job)
	_mutex.unlock()


static func _quitar_zonas(items: PackedFloat32Array, zonas: RefCounted, limpio: RefCounted) -> PackedFloat32Array:
	if zonas.vacia() and limpio.vacia():
		return items
	var r := PackedFloat32Array()
	for i in range(0, items.size() - 5, 6):
		if zonas.libre(items[i], items[i + 1]) and limpio.libre(items[i], items[i + 1]):
			r.append_array(items.slice(i, i + 6))
	return r


## Árboles y rocas de un chunk, deterministas (semilla + chunk). [x, z, giro, escala, azar, tipo(0 árbol, 1 roca)]
func _generar_items(cx: int, cz: int, cal: int) -> PackedFloat32Array:
	var datos := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(cx, cz, _semilla))
	var x0 := cx * TAM
	var z0 := cz * TAM
	var paso := _paso
	var fraccion: float = DENSIDAD_CAL[cal]
	var n := int(ceil(TAM / paso))
	var maxx := float(_ancho) - 1.5
	var maxz := float(_alto) - 1.5
	for gz in n:
		for gx in n:
			# todos los azares se sacan siempre, aceptemos o no el árbol: la densidad por calidad no cambia el reparto
			var px := x0 + (gx + rng.randf()) * paso
			var pz := z0 + (gz + rng.randf()) * paso
			var u_acepta := rng.randf()
			var u_giro := rng.randf()
			var u_esc := rng.randf()
			var u_tipo := rng.randf()
			var u_cal := rng.randf()
			if px >= x0 + TAM or pz >= z0 + TAM or px >= maxx or pz >= maxz or px < 1.5 or pz < 1.5:
				continue
			if u_cal > fraccion:
				continue
			var ya: float = terreno.altura_en(px, pz)
			if ya < ALT_MIN_ARBOL or ya > _linea:
				continue
			var pend := _pend_en(px, pz)
			if pend > PEND_MAX_ARBOL:
				continue
			# bosques en laderas suaves y orillas: menos densos al aumentar la pendiente y cerca de la playa
			var dens_base := _masc_en(px, pz) if not _mascara.is_empty() else smoothstep(_umbral - 0.04, _umbral + 0.1, _hume(px, pz))
			var p := dens_base * (1.0 - smoothstep(_linea * 0.6, _linea, ya))
			p *= (1.0 - smoothstep(0.22, PEND_MAX_ARBOL, pend)) * smoothstep(ALT_MIN_ARBOL, ALT_MIN_ARBOL + 1.6, ya)
			if u_acepta > p:
				continue
			datos.append_array(PackedFloat32Array([px, pz, u_giro * TAU, 0.75 + 0.6 * u_esc, u_tipo, 0.0]))
	# rocas: algunas por chunk, más en pendientes y altura
	var rocas := 1 + int(rng.randf() * 3.0 * fraccion)
	for _i in rocas * 6:
		if rocas <= 0:
			break
		var rx := x0 + rng.randf() * TAM
		var rz := z0 + rng.randf() * TAM
		var u1 := rng.randf()
		var u2 := rng.randf()
		var u3 := rng.randf()
		if rx < 2.0 or rz < 2.0 or rx > _ancho - 2.0 or rz > _alto - 2.0:
			continue
		var ya2: float = terreno.altura_en(rx, rz)
		if ya2 < 1.0:
			continue
		if _pend_en(rx, rz) > 0.4 or ya2 > _linea * 0.9 or u1 < 0.06:
			datos.append_array(PackedFloat32Array([rx, rz, u2 * TAU, 0.7 + 0.6 * u3, u1 / 0.06 if u1 < 0.06 else u1, 1.0]))
			rocas -= 1
	return datos


func _buffers(items: PackedFloat32Array, cerca: bool, _k: Vector2i) -> Dictionary:
	var por_id: Dictionary = {}
	var imp := PackedFloat32Array()
	for i in range(0, items.size() - 5, 6):
		var tipo := int(items[i + 5])
		var x := items[i]
		var z := items[i + 1]
		var y: float = terreno.altura_en(x, z) - 0.06
		var id := _id_de(tipo, items[i + 4], y)
		if id == "":
			continue
		var esc: float = items[i + 3] * float(_fac.get(id, 1.0))
		if cerca:
			if not por_id.has(id):
				por_id[id] = []
			var base := Basis(Vector3.UP, items[i + 2]).scaled(Vector3.ONE * esc * ESC_M)
			(por_id[id] as Array).append(Transform3D(base, Vector3(x, y, z)))
		if tipo == 0 and _imp.has(id):
			var d: Dictionary = _imp[id]
			var yy: float = y + float(d["y0"]) * ESC_M * esc
			imp.append_array(PackedFloat32Array([esc, 0, 0, x, 0, esc, 0, yy, 0, 0, esc, z,
				float(d["col"]), float(d["fila"]), float(d["lado"]), 0.0]))
	var near: Dictionary = {}
	for id in por_id:
		var xfs: Array = por_id[id]
		var partes: Array = _partes[id]
		var bufs: Array = []
		for parte in partes:
			var pxf: Transform3D = parte["xf"]
			var buf := PackedFloat32Array()
			buf.resize(xfs.size() * 12)
			var o := 0
			for t in xfs:
				var m: Transform3D = (t as Transform3D) * pxf
				var b := m.basis
				buf[o] = b.x.x
				buf[o + 1] = b.y.x
				buf[o + 2] = b.z.x
				buf[o + 3] = m.origin.x
				buf[o + 4] = b.x.y
				buf[o + 5] = b.y.y
				buf[o + 6] = b.z.y
				buf[o + 7] = m.origin.y
				buf[o + 8] = b.x.z
				buf[o + 9] = b.y.z
				buf[o + 10] = b.z.z
				buf[o + 11] = m.origin.z
				o += 12
			bufs.append(buf)
		near[id] = bufs
	return {"near": near, "imp": imp, "items": items}
