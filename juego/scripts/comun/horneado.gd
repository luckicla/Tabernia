class_name Horneado
extends Node3D
## Dibuja lo estático de un mundo con MultiMesh por chunk y modelo (menos llamadas de dibujo) a partir de la caché de OptimizarMapa.
## Los objetos siguen siendo entradas separadas en datos["objetos"] y nodos propios en mundo.gd (para elegirlos y moverlos):
## aquí solo se oculta su parte visual mientras estén agrupados. sacar(uid) los devuelve a su nodo individual.
## Uso: var h := Horneado.new(); mundo.add_child(h); h.construir(mundo, datos_del_mundo)

var mundo: Node3D = null
var datos: Dictionary = {}
var _sacados: Dictionary = {}
var _grupos: Dictionary = {}     # clave -> Node3D
var _partes: Dictionary = {}


func construir(p_mundo: Node3D, p_datos: Dictionary) -> int:
	mundo = p_mundo
	datos = p_datos
	for h in get_children():
		remove_child(h)
		h.queue_free()
	_grupos.clear()
	var cache := OptimizarMapa.asegurar_cache(datos)
	var n := 0
	for g: Dictionary in cache["grupos"]:
		n += _crear_grupo(g)
	return n


func _obj(uid: String) -> Dictionary:
	for o: Dictionary in datos.get("objetos", []):
		if str(o.get("uid", "")) == uid:
			return o
	return {}


func _crear_grupo(g: Dictionary) -> int:
	var id := str(g["modelo"])
	var rec: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Recursos") if Engine.get_main_loop() is SceneTree else null
	if rec != null and rec.has_method("luz_modelo") and not (rec.call("luz_modelo", id) as Dictionary).is_empty():
		return 0   # antorchas, velas y braseros: llevan llama y luz propias, no se agrupan
	if not _partes.has(id):
		var partes: Array = []
		var raiz := mundo.call("crear_modelo", id) as Node3D
		_recoger(raiz, Transform3D.IDENTITY, partes)
		raiz.free()
		_partes[id] = partes
	var partes2: Array = _partes[id]
	var tr: Array = []
	var vivos: Array = []
	for uid: Variant in g["uids"]:
		if _sacados.has(str(uid)):
			continue
		var o := _obj(str(uid))
		if o.is_empty():
			continue
		var p: Array = o.get("pos", [0, 0, 0])
		var b := Basis(Vector3.UP, deg_to_rad(float(o.get("rot", 0.0)))) * Basis.from_scale(Vector3.ONE * float(o.get("esc", 1.0)))
		tr.append(Transform3D(b, Vector3(float(p[0]), float(p[1]), float(p[2]))))
		vivos.append(str(uid))
	if tr.size() < 2:
		for u: String in vivos:
			_mostrar_individual(u, true)
		return 0
	var raiz2 := Node3D.new()
	for parte: Dictionary in partes2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = parte["malla"]
		mm.instance_count = tr.size()
		for j in tr.size():
			mm.set_instance_transform(j, (tr[j] as Transform3D) * (parte["xf"] as Transform3D))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.visibility_range_end = 160.0
		raiz2.add_child(mmi)
	add_child(raiz2)
	_grupos["%s|%d|%d" % [id, int(g["cx"]), int(g["cz"])]] = raiz2
	for u: String in vivos:
		_mostrar_individual(u, false)
	return tr.size()


func _recoger(n: Node, xf: Transform3D, partes: Array) -> void:
	var local := xf
	if n is Node3D:
		local = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and partes.size() < 8:
		partes.append({"malla": (n as MeshInstance3D).mesh, "xf": local})
	for h in n.get_children():
		_recoger(h, local, partes)


func _mostrar_individual(uid: String, v: bool) -> void:
	var n: Node3D = mundo.call("nodo_de", "objetos", uid)
	if n == null:
		return
	for h in n.get_children():
		if h is Node3D and not (h is StaticBody3D) and not (h is Light3D):
			(h as Node3D).visible = v


## Un objeto se toca o se mueve: sale de su grupo y vuelve a verse como nodo propio. Devuelve true si estaba agrupado.
func sacar(uid: String) -> bool:
	if _sacados.has(uid):
		return false
	var o := _obj(uid)
	if o.is_empty():
		return false
	_sacados[uid] = true
	var cache := OptimizarMapa.asegurar_cache(datos)
	for g: Dictionary in cache["grupos"]:
		if (g["uids"] as Array).has(uid):
			var k := "%s|%d|%d" % [str(g["modelo"]), int(g["cx"]), int(g["cz"])]
			if _grupos.has(k):
				(_grupos[k] as Node).queue_free()
				_grupos.erase(k)
			_crear_grupo(g)
			_mostrar_individual(uid, true)
			return true
	return false


func num_grupos() -> int:
	return _grupos.size()
