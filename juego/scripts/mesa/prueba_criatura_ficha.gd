extends Node3D
## Comprueba que cada criatura 3D está de pie ENCIMA de su ficha: centrada, con los pies en la superficie de la peana y a su tamaño.
## xvfb-run -a godot --path juego escenas/prueba_criatura_ficha.tscn -- --recursos=../build/recursos.pck [--captura]   (capturas /tmp/cf_*.png)
const MESA := preload("res://scripts/mesa/mesa.gd")
var mesa: MESA = MESA.new()
var _fallos := 0
const CASOS := [["a", "trasgo", 1, 1], ["b", "arana_gigante", 2, 1], ["c", "arquero_elfico", 1, 1], ["d", "ogro", 3, 1]]


func _ready() -> void:
	add_child(mesa)
	mesa.configurar(24, 16, null)
	mesa.es_master = true
	mesa.mi_ficha = "a"
	var x := 8
	for c: Array in CASOS:
		mesa.poner_ficha(str(c[0]), {"x": x, "y": 8, "tipo": "enemigo", "nombre": str(c[1]), "color": "#7a1f22", "pg": 7, "pg_max": 7, "tam": int(c[2]),
			"criatura3d": {"id": str(c[1]), "v": int(c[3])}})
		x += 3
	_guion.call_deferred()


func _ok(c: bool, m: String) -> void:
	if not c:
		_fallos += 1
	print(("OK   " if c else "FALLO ") + m)


func _foto(n: String) -> void:
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if "--captura" in OS.get_cmdline_user_args():
		get_viewport().get_texture().get_image().save_png("/tmp/cf_%s.png" % n)


func _aabb_mundo(n: Node3D) -> AABB:
	var r := AABB()
	var primera := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var b := mi.global_transform * mi.get_aabb()
		r = b if primera else r.merge(b)
		primera = false
	return r


func _medir() -> void:
	for c: Array in CASOS:
		var f = mesa.fichas.get(str(c[0])) if "fichas" in mesa else null
		if f == null:
			_ok(false, "no existe la ficha " + str(c[0]))
			continue
		var cr: Node3D = f._criatura
		_ok(cr != null, "%s tiene criatura 3D" % c[1])
		if cr == null:
			continue
		var caja := _aabb_mundo(cr)
		var superficie: float = f.global_position.y + 0.09
		if f._peana != null:
			superficie = _aabb_mundo(f._peana).end.y
		var centro := Vector2(caja.get_center().x - f.global_position.x, caja.get_center().z - f.global_position.z)
		var huella := maxf(caja.size.x, caja.size.z)
		print("  %s: pies %.3f (superficie %.3f), centro desviado %.2f, huella %.2f de %d casillas, alto %.2f" % [c[1], caja.position.y, superficie, centro.length(), huella, int(c[2]), caja.size.y])
		_ok(absf(caja.position.y - superficie) < 0.06, "%s: los pies están en la superficie de la peana" % c[1])
		_ok(centro.length() < 0.35 * float(c[2]), "%s: centrada en la ficha" % c[1])
		_ok(huella <= float(c[2]) * 1.4 and huella >= float(c[2]) * 0.4, "%s: a la escala de la ficha" % c[1])


func _guion() -> void:
	for i in 40:
		await get_tree().process_frame
	_medir()
	mesa.modo_camara("cenital")
	mesa.camara.zoom = 9.0
	mesa.camara.objetivo = Vector3(11.0, 0, 8.5)
	await get_tree().create_timer(1.0).timeout
	await _foto("cenital")
	mesa.modo_camara("libre")
	mesa.camara.zoom = 7.0
	mesa.camara.objetivo = Vector3(11.0, 0, 8.5)
	await get_tree().create_timer(1.2).timeout
	await _foto("libre")
	mesa.modo_camara("tercera")
	await get_tree().create_timer(1.5).timeout
	await _foto("tercera")
	mesa.modo_camara("libre")
	# movimiento: la criatura sigue a la ficha
	var f = mesa.fichas["a"]
	var antes: Vector3 = _aabb_mundo(f._criatura).get_center()
	mesa.mover_ficha("a", Vector2i(8, 12))
	await get_tree().create_timer(1.5).timeout
	var despues: Vector3 = _aabb_mundo(f._criatura).get_center()
	_ok(antes.distance_to(despues) > 1.0, "la criatura sigue a la ficha al moverla")
	print("RESULTADO fallos=", _fallos)
	get_tree().quit()
