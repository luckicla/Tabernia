extends Node3D
## Bosque generado en el creador: nada sobre caminos, edificios ni suelos; elegir, mover y borrar un árbol; limpiar zona;
## tamaños naturales; caminos medievales. Con --captura guarda /tmp/bq_*.png.
const EditorMundo := preload("res://scripts/mundo/editor.gd")
const EditorPanel := preload("res://scripts/ui/editor_panel.gd")
const GEN := preload("res://scripts/mundo/generador.gd")
const ZONAS := preload("res://scripts/mundo/zonas_libres.gd")
const CAMINOS := preload("res://scripts/mundo/caminos.gd")
var editor: EditorMundo = EditorMundo.new()
var panel: EditorPanel = EditorPanel.new()
var datos: Dictionary = {}
var _fallos := 0


func _ready() -> void:
	add_child(editor)
	var capa := CanvasLayer.new()
	add_child(capa)
	capa.add_child(panel)
	datos = {"suelos": {}, "muros": [], "huecos": [], "objetos": [], "imagenes": [], "luces": [], "caminos": [],
		"ambiente": {"hora": 13.0, "cielo": "", "niebla": 0.0, "interior": false}}
	editor.abrir(datos, null, 128, 128)
	panel.vincular(editor)
	_secuencia.call_deferred()


func _ok(c: bool, m: String) -> void:
	if not c:
		_fallos += 1
	print(("OK    " if c else "FALLO ") + m)


func _espera(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _foto(n: String) -> void:
	await _espera(0.4)
	if "--captura" in OS.get_cmdline_user_args():
		get_viewport().get_texture().get_image().save_png("/tmp/bq_%s.png" % n)


func _mirar(x: float, z: float, d: float) -> void:
	editor._objetivo = Vector3(x, editor.mundo.altura_en(x, z), z)
	editor._dist = d
	editor._aplicar_camara()


func _items() -> Array:
	var r: Array = []
	var v: Node = editor.mundo._bosque
	for k: Vector2i in v._chunks:
		var it: PackedFloat32Array = v._chunks[k].items
		for i in range(0, it.size() - 5, 6):
			r.append([it[i], it[i + 1], int(it[i + 5]), it[i + 3], it[i + 4]])
	return r


func _asentar() -> void:
	await _espera(0.6)
	for i in 200:
		if editor.mundo._bosque.esta_listo() and editor.mundo._bosque._sucios.is_empty():
			break
		await _espera(0.05)
	await _espera(0.7)


func _secuencia() -> void:
	var res: Dictionary = GEN.generar(7, {"ancho": 128, "alto": 128, "bosque": 1.0})
	editor.aplicar_generado(res)
	await _espera(2.0)
	var v: Node = editor.mundo._bosque
	_ok(v != null and v.disponible(), "hay bosque generado")
	editor._poner_vista("3d")
	if "--captura" in OS.get_cmdline_user_args():
		panel.hide()
		for w in Ventana.todas():
			w.hide()
	_mirar(64, 64, 60)
	await _asentar()
	var todos := _items()
	var arboles := todos.filter(func(a: Array) -> bool: return a[2] == 0)
	print("      árboles %d, rocas %d, caminos %d" % [arboles.size(), todos.size() - arboles.size(), datos["caminos"].size()])
	_ok(arboles.size() > 50, "con árboles de sobra")
	await _foto("1_general")
	# tamaños
	var mal := []
	for id: String in v._ids[0] + v._ids[1]:
		var t: Vector3 = v._medida[id] * v._fac[id]
		var lado := maxf(t.y, maxf(t.x, t.z))
		if (id in v._ids[0] and (t.y < 4.4 or t.y > 11.0)) or (id in v._ids[1] and (lado < 0.69 or lado > 3.1)):
			mal.append("%s %.2f" % [id, lado])
	_ok(mal.is_empty(), "árboles de 4,5 a 11 m y rocas de 0,7 a 3 m (%s)" % [mal])
	print("      ", v._comunes, v._nevados, v._muertos, v._ids[1])
	# camino nuevo por el medio de lo más denso
	var c: Array = arboles[arboles.size() / 2]
	editor.p_calle_tipo = "camino"
	editor._calle_pts = [[c[0] - 14.0, c[1] - 4.0], [c[0], c[1]], [c[0] + 12.0, c[1] + 6.0]]
	editor._terminar_calle()
	# y un suelo y un muro cerca
	var s: Array = arboles[arboles.size() / 4]
	for y in 5:
		for x in 5:
			datos["suelos"]["%d,%d" % [int(s[0]) - 2 + x, int(s[1]) - 2 + y]] = "suelo_madera"
	editor.mundo.actualizar_parte("suelos")
	await _asentar()
	var z := ZONAS.new()
	z.caminos(datos["caminos"], 0.5)
	z.suelos(datos["suelos"])
	z.rios(editor.terreno().rios, 1.0)
	var encima := _items().filter(func(a: Array) -> bool: return not z.libre(a[0], a[1]))
	_ok(encima.is_empty(), "nada sobre caminos, ríos ni suelos (%d)" % encima.size())
	_ok(_items().size() < todos.size() and _items().size() > todos.size() / 2, "y el resto del bosque sigue (%d de %d)" % [_items().size(), todos.size()])
	_mirar(c[0], c[1], 22)
	await _espera(1.0)
	await _foto("2_camino")
	# elegir un árbol con el ratón
	editor.elegir_herramienta("seleccionar")
	var a: Array = []
	for q: Array in _items():
		if q[2] == 0 and Vector2(q[0] - c[0], q[1] - c[1]).length() < 14.0:
			var pie := Vector3(q[0], editor.mundo.altura_en(q[0], q[1]) + 1.8, q[1])
			var mp := editor._cam.unproject_position(pie)
			var h: Dictionary = editor.mundo.planta_en(editor._cam.project_ray_origin(mp), editor._cam.project_ray_normal(mp))
			if not h.is_empty() and absf(h["x"] - q[0]) < 0.01 and absf(h["z"] - q[1]) < 0.01:
				a = [q, mp]
				break
	_ok(not a.is_empty(), "el rayo encuentra un árbol")
	if not a.is_empty():
		var n0 := _items().size()
		_ok(editor.elegir_planta(a[1]), "clic: el árbol se elige")
		await _asentar()
		var o: Dictionary = datos["objetos"][-1]
		_ok(editor.sel_tipo == "objetos" and _items().size() == n0 - 1, "pasa a objeto y solo desaparece él (%d a %d)" % [n0, _items().size()])
		_ok(absf(float(o["pos"][0]) - a[0][0]) < 0.02 and editor.mundo.es_planta(o["modelo"]), "en su sitio y con su modelo (%s esc %s)" % [o["modelo"], o["esc"]])
		await _foto("3_elegido")
		editor.borrar()
		_ok(datos["objetos"].is_empty(), "se borra")
		editor.deshacer()
		_ok(datos["objetos"].size() == 1, "deshacer lo devuelve")
		editor.deshacer()
		_ok(datos["objetos"].is_empty() and (datos["bosque"].get("limpio", []) as Array).is_empty(), "y otra vez: vuelve al bosque")
		await _espera(1.5)
		await _asentar()
		_ok(_items().size() == n0, "el bosque está como antes")
	# de cerca, con una persona de 1,8 m para comparar
	if "--captura" in OS.get_cmdline_user_args():
		var mi := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.height = 1.2
		cm.radius = 0.25
		mi.mesh = cm
		add_child(mi)
		mi.position = Vector3(c[0] + 2.0, editor.mundo.altura_en(c[0] + 2.0, c[1] + 3.0) + 0.6, c[1] + 3.0)
		editor._pitch = 0.3
		_mirar(c[0] + 2.0, c[1] + 3.0, 13)
		await _foto("6_escala")
		mi.queue_free()
	# limpiar zona
	editor.p_veg_radio = 8.0
	editor._veg_estampar(Vector2(c[0], c[1]), true)
	editor._veg_estampar(Vector2(c[0] + 1.0, c[1]), true)
	editor._veg_estampar(Vector2(c[0], c[1]), true)
	await _asentar()
	var dentro := _items().filter(func(q: Array) -> bool: return Vector2(q[0] - c[0], q[1] - c[1]).length() < 7.9)
	_ok(dentro.is_empty(), "limpiar zona la deja vacía (%d)" % dentro.size())
	_ok(datos["bosque"]["limpio"].size() == 2, "sin repetir círculos (%d)" % datos["bosque"]["limpio"].size())
	var copia: Dictionary = JSON.parse_string(JSON.stringify(datos))
	_ok(copia["bosque"]["limpio"].size() == 2, "y se guarda con el mapa")
	# plantas pintadas con pincel
	editor.p_veg_modelos = ["roca_grande_v1"]
	editor.p_veg_radio = 3.0
	editor._veg_estampar(Vector2(c[0], c[1]), false)
	await _espera(0.5)
	var ex: Node = editor.extras
	var n1: int = ex.total_instancias()
	_ok(n1 > 0, "pincel: %d rocas" % n1)
	var he := {}
	for i in range(0, ex.grupos["roca_grande_v1"]["arr"].size(), 6):
		var ar: PackedFloat32Array = ex.grupos["roca_grande_v1"]["arr"]
		he = ex.elegir(Vector3(ar[i], 80, ar[i + 1]), Vector3.DOWN, 200.0)
		if not he.is_empty():
			break
	_ok(not he.is_empty(), "lo pintado también se puede elegir")
	if not he.is_empty():
		editor.mundo.planta_a_objeto(he, "ox1")
		_ok(ex.total_instancias() == n1 - 1 and datos["objetos"].size() == 1, "y pasa a objeto")
	editor._veg_estampar(Vector2(c[0], c[1]), true)
	_ok(ex.total_instancias() == 0 and datos["objetos"].is_empty(), "limpiar quita lo pintado y las rocas sueltas")
	await _foto("4_limpio")
	# caminos
	print("== caminos")
	var ids: Array = editor.mundo.catalogo_materiales("camino").map(func(e: Dictionary) -> String: return e["id"])
	_ok(not ids.is_empty() and ids.all(func(i: String) -> bool: return not Recursos.CAMINOS_MODERNOS.has(i)), "la lista solo tiene medievales (%d)" % ids.size())
	_ok(CAMINOS.material_de("paving_stones_005", true) == "cobblestone_01" and CAMINOS.material_de("", false) == CAMINOS.MAT_CAMINO, "los viejos se cambian solos")
	editor._restaurar({"suelos": {}, "muros": [], "huecos": [], "objetos": [], "imagenes": [], "luces": [], "ambiente": datos["ambiente"],
		"caminos": [{"puntos": [[56, 50], [64, 52], [72, 50]], "mat": "paving_stones_005", "ancho": 3.0, "calle": true, "acera": true},
			{"puntos": [[56, 57], [64, 59], [72, 57]], "mat": "", "ancho": 2.5},
			{"puntos": [[56, 63], [64, 65], [72, 63]], "mat": "losas_de_plaza_v1", "ancho": 3.0, "calle": true}]})
	_ok(editor.mundo._caminos.get_child_count() == 3, "una sola cinta por camino, sin aceras")
	var arr: Array = (editor.mundo._caminos.get_child(0) as MeshInstance3D).mesh.surface_get_arrays(0)
	var pv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var pu: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var estirada := 0
	for i in range(7, pv.size(), 5):
		if absf((pu[i].y - pu[i - 5].y) * CAMINOS.TILE_M - pv[i].distance_to(pv[i - 5])) > 0.05:
			estirada += 1
	_ok(estirada == 0, "la textura no se estira a lo largo del camino (%d)" % estirada)
	_mirar(64, 58, 22)
	await _foto("5_calles")
	print("FIN fallos=%d" % _fallos)
	get_tree().quit(_fallos)
