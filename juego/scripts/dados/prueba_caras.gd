extends Node
## Hoja de comprobación de caras_dados.json: para cada tipo, cada cara de frente con el valor que el juego le da escrito encima.
## Monta el dado real (Dado.configurar) y lo orienta con la lectura del juego, así se prueba lo mismo que ve el jugador.
##   xvfb-run -a -s "-screen 0 1280x760x24" godot --path juego --rendering-driver opengl3 res://escenas/prueba_caras.tscn -- [--tipos=d6,d20] [--material=0]
## Salida: /tmp/caras_<tipo>_<material>.png

const Dado := preload("res://scripts/dados/dado.gd")
const TIPOS := ["moneda", "d3", "d4", "d6", "d6puntos", "d8", "d10", "d100", "d12", "d20", "d100esfera"]
var valores_filtro: Array = []
var ancho_vista := 0.0
const CARAS_LOGICAS := {"moneda": 2, "d3": 3, "d4": 4, "d6": 6, "d6puntos": 6, "d8": 8, "d10": 10, "d100": 10, "d12": 12, "d20": 20, "d100esfera": 100}


func _ready() -> void:
	_guion.call_deferred()


func _guion() -> void:
	var tipos: Array = TIPOS
	var mat := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tipos="):
			tipos = a.trim_prefix("--tipos=").split(",")
		elif a.begins_with("--material="):
			mat = int(a.trim_prefix("--material="))
		elif a.begins_with("--valores="):      # solo esas caras (para ampliar las dudosas)
			valores_filtro = Array(a.trim_prefix("--valores=").split(",")).map(func(v): return int(v))
		elif a.begins_with("--vista="):
			ancho_vista = float(a.trim_prefix("--vista="))
	for tipo: String in tipos:
		await _hoja(tipo, mat)
	get_tree().quit()


func _hoja(tipo: String, mat: int) -> void:
	var celda := 150
	var modelo := _dado(tipo, mat)
	var normales: Array = modelo.normales.duplicate()
	var vals: Array = modelo.valores.duplicate()
	if not valores_filtro.is_empty():
		var sel := range(vals.size()).filter(func(i): return int(vals[i]) in valores_filtro)
		sel.sort_custom(func(a, b): return valores_filtro.find(int(vals[a])) < valores_filtro.find(int(vals[b])))
		normales = sel.map(func(i): return modelo.normales[i])
		vals = sel.map(func(i): return modelo.valores[i])
	modelo.free()
	var cols := mini(10 if tipo == "d100esfera" else 5, normales.size())
	var vp := SubViewport.new()
	vp.size = Vector2i(celda, celda)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.1, 0.1, 0.12)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.75, 0.75, 0.75)
	vp.add_child(we)
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-60, 25, 0)
	vp.add_child(luz)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	var d := _dado(tipo, mat)
	vp.add_child(d)
	cam.size = 1.25 if tipo != "d100esfera" else 0.62
	if ancho_vista > 0.0:
		cam.size = ancho_vista
	cam.look_at_from_position(Vector3(0, 6, 0), Vector3.ZERO, Vector3.FORWARD)
	var rot := Label.new()
	rot.position = Vector2(4, 0)
	rot.add_theme_font_size_override("font_size", 24)
	rot.add_theme_color_override("font_color", Color.YELLOW)
	rot.add_theme_color_override("font_outline_color", Color.BLACK)
	rot.add_theme_constant_override("outline_size", 8)
	vp.add_child(rot)
	var hoja := Image.create(cols * celda, ceili(float(normales.size()) / cols) * celda, false, Image.FORMAT_RGBA8)
	for i in normales.size():
		var n: Vector3 = normales[i]
		# la cara que decide el valor, mirando a la mesa (d3 y d4) o arriba (los demás)
		var meta := Vector3.DOWN if d.modo_abajo else Vector3.UP
		if d.modo_abajo:
			# d3 y d4: se enseñan de lado y boca abajo, con la cara que decide hacia la cámara
			meta = Vector3.UP
		var b := Basis(Quaternion(n, meta)) if n.dot(meta) > -0.9999 else Basis(Vector3.RIGHT, PI)
		d.global_transform = Transform3D(b, Vector3.ZERO)
		rot.text = str(int(vals[i]))
		for k in 4:      # el SubViewport va por detrás: sin esta espera se repite la cara anterior
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var im := vp.get_texture().get_image()
		im.convert(Image.FORMAT_RGBA8)
		hoja.blit_rect(im, Rect2i(0, 0, celda, celda), Vector2i((i % cols) * celda, (i / cols) * celda))
	var ruta := "/tmp/caras_%s_%s.png" % [tipo, Dado.MATERIALES[mat]]
	hoja.save_png(ruta)
	print("hoja %s: %d caras, glb=%s" % [ruta, normales.size(), d.glb])
	vp.queue_free()


func _dado(tipo: String, mat: int) -> Dado:
	var d := Dado.new()
	d.configurar(int(CARAS_LOGICAS[tipo]), tipo == "d100", mat, true, 1.0, tipo)
	return d
