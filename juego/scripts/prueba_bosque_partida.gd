extends Node
## En partida (-- --demo): el master elige un árbol del bosque con Mover, lo mueve y lo borra con Supr; lo último siempre se envía.
const GEN := preload("res://scripts/mundo/generador.gd")
var _main: Node
var _fallos := 0


func _ok(c: bool, m: String) -> void:
	if not c:
		_fallos += 1
	print(("OK    " if c else "FALLO ") + m)


func _ready() -> void:
	_main = load("res://escenas/main.tscn").instantiate()
	add_child(_main)
	await get_tree().create_timer(3.0).timeout
	var res: Dictionary = GEN.generar(7, {"ancho": 128, "alto": 128, "bosque": 1.0})
	_main.datos["ancho"] = 128
	_main.datos["alto"] = 128
	_main.datos["mundo"] = {"terreno": res["terreno"], "caminos": res["caminos"], "bosque": res["bosque"], "lugares": res["lugares"]}
	_main._aplicar_mundo()
	await get_tree().create_timer(4.0).timeout
	var m: Node = _main.mundo
	var v: Node = m._bosque
	v._revisar(Vector3(64, 5, 64))
	v.cargar_ahora()
	await get_tree().create_timer(1.0).timeout
	var a: Array = []
	for k: Vector2i in v._chunks:
		var it: PackedFloat32Array = v._chunks[k].items
		if v._chunks[k].cerca and it.size() >= 6:
			a = [it[0], it[1]]
			break
	_ok(not a.is_empty(), "hay árboles cerca")
	_main._al_elegir_herramienta("gizmo")
	var h: Dictionary = v.elegir(Vector3(a[0], 120, a[1]), Vector3.DOWN, 300.0)
	_ok(not h.is_empty(), "el rayo lo toca")
	_main.mesa.planta_elegida.emit(h)
	await get_tree().create_timer(0.3).timeout
	var objs: Array = _main.datos["mundo"]["objetos"]
	var g: Dictionary = _main.mesa.gizmo_seleccion()
	_ok(objs.size() == 1 and str(g.get("uid", "")) == str(objs[0]["uid"]), "pasa a objeto y lleva el gizmo")
	_ok((_main.datos["mundo"]["bosque"]["limpio"] as Array).size() == 1, "y queda apuntado en el bosque")
	var n: Node3D = g["nodo"]
	n.position.x += 3.0
	_main.mesa._al_gizmo_terminado([n], [])
	_ok(absf(float(objs[0]["pos"][0]) - float(h["x"]) - 3.0) < 0.05, "se mueve y se guarda")
	_ok(_main._mundo_pend, "el segundo cambio seguido queda pendiente de enviar")
	var t: float = _main._mundo_envio
	await get_tree().create_timer(2.4).timeout
	_ok(not _main._mundo_pend and _main._mundo_envio > t, "y se envía")
	var ev := InputEventKey.new()
	ev.keycode = KEY_DELETE
	ev.pressed = true
	get_viewport().gui_release_focus()
	Input.parse_input_event(ev)
	await get_tree().create_timer(0.5).timeout
	_ok((_main.datos["mundo"]["objetos"] as Array).is_empty() and m.nodo_de("objetos", str(g["uid"])) == null, "Supr lo borra")
	print("FIN fallos=%d" % _fallos)
	get_tree().quit(_fallos)
