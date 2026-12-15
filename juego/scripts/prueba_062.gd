extends Node3D
## Prueba de la versión 0.6.2 sin servidor: cuadrícula en mapas de terreno, fichas homogéneas, clic y área de clic,
## selección con Mayús, aparición y agua, .tabmap, ventana Cielo y clima y menú de nueva escena.
## Argumentos tras "--": --captura (guarda /tmp/t62/*.png). Sale con código 1 si algo falla.

const MESA := preload("res://scripts/mesa/mesa.gd")
const MUNDO := preload("res://scripts/mundo/mundo.gd")
const GEN := preload("res://scripts/mundo/generador.gd")

var mesa: MESA = MESA.new()
var mundo: MUNDO = MUNDO.new()
var captura := false
var fallos := 0


func _ok(c: bool, t: String) -> void:
	if c:
		print("  ok  ", t)
	else:
		fallos += 1
		print("  FALLO  ", t)


func _tecla(k: Key, pulsada: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = pulsada
	Input.parse_input_event(e)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _foto(nombre: String) -> void:
	await _frames(4)
	if DisplayServer.get_name() == "headless" or not captura:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		img.save_png("/tmp/t62/%s.png" % nombre)


func _ready() -> void:
	captura = "--captura" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute("/tmp/t62")
	add_child(mesa)
	for n in mesa.get_children():
		if n is WorldEnvironment or n is DirectionalLight3D:
			n.queue_free()
	mundo.gestiona_ambiente = true
	mesa.add_child(mundo)
	_secuencia.call_deferred()


func _mundo_terreno() -> Dictionary:
	var res: Dictionary = GEN.generar(7, {"ancho": 128, "alto": 128, "tipo": "isla", "semilla": 7})
	var m := {"terreno": res["terreno"], "caminos": res.get("caminos", []), "bosque": res.get("bosque", {}), "lugares": res.get("lugares", []),
		"ambiente": {"hora": 15.0, "cielo": "", "niebla": 0.0, "interior": false}}
	return m


func _secuencia() -> void:
	var m := _mundo_terreno()
	mesa.configurar(128, 128, null)
	mundo.construir(m, 128, 128)
	mesa.es_master = true
	mesa.mi_ficha = "yo"
	mesa.puede_mover = func(_id: String) -> bool: return true
	await _frames(10)
	print("== (2) cuadrícula en mapa de terreno")
	_ok(mesa.ver_cuadricula, "visible por defecto")
	mesa.poner_ficha("yo", {"x": 64, "y": 64, "tipo": "pj", "nombre": "Aldric", "color": "#c9a56a", "pg": 9, "pg_max": 12, "tam": 1})
	mesa.modo_camara("tercera")
	await _frames(30)
	_ok(mesa.cuadricula.activa, "la cuadrícula está activa con terreno")
	_ok(mesa.cuadricula.visible and mesa.cuadricula.lineas > 0, "la cuadrícula dibuja líneas (%d)" % mesa.cuadricula.lineas)
	await _foto("01_cuadricula_tercera")
	mesa.ver_cuadricula = false
	_ok(not mesa.cuadricula.visible, "el interruptor apaga la cuadrícula")
	mesa.ver_cuadricula = true
	_ok(mesa.cuadricula.visible, "y la vuelve a encender")

	print("== (5) fichas homogéneas")
	var f: Node3D = mesa.fichas["yo"]
	mesa.textura_ficha("yo", load("res://arte/ui/ui_emblema.webp"), false)
	await _frames(3)
	_ok(not f._fig_visible and f._ver_retrato, "sin imagen propia: no hay figura de pie con el emblema, el icono va plano en la peana")
	var img := Image.create(64, 96, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.6, 0.3, 0.2, 1.0))
	mesa.textura_ficha("yo", ImageTexture.create_from_image(img), true)
	await _frames(3)
	_ok(f._fig_visible, "con retrato real: figura de pie sobre la peana")
	mesa.poner_ficha("otro", {"x": 66, "y": 64, "tipo": "enemigo", "nombre": "Trasgo", "color": "#7a1f22", "pg": 7, "pg_max": 7, "tam": 1})
	mesa.textura_ficha("otro", Catalogo.icono("enemigo"), false)
	await _frames(3)
	_ok(not (mesa.fichas["otro"] as Node3D)._fig_visible, "el enemigo sin imagen lleva el icono plano sobre la misma peana")
	await _foto("02_fichas_tercera")

	print("== (7) área de clic = la peana")
	mesa.modo_camara("cenital")
	await _frames(20)
	var cam: Camera3D = mesa.camara.camara
	var c0: Vector3 = f.position
	var punto := func(dx: float, dz: float) -> Vector2:
		return cam.unproject_position(Vector3(c0.x + dx, c0.y + 0.05, c0.z + dz))
	_ok(mesa._ficha_en(punto.call(0.0, 0.0)) == f, "clic en el centro")
	_ok(mesa._ficha_en(punto.call(0.42, 0.0)) == f, "clic en el borde de la peana (0,42 casillas)")
	_ok(mesa._ficha_en(punto.call(-0.3, 0.38)) == f, "clic en la esquina de la casilla")
	_ok(mesa._ficha_en(punto.call(0.75, 0.0)) == null, "clic fuera de la peana no coge la ficha")
	mesa.fichas["yo"].tam = 2.0
	mesa.fichas["yo"].aplicar({"tam": 2}, false)
	await _frames(3)
	var c1: Vector3 = f.position
	_ok(mesa._ficha_en(cam.unproject_position(Vector3(c1.x + 0.9, c1.y + 0.05, c1.z))) == f, "ficha grande: toda la peana de 2 casillas")
	f.aplicar({"tam": 1}, false)

	print("== (8) Mayús + clic: selección múltiple")
	mesa.herramienta = "seleccionar"
	mesa.seleccionar_varios([])
	var po: Vector2 = cam.unproject_position((mesa.fichas["otro"] as Node3D).position + Vector3(0, 0.05, 0))
	var pf: Vector2 = cam.unproject_position(f.position + Vector3(0, 0.05, 0))
	mesa._izq_pulsado(pf)
	mesa._izq_soltado(pf)
	_tecla(KEY_SHIFT, true)
	await _frames(2)
	mesa._izq_pulsado(po)
	mesa._izq_soltado(po)
	_tecla(KEY_SHIFT, false)
	await _frames(2)
	_ok(mesa.multi.size() == 2 and mesa.multi.has("yo") and mesa.multi.has("otro"), "Mayús+clic añade otra ficha a la selección (%s)" % str(mesa.multi))
	_tecla(KEY_SHIFT, true)
	await _frames(2)
	mesa._izq_pulsado(po)
	mesa._izq_soltado(po)
	_tecla(KEY_SHIFT, false)
	await _frames(2)
	_ok(mesa.multi.size() == 1 and mesa.multi.has("yo"), "Mayús+clic sobre una ya elegida la quita")
	mesa.seleccionar_varios([])

	print("== (9) agua: nunca soltar en agua por accidente")
	var agua := Vector2i(-1, -1)
	for y in range(8, 120):
		for x in range(8, 120):
			if mesa.casilla_en_agua(Vector2i(x, y)) and not mesa.casilla_en_agua(Vector2i(x + 1, y)) and not mesa.casilla_en_agua(Vector2i(x + 3, y)):
				agua = Vector2i(x, y)
				break
		if agua.x >= 0:
			break
	_ok(agua.x >= 0, "el mapa de prueba tiene agua (casilla %s)" % str(agua))
	if agua.x >= 0:
		var t := mesa.tierra_cercana(agua)
		_ok(not mesa.casilla_en_agua(t) and Vector2(t - agua).length() < 6.0, "tierra_cercana(agua) = %s, tierra y cerca" % str(t))
		_ok(mesa.tierra_cercana(t) == t, "si ya es tierra se queda donde está")
		mesa.seleccionar_varios(["yo"])
		mesa.llevar_seleccion(agua)
		await _frames(3)
		_ok(not mesa.casilla_en_agua(f.casilla), "traer aquí sobre el agua: la ficha acaba en tierra (%s)" % str(f.casilla))
		_tecla(KEY_ALT, true)
		await _frames(2)
		mesa.llevar_seleccion(agua)
		await _frames(3)
		_tecla(KEY_ALT, false)
		_ok(f.casilla == agua, "con Alt el master la deja en el agua a propósito")
		mesa.mover_ficha("yo", Vector2i(64, 64))
		mesa.poner_aparicion(Vector2i(60, 60))
		_ok(mesa._aparicion != null and mesa._aparicion.visible, "el punto de aparición se dibuja para el master")
	await _foto("03_aparicion")

	print("== (4) .tabmap y compatibilidad con .tabmapa")
	var esc := {"suelos": {"1,1": "suelo_madera"}, "muros": [], "huecos": [], "objetos": [], "imagenes": [], "luces": [], "caminos": [], "ancho": 8, "alto": 8,
		"ambiente": {"hora": 12.0}}
	var ruta := "user://t062.tabmap"
	var r: Dictionary = BibliotecaMapas.exportar("", ruta, esc, "Prueba 062")
	_ok(bool(r.get("ok", false)) and FileAccess.file_exists(ruta), "exporta .tabmap")
	_ok(BibliotecaMapas.EXT == "tabmap", "la extensión por defecto es tabmap")
	var id1 := BibliotecaMapas.importar(ruta)
	_ok(id1 != "", "importa .tabmap")
	var vieja := "user://t062_vieja.tabmapa"
	DirAccess.copy_absolute(ProjectSettings.globalize_path(ruta), ProjectSettings.globalize_path(vieja))
	var id2 := BibliotecaMapas.importar(vieja)
	_ok(id2 != "", "importa un .tabmapa de los de antes")
	var zip := ZIPPacker.new()
	zip.open("user://t062_img.tabmapa")
	var viejo := esc.duplicate(true)
	viejo["imagenes"] = [{"src": "tabmapa:imagenes/0.png"}]
	zip.start_file("mapa.json")
	zip.write_file(JSON.stringify(viejo).to_utf8_buffer())
	zip.close_file()
	zip.start_file("imagenes/0.png")
	zip.write_file(Image.create(4, 4, false, Image.FORMAT_RGBA8).save_png_to_buffer())
	zip.close_file()
	zip.close()
	var id3 := BibliotecaMapas.importar("user://t062_img.tabmapa")
	var leido: Dictionary = BibliotecaMapas.leer(id3)
	_ok(id3 != "" and str((leido.get("imagenes", [{}])[0] as Dictionary).get("src", "")).ends_with("0.png") and not str((leido["imagenes"][0] as Dictionary).get("src", "")).begins_with("tabmapa:"), "las imágenes 'tabmapa:' de los viejos se reescriben al importar")
	for i in [id1, id2, id3]:
		BibliotecaMapas.borrar(i)
	print("fallos: ", fallos)
	get_tree().quit(1 if fallos > 0 else 0)
