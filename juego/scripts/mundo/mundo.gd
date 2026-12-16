extends Node3D
## Mundo 3D del constructor: suelos por casilla, muros con huecos, objetos, imágenes, luces y ambiente.
## Datos: ver "API del constructor" de PLAN.md (datos["mundo"]). 1 casilla = 1 unidad = 1,5 m.
## Alto, grosor y ancho de huecos de los muros van en METROS; posiciones, tamaños de imagen y radios de luz en unidades (casillas).
## No dibuja arte: usa Recursos (si existe) y, si no, materiales lisos y cajas como respaldo.

signal objeto_pulsado(uid: String)
signal hueco_alternado(indice: int, abierta: bool)   ## el master abrió o cerró una puerta con un clic (para guardar/enviar al resto)

const Nube := preload("res://scripts/nube.gd")
const M2U := 1.0 / 1.5
const U2M := 1.5
const CAPA_PICK := 2
const CAPA_COLISION := 4          ## muros y objetos: lo que bloquea a las fichas que andan (mesa.gd, camara.gd)
const AmbienteMundo := preload("res://scripts/mundo/ambiente.gd")
const ALTO_PUERTA := 2.1
const ALTO_ARCO := 2.5
const VENTANA_BAJA := 0.9
const VENTANA_ALTA := 2.1
const ARCO_SEGMENTOS := 10
## Tipos de hueco del muro. Medidas por defecto en METROS (ancho, alto, zocalo = altura del borde inferior del hueco).
## forma: "rect" o "arco" (borde superior curvo; "curva" = fraccion del alto donde empieza la curva).
## modelos: ids del paquete de recursos (el primero que exista). Sin modelo se dibuja un marco geometrico a medida del hueco.
## abertura: [fraccion del ancho, fraccion del alto] de la parte DESPEJADA del modelo (arcos de piedra: el marco sobresale
## alrededor del hueco); sin "abertura" el modelo entero llena el hueco (AABB = hueco).
## paso: "puerta" (bloquea cerrada, se abre con clic), "libre" (arco: siempre se cruza), "nunca" (ventana).
const TIPOS_HUECO := {
	"puerta": {"nombre": "Puerta sencilla", "ancho": 1.0, "alto": 2.1, "zocalo": 0.0, "forma": "rect", "modelos": ["puerta_madera"], "paso": "puerta", "geo": "puerta"},
	"puerta_doble": {"nombre": "Puerta doble", "ancho": 2.0, "alto": 2.5, "zocalo": 0.0, "forma": "arco", "curva": 0.8, "modelos": ["large_castle_door"], "paso": "puerta", "geo": "puerta"},
	"porton": {"nombre": "Portón grande", "ancho": 3.0, "alto": 2.9, "zocalo": 0.0, "forma": "rect", "modelos": ["puerta_de_castillo_v1"], "paso": "puerta", "geo": "puerta"},
	"reja": {"nombre": "Puerta de reja", "ancho": 1.0, "alto": 2.2, "zocalo": 0.0, "forma": "rect", "modelos": ["puerta_mazmorra"], "paso": "puerta", "geo": "reja"},
	"rastrillo": {"nombre": "Rastrillo", "ancho": 2.0, "alto": 2.5, "zocalo": 0.0, "forma": "rect", "modelos": [], "paso": "puerta", "geo": "reja"},
	"verja": {"nombre": "Verja doble de hierro", "ancho": 2.8, "alto": 2.6, "zocalo": 0.0, "forma": "arco", "curva": 0.85, "modelos": ["large_iron_gate"], "paso": "puerta", "geo": "reja"},
	"secreta": {"nombre": "Puerta secreta", "ancho": 1.0, "alto": 2.1, "zocalo": 0.0, "forma": "rect", "modelos": [], "paso": "puerta", "secreta": true},
	"arco": {"nombre": "Arco", "ancho": 2.0, "alto": 2.5, "zocalo": 0.0, "forma": "arco", "curva": 0.6, "modelos": ["arco_arquitectura_modular_v1"], "abertura": [0.6587, 0.83], "paso": "libre"},
	"ventana": {"nombre": "Ventana", "ancho": 0.9, "alto": 1.3, "zocalo": 0.9, "forma": "arco", "curva": 0.65, "modelos": ["ventana_piedra"], "paso": "nunca", "geo": "ventana"},
	"ventana_grande": {"nombre": "Ventana grande", "ancho": 1.6, "alto": 1.8, "zocalo": 0.6, "forma": "arco", "curva": 0.65, "modelos": ["ventana_piedra"], "paso": "nunca", "geo": "ventana"},
}
const ANGULO_PUERTA := 1.75           ## radianes que gira la hoja al abrirse (100 grados)
const RUTA_TERRENO := "res://scripts/mundo/terreno.gd"
const RUTA_CAMINOS := "res://scripts/mundo/caminos.gd"
const GeneradorMundo := preload("res://scripts/mundo/generador.gd")
const ExtrasMundo := preload("res://scripts/ui/creador/extras.gd")
const OBJETOS_HORNEAR_MIN := 12     ## con menos objetos no merece la pena agrupar

const CATEGORIAS_MATERIALES := ["suelo", "muro", "camino", "terreno"]
const MATERIALES_RESPALDO := {
	"suelo": [["suelo_madera", "Tablas de madera"], ["suelo_piedra", "Losas de piedra"], ["suelo_tierra", "Tierra apisonada"], ["suelo_hierba", "Hierba"], ["suelo_arena", "Arena"], ["suelo_adoquin", "Adoquines"]],
	"muro": [["muro_piedra", "Piedra"], ["muro_ladrillo", "Ladrillo"], ["muro_madera", "Madera"], ["muro_yeso", "Yeso"]],
	"camino": [["camino_tierra", "Camino de tierra"], ["camino_grava", "Grava"], ["camino_adoquin", "Adoquines"]],
	"terreno": [["terreno_hierba", "Hierba"], ["terreno_roca", "Roca"], ["terreno_nieve", "Nieve"]],
}
const MODELOS_RESPALDO := {
	"muebles": [["mesa", "Mesa", [1.6, 0.8, 0.9]], ["silla", "Silla", [0.45, 0.9, 0.45]], ["banco", "Banco", [1.5, 0.5, 0.4]], ["cama", "Cama", [1.0, 0.6, 2.0]], ["estanteria", "Estantería", [1.2, 1.9, 0.4]], ["taburete", "Taburete", [0.4, 0.5, 0.4]]],
	"contenedores": [["barril", "Barril", [0.6, 0.9, 0.6]], ["cofre", "Cofre", [0.9, 0.6, 0.55]], ["caja", "Caja", [0.7, 0.7, 0.7]], ["saco", "Saco", [0.5, 0.6, 0.4]]],
	"luces": [["antorcha", "Antorcha", [0.15, 0.7, 0.15]], ["vela", "Vela", [0.1, 0.25, 0.1]], ["candelabro", "Candelabro", [0.4, 1.6, 0.4]]],
	"cocina": [["jarra", "Jarra", [0.18, 0.25, 0.18]], ["olla", "Olla", [0.5, 0.4, 0.5]], ["pan", "Pan", [0.3, 0.12, 0.2]]],
	"decoracion": [["columna", "Columna", [0.5, 2.6, 0.5]], ["estatua", "Estatua", [0.6, 1.8, 0.6]], ["cuadro", "Cuadro", [0.9, 0.7, 0.08]], ["chimenea", "Chimenea", [1.8, 1.6, 0.7]]],
	"armas": [["espada", "Espada", [0.1, 1.0, 0.04]], ["escudo", "Escudo", [0.6, 0.7, 0.08]]],
	"herramientas": [["pala", "Pala", [0.2, 1.3, 0.05]], ["martillo", "Martillo", [0.3, 0.6, 0.1]]],
	"naturaleza": [["arbol", "Árbol", [1.6, 4.0, 1.6]], ["roca", "Roca", [1.2, 0.9, 1.0]], ["arbusto", "Arbusto", [1.0, 0.8, 1.0]]],
	"arquitectura": [["puerta", "Puerta", [1.0, 2.1, 0.1]], ["ventana", "Ventana", [1.0, 1.0, 0.1]], ["escalera", "Escalera", [1.0, 1.6, 2.4]], ["arco", "Arco", [1.4, 2.5, 0.3]]],
}

var datos: Dictionary = {}
var ancho: int = 24
var alto: int = 16
var editando: bool = false:
	set(v):
		if v == editando:
			return
		editando = v
		if not datos.is_empty():
			construir(datos)
var calidad_alta: bool = false
var gestiona_ambiente: bool = true
var sol: DirectionalLight3D = DirectionalLight3D.new()
var entorno: Environment = Environment.new()

var _n_suelos: MeshInstance3D = MeshInstance3D.new()
var extras_editor: Node = null      ## los extras del editor, mientras está abierto
var _huella: Dictionary = {}        # modelo -> radio de su planta (casillas)
var _zonas_pend := false
var _zonas_caminos := false
var _n_muros: Node3D = Node3D.new()
var _n_huecos: Node3D = Node3D.new()
var _n_objetos: Node3D = Node3D.new()
var _n_imagenes: Node3D = Node3D.new()
var _n_luces: Node3D = Node3D.new()
var _n_extra: Node3D = Node3D.new()
var _we: WorldEnvironment = WorldEnvironment.new()
var _amb: Node3D = AmbienteMundo.new()
var _nodos: Dictionary = {"objetos": {}, "imagenes": {}, "luces": {}}
var _mats: Dictionary = {}
var _texturas: Dictionary = {}
var _pendientes: Dictionary = {}
var _parpadeos: Array = []
var _mat_llama: StandardMaterial3D
var _reloj: float = 0.0
var _acum: float = 0.0
var _extras: Node3D = null          ## lagos, zonas de niebla, dispersión, colisiones correctas y luces foco/ambiental (solo fuera del editor)
var _horneado: Node3D = null        ## objetos estáticos agrupados en MultiMesh por chunk (solo fuera del editor)
var _cielo_cache: Dictionary = {}
var _terreno: Node3D = null
var _caminos: Node3D = null
var _bosque: Node3D = null
var _id_hueco: Dictionary = {}
var _puertas: Dictionary = {}       ## indice de hueco -> {"col": StaticBody3D, "hoja": Node3D, "sp": Dictionary, "alto_h": float}
var _n_uid: int = 0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--calidad="):
			calidad_alta = a.substr(10) == "alta"
	add_child(_n_suelos)
	for n: Node3D in [_n_muros, _n_huecos, _n_objetos, _n_imagenes, _n_luces, _n_extra]:
		add_child(n)
	_n_suelos.name = "Suelos"
	sol.name = "Sol"
	add_child(sol)
	_we.environment = entorno
	add_child(_we)
	_amb.name = "Ambiente"
	_amb.call("configurar", sol, entorno)
	add_child(_amb)
	set_process(false)


# ------------------------------------------------------------------ API
func construir(m: Dictionary, p_ancho: int = -1, p_alto: int = -1) -> void:
	datos = m
	if p_ancho > 0:
		ancho = p_ancho
	if p_alto > 0:
		alto = p_alto
	# El terreno va antes que los objetos: sus colisiones dependen de la altura del suelo. "terreno" ya construye el bosque.
	for t in ["terreno", "suelos", "muros", "caminos", "objetos", "imagenes", "luces", "ambiente"]:
		actualizar_parte(t)
	_construir_extras()


## tipo: suelos, muros (y huecos), objetos, imagenes, luces, terreno, caminos, ambiente.
## indice >= 0 reconstruye solo ese elemento de objetos/imagenes/luces (mismo orden que en datos).
func actualizar_parte(tipo: String, indice: int = -1) -> void:
	match tipo:
		"suelos": _construir_suelos()
		"muros", "huecos": _construir_muros()
		"objetos", "imagenes", "luces":
			_parte_lista(tipo, indice)
			if tipo == "luces" and _extras != null:
				_extras.call("reconstruir_luces")   # focos y luces ambientales cuelgan de estos nodos
		"terreno":
			_parte_terreno()
			_parte_bosque()
			# El suelo pintado se apoya en el terreno: si cambia el relieve, se recoloca.
			if not datos.get("suelos", {}).is_empty():
				_construir_suelos()
		"caminos": _parte_caminos()
		"bosque": _parte_bosque()
		"ambiente": _aplicar_ambiente()
	if tipo in ["suelos", "muros", "objetos", "caminos"]:
		_avisar_zonas(tipo == "caminos")


## Fuera del editor (que tiene los suyos): lagos, niebla, dispersión, luces foco y ambientales y el horneado de objetos repetidos.
func _construir_extras() -> void:
	if _extras != null:
		remove_child(_extras)
		_extras.queue_free()
		_extras = null
	if _horneado != null:
		remove_child(_horneado)
		_horneado.queue_free()
		_horneado = null
	if editando or datos.is_empty():
		return
	_extras = ExtrasMundo.new()
	add_child(_extras)
	_extras.construir(self, datos, false)
	var objs: Array = datos.get("objetos", [])
	if objs.size() >= OBJETOS_HORNEAR_MIN:
		_horneado = Horneado.new()
		add_child(_horneado)
		(_horneado as Horneado).construir(self, datos)


## Un objeto se elige o se mueve (gizmo del master): sale de su grupo horneado y vuelve a ser un nodo propio. true si estaba agrupado.
func sacar_del_horneado(uid: String) -> bool:
	return _horneado != null and (_horneado as Horneado).sacar(uid)


func altura_en(x: float, z: float) -> float:
	var h := 0.0
	if _terreno != null and _terreno.has_method("altura_en"):
		h = float(_terreno.call("altura_en", x, z))
	return h


## ¿Hay agua en ese punto? El terreno por debajo del nivel del agua (mar, lagos del terreno); los ríos cuentan si el punto cae en su cauce.
func es_agua(x: float, z: float) -> bool:
	if _terreno == null or not is_instance_valid(_terreno) or not _terreno.has_method("altura_en"):
		return false
	var nivel: float = float(_terreno.get("nivel_agua"))
	var h: float = float(_terreno.call("altura_en", x, z))
	if h < nivel - 0.02:
		return true
	var rios: Variant = _terreno.get("rios")
	if rios is Array:
		for rio: Variant in rios:
			var ps: Array = (rio as Dictionary).get("puntos", [])
			var ws: Array = (rio as Dictionary).get("anchos", [])
			for i in ps.size() - 1:
				var a: Array = ps[i]
				var b: Array = ps[i + 1]
				var w: float = (float(ws[i]) if i < ws.size() else 2.0) * 0.4
				if _dist_seg2(x, z, float(a[0]), float(a[1]), float(b[0]), float(b[1])) < w:
					return true
	return false


static func _dist_seg2(px: float, pz: float, ax: float, az: float, bx: float, bz: float) -> float:
	var vx := bx - ax
	var vz := bz - az
	var l2 := vx * vx + vz * vz
	var t := 0.0
	if l2 > 0.0001:
		t = clampf(((px - ax) * vx + (pz - az) * vz) / l2, 0.0, 1.0)
	return sqrt(pow(px - (ax + vx * t), 2.0) + pow(pz - (az + vz * t), 2.0))


func pulsar(uid: String) -> void:
	objeto_pulsado.emit(uid)


## Lanza un rayo contra lo pulsable. Devuelve {} o {tipo, uid, indice, pos, normal}.
func golpear(origen: Vector3, dir: Vector3, largo: float = 400.0) -> Dictionary:
	if not is_inside_tree():
		return {}
	var q := PhysicsRayQueryParameters3D.create(origen, origen + dir * largo, CAPA_PICK)
	var r: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty():
		return {}
	var c: Object = r["collider"]
	var tipo: String = str(c.get_meta("tipo", ""))
	return {"tipo": tipo, "uid": str(c.get_meta("uid", "")), "indice": int(c.get_meta("indice", -1)), "pos": r["position"], "normal": r["normal"]}


func fijar_hora(h: float) -> void:
	if not datos.has("ambiente"):
		datos["ambiente"] = {}
	datos["ambiente"]["hora"] = h
	_aplicar_ambiente()


func nuevo_uid(prefijo: String) -> String:
	_n_uid += 1
	return "%s%d%d" % [prefijo, Time.get_ticks_usec() % 10000000, _n_uid]


# ------------------------------------------------------------------ catálogo con respaldo
func _rec() -> Node:
	var st := Engine.get_main_loop() as SceneTree
	return st.root.get_node_or_null("Recursos") if st != null else null


func categorias_materiales() -> Array:
	var r := _rec()
	if r != null and r.has_method("categorias_materiales"):
		var c: Variant = r.call("categorias_materiales")
		if c is Array and not (c as Array).is_empty():
			return c
	return CATEGORIAS_MATERIALES


func categorias_modelos() -> Array:
	var r := _rec()
	if r != null and r.has_method("categorias_modelos"):
		var c: Variant = r.call("categorias_modelos")
		if c is Array and not (c as Array).is_empty():
			return c
	return MODELOS_RESPALDO.keys()


## Devuelve [{id, nombre, categoria}]
func catalogo_materiales(cat: String) -> Array:
	var r := _rec()
	if r != null and r.has_method("materiales"):
		var l: Variant = r.call("materiales", cat)
		if l is Array and not (l as Array).is_empty():
			return l
	var res: Array = []
	for e: Array in MATERIALES_RESPALDO.get(cat, []):
		res.append({"id": e[0], "nombre": e[1], "categoria": cat})
	return res


func catalogo_modelos(cat: String) -> Array:
	var r := _rec()
	if r != null and r.has_method("modelos"):
		var l: Variant = r.call("modelos", cat)
		if l is Array and not (l as Array).is_empty():
			return l
	var res: Array = []
	for e: Array in MODELOS_RESPALDO.get(cat, []):
		res.append({"id": e[0], "nombre": e[1], "categoria": cat})
	return res


func miniatura(id: String) -> Texture2D:
	var r := _rec()
	if r != null and r.has_method("miniatura"):
		return r.call("miniatura", id) as Texture2D
	return null


func color_respaldo(id: String) -> Color:
	var s := id.to_lower()
	if s.begins_with("obj_"):
		return Color.from_hsv(0.04 + float(absi(s.hash()) % 100) / 1000.0, 0.45, 0.52)
	var tabla := [
		[["madera", "wood", "tabla", "parquet", "roble"], Color(0.42, 0.27, 0.15)],
		[["ladrill", "brick"], Color(0.55, 0.29, 0.22)],
		[["adoqu", "paving", "losa", "piedra", "stone", "roca", "rock", "granit"], Color(0.48, 0.47, 0.46)],
		[["hierba", "grass", "musgo"], Color(0.27, 0.43, 0.19)],
		[["tierra", "dirt", "ground", "barro", "mud"], Color(0.38, 0.28, 0.19)],
		[["grava", "gravel"], Color(0.55, 0.52, 0.47)],
		[["arena", "sand"], Color(0.74, 0.65, 0.45)],
		[["nieve", "snow"], Color(0.92, 0.94, 0.97)],
		[["yeso", "plaster", "concrete", "hormigon", "facade"], Color(0.74, 0.7, 0.62)],
		[["tela", "fabric", "alfombra"], Color(0.5, 0.2, 0.2)],
	]
	for fila: Array in tabla:
		for k: String in fila[0]:
			if s.contains(k):
				return fila[1]
	var h := float(absi(s.hash()) % 360) / 360.0
	return Color.from_hsv(h, 0.35, 0.6)


func material(id: String) -> Material:
	if _mats.has(id):
		return _mats[id]
	var m: Material = null
	var r := _rec()
	if r != null and r.has_method("material"):
		m = r.call("material", id) as Material
	if m == null:
		var sm := StandardMaterial3D.new()
		sm.albedo_color = color_respaldo(id)
		sm.roughness = 0.9
		m = sm
	_mats[id] = m
	return m


# ------------------------------------------------------------------ utilidades
func _v3(a: Variant, def: Vector3 = Vector3.ZERO) -> Vector3:
	if a is Array and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return def


func _v2(a: Variant, def: Vector2 = Vector2.ZERO) -> Vector2:
	if a is Array and (a as Array).size() >= 2:
		return Vector2(float(a[0]), float(a[1]))
	return def


func _col(s: Variant, def: Color = Color.WHITE) -> Color:
	if s is String and Color.html_is_valid(s):
		return Color.html(s)
	return def


func _vaciar(n: Node) -> void:
	for h in n.get_children():
		n.remove_child(h)
		h.queue_free()


func _llamar(n: Object, metodo: String, args: Array) -> void:
	for info: Dictionary in n.get_method_list():
		if info["name"] == metodo:
			var tot: int = (info["args"] as Array).size()
			var req: int = tot - (info["default_args"] as Array).size()
			if args.size() < req:
				return
			n.callv(metodo, args.slice(0, mini(tot, args.size())))
			return


func _cuerpo(tipo: String, uid: String, indice: int, centro: Vector3, tam: Vector3, basis: Basis = Basis.IDENTITY) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = CAPA_PICK
	b.collision_mask = 0
	b.set_meta("tipo", tipo)
	b.set_meta("uid", uid)
	b.set_meta("indice", indice)
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = tam.max(Vector3(0.05, 0.05, 0.05))
	cs.shape = bx
	b.add_child(cs)
	b.transform = Transform3D(basis, centro)
	return b


## Caja de colisión para quien anda (capa CAPA_COLISION). Solo bloquea a la ficha; no sirve para seleccionar.
func _cuerpo_col(centro: Vector3, tam: Vector3, basis: Basis = Basis.IDENTITY) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = CAPA_COLISION
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = tam.max(Vector3(0.05, 0.05, 0.05))
	cs.shape = bx
	b.add_child(cs)
	b.transform = Transform3D(basis, centro)
	return b


## Colisión de un muro: tramos sólidos entre huecos. Arcos: se cruzan siempre; ventanas: nunca; puertas (y rejas, portones...):
## un cuerpo aparte que bloquea mientras estén cerradas (alternar_puerta lo apaga al abrirlas).
func _colision_muro(o: Vector3, d: Vector3, n: Vector3, ht: float, largo: float, alto_u: float, ops: Array) -> void:
	var cur := -ht
	var tramos: Array = []
	for op: Dictionary in ops:
		var paso := str((op["sp"] as Dictionary).get("paso", "puerta"))
		if op["a"] > cur + 0.01:
			tramos.append([cur, op["a"]])
		if paso == "nunca":
			tramos.append([op["a"], op["b"]])
		elif paso == "puerta":
			var cen := o + d * ((float(op["a"]) + float(op["b"])) * 0.5) + Vector3(0, alto_u * 0.5, 0)
			var col := _cuerpo_col(cen, Vector3(float(op["b"]) - float(op["a"]), alto_u, ht * 2.0 + 0.04), Basis(d, Vector3.UP, n))
			if bool((op["h"] as Dictionary).get("abierta", false)):
				col.collision_layer = 0
			_n_muros.add_child(col)
			_puertas[int(op["i"])] = {"col": col, "hoja": null, "sp": op["sp"], "alto_h": float(op["y1"]) - float(op["y0"])}
		cur = maxf(cur, op["b"])
	if largo + ht > cur + 0.01:
		tramos.append([cur, largo + ht])
	for s: Array in tramos:
		var cen := o + d * ((float(s[0]) + float(s[1])) * 0.5) + Vector3(0, alto_u * 0.5, 0)
		_n_muros.add_child(_cuerpo_col(cen, Vector3(float(s[1]) - float(s[0]), alto_u, ht * 2.0 + 0.04), Basis(d, Vector3.UP, n)))


func _colision_objeto(id: String, n: Node3D, bb: AABB) -> void:
	var r := _rec()
	var cat := ""
	if r != null and r.has_method("datos_modelo"):
		cat = str((r.call("datos_modelo", id) as Dictionary).get("categoria", ""))
	if cat in ["luces", "armas", "herramientas"]:
		return
	var esc := maxf(n.scale.y, 0.01)
	# La altura cuenta desde el suelo de debajo (terreno y caminos): una colina a 40 m no deja sin colisión lo que hay encima.
	var suelo_y := altura_en(n.position.x, n.position.z) if _terreno != null else 0.0
	if bb.size.y * esc < 0.12 or n.position.y - suelo_y + bb.position.y * esc > 0.9:
		return
	var s := bb.size
	var f := 0.3 if cat == "naturaleza" else 0.92
	s.x = maxf(s.x * f, 0.2 / maxf(esc, 0.01))
	s.z = maxf(s.z * f, 0.2 / maxf(esc, 0.01))
	n.add_child(_cuerpo_col(bb.get_center(), s))


# ------------------------------------------------------------------ suelos
## El suelo pintado va a y=0 y el suelo de la mesa (-0,03) y la base del editor (-0,02) van debajo:
## si estuvieran a la misma altura, la gráfica dibujaría rayas parpadeando (z-fighting).
const Y_SUELO := 0.0


## Altura de una esquina del suelo pintado: sobre el terreno, un poco por encima de él (si no, raya con el terreno).
func _y_suelo(x: float, z: float, sobre_terreno: bool) -> float:
	if not sobre_terreno:
		return Y_SUELO
	return altura_en(x, z) + 0.12


func _construir_suelos() -> void:
	_n_suelos.mesh = null
	var suelos: Dictionary = datos.get("suelos", {})
	if suelos.is_empty():
		return
	var por_mat: Dictionary = {}
	for k: String in suelos:
		var p := k.split(",")
		if p.size() != 2:
			continue
		var mid := str(suelos[k])
		if not por_mat.has(mid):
			por_mat[mid] = []
		(por_mat[mid] as Array).append(Vector2i(int(p[0]), int(p[1])))
	var mesh := ArrayMesh.new()
	var sobre_terreno := _terreno != null and is_instance_valid(_terreno) and _terreno.is_inside_tree()
	for mid: String in por_mat:
		var celdas: Array = por_mat[mid]
		celdas.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var i := 0
		while i < celdas.size():
			var c0: Vector2i = celdas[i]
			var j := i
			# Sobre terreno cada casilla va a su altura (no se juntan en tiras); en suelo plano se juntan para ahorrar.
			while not sobre_terreno and j + 1 < celdas.size() and (celdas[j + 1] as Vector2i).y == c0.y and (celdas[j + 1] as Vector2i).x == (celdas[j] as Vector2i).x + 1:
				j += 1
			var x1 := float(c0.x)
			var x2 := float((celdas[j] as Vector2i).x + 1)
			var z1 := float(c0.y)
			var z2 := z1 + 1.0
			_cara(st, [Vector3(x1, _y_suelo(x1, z1, sobre_terreno), z1), Vector3(x2, _y_suelo(x2, z1, sobre_terreno), z1), Vector3(x2, _y_suelo(x2, z2, sobre_terreno), z2), Vector3(x1, _y_suelo(x1, z2, sobre_terreno), z2)], Vector3.UP,
				[Vector2(x1, z1) * U2M, Vector2(x2, z1) * U2M, Vector2(x2, z2) * U2M, Vector2(x1, z2) * U2M])
			i = j + 1
		st.generate_tangents()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material(mid))
	_n_suelos.mesh = mesh


## Cuatro puntos con UV; orienta el giro solo para que la normal mire a "hacia".
func _cara(st: SurfaceTool, p: Array, hacia: Vector3, uv: Array) -> void:
	var n := ((p[1] as Vector3) - (p[0] as Vector3)).cross((p[2] as Vector3) - (p[0] as Vector3))
	if n.length_squared() < 1e-10:
		n = ((p[2] as Vector3) - (p[0] as Vector3)).cross((p[3] as Vector3) - (p[0] as Vector3))
		if n.length_squared() < 1e-10:
			return
	n = n.normalized()
	var idx: Array = [0, 1, 2, 3]
	if n.dot(hacia) < 0.0:
		n = -n
		idx = [0, 3, 2, 1]
	# Godot: caras frontales en sentido horario; (p0,p1,p2) antihorario respecto a n, así que se invierte.
	for t: Array in [[0, 2, 1], [0, 3, 2]]:
		for k: int in t:
			var q: int = idx[k]
			st.set_normal(n)
			st.set_uv(uv[q])
			st.add_vertex(p[q])


# ------------------------------------------------------------------ muros
func _construir_muros() -> void:
	_vaciar(_n_muros)
	_vaciar(_n_huecos)
	var muros: Array = datos.get("muros", [])
	var huecos: Array = datos.get("huecos", [])
	if muros.is_empty():
		return
	var por_muro: Dictionary = {}
	_puertas.clear()
	for hi in huecos.size():
		var h: Dictionary = huecos[hi]
		var mi := int(h.get("muro", -1))
		if not por_muro.has(mi):
			por_muro[mi] = []
		(por_muro[mi] as Array).append({"h": h, "i": hi})
	var sts: Dictionary = {}
	for i in muros.size():
		var w: Dictionary = muros[i]
		var a := _v2(w.get("a"))
		var b := _v2(w.get("b"))
		var largo := a.distance_to(b)
		if largo < 0.01:
			continue
		var mid := str(w.get("mat", "muro_piedra"))
		if not sts.has(mid):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			sts[mid] = st
		var alto_u := float(w.get("alto", 3.0)) * M2U + float(i) * 0.0004
		var ht := float(w.get("grosor", 0.3)) * M2U * 0.5
		var d2 := (b - a) / largo
		var d := Vector3(d2.x, 0, d2.y)
		var n := Vector3(-d.z, 0, d.x)
		var o := Vector3(a.x, 0, a.y)
		var ops: Array = []
		for eh: Dictionary in por_muro.get(i, []):
			var h: Dictionary = eh["h"]
			var sp := spec_hueco(h)
			var hw := float(sp["ancho"]) * M2U * 0.5
			var c := clampf(float(h.get("t", 0.5)) * largo, hw, maxf(hw, largo - hw))
			var y0 := minf(float(sp["zocalo"]) * M2U, alto_u - 0.2)
			var y1 := minf(y0 + float(sp["alto"]) * M2U, alto_u - 0.05)
			ops.append({"h": h, "i": eh["i"], "sp": sp, "a": c - hw, "b": c + hw, "c": c, "hw": hw, "y0": y0, "y1": y1})
		ops.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x["a"] < y["a"])
		var cur := -ht
		for op: Dictionary in ops:
			var sp: Dictionary = op["sp"]
			if op["a"] > cur + 0.001:
				_caja(sts[mid], o, d, n, ht, cur, op["a"], 0.0, alto_u, true)
			if bool(sp.get("secreta", false)) and not bool((op["h"] as Dictionary).get("abierta", false)):
				# Puerta secreta cerrada: el hueco se rellena con el mismo material del muro.
				_caja(sts[mid], o, d, n, ht, op["a"], op["b"], 0.0, alto_u, false)
			else:
				if float(op["y0"]) > 0.001:
					_caja(sts[mid], o, d, n, ht, op["a"], op["b"], 0.0, op["y0"], false)
				if str(sp.get("forma", "rect")) == "arco":
					var y_ini := float(op["y0"]) + (float(op["y1"]) - float(op["y0"])) * float(sp.get("curva", 0.6))
					_arco(sts[mid], o, d, n, ht, op["a"], op["b"], op["y1"], alto_u, y_ini)
				else:
					_caja(sts[mid], o, d, n, ht, op["a"], op["b"], op["y1"], alto_u, false)
			cur = op["b"]
		if largo + ht > cur + 0.001:
			_caja(sts[mid], o, d, n, ht, cur, largo + ht, 0.0, alto_u, true)
		_colision_muro(o, d, n, ht, largo, alto_u, ops)
		if editando:
			var cen := o + d * (largo * 0.5) + Vector3(0, alto_u * 0.5, 0)
			_n_muros.add_child(_cuerpo("muros", "", i, cen, Vector3(largo + ht * 2.0, alto_u, ht * 2.0), Basis(d, Vector3.UP, n)))
		for op: Dictionary in ops:
			_modelo_de_hueco(op, o, d, ht, alto_u)
	var mesh := ArrayMesh.new()
	for mid: String in sts:
		var st: SurfaceTool = sts[mid]
		st.generate_tangents()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material(mid))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.name = "Muros"
	_n_muros.add_child(mi)


## Caja de pared entre s0 y s1 (a lo largo) y y0..y1. Las caras de cierre solo si "tapas".
func _caja(st: SurfaceTool, o: Vector3, d: Vector3, n: Vector3, ht: float, s0: float, s1: float, y0: float, y1: float, tapas: bool) -> void:
	if s1 - s0 < 0.001 or y1 - y0 < 0.001:
		return
	var up := Vector3.UP
	var p := func(s: float, off: float, y: float) -> Vector3: return o + d * s + n * off + up * y
	var m := U2M
	# cara +n y -n
	for lado in [1.0, -1.0]:
		var off: float = ht * lado
		_cara(st, [p.call(s0, off, y0), p.call(s1, off, y0), p.call(s1, off, y1), p.call(s0, off, y1)], n * lado,
			[Vector2(s0 * m, y0 * m), Vector2(s1 * m, y0 * m), Vector2(s1 * m, y1 * m), Vector2(s0 * m, y1 * m)])
	# techo
	_cara(st, [p.call(s0, -ht, y1), p.call(s1, -ht, y1), p.call(s1, ht, y1), p.call(s0, ht, y1)], up,
		[Vector2(s0 * m, -ht * m), Vector2(s1 * m, -ht * m), Vector2(s1 * m, ht * m), Vector2(s0 * m, ht * m)])
	if y0 > 0.001:
		_cara(st, [p.call(s0, -ht, y0), p.call(s1, -ht, y0), p.call(s1, ht, y0), p.call(s0, ht, y0)], -up,
			[Vector2(s0 * m, -ht * m), Vector2(s1 * m, -ht * m), Vector2(s1 * m, ht * m), Vector2(s0 * m, ht * m)])
	if tapas:
		for e in [[s0, -d], [s1, d]]:
			var s: float = e[0]
			_cara(st, [p.call(s, -ht, y0), p.call(s, ht, y0), p.call(s, ht, y1), p.call(s, -ht, y1)], e[1],
				[Vector2(-ht * m, y0 * m), Vector2(ht * m, y0 * m), Vector2(ht * m, y1 * m), Vector2(-ht * m, y1 * m)])
	else:
		# Jambas: solo se ven las del hueco; se emiten ambas, la oculta no molesta.
		for e in [[s0, -d], [s1, d]]:
			var s: float = e[0]
			_cara(st, [p.call(s, -ht, y0), p.call(s, ht, y0), p.call(s, ht, y1), p.call(s, -ht, y1)], e[1],
				[Vector2(-ht * m, y0 * m), Vector2(ht * m, y0 * m), Vector2(ht * m, y1 * m), Vector2(-ht * m, y1 * m)])


## Dintel con curva de medio punto sobre el hueco entre s0 y s1.
func _arco(st: SurfaceTool, o: Vector3, d: Vector3, n: Vector3, ht: float, s0: float, s1: float, y_tope: float, y_techo: float, y_ini_dado: float = -1.0) -> void:
	var r := (s1 - s0) * 0.5
	var c := (s0 + s1) * 0.5
	var y_ini := maxf(y_tope - r, 0.2) if y_ini_dado < 0.0 else clampf(y_ini_dado, 0.0, y_tope - 0.01)
	var m := U2M
	var up := Vector3.UP
	var p := func(s: float, off: float, y: float) -> Vector3: return o + d * s + n * off + up * y
	var altura := func(s: float) -> float:
		var q := clampf(1.0 - pow((s - c) / r, 2.0), 0.0, 1.0)
		return y_ini + (y_tope - y_ini) * sqrt(q)
	for k in ARCO_SEGMENTOS:
		var sa := s0 + (s1 - s0) * float(k) / float(ARCO_SEGMENTOS)
		var sb := s0 + (s1 - s0) * float(k + 1) / float(ARCO_SEGMENTOS)
		var ya: float = altura.call(sa)
		var yb: float = altura.call(sb)
		for lado in [1.0, -1.0]:
			var off: float = ht * lado
			_cara(st, [p.call(sa, off, ya), p.call(sb, off, yb), p.call(sb, off, y_techo), p.call(sa, off, y_techo)], n * lado,
				[Vector2(sa * m, ya * m), Vector2(sb * m, yb * m), Vector2(sb * m, y_techo * m), Vector2(sa * m, y_techo * m)])
		_cara(st, [p.call(sa, -ht, ya), p.call(sb, -ht, yb), p.call(sb, ht, yb), p.call(sa, ht, ya)], -up,
			[Vector2(sa * m, -ht * m), Vector2(sb * m, -ht * m), Vector2(sb * m, ht * m), Vector2(sa * m, ht * m)])
		_cara(st, [p.call(sa, -ht, y_techo), p.call(sb, -ht, y_techo), p.call(sb, ht, y_techo), p.call(sa, ht, y_techo)], up,
			[Vector2(sa * m, -ht * m), Vector2(sb * m, -ht * m), Vector2(sb * m, ht * m), Vector2(sa * m, ht * m)])


## Medidas efectivas de un hueco (m): lo guardado en el hueco (ancho, alto, zocalo) y, si falta, lo del catalogo del tipo.
static func spec_hueco(h: Dictionary) -> Dictionary:
	var tipo := str(h.get("tipo", "puerta"))
	var base: Dictionary = (TIPOS_HUECO.get(tipo, TIPOS_HUECO["puerta"]) as Dictionary).duplicate()
	base["tipo"] = tipo
	base["ancho"] = clampf(float(h.get("ancho", base["ancho"])), 0.3, 8.0)
	base["alto"] = clampf(float(h.get("alto", base["alto"])), 0.3, 8.0)
	base["zocalo"] = clampf(float(h.get("zocalo", base["zocalo"])), 0.0, 6.0)
	return base


## Lista [[id, nombre], ...] de los tipos de hueco (para los desplegables del editor).
static func tipos_hueco() -> Array:
	var l: Array = []
	for k: String in TIPOS_HUECO:
		l.append([k, str((TIPOS_HUECO[k] as Dictionary)["nombre"])])
	return l


## Primer modelo real (del paquete de recursos) de la lista del tipo; "" si no hay ninguno.
func _id_modelo_hueco(sp: Dictionary) -> String:
	var tipo := str(sp.get("tipo", ""))
	if _id_hueco.has(tipo):
		return _id_hueco[tipo]
	var res := ""
	var r := _rec()
	if r != null and r.has_method("modelo"):
		for id: String in sp.get("modelos", []):
			if r.call("modelo", id) != null:
				res = id
				break
	_id_hueco[tipo] = res
	return res


## Modelo del paquete escalado a MEDIDA del hueco por su caja delimitadora real. Origen local: centro del hueco, a ras de suelo
## del hueco y en el eje del muro. Sin "abertura": el modelo entero (AABB) llena ancho x alto. Con "abertura" (arcos de piedra):
## la parte despejada del modelo mide ancho x alto y el marco sobresale alrededor.
func _ajustar_modelo(sp: Dictionary, id: String, ancho_u: float, alto_h: float, grosor_u: float) -> Node3D:
	var n := crear_modelo(id)
	if n == null or not n.has_meta("aabb"):
		return null
	var bb: AABB = n.get_meta("aabb")
	var sx := 1.0
	var sy := 1.0
	var sz := 1.0
	var ab: Variant = sp.get("abertura")
	if ab is Array:
		sx = ancho_u / maxf(bb.size.x * float((ab as Array)[0]), 0.01)
		sy = alto_h / maxf(bb.size.y * float((ab as Array)[1]), 0.01)
		sz = sqrt(sx * sy)
	else:
		sx = ancho_u / maxf(bb.size.x, 0.01)
		sy = alto_h / maxf(bb.size.y, 0.01)
		var media := sqrt(sx * sy)
		sz = clampf(grosor_u * 0.95 / maxf(bb.size.z, 0.01), media * 0.5, media * 1.5)
	n.scale = Vector3(sx, sy, sz)
	n.position = Vector3(-bb.get_center().x * sx, -bb.position.y * sy, -bb.get_center().z * sz)
	var cont := Node3D.new()
	cont.add_child(n)
	return cont


func _mat_geo(clave: String, col: Color, metal: float = 0.0) -> StandardMaterial3D:
	var k := "hueco_geo_" + clave
	if _mats.has(k):
		return _mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.85
	m.metallic = metal
	_mats[k] = m
	return m


func _pieza_geo(padre: Node3D, centro: Vector3, tam: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.position = centro
	padre.add_child(mi)


## Marco sencillo a medida del hueco cuando el tipo no tiene modelo. Mismo origen que _ajustar_modelo. "" = nada que dibujar.
func _marco_geometrico(sp: Dictionary, ancho_u: float, alto_h: float, grosor_u: float) -> Node3D:
	var geo := str(sp.get("geo", ""))
	if geo == "":
		return null
	var raiz := Node3D.new()
	var g := minf(0.07, ancho_u * 0.12)           # grosor de las piezas del marco
	var e := minf(grosor_u * 0.6, 0.14)           # fondo del marco
	var madera := _mat_geo("madera", Color(0.30, 0.19, 0.10))
	var hierro := _mat_geo("hierro", Color(0.16, 0.16, 0.18), 0.6)
	match geo:
		"puerta":
			_pieza_geo(raiz, Vector3(-ancho_u * 0.5 + g * 0.5, alto_h * 0.5, 0), Vector3(g, alto_h, e), madera)
			_pieza_geo(raiz, Vector3(ancho_u * 0.5 - g * 0.5, alto_h * 0.5, 0), Vector3(g, alto_h, e), madera)
			_pieza_geo(raiz, Vector3(0, alto_h - g * 0.5, 0), Vector3(ancho_u, g, e), madera)
			_pieza_geo(raiz, Vector3(0, alto_h * 0.5, 0), Vector3(ancho_u - g * 2.0, alto_h - g, e * 0.5), madera)
			_pieza_geo(raiz, Vector3(ancho_u * 0.3, alto_h * 0.45, e * 0.4), Vector3(0.05, 0.05, 0.05), hierro)
		"reja":
			var barras := maxi(int(ancho_u / 0.12), 3)
			for k in barras + 1:
				_pieza_geo(raiz, Vector3(-ancho_u * 0.5 + ancho_u * float(k) / float(barras), alto_h * 0.5, 0), Vector3(0.03, alto_h, 0.03), hierro)
			for yy: float in [0.08, 0.5, 0.92]:
				_pieza_geo(raiz, Vector3(0, alto_h * yy, 0), Vector3(ancho_u, 0.04, 0.05), hierro)
		"ventana":
			_pieza_geo(raiz, Vector3(-ancho_u * 0.5 + g * 0.5, alto_h * 0.5, 0), Vector3(g, alto_h, e), madera)
			_pieza_geo(raiz, Vector3(ancho_u * 0.5 - g * 0.5, alto_h * 0.5, 0), Vector3(g, alto_h, e), madera)
			_pieza_geo(raiz, Vector3(0, g * 0.5, 0), Vector3(ancho_u, g, e), madera)
			_pieza_geo(raiz, Vector3(0, alto_h - g * 0.5, 0), Vector3(ancho_u, g, e), madera)
			_pieza_geo(raiz, Vector3(0, alto_h * 0.5, 0), Vector3(g * 0.6, alto_h, e * 0.6), madera)
			_pieza_geo(raiz, Vector3(0, alto_h * 0.5, 0), Vector3(ancho_u, g * 0.6, e * 0.6), madera)
	return raiz


## Coloca el modelo (o el marco geometrico) de un hueco. Las puertas cuelgan de un pivote en la bisagra (lado "a" del hueco):
## abrirlas gira ese pivote. Las ventanas y los arcos son fijos. La puerta secreta cerrada no dibuja nada (es muro).
func _modelo_de_hueco(op: Dictionary, o: Vector3, d: Vector3, ht: float, alto_u: float) -> void:
	var h: Dictionary = op["h"]
	var sp: Dictionary = op["sp"]
	var secreta := bool(sp.get("secreta", false))
	var ancho_u := float(op["b"]) - float(op["a"])
	var alto_h := float(op["y1"]) - float(op["y0"])
	var rot := atan2(-d.z, d.x)
	var operable := str(sp.get("paso", "")) == "puerta"
	var cont: Node3D = null
	if not secreta:
		var id := _id_modelo_hueco(sp)
		if id != "":
			cont = _ajustar_modelo(sp, id, ancho_u, alto_h, ht * 2.0)
		if cont == null:
			cont = _marco_geometrico(sp, ancho_u, alto_h, ht * 2.0)
	if cont == null and not (secreta and operable):
		return
	var pivote := Node3D.new()
	var base_y := float(op["y0"])
	if operable:
		pivote.position = o + d * float(op["a"]) + Vector3(0, base_y, 0)
		if cont != null:
			cont.position = Vector3(ancho_u * 0.5, 0, 0)
	else:
		pivote.position = o + d * float(op["c"]) + Vector3(0, base_y, 0)
	pivote.rotation.y = rot
	if cont != null:
		pivote.add_child(cont)
	_n_huecos.add_child(pivote)
	if not operable:
		return
	var i := int(op["i"])
	if _puertas.has(i):
		(_puertas[i] as Dictionary)["hoja"] = pivote
	else:
		_puertas[i] = {"col": null, "hoja": pivote, "sp": sp, "alto_h": alto_h}
	pivote.set_meta("rot_base", rot)
	# Zona pulsable (solo jugando): el clic del master sobre la hoja la abre o la cierra (ver alternar_puerta).
	if not editando:
		pivote.add_child(_cuerpo("hoja", "", i, Vector3(ancho_u * 0.5, alto_h * 0.5, 0), Vector3(ancho_u, alto_h, 0.16)))
	_pose_puerta(i, false)


## Pone la hoja del hueco i abierta o cerrada segun datos["huecos"][i]["abierta"]; con animar, gira en 0,35 s.
func _pose_puerta(i: int, animar: bool) -> void:
	if not _puertas.has(i):
		return
	var p: Dictionary = _puertas[i]
	var h: Dictionary = (datos.get("huecos", []) as Array)[i]
	var abierta := bool(h.get("abierta", false))
	var col: Variant = p.get("col")
	if col is StaticBody3D and is_instance_valid(col):
		(col as StaticBody3D).collision_layer = 0 if abierta else CAPA_COLISION
	var hoja: Variant = p.get("hoja")
	if hoja is Node3D and is_instance_valid(hoja):
		var pv := hoja as Node3D
		var meta_rot := float(pv.get_meta("rot_base", 0.0))
		var destino := meta_rot - (ANGULO_PUERTA if abierta else 0.0)
		if animar and pv.is_inside_tree():
			create_tween().tween_property(pv, "rotation:y", destino, 0.35).set_trans(Tween.TRANS_SINE)
		else:
			pv.rotation.y = destino


## Abre o cierra la puerta del hueco i (clic del master). La hoja gira sobre su bisagra y la colision se actualiza.
## La puerta secreta cierra/abre el muro, asi que reconstruye los muros.
func alternar_puerta(i: int) -> void:
	var hs: Array = datos.get("huecos", [])
	if i < 0 or i >= hs.size():
		return
	var h: Dictionary = hs[i]
	h["abierta"] = not bool(h.get("abierta", false))
	if bool(spec_hueco(h).get("secreta", false)):
		_construir_muros()
	else:
		_pose_puerta(i, true)
	hueco_alternado.emit(i, bool(h["abierta"]))


## Deja la puerta como dice el master (llega por la red): se mueve igual, pero no vuelve a avisar.
func poner_puerta(i: int, abierta: bool) -> void:
	var hs: Array = datos.get("huecos", [])
	if i < 0 or i >= hs.size() or bool((hs[i] as Dictionary).get("abierta", false)) == abierta:
		return
	hs[i]["abierta"] = abierta
	if bool(spec_hueco(hs[i]).get("secreta", false)):
		_construir_muros()
	else:
		_pose_puerta(i, true)


# ------------------------------------------------------------------ modelos y objetos
func _aabb_de(nodo: Node, xf: Transform3D) -> AABB:
	var res := AABB()
	var vacio := true
	var t := xf
	if nodo is Node3D:
		t = xf * (nodo as Node3D).transform
	if nodo is MeshInstance3D and (nodo as MeshInstance3D).mesh != null:
		res = t * (nodo as MeshInstance3D).mesh.get_aabb()
		vacio = false
	for h in nodo.get_children():
		var sub := _aabb_de(h, t)
		if sub.size != Vector3.ZERO:
			res = sub if vacio else res.merge(sub)
			vacio = false
	return res


## Nodo visual de un modelo (ya a escala de unidades, sin colisión). meta "aabb": AABB local en unidades.
func crear_modelo(id: String) -> Node3D:
	var raiz := Node3D.new()
	var ps: PackedScene = null
	var r := _rec()
	if r != null and r.has_method("modelo"):
		ps = r.call("modelo", id) as PackedScene
	var bb := AABB()
	if ps != null:
		var inst := ps.instantiate()
		var dentro := Node3D.new()
		dentro.scale = Vector3.ONE * M2U
		raiz.add_child(dentro)
		dentro.add_child(inst)
		if r != null and r.has_method("luz_modelo"):
			_anadir_llama(dentro, r.call("luz_modelo", id) as Dictionary)
		bb = Transform3D(Basis.from_scale(Vector3.ONE * M2U)) * _aabb_de(inst, Transform3D.IDENTITY)
		if bb.size == Vector3.ZERO:
			bb = AABB(Vector3(-0.25, 0, -0.25), Vector3(0.5, 0.5, 0.5))
	else:
		var dim := Vector3(0.8, 0.8, 0.8)
		for cat: String in MODELOS_RESPALDO:
			for e: Array in MODELOS_RESPALDO[cat]:
				if e[0] == id:
					dim = Vector3(e[2][0], e[2][1], e[2][2])
		dim *= M2U
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = dim
		mi.mesh = bm
		mi.material_override = material("obj_" + id)
		mi.position = Vector3(0, dim.y * 0.5, 0)
		raiz.add_child(mi)
		bb = AABB(Vector3(-dim.x * 0.5, 0, -dim.z * 0.5), dim)
	raiz.set_meta("aabb", bb)
	return raiz


## Llama de un modelo con luz del catálogo: OmniLight con parpadeo y chispas ligeras (CPUParticles3D).
## `dentro` está en metros del modelo; datos: {offset, llamas, color, energia, radio, tam}.
func _anadir_llama(dentro: Node3D, luz: Dictionary) -> void:
	if luz.is_empty():
		return
	var l := OmniLight3D.new()
	l.name = "LlamaLuz"
	l.position = _v3(luz.get("offset"))
	l.light_color = _col(luz.get("color"), Color("ffa955"))
	l.light_energy = float(luz.get("energia", 1.5))
	l.omni_range = maxf(float(luz.get("radio", 6.0)), 0.5)
	l.omni_attenuation = 1.4
	l.shadow_enabled = calidad_alta
	dentro.add_child(l)
	if _mat_llama == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(0.5, 0.0)
		gt.width = 32
		gt.height = 32
		_mat_llama = StandardMaterial3D.new()
		_mat_llama.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_llama.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_llama.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_mat_llama.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_mat_llama.vertex_color_use_as_albedo = true
		_mat_llama.albedo_texture = gt
		_mat_llama.disable_receive_shadows = true
	var tam := float(luz.get("tam", 1.0))
	var quad := QuadMesh.new()
	quad.size = Vector2(0.12, 0.16) * tam
	quad.material = _mat_llama
	var rampa := Gradient.new()
	rampa.set_color(0, Color(1.0, 0.85, 0.45, 0.9))
	rampa.add_point(0.5, Color(1.0, 0.45, 0.12, 0.6))
	rampa.set_color(2, Color(0.5, 0.1, 0.02, 0.0))
	for p in (luz.get("llamas", [luz.get("offset", [0, 0, 0])]) as Array):
		var pa := CPUParticles3D.new()
		pa.name = "LlamaFuego"
		pa.position = _v3(p)
		pa.amount = 7
		pa.lifetime = 0.8
		pa.local_coords = true
		pa.mesh = quad
		pa.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		pa.emission_sphere_radius = 0.035 * tam
		pa.direction = Vector3.UP
		pa.spread = 12.0
		pa.gravity = Vector3(0, 0.25, 0)
		pa.initial_velocity_min = 0.08 * tam
		pa.initial_velocity_max = 0.2 * tam
		pa.scale_amount_min = 0.7
		pa.scale_amount_max = 1.2
		pa.color_ramp = rampa
		pa.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dentro.add_child(pa)


func _parte_lista(tipo: String, indice: int) -> void:
	var lista: Array = datos.get(tipo, [])
	var padre: Node3D = {"objetos": _n_objetos, "imagenes": _n_imagenes, "luces": _n_luces}[tipo]
	var mapa: Dictionary = _nodos[tipo]
	if tipo == "luces":
		_parpadeos = _parpadeos.filter(func(e: Dictionary) -> bool: return is_instance_valid(e["luz"]))
	if indice < 0 or indice >= lista.size():
		_vaciar(padre)
		mapa.clear()
		if tipo == "luces":
			_parpadeos.clear()
		for i in lista.size():
			_crear_item(tipo, i, padre, mapa)
	else:
		var d: Dictionary = lista[indice]
		var uid := str(d.get("uid", ""))
		if mapa.has(uid):
			var viejo: Node = mapa[uid]
			if tipo == "luces":
				_parpadeos = _parpadeos.filter(func(e: Dictionary) -> bool: return e["luz"] != viejo)
			padre.remove_child(viejo)
			viejo.queue_free()
			mapa.erase(uid)
		_crear_item(tipo, indice, padre, mapa)
	set_process(not _parpadeos.is_empty())


func _crear_item(tipo: String, i: int, padre: Node3D, mapa: Dictionary) -> void:
	var d: Dictionary = (datos[tipo] as Array)[i]
	if not d.has("uid") or str(d["uid"]) == "":
		d["uid"] = nuevo_uid(tipo.substr(0, 1))
	var uid := str(d["uid"])
	var n: Node3D = null
	match tipo:
		"objetos": n = _nodo_objeto(d, i)
		"imagenes": n = _nodo_imagen(d, i)
		"luces": n = _nodo_luz(d, i)
	if n == null:
		return
	padre.add_child(n)
	mapa[uid] = n


func _nodo_objeto(d: Dictionary, i: int) -> Node3D:
	var n := crear_modelo(str(d.get("modelo", "caja")))
	n.position = _v3(d.get("pos"))
	_transformar_objeto(n, d)
	n.visible = editando or not bool(d.get("oculto", false))
	var llama := n.find_child("LlamaLuz", true, false) as OmniLight3D
	if llama != null:
		_parpadeos.append({"luz": llama, "base": llama.light_energy, "fase": randf() * TAU})
		set_process(true)
	var bb: AABB = n.get_meta("aabb")
	n.add_child(_cuerpo("objetos", str(d["uid"]), i, bb.get_center(), bb.size))
	if not bool(d.get("oculto", false)):
		_colision_objeto(str(d.get("modelo", "")), n, bb)
	return n


## Giro en los tres ejes (rot = Y, rotx, rotz) y escala por eje (esc3) sobre la escala general (esc).
func _transformar_objeto(n: Node3D, d: Dictionary) -> void:
	n.rotation_degrees = Vector3(float(d.get("rotx", 0.0)), float(d.get("rot", 0.0)), float(d.get("rotz", 0.0)))
	n.scale = _v3(d.get("esc3"), Vector3.ONE) * float(d.get("esc", 1.0))


func _nodo_imagen(d: Dictionary, i: int) -> Node3D:
	var modo := str(d.get("modo", "cartel"))
	var tam := _v2(d.get("tam"), Vector2(2, 0))
	var raiz := Node3D.new()
	raiz.position = _v3(d.get("pos"))
	raiz.rotation_degrees.y = float(d.get("rot", 0.0))
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	mi.mesh = q
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	sm.alpha_scissor_threshold = 0.4
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.roughness = 1.0
	sm.albedo_color = Color(0.7, 0.7, 0.7, 0.6)
	if modo == "standee":
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		sm.billboard_keep_scale = true
	mi.material_override = sm
	raiz.add_child(mi)
	_colocar_imagen(raiz, mi, q, modo, tam, null)
	var url := str(d.get("url", ""))
	var uid := str(d["uid"])
	if url != "":
		pedir_textura(url, func(t: Texture2D) -> void:
			if t != null and is_instance_valid(mi):
				sm.albedo_texture = t
				sm.albedo_color = Color.WHITE
				_colocar_imagen(raiz, mi, q, modo, tam, t))
	var ext := q.size
	var alto_c := 0.05 if modo == "suelo" else ext.y
	raiz.add_child(_cuerpo("imagenes", uid, i, mi.position, Vector3(ext.x, alto_c, 0.05 if modo != "suelo" else ext.y)))
	return raiz


func _colocar_imagen(raiz: Node3D, mi: MeshInstance3D, q: QuadMesh, modo: String, tam: Vector2, t: Texture2D) -> void:
	var w := maxf(tam.x, 0.05)
	var h := tam.y
	if h <= 0.0:
		h = w * (float(t.get_height()) / float(t.get_width()) if t != null and t.get_width() > 0 else 1.0)
	q.size = Vector2(w, h)
	match modo:
		"suelo":
			mi.rotation_degrees = Vector3(-90, 0, 0)
			mi.position = Vector3(0, 0.012, 0)
		"standee":
			mi.rotation_degrees = Vector3.ZERO
			mi.position = Vector3(0, h * 0.5, 0)
		_:
			mi.rotation_degrees = Vector3.ZERO
			mi.position = Vector3.ZERO
	# el colisionador (si ya existe) se ajusta al nuevo tamaño
	for hijo in raiz.get_children():
		if hijo is StaticBody3D:
			var cs := (hijo as StaticBody3D).get_child(0) as CollisionShape3D
			(cs.shape as BoxShape3D).size = Vector3(w, 0.05 if modo == "suelo" else h, h if modo == "suelo" else 0.05)
			(hijo as StaticBody3D).position = mi.position


func _nodo_luz(d: Dictionary, i: int) -> Node3D:
	var l := OmniLight3D.new()
	l.position = _v3(d.get("pos"), Vector3(0, 2, 0))
	l.light_color = _col(d.get("color"), Color("ffb070"))
	var e := float(d.get("energia", 1.5))
	l.light_energy = e
	l.omni_range = maxf(float(d.get("radio", 6.0)), 0.5)
	l.omni_attenuation = 1.4
	l.shadow_enabled = calidad_alta
	if bool(d.get("parpadeo", false)):
		_parpadeos.append({"luz": l, "base": e, "fase": randf() * TAU})
	if editando:
		var mi := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.12
		sp.height = 0.24
		sp.radial_segments = 8
		sp.rings = 4
		mi.mesh = sp
		var mm := StandardMaterial3D.new()
		mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mm.albedo_color = l.light_color
		mi.material_override = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l.add_child(mi)
		l.add_child(_cuerpo("luces", str(d["uid"]), i, Vector3.ZERO, Vector3(0.4, 0.4, 0.4)))
	return l


func _process(dt: float) -> void:
	_reloj += dt
	_acum += dt
	if _acum < 0.033:
		return
	_acum = 0.0
	var hay_muertas := false
	for e: Dictionary in _parpadeos:
		var l: OmniLight3D = e["luz"]
		if not is_instance_valid(l):
			hay_muertas = true
			continue
		var f: float = e["fase"]
		var v := 1.0 + 0.09 * sin(_reloj * 9.0 + f) + 0.06 * sin(_reloj * 23.3 + f * 2.1) + 0.04 * sin(_reloj * 3.1 + f * 0.7)
		l.light_energy = float(e["base"]) * v
	if hay_muertas:
		_parpadeos = _parpadeos.filter(func(e: Dictionary) -> bool: return is_instance_valid(e["luz"]))


## Nodo vivo de un elemento (objetos, imagenes, luces) por uid, o null.
func nodo_de(tipo: String, uid: String) -> Node3D:
	return (_nodos.get(tipo, {}) as Dictionary).get(uid)


## Actualización rápida al mover o girar: solo la transformación (no reinstancia el modelo).
func refrescar_item(tipo: String, indice: int) -> void:
	var lista: Array = datos.get(tipo, [])
	if indice < 0 or indice >= lista.size():
		return
	var d: Dictionary = lista[indice]
	var n := nodo_de(tipo, str(d.get("uid", "")))
	if n == null:
		actualizar_parte(tipo, indice)
		return
	n.position = _v3(d.get("pos"), n.position)
	if tipo != "luces" and tipo != "objetos":
		n.rotation_degrees.y = float(d.get("rot", 0.0))
	if tipo == "objetos":
		_transformar_objeto(n, d)
		n.visible = editando or not bool(d.get("oculto", false))


# ------------------------------------------------------------------ texturas de imágenes subidas
func textura(url: String) -> Texture2D:
	if _texturas.has(url):
		return _texturas[url]
	var t: Texture2D = null
	if url.begins_with("sb://"):
		t = Nube.en_memoria(url)
	elif url.begins_with("res://"):
		t = load(url) as Texture2D
	elif not url.begins_with("http"):
		var im := preload("res://scripts/nube.gd").leer_imagen(url.trim_prefix("file://"))
		if im != null:
			im.generate_mipmaps()
			t = ImageTexture.create_from_image(im)
	if t != null:
		_texturas[url] = t
	return t


func _bajar_nube(url: String) -> void:
	var tx: Texture2D = await Nube.textura(url)
	if tx != null:
		_texturas[url] = tx
	for f: Callable in _pendientes.get(url, []):
		f.call(tx)
	_pendientes.erase(url)


func pedir_textura(url: String, cb: Callable) -> void:
	var t := textura(url)
	if t != null:
		cb.call(t)
		return
	if url.begins_with("sb://"):
		if _pendientes.has(url):
			(_pendientes[url] as Array).append(cb)
			return
		_pendientes[url] = [cb]
		_bajar_nube(url)
		return
	if not url.begins_with("http"):
		return
	if _pendientes.has(url):
		(_pendientes[url] as Array).append(cb)
		return
	_pendientes[url] = [cb]
	var req := HTTPRequest.new()
	add_child(req)
	req.request_completed.connect(func(_r: int, code: int, _h: PackedStringArray, cuerpo: PackedByteArray) -> void:
		var im := Image.new()
		var ok := code == 200 and (im.load_png_from_buffer(cuerpo) == OK or im.load_jpg_from_buffer(cuerpo) == OK or im.load_webp_from_buffer(cuerpo) == OK)
		var tx: Texture2D = null
		if ok:
			im.generate_mipmaps()
			tx = ImageTexture.create_from_image(im)
			_texturas[url] = tx
		for f: Callable in _pendientes.get(url, []):
			f.call(tx)
		_pendientes.erase(url)
		req.queue_free())
	req.request(url)


# ------------------------------------------------------------------ terreno y caminos (otros agentes)
func _parte_terreno() -> void:
	if _terreno != null:
		_n_extra.remove_child(_terreno)
		_terreno.queue_free()
		_terreno = null
		_amb.set("terreno", null)
	var t: Dictionary = datos.get("terreno", {})
	if not bool(t.get("activo", false)) or not ResourceLoader.exists(RUTA_TERRENO):
		return
	var sc: Variant = load(RUTA_TERRENO)
	if sc is GDScript:
		var n: Variant = (sc as GDScript).new()
		if n is Node3D:
			_terreno = n
			_n_extra.add_child(_terreno)
			# Ajustes.calidad pasa al radio de carga (la calidad forzada por --calidad=alta manda).
			var cal := "alta" if calidad_alta else str(_ajuste_calidad())
			_terreno.call("set_calidad", {"baja": 0, "media": 1, "alta": 2}.get(cal, 1))
			_llamar(_terreno, "construir", [t, ancho, alto])
	_amb.set("terreno", _terreno)


## Vegetación de un mundo generado: datos["bosque"] (y datos["lugares"] para no plantar sobre aldeas). Sin terreno no hay nada.
func _parte_bosque() -> void:
	if _bosque != null:
		_n_extra.remove_child(_bosque)
		_bosque.queue_free()
		_bosque = null
	var b: Variant = datos.get("bosque", {})
	if _terreno == null or typeof(b) != TYPE_DICTIONARY or (b as Dictionary).is_empty():
		return
	var cal: int = {"baja": 0, "media": 1, "alta": 2}.get("alta" if calidad_alta else _ajuste_calidad(), 1)
	_bosque = GeneradorMundo.construir_bosque(_n_extra, b, _terreno, cal, _datos_zonas())


## Lo que mira la vegetación para no crecer encima: caminos, lugares, edificios y muebles, muros y suelos pintados.
func _datos_zonas() -> Dictionary:
	var ed: Array = []
	var r := _rec()
	for o: Variant in datos.get("objetos", []):
		var id := str((o as Dictionary).get("modelo", ""))
		if r == null or es_planta(id):
			continue
		if not _huella.has(id):
			var m := crear_modelo(id)
			var t := (m.get_meta("aabb") as AABB).size
			_huella[id] = Vector2(t.x, t.z).length() * 0.5
			m.free()
		var p: Array = (o as Dictionary).get("pos", [0, 0, 0])
		ed.append([float(p[0]), float(p[2]), float(_huella[id]) * float((o as Dictionary).get("esc", 1.0)) + 0.5])
	return {"caminos": datos.get("caminos", []), "lugares": datos.get("lugares", []), "edificios": ed,
		"muros": datos.get("muros", []), "suelos": datos.get("suelos", {})}


func es_planta(id: String) -> bool:
	var r := _rec()
	return r != null and r.has_method("datos_modelo") and str((r.call("datos_modelo", id) as Dictionary).get("categoria", "")) == "naturaleza"


## Agrupa los cambios (pintar suelo o arrastrar objetos avisa muchas veces por segundo) y rehace solo lo afectado.
func _avisar_zonas(hay_caminos: bool) -> void:
	_zonas_caminos = _zonas_caminos or hay_caminos
	if _zonas_pend or not is_inside_tree() or datos.is_empty():
		return
	_zonas_pend = true
	await get_tree().create_timer(0.35).timeout
	_zonas_pend = false
	if _bosque != null and is_instance_valid(_bosque):
		_bosque.call("actualizar_zonas", _datos_zonas())
	if _zonas_caminos:
		_zonas_caminos = false
		var ex := extras_activos()
		if ex != null:
			ex.call("actualizar_zonas")


## El nodo de extras que manda: el del editor si está abierto, o el propio.
func extras_activos() -> Node:
	if extras_editor != null and is_instance_valid(extras_editor):
		return extras_editor
	return _extras if _extras != null and is_instance_valid(_extras) else null


## Árbol, arbusto o roca (del bosque generado o pintado con pincel) que hay bajo el rayo; {} si no hay o lo tapa el suelo.
func planta_en(o: Vector3, n: Vector3) -> Dictionary:
	var largo := 300.0
	if _terreno != null:
		var d := 0.5
		while d < largo:
			var p := o + n * d
			if p.x >= 0.0 and p.z >= 0.0 and p.x <= ancho and p.z <= alto and p.y < altura_en(p.x, p.z) - 0.4:
				largo = d + 1.0
				break
			d += 0.5
	var r: Dictionary = {}
	if _bosque != null and is_instance_valid(_bosque):
		r = _bosque.call("elegir", o, n, largo)
	var ex := extras_activos()
	if ex != null:
		var e: Dictionary = ex.call("elegir", o, n, float(r.get("d", largo)))
		if not e.is_empty():
			return e
	return r


## Saca esa planta del bosque y la deja como un objeto normal (se mueve, gira, escala y borra igual). Devuelve su índice.
func planta_a_objeto(h: Dictionary, uid: String) -> int:
	if h.has("grupo"):
		extras_activos().call("sacar", h)
	else:
		_limpiar_bosque(float(h["x"]), float(h["z"]), 0.12)
	if not datos.has("objetos"):
		datos["objetos"] = []
	var l: Array = datos["objetos"]
	l.append({"uid": uid, "modelo": h["modelo"], "pos": [snappedf(h["x"], 0.01), snappedf(h["y"], 0.01), snappedf(h["z"], 0.01)],
		"rot": snappedf(h["rot"], 0.1), "esc": snappedf(h["esc"], 0.01)})
	actualizar_parte("objetos", l.size() - 1)
	return l.size() - 1


## Borra un objeto suelto (con la partida en marcha, sin rehacer los demás).
func quitar_objeto(uid: String) -> bool:
	var l: Array = datos.get("objetos", [])
	for i in l.size():
		if str((l[i] as Dictionary).get("uid", "")) != uid:
			continue
		sacar_del_horneado(uid)
		l.remove_at(i)
		var n := nodo_de("objetos", uid)
		if n != null:
			(_nodos["objetos"] as Dictionary).erase(uid)
			n.get_parent().remove_child(n)
			n.queue_free()
		_avisar_zonas(false)
		return true
	return false


func _limpiar_bosque(x: float, z: float, r: float) -> void:
	var b: Variant = datos.get("bosque", {})
	if typeof(b) != TYPE_DICTIONARY or (b as Dictionary).is_empty():
		return
	preload("res://scripts/mundo/vegetacion.gd").anadir_limpio(b, x, z, r)
	if _bosque != null and is_instance_valid(_bosque):
		_bosque.bosque = b
		_bosque.call("actualizar_limpio")


## Limpia una zona: fuera los árboles y rocas generados, los pintados y los que ya eran objetos sueltos (los bloqueados no).
func limpiar_zona(c: Vector2, r: float) -> void:
	_limpiar_bosque(c.x, c.y, r)
	var ex := extras_activos()
	if ex != null:
		ex.call("borrar_en", c, r)
	var antes: Array = datos.get("objetos", [])
	var quedan := antes.filter(func(o: Dictionary) -> bool:
		var p: Array = o.get("pos", [0, 0, 0])
		return bool(o.get("bloq", false)) or Vector2(float(p[0]), float(p[2])).distance_to(c) > r or not es_planta(str(o.get("modelo", ""))))
	if quedan.size() != antes.size():
		datos["objetos"] = quedan
		actualizar_parte("objetos")


func _ajuste_calidad() -> String:
	var aj := get_node_or_null("/root/Ajustes")
	return str(aj.get("calidad")) if aj != null else "media"


func _parte_caminos() -> void:
	if _caminos != null:
		_n_extra.remove_child(_caminos)
		_caminos.queue_free()
		_caminos = null
	var c: Array = datos.get("caminos", [])
	if c.is_empty() or not ResourceLoader.exists(RUTA_CAMINOS):
		return
	var sc: Variant = load(RUTA_CAMINOS)
	if sc is GDScript:
		var n: Variant = (sc as GDScript).new()
		if n is Node3D:
			_caminos = n
			_n_extra.add_child(_caminos)
			if _terreno != null and _terreno.has_method("niebla_rango") and maxi(ancho, alto) > 400:
				var rg: Vector2 = _terreno.call("niebla_rango")
				_caminos.set("distancia_max", rg.y)
				_llamar(_caminos, "construir", [c, _terreno])
				_caminos.call("set_niebla", rg)
			else:
				_llamar(_caminos, "construir", [c, _terreno])


# ------------------------------------------------------------------ ambiente y hora del día
func _aplicar_ambiente() -> void:
	sol.shadow_enabled = false
	if not gestiona_ambiente:
		sol.visible = false
		_we.environment = null
		_amb.call("apagar")
		return
	_we.environment = entorno
	_amb.set("calidad_forzada", "alta" if calidad_alta else "")
	_amb.call("aplicar", datos.get("ambiente", {}), editando)
	_cielo_imagen()


## Cielo propio: una imagen panorámica (equirrectangular o HDRI) del master en ambiente["cielo_imagen"] (ruta local, file:// o sb://).
func _cielo_imagen() -> void:
	var a: Variant = datos.get("ambiente", {})
	if typeof(a) != TYPE_DICTIONARY:
		return
	var ref := str((a as Dictionary).get("cielo_imagen", ""))
	if ref == "":
		return
	var tex: Texture2D = _cielo_cache.get(ref)
	if tex == null:
		if ref.begins_with("sb://"):
			tex = Nube.en_memoria(ref)
			if tex == null:
				_bajar_cielo(ref)
				return
		else:
			var im := Image.new()
			if im.load(ref.trim_prefix("file://")) != OK:
				return
			if im.get_width() > 4096:
				im.resize(4096, maxi(im.get_height() * 4096 / im.get_width(), 2), Image.INTERPOLATE_BILINEAR)
			if im.get_format() in [Image.FORMAT_RGBE9995, Image.FORMAT_RGBF, Image.FORMAT_RGBAF]:
				im.convert(Image.FORMAT_RGBAH)
			elif im.get_format() != Image.FORMAT_RGBA8:
				im.convert(Image.FORMAT_RGBA8)
			tex = ImageTexture.create_from_image(im)
		_cielo_cache[ref] = tex
	var sm := PanoramaSkyMaterial.new()
	sm.panorama = tex
	sm.energy_multiplier = float((a as Dictionary).get("cielo_energia", 1.0))
	var sky := Sky.new()
	sky.sky_material = sm
	entorno.background_mode = Environment.BG_SKY
	entorno.sky = sky
	entorno.sky_rotation = Vector3(0, deg_to_rad(float((a as Dictionary).get("cielo_rot", 0.0))), 0)


func _bajar_cielo(ref: String) -> void:
	var t: Texture2D = await Nube.textura(ref)
	if t != null and is_inside_tree():
		_cielo_cache[ref] = t
		_cielo_imagen()
