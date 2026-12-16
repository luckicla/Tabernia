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
## De modelos: muebles, taberna, contenedores, luces, cocina, decoracion, armas, herramientas, naturaleza, arquitectura, exterior
## (la categoría "sistema" guarda peana y bandeja_dados y no sale en el constructor).
##   Recursos.dado("d20", "resina") -> PackedScene del dado GLB (null si no hay paquete); Recursos.tiene_dado(tipo, material)
##   Recursos.luz_modelo(id) -> Dictionary {offset, llamas, color, energia, radio, tam} si el modelo tiene llama, o {}
## Paquete de ChatGPT (15 dic): objetos en las categorías dormitorio, taberna, cocina, luces, estudio_magia, templo, mazmorra, tesoro, armas,
## exterior, naturaleza y arquitectura (ids como "cama_sencilla_v1" y "cama_sencilla_v2"), criaturas animadas, materiales nuevos
## (suelo, muro, tejado, camino, terreno y especial), cielos panorámicos y fondos cenitales.
##   Recursos.criaturas() -> Array[Dictionary] {id, nombre, tamano_dnd, medidas_m, animaciones, variantes {"1": "trasgo_v1", ...}, voladora, miniatura}
##   Recursos.criatura(id) -> Dictionary ({} si no existe); Recursos.modelo_criatura(id, variante) -> id del modelo ("trasgo_v1")
##   Recursos.criatura_de_bestiario("goblin-warrior") -> {modelo: "trasgo", variante: 1, exacto: true} ({} si no tiene modelo 3D; datos/criaturas_modelos.json)
##   Recursos.fondos() -> Array[Dictionary] {id, nombre, miniatura, ruta}; Recursos.fondo(id) -> Texture2D (1024 en calidad baja)
##   Recursos.cielo(id) sirve también para los nuevos (atardecer_naranja, noche_estrellada_con_luna, tormenta...) y Recursos.cielos() los lista.
## Calidad: Recursos.calidad_alta (true: texturas de 1024, el dragón anciano a 2048; false: de 512, también en los modelos del paquete de ChatGPT). Se puede forzar con --recursos-calidad=baja.

signal cargado(hay_paquete: bool)

var calidad_alta := true
var paquete_montado := false
var ruta_paquete := ""

var _catalogo := {}
var _modelos := {}      # id -> entrada
var _materiales := {}
var _cielos := {}
var _fondos := {}
var _criaturas := {}
var _relacion_bestiario := {}
var _arreglados := {}   # id -> true: modelos Kenney ya corregidos
var _dados := {}        # "d20_resina" -> ruta
var _entornos := {}     # id -> Environment
var _disponible := -1   # -1 sin comprobar, 0 no, 1 sí


func _ready() -> void:
	_leer_argumentos()
	_montar_paquete()
	_leer_catalogo()
	cargado.emit(disponible())
	if not disponible() and DisplayServer.get_name() != "headless":
		_avisar_sin_paquete.call_deferred()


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
	_fondos.clear()
	_criaturas.clear()
	_dados.clear()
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
	for e in d.get("dados", []):
		_dados[e["id"]] = e["ruta"]
	for e in d.get("fondos", []):
		_fondos[e["id"]] = e
	for e in d.get("criaturas", []):
		_criaturas[e["id"]] = e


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
	return _modelos.has(id) and ResourceLoader.exists(_ruta_modelo(id))


## Ruta del GLB según la calidad (los del paquete de ChatGPT traen una copia con texturas de 512 en "ruta_bajo").
func _ruta_modelo(id: String) -> String:
	var e: Dictionary = _modelos[id]
	if not calidad_alta and e.has("ruta_bajo") and ResourceLoader.exists(e["ruta_bajo"]):
		return e["ruta_bajo"]
	return e["ruta"]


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
	var m := load(r) as Material
	# La lava del paquete viene con emisión blanca, que se SUMA a su textura de brillo y la deja toda blanca: el color base
	# tiene que ser negro para que brille solo lo que dice la textura.
	var b := m as BaseMaterial3D
	if b != null and b.emission_enabled and b.emission_texture != null and b.emission_operator == BaseMaterial3D.EMISSION_OP_ADD and b.emission == Color.WHITE:
		b.emission = Color.BLACK
	return m


## Datos de un material ({id, nombre, categoria, triplanar, tam_m, escala_uv, ...}) o {}.
func datos_material(id: String) -> Dictionary:
	return _materiales.get(id, {})


## Pavimentos de aspecto moderno: no salen en las listas de caminos y, en los mapas que ya los usan, los caminos se dibujan con
## su equivalente medieval. Como suelo de casilla siguen existiendo para no cambiar mapas hechos.
const CAMINOS_MODERNOS := {"paving_stones_005": "cobblestone_01", "paving_stones_047": "cobblestone_01", "paving_stones_067": "mossy_cobblestone",
	"adoquines_v1": "empedrado_irregular_v1", "adoquines_v2": "empedrado_irregular_v2", "camino_adoquin": "cobblestone_01"}


func camino_medieval(id: String) -> String:
	return str(CAMINOS_MODERNOS.get(id, id))


func materiales(categoria := "") -> Array[Dictionary]:
	var l := _lista(_materiales, categoria)
	return l.filter(func(e: Dictionary) -> bool: return not CAMINOS_MODERNOS.has(e["id"])) if categoria == "camino" else l


func modelo(id: String) -> PackedScene:
	if not _modelos.has(id):
		return null
	var r := _ruta_modelo(id)
	if not ResourceLoader.exists(r):
		return null
	var ps := load(r) as PackedScene
	if ps != null and not _arreglados.has(id):
		_arreglados[id] = true
		if str(_modelos[id].get("autor", "")) == "Kenney":
			_arreglar_kenney(ps)
	return ps


## Los GLB de Kenney llevan KHR_materials_unlit y colores que en Godot salen cian y planos (hojas 0.16,0.79,0.67).
## Se cambian por materiales normales con colores de bosque en las mallas (compartidas por todas las instancias).
const COLORES_KENNEY := [["leaf", Color(0.24, 0.46, 0.16)], ["wood", Color(0.36, 0.25, 0.16)], ["bark", Color(0.36, 0.25, 0.16)]]


func _arreglar_kenney(ps: PackedScene) -> void:
	var inst := ps.instantiate()
	_arreglar_mallas(inst)
	inst.free()


func _arreglar_mallas(n: Node) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var malla: Mesh = (n as MeshInstance3D).mesh
		for i in malla.get_surface_count():
			var m := malla.surface_get_material(i) as BaseMaterial3D
			if m == null:
				continue
			var nombre := m.resource_name.to_lower()
			var color := m.albedo_color
			for par in COLORES_KENNEY:
				if nombre.contains(par[0]):
					color = par[1]
					if nombre.contains("dark"):
						color = color.darkened(0.3)
			var nuevo := StandardMaterial3D.new()
			nuevo.resource_name = m.resource_name
			nuevo.albedo_color = color
			nuevo.roughness = 0.95
			nuevo.metallic = 0.0
			nuevo.metallic_specular = 0.2
			malla.surface_set_material(i, nuevo)
	for h in n.get_children():
		_arreglar_mallas(h)


## Instancia el modelo (o null). Cómodo para el constructor.
func instanciar(id: String) -> Node3D:
	var ps := modelo(id)
	if ps == null:
		return null
	return ps.instantiate() as Node3D


## Dado GLB de un tipo (moneda, d3, d4, d6, d6puntos, d8, d10, d100, d12, d20, d100esfera) y material (hueso, resina, laton, madera).
func dado(tipo: String, material: String) -> PackedScene:
	var r: String = _dados.get(tipo + "_" + material, "")
	if r == "" or not ResourceLoader.exists(r):
		return null
	return load(r) as PackedScene


func tiene_dado(tipo: String, material: String) -> bool:
	var r: String = _dados.get(tipo + "_" + material, "")
	return r != "" and ResourceLoader.exists(r)


## Datos de la llama de un modelo con luz (antorcha, candelabro, brasero, hoguera, chimenea) o {}.
func luz_modelo(id: String) -> Dictionary:
	return _modelos.get(id, {}).get("luz", {})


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


## Fondos cenitales de escena (catálogo del paquete de ChatGPT).
func fondos() -> Array[Dictionary]:
	return _lista(_fondos, "")


## Textura de un fondo (2048; 1024 en calidad baja). null si no hay.
func fondo(id: String) -> Texture2D:
	if not _fondos.has(id):
		return null
	var e: Dictionary = _fondos[id]
	if not calidad_alta and e.has("ruta_bajo") and ResourceLoader.exists(e["ruta_bajo"]):
		return _cargar_textura(e["ruta_bajo"])
	return _cargar_textura(e.get("ruta", ""))


## Criaturas 3D animadas (una entrada por criatura, con sus variantes y animaciones).
func criaturas() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not disponible():
		return out
	for id in _criaturas:
		var c: Dictionary = (_criaturas[id] as Dictionary).duplicate()
		var v1: String = c.get("variantes", {}).get("1", "")
		if v1 == "" or not tiene_modelo(v1):
			continue
		c["miniatura"] = miniatura(v1)
		out.append(c)
	return out


func criatura(id: String) -> Dictionary:
	return _criaturas.get(id, {})


## Modelo 3D de una criatura del bestiario SRD (ids de bestiario.json) según datos/criaturas_modelos.json, o {} si no tiene.
## Solo devuelve algo si el paquete trae ese modelo. Uso: var m := Recursos.criatura_de_bestiario(id); criatura3d.poner(m.modelo, m.variante)
func criatura_de_bestiario(id_bestiario: String) -> Dictionary:
	if _relacion_bestiario.is_empty():
		var f := FileAccess.open("res://datos/criaturas_modelos.json", FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if typeof(d) == TYPE_DICTIONARY:
				_relacion_bestiario = d.get("criaturas", {})
		if _relacion_bestiario.is_empty():
			_relacion_bestiario = {"_": {}}
	var r: Dictionary = _relacion_bestiario.get(id_bestiario, {})
	if r.is_empty() or not _criaturas.has(str(r.get("modelo", ""))):
		return {}
	return r


## id del modelo de una variante ("trasgo", 2 -> "trasgo_v2"). Si la variante no existe, la 1.
func modelo_criatura(id: String, variante := 1) -> String:
	var v: Dictionary = _criaturas.get(id, {}).get("variantes", {})
	if v.has(str(variante)):
		return v[str(variante)]
	return v.get("1", "")


## Miniatura de 128 px de un modelo, material o cielo (null si no hay).
func miniatura(id: String) -> Texture2D:
	var e: Dictionary = _modelos.get(id, _materiales.get(id, _cielos.get(id, _fondos.get(id, {}))))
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


## Si el juego se abre sin el paquete 3D, se avisa en lugar de enseñar cajas sin explicación.
func _avisar_sin_paquete() -> void:
	var capa := CanvasLayer.new()
	capa.layer = 100
	get_tree().root.add_child(capa)
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("1a110a")
	sb.border_color = Color("c9a56a")
	sb.set_border_width_all(2)
	sb.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = "No se han cargado los recursos 3D (muebles, criaturas, texturas).\nSe ven objetos simples. Cierra el juego y ábrelo desde el launcher para que termine de descargarlos."
	l.add_theme_color_override("font_color", Color("eadcbc"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	capa.add_child(p)
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	p.position.y = 60
	await get_tree().create_timer(15.0).timeout
	if is_instance_valid(capa):
		capa.queue_free()
