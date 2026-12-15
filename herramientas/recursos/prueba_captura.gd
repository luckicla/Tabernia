extends SceneTree

func _initialize() -> void:
	await process_frame
	var R = root.get_node("Recursos")
	print("disponible=", R.disponible(), " pck=", R.paquete_montado, " version=", R.version())
	print("cat mat=", R.categorias_materiales(), " mod=", R.categorias_modelos())
	print("n materiales muro=", R.materiales("muro").size(), " muebles=", R.modelos("muebles").size())
	print("null checks: ", R.material("no_existe"), R.modelo("no_existe"), R.miniatura("no_existe"), R.cielo("no_existe"))
	var mini = R.miniatura("gothic_bed_01")
	print("miniatura ", mini, " ", mini.get_size() if mini else null)

	var raiz := Node3D.new()
	root.add_child(raiz)
	var env: Environment = R.cielo("dia_claro")
	var we := WorldEnvironment.new()
	we.environment = env
	env.ambient_light_energy = 0.35
	env.background_energy_multiplier = 0.4
	raiz.add_child(we)

	# suelo
	var suelo := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(10, 8)
	suelo.mesh = pm
	suelo.material_override = R.material("monastery_stone_floor")
	suelo.position = Vector3(0, 0, 0)
	raiz.add_child(suelo)
	# pared de ladrillo (UV por metros)
	var mur := MeshInstance3D.new()
	var q := PlaneMesh.new(); q.size = Vector2(10, 3.4); q.orientation = PlaneMesh.FACE_Z
	mur.mesh = q
	var mm: StandardMaterial3D = R.material("bricks_018").duplicate()
	mm.uv1_scale = Vector3(10.0 / 2.0, 3.4 / 2.0, 1)
	mur.material_override = mm
	mur.position = Vector3(0, 1.7, -4)
	raiz.add_child(mur)
	# muro lateral de piedra
	var mur2 := MeshInstance3D.new()
	var q2 := PlaneMesh.new(); q2.size = Vector2(8, 3.4); q2.orientation = PlaneMesh.FACE_Z
	mur2.mesh = q2
	var m2: StandardMaterial3D = R.material("medieval_blocks_05").duplicate()
	m2.uv1_scale = Vector3(8.0 / 2.0, 3.4 / 2.0, 1)
	mur2.material_override = m2
	mur2.position = Vector3(-5, 1.7, 0)
	mur2.rotation.y = deg_to_rad(90)
	raiz.add_child(mur2)

	# muebles
	var colocar := func(id: String, pos: Vector3, rot: float) -> void:
		var n: Node3D = R.instanciar(id)
		if n == null:
			print("NO modelo ", id); return
		n.position = pos
		n.rotation.y = deg_to_rad(rot)
		raiz.add_child(n)
	colocar.call("gothic_cabinet_01", Vector3(-1.6, 0, -3.5), 0)
	colocar.call("gothic_bed_01", Vector3(3.0, 0, -2.6), 0)
	colocar.call("gothic_commode_01", Vector3(-4.4, 0, -1.2), 90)
	colocar.call("wine_barrel_01", Vector3(1.2, 0, -3.5), 20)
	colocar.call("wooden_picnic_table", Vector3(-0.5, 0, 0.2), 15)
	colocar.call("vintage_oil_lamp", Vector3(-0.5, 0.78, 0.2), 0)

	# luz calida
	var l := OmniLight3D.new()
	l.light_color = Color("ffb070"); l.light_energy = 3.0; l.omni_range = 9.0
	l.shadow_enabled = true
	l.position = Vector3(-0.5, 2.4, -0.5)
	raiz.add_child(l)
	var l2 := OmniLight3D.new()
	l2.light_color = Color("ff9a50"); l2.light_energy = 1.6; l2.omni_range = 7.0
	l2.position = Vector3(3.0, 2.0, -1.5)
	raiz.add_child(l2)
	var cam := Camera3D.new()
	cam.position = Vector3(3.2, 3.6, 5.8)
	raiz.add_child(cam)
	cam.look_at(Vector3(-0.8, 0.8, -1.5))
	cam.current = true
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("/tmp/rec/test/captura.png")
	print("captura ", img.get_size())
	quit()
