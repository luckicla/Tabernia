extends Node
## Autoload Recursos: modelos 3D, materiales PBR y cielos reales (CC0) que viven en un paquete aparte (recursos.pck).
## El paquete lo descarga el launcher; el juego lo monta al arrancar. Si no hay paquete, todo devuelve null o vacío.
## Datos en res://recursos/catalogo.json (lo genera herramientas/recursos/preparar.py).
##
## Uso:
##   Recursos.material("bricks_001")            -> Material (StandardMaterial3D PBR)
##   Recursos.materiales("muro")                -> Array de {id, nombre, categoria, miniatura, ruta}
##   Recursos.modelo("gothic_bed_01")           -> PackedScene
##   Recursos.modelos("muebles")                -> Array de {id, nombre, categoria, miniatura, ruta}
##   Recursos.categorias_modelos(), categorias_materiales()
##   Recursos.miniatura(id)                     -> Texture2D (modelo, material o cielo)
##   Recursos.cielo("atardecer")                -> Environment con el cielo panorámico
## Categorías de materiales: suelo, muro, tejado, camino, terreno.
## De modelos: muebles, contenedores, luces, cocina, decoracion, armas, herramientas, naturaleza, arquitectura.
## Calidad: Recursos.calidad_alta (true: texturas de 1024; false: de 512). Se puede forzar con --recursos-calidad=baja.

signal cargado(hay_paquete: bool)

var calidad_alta := true
var paquete_montado := false
var ruta_paquete := ""

var _catalogo := {}
var _modelos := {}      # id -> entrada
var _materiales := {}
var _cielos := {}
var _entornos := {}     # id -> Environment
var _disponible := -1   # -1 sin comprobar, 0 no, 1 sí


func _ready() -> void:
	_leer_argumentos()
	_montar_paquete()
	_leer_catalogo()
	cargado.emit(disponible())


func _leer_argumentos() -> void:
	var args := OS.get_cmdline_user_args()
	args.append_array(OS.get_cmdline_args())
	for a in args:
		if a.begins_with("--recursos="):
			ruta_paquete = a.trim_prefix("--recursos=").strip_edges().trim_prefix("\"").trim_suffix("\"")
		elif a == "--recursos-calidad=baja":
			calidad_alta = false
		elif a == "--recursos-calidad=alta":
			calidad_alta = true


func _montar_paquete() -> void:
	var candidatas: Array[String] = []
	if ruta_paquete != "":
		candidatas.append(ruta_paquete)
	else:
		# Sitios habituales de la carpeta de datos del launcher (Electron: %APPDATA%\Tabernia, ~/.config/Tabernia)
		for base in [OS.get_config_dir(), OS.get_data_dir()]:
			for nombre in ["Tabernia", "tabernia-launcher"]:
				candidatas.append(String(base).path_join(nombre).path_join("recursos.pck"))
	for c in candidatas:
		if FileAccess.file_exists(c):
			# replace_files=false: el paquete nunca pisa archivos del propio juego
			if ProjectSettings.load_resource_pack(c, false):
				paquete_montado = true
				ruta_paquete = c
				break


func _leer_catalogo() -> void:
	_catalogo = {}
	_modelos.clear()
	_materiales.clear()
	_cielos.clear()
	_disponible = -1
	var f := FileAccess.open("res://recursos/catalogo.json", FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return
	_catalogo = d
	for e in d.get("modelos", []):
		_modelos[e["id"]] = e
	for e in d.get("materiales", []):
		_materiales[e["id"]] = e
	for e in d.get("cielos", []):
		_cielos[e["id"]] = e


## true si hay catálogo y los archivos que describe existen (paquete montado o carpeta recursos/ en el proyecto).
func disponible() -> bool:
	if _disponible == -1:
		_disponible = 0
		for tabla in [_materiales, _modelos]:
			for id in tabla:
				if ResourceLoader.exists(tabla[id]["ruta"]):
					_disponible = 1
				break
			if _disponible == 1:
				break
	return _disponible == 1


func version() -> String:
	return str(_catalogo.get("version", ""))


func tiene_material(id: String) -> bool:
	return _materiales.has(id) and ResourceLoader.exists(_ruta_material(id))


func tiene_modelo(id: String) -> bool:
	return _modelos.has(id) and ResourceLoader.exists(_modelos[id]["ruta"])


func _ruta_material(id: String) -> String:
	var e: Dictionary = _materiales[id]
	if not calidad_alta and e.has("ruta_bajo") and ResourceLoader.exists(e["ruta_bajo"]):
		return e["ruta_bajo"]
	return e["ruta"]


## Material PBR (StandardMaterial3D). Los de suelo, camino y terreno van en triplanar de mundo.
func material(id: String) -> Material:
	if not _materiales.has(id):
		return null
	var r := _ruta_material(id)
	if not ResourceLoader.exists(r):
		return null
	return load(r) as Material


## Datos de un material ({id, nombre, categoria, triplanar, tam_m, escala_uv, ...}) o {}.
func datos_material(id: String) -> Dictionary:
	return _materiales.get(id, {})


func materiales(categoria := "") -> Array[Dictionary]:
	return _lista(_materiales, categoria)


func modelo(id: String) -> PackedScene:
	if not _modelos.has(id):
		return null
	var r: String = _modelos[id]["ruta"]
	if not ResourceLoader.exists(r):
		return null
	return load(r) as PackedScene


## Instancia el modelo (o null). Cómodo para el constructor.
func instanciar(id: String) -> Node3D:
	var ps := modelo(id)
	if ps == null:
		return null
	return ps.instantiate() as Node3D


func datos_modelo(id: String) -> Dictionary:
	return _modelos.get(id, {})


func modelos(categoria := "") -> Array[Dictionary]:
	return _lista(_modelos, categoria)


func categorias_modelos() -> Array[String]:
	return _categorias("categorias_modelos", _modelos)


func categorias_materiales() -> Array[String]:
	return _categorias("categorias_materiales", _materiales)


func cielos() -> Array[Dictionary]:
	return _lista(_cielos, "")


## Miniatura de 128 px de un modelo, material o cielo (null si no hay).
func miniatura(id: String) -> Texture2D:
	var e: Dictionary = _modelos.get(id, _materiales.get(id, _cielos.get(id, {})))
	if e.is_empty():
		return null
	return _cargar_textura(e.get("miniatura", ""))


## Environment con el cielo panorámico indicado (dia_claro, nublado, atardecer, noche). null si no hay.
func cielo(id: String) -> Environment:
	if _entornos.has(id):
		return _entornos[id]
	if not _cielos.has(id):
		return null
	var tex := _cargar_textura(_cielos[id]["ruta"])
	if tex == null:
		return null
	var mat := PanoramaSkyMaterial.new()
	mat.panorama = tex
	var sky := Sky.new()
	sky.sky_material = mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_entornos[id] = env
	return env


func _cargar_textura(ruta: String) -> Texture2D:
	if ruta == "" or not ResourceLoader.exists(ruta):
		return null
	return load(ruta) as Texture2D


func _lista(tabla: Dictionary, categoria: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not disponible():
		return out
	for id in tabla:
		var e: Dictionary = tabla[id]
		if categoria != "" and e.get("categoria", "") != categoria:
			continue
		var ruta: String = e.get("ruta", "")
		if ruta == "" or not ResourceLoader.exists(ruta):
			continue
		out.append({
			"id": e["id"], "nombre": e.get("nombre", e["id"]), "categoria": e.get("categoria", ""),
			"miniatura": _cargar_textura(e.get("miniatura", "")), "ruta": ruta,
			"autor": e.get("autor", ""), "estilo": e.get("estilo", ""),
		})
	return out


func _categorias(clave: String, tabla: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if not disponible():
		return out
	for c in _catalogo.get(clave, []):
		for id in tabla:
			if tabla[id].get("categoria", "") == c and ResourceLoader.exists(tabla[id]["ruta"]):
				out.append(c)
				break
	return out
