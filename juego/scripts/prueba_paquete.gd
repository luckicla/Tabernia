extends Node3D
## Prueba del paquete de ChatGPT: taberna con objetos y luces nuevos, suelo y muro con materiales nuevos, cielo nuevo,
## 6 criaturas animadas y el dragón anciano. Comprueba animaciones, colores raros (negro, rosa, cian) y mide la CPU por fotograma.
## CPU del código sin rasterizar (llvmpipe falsea el reloj): godot --headless --path juego res://escenas/prueba_paquete.tscn -- --fotogramas=300
##   xvfb-run -a godot --path juego res://escenas/prueba_paquete.tscn --rendering-driver opengl3 --resolution 640x360 -- --recursos=<recursos.pck> [--calidad=baja|alta] [--captura] [--fotogramas=300]
## Calidad "baja" (por defecto) = perfil N95: escala 3D 0,6, sin sombras, sin glow, texturas de 512, pocas luces.
## Escribe líneas OK / FALLO y capturas /tmp/paq_*.png. Sale con FIN fallos=N.

const Criatura3D := preload("res://scripts/comun/criatura3d.gd")
const M2U := 1.0 / 1.5

var fallos := 0
var baja := true
var criaturas: Array = []
var camara: Camera3D


func _ok(texto: String, cond: bool) -> void:
	print("%s %s" % ["OK   " if cond else "FALLO", texto])
	if not cond:
		fallos += 1


func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + k + "="):
			return a.substr(k.length() + 3)
	return d


func _ready() -> void:
	baja = _arg("calidad", "baja") != "alta"
	Recursos.calidad_alta = not baja
	if baja:
		get_viewport().scaling_3d_scale = 0.6
	_ejecutar.call_deferred()


func _ejecutar() -> void:
	await get_tree().process_frame
	_ok("hay paquete de recursos con el contenido nuevo", Recursos.disponible() and Recursos.criaturas().size() >= 40)
	_ok("categorías de objetos nuevas", Recursos.categorias_modelos().has("dormitorio") and Recursos.categorias_modelos().has("criaturas"))
	_ok("materiales especiales", Recursos.categorias_materiales().has("especial") and Recursos.materiales("especial").size() >= 10)
	_ok("cielos y fondos nuevos", Recursos.cielos().size() >= 12 and Recursos.fondos().size() == 12 and Recursos.fondo("taberna") != null)
	_ok("cielo(atardecer_naranja)", Recursos.cielo("atardecer_naranja") != null)
	_ok("relación con el bestiario", Recursos.criatura_de_bestiario("goblin-warrior").get("modelo", "") == "trasgo")
	_ok("el dragón adulto usa el anciano", Recursos.criatura_de_bestiario("adult-red-dragon").get("modelo", "") == "dragon_rojo_anciano")
	_montar()
	await _esperar(30)
	_comprobar_animaciones()
	await _acciones()
	await _medir()
	if "--captura" in OS.get_cmdline_user_args():
		await _capturas()
	print("FIN fallos=", fallos)
	get_tree().quit()


func _esperar(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _colocar(id: String, pos: Vector3, rot := 0.0, esc := 1.0) -> Node3D:
	var n := Recursos.instanciar(id)
	if n == null:
		_ok("existe el modelo " + id, false)
		return null
	n.position = pos
	n.rotation_degrees.y = rot
	n.scale = Vector3.ONE * M2U * esc
	add_child(n)
	var luz := Recursos.luz_modelo(id)
	if not luz.is_empty():
		var l := OmniLight3D.new()
		l.position = pos + (Vector3(luz["offset"][0], luz["offset"][1], luz["offset"][2]) * M2U * esc)
		l.light_color = Color(luz["color"])
		l.light_energy = float(luz["energia"])
		l.omni_range = float(luz["radio"])
		l.shadow_enabled = false
		add_child(l)
	return n


func _montar() -> void:
	# cielo y luz
	var we := WorldEnvironment.new()
	var env := Recursos.cielo("atardecer_naranja")
	if env != null:
		env = env.duplicate()
		env.ambient_light_energy = 0.7
		env.glow_enabled = false
		we.environment = env
	add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-50, -30, 0)
	sol.light_energy = 0.8
	sol.shadow_enabled = not baja
	add_child(sol)
	# suelo y muro con materiales nuevos
	var suelo := MeshInstance3D.new()
	var bs := BoxMesh.new()
	bs.size = Vector3(26, 0.1, 16)
	suelo.mesh = bs
	suelo.position = Vector3(0, -0.05, 0)
	suelo.material_override = Recursos.material("tablones_de_madera_oscura_v1")
	_ok("material de suelo nuevo", suelo.material_override != null)
	add_child(suelo)
	var muro := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(26, 3.0, 0.3)
	muro.mesh = bm
	muro.position = Vector3(0, 1.5, -8)
	var mm := (Recursos.material("ladrillo_viejo_v1") as BaseMaterial3D).duplicate() as BaseMaterial3D
	mm.uv1_triplanar = true  # la caja del muro no tiene UV por metros: en el mundo real lo hace mundo.gd
	mm.uv1_world_triplanar = true
	muro.material_override = mm
	_ok("material de muro nuevo", muro.material_override != null)
	add_child(muro)
	# taberna (lado izquierdo)
	_colocar("barra_de_bar_v1", Vector3(-9, 0, -6.5))
	_colocar("estanteria_de_botellas_v1", Vector3(-6.2, 0, -7.4))
	_colocar("mesa_larga_v1", Vector3(-8, 0, -2))
	_colocar("banco_v1", Vector3(-8, 0, -0.9))
	_colocar("silla_v1", Vector3(-6.2, 0, -2), 90)
	_colocar("silla_v1", Vector3(-9.8, 0, -2), -90)
	_colocar("jarras_v1", Vector3(-8, 0.55, -2))
	_colocar("barril_v1", Vector3(-11.5, 0, -6.5))
	_colocar("tonel_con_grifo_v1", Vector3(-11.5, 0, -4.5))
	_colocar("cajas_v1", Vector3(-4.2, 0, -6.8))
	_colocar("cofre_cerrado_v1", Vector3(-4.5, 0, -4.5), 20)
	_colocar("cama_sencilla_v2", Vector3(-11, 0, 1.5), 90)
	_colocar("candelabro_v1", Vector3(-6.0, 0, -4.2))
	_colocar("brasero_v1", Vector3(-3.5, 0, -2.5))
	_colocar("farol_de_pared_v1", Vector3(-9, 1.3, -7.7))
	# 6 criaturas animadas en fila + dragón anciano al fondo
	var lista := [["trasgo", 1], ["ogro", 1], ["lobo", 2], ["esqueleto_guerrero", 1], ["grifo", 1], ["mago", 2]]
	var x := -1.5
	for c in lista:
		var cr := Criatura3D.new()
		add_child(cr)
		var ok: bool = cr.poner(c[0], c[1])
		_ok("criatura %s v%d cargada (%d casillas)" % [c[0], c[1], cr.tam_casillas], ok)
		cr.position = Vector3(x, 0, 2.0 if cr.tam_casillas == 1 else 1.4)
		x += 1.6 if cr.tam_casillas == 1 else 2.4
		criaturas.append(cr)
	var dr := Criatura3D.new()
	add_child(dr)
	_ok("dragón rojo anciano cargado", dr.poner("dragon_rojo_anciano", 1))
	dr.position = Vector3(6.5, 0, -2.5)
	dr.rotation_degrees.y = -30
	criaturas.append(dr)
	# cámara
	camara = Camera3D.new()
	camara.fov = 55
	camara.position = Vector3(0, 6.5, 11)
	add_child(camara)
	camara.look_at(Vector3(-1, 0.6, -1.5))
	camara.make_current()
	# alguna criatura anda y otra corre
	criaturas[1].mover(1.0)
	criaturas[2].mover(5.0)
	criaturas[4].en_vuelo = true
	criaturas[4].mover(0.0)


func _comprobar_animaciones() -> void:
	for c in criaturas:
		var a: AnimationPlayer = c._anim
		_ok("%s tiene animador y reposo" % c.id_criatura, a != null and c.tiene_animacion("reposo"))
		if a != null:
			_ok("%s reproduce %s" % [c.id_criatura, a.current_animation], a.is_playing() and a.current_animation != "")
	var d = criaturas.back()
	for n in ["rugir", "aliento_fuego", "aterrizar", "volar", "planear"]:
		_ok("el dragón anciano tiene " + n, d.tiene_animacion(n))
	_ok("grifo vuela con en_vuelo", criaturas[4]._anim.current_animation == "volar")
	_ok("ogro anda y lobo corre", criaturas[1]._anim.current_animation == "andar" and criaturas[2]._anim.current_animation == "correr")


func _acciones() -> void:
	var c = criaturas[0]
	var pos0: float = c._anim.current_animation_position
	await _esperar(20)
	var avanza: bool = absf(c._anim.current_animation_position - pos0) > 0.001 or c._anim.current_animation_position < pos0
	_ok("la animación avanza", avanza)
	c.atacar()
	await _esperar(3)
	_ok("atacar suena", c._anim.current_animation.begins_with("atacar"))
	await get_tree().create_timer(c._anim.current_animation_length + 0.6).timeout
	_ok("tras atacar vuelve a reposo", c._anim.current_animation == "reposo")
	c.estado(0.6)
	await _esperar(3)
	_ok("bajar PG anima recibir_golpe", c._anim.current_animation == "recibir_golpe")
	await get_tree().create_timer(c._anim.current_animation_length + 0.6).timeout
	c.estado(0.0)
	await _esperar(3)
	_ok("a 0 PG muere", c.muerta and c._anim.current_animation == "morir")
	await get_tree().create_timer(c._anim.current_animation_length + 0.3).timeout
	_ok("se queda tumbada", c.muerta and c._anim.assigned_animation == "morir")
	c.estado(0.5)
	await _esperar(5)
	_ok("si suben los PG se levanta", not c.muerta and c._anim.current_animation == "reposo")
	var d = criaturas.back()
	d.animar("rugir")
	await _esperar(3)
	_ok("el dragón ruge", d._anim.current_animation == "rugir")


func _medir() -> void:
	var n := int(_arg("fotogramas", "240"))
	var suma_proc := 0.0
	var suma_prep := 0.0
	var peor := 0.0
	var t0 := Time.get_ticks_usec()
	for i in n:
		await get_tree().process_frame
		var p := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var f := RenderingServer.get_frame_setup_time_cpu()
		suma_proc += p
		suma_prep += f
		peor = maxf(peor, p + f)
	var total := (Time.get_ticks_usec() - t0) / 1000.0 / n
	print("CPU por fotograma (calidad %s): proceso medio %.2f ms, preparación de dibujo media %.2f ms, suma peor %.2f ms; reloj total %.1f ms/fot (incluye rasterizado por software)" % [
		"baja" if baja else "alta", suma_proc / n, suma_prep / n, peor, total])
	print("Dibujo: %d llamadas, %d objetos, %d primitivas, memoria estática %.0f MB, memoria de texturas %.0f MB" % [
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0])
	if DisplayServer.get_name() == "headless":  # con xvfb el tiempo de proceso incluye el rasterizado por software y no vale
		_ok("CPU del código por fotograma por debajo de 33 ms", suma_proc / n + suma_prep / n < 33.0)


func _foto(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("/tmp/paq_%s.png" % nombre)
	# colores raros: negro casi total, rosa (magenta) y cian
	var negro := 0
	var rosa := 0
	var cian := 0
	var total := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			total += 1
			if c.r < 0.02 and c.g < 0.02 and c.b < 0.02:
				negro += 1
			elif c.r > 0.8 and c.g < 0.25 and c.b > 0.8:
				rosa += 1
			elif c.r < 0.25 and c.g > 0.8 and c.b > 0.8:
				cian += 1
	print("   %s: negro %.1f %%, rosa %.2f %%, cian %.2f %%" % [nombre, 100.0 * negro / total, 100.0 * rosa / total, 100.0 * cian / total])
	_ok("%s sin rosa ni cian" % nombre, rosa * 200 < total and cian * 200 < total)


func _capturas() -> void:
	var vistas := {
		"general": [Vector3(0, 6.5, 11), Vector3(-1, 0.6, -1.5)],
		"taberna": [Vector3(-6, 3.2, 2.5), Vector3(-8, 0.6, -4)],
		"criaturas": [Vector3(0.5, 2.0, 6.5), Vector3(0.8, 0.7, 2)],
		"dragon": [Vector3(5.0, 3.5, 4.5), Vector3(6.5, 1.0, -2.5)],
	}
	for k in vistas:
		camara.position = vistas[k][0]
		camara.look_at(vistas[k][1])
		await _esperar(8)
		await _foto(k)
