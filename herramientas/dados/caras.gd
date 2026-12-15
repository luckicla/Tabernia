extends SceneTree
## Herramienta: saca las caras planas principales de cada dado GLB y hace una hoja de contacto por tipo
## con una vista ortográfica de cada cara de frente y su índice. Con ella se apunta qué número hay en cada
## cara y se escribe juego/datos/caras_dados.json (normal -> valor).
##
## Uso (desde la raíz del repo, con la pantalla virtual):
##   xvfb-run -a godot --path juego -s ../herramientas/dados/caras.gd -- [--tipos=d6,d20] [--material=hueso] [--espejo] [--celda=288] [--vista=2.3] [--columnas=6] [--salida=/tmp/caras]
## Salida: <salida>/<tipo>.png (hoja), <salida>/<tipo>.json (índice, normal, área) y por la consola la
## comprobación de que los 4 materiales comparten geometría.

const TIPOS := ["moneda", "d3", "d4", "d6", "d6puntos", "d8", "d10", "d100", "d12", "d20", "d100esfera"]
const MATERIALES := ["hueso", "resina", "laton", "madera"]
const COS_AGRUPAR := 0.9994       # ~2 grados

var tipos: Array = TIPOS
var material := "hueso"
var salida := "/tmp/caras"
var espejo := false               ## true: refleja el modelo en X (los números tallados salen del Blender al revés en Godot)
var celda := 288
var vista := 2.3                  ## tamaño de la vista ortográfica en radios del dado (menos = más cerca)
var columnas := 6
var fraccion := 0.35               ## una cara principal tiene al menos esta fracción del área de la mayor


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tipos="):
			tipos = a.trim_prefix("--tipos=").split(",")
		elif a.begins_with("--material="):
			material = a.trim_prefix("--material=")
		elif a == "--espejo":
			espejo = true
		elif a.begins_with("--vista="):
			vista = float(a.trim_prefix("--vista="))
		elif a.begins_with("--fraccion="):
			fraccion = float(a.trim_prefix("--fraccion="))
		elif a.begins_with("--columnas="):
			columnas = int(a.trim_prefix("--columnas="))
		elif a.begins_with("--celda="):
			celda = int(a.trim_prefix("--celda="))
		elif a.begins_with("--salida="):
			salida = a.trim_prefix("--salida=")
	DirAccess.make_dir_recursive_absolute(salida)
	_trabajo.call_deferred()


func _trabajo() -> void:
	for tipo in tipos:
		var an := _analizar(tipo, material)
		if an.is_empty():
			print("%s: no se pudo cargar" % tipo)
			continue
		var caras: Array = an["caras"]
		print("%s: %d vertices, %d caras principales, caja %s" % [tipo, an["verts"], caras.size(), an["caja"]])
		# misma geometría en los otros materiales
		for m in MATERIALES:
			if m == material:
				continue
			var o := _analizar(tipo, m)
			var igual: bool = not o.is_empty() and o["verts"] == an["verts"] and (o["caja"] as Vector3).is_equal_approx(an["caja"]) and (o["caras"] as Array).size() == caras.size()
			if igual:
				for i in caras.size():
					if (o["caras"][i]["n"] as Vector3).dot(caras[i]["n"]) < 0.999:
						igual = false
			print("   geometria %s == %s: %s" % [m, material, "si" if igual else "NO"])
		await _hoja(tipo, an)
	quit()


func _recoger(n: Node, xf: Transform3D, out: Array) -> void:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		out.append([(n as MeshInstance3D).mesh, t])
	for c in n.get_children():
		_recoger(c, t, out)


func _analizar(tipo: String, mat: String) -> Dictionary:
	var ruta := "res://recursos/dados/%s_%s.glb" % [tipo, mat]
	if not ResourceLoader.exists(ruta):
		return {}
	var raiz := (load(ruta) as PackedScene).instantiate()
	var ms: Array = []
	_recoger(raiz, Transform3D(Basis.from_scale(Vector3(-1, 1, 1))) if espejo else Transform3D.IDENTITY, ms)
	var cl: Array = []
	var nv := 0
	var bb := AABB()
	var primero := true
	var bb_centro := Vector3.ZERO
	var caja := AABB()
	for c in ms:
		var mesh0: Mesh = c[0]
		var xf0: Transform3D = c[1]
		var b0: AABB = xf0 * mesh0.get_aabb()
		caja = b0 if caja.size == Vector3.ZERO and caja.position == Vector3.ZERO else caja.merge(b0)
	bb_centro = caja.get_center()
	for c in ms:
		var mesh: Mesh = c[0]
		var xf: Transform3D = c[1]
		for s in mesh.get_surface_count():
			var a := mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			if idx.is_empty():
				idx = PackedInt32Array(range(v.size()))
			nv += v.size()
			for i in range(0, idx.size() - 2, 3):
				var p0 := xf * v[idx[i]]
				var p1 := xf * v[idx[i + 1]]
				var p2 := xf * v[idx[i + 2]]
				if primero:
					bb = AABB(p0, Vector3.ZERO)
					primero = false
				bb = bb.expand(p0).expand(p1).expand(p2)
				var nn := (p1 - p0).cross(p2 - p0)
				var area := nn.length() * 0.5
				if area < 1e-13:
					continue
				nn = nn.normalized()
				var centro := (p0 + p1 + p2) / 3.0
				# el sentido de giro de Godot es el contrario al de glTF: se orienta hacia fuera por geometría (dados convexos)
				if nn.dot(centro - bb_centro) < 0.0:
					nn = -nn
				var hit := false
				for k in cl:
					if (k["n"] as Vector3).dot(nn) > COS_AGRUPAR:
						k["suma"] = (k["suma"] as Vector3) + nn * area
						k["area"] = float(k["area"]) + area
						k["c"] = (k["c"] as Vector3) + centro * area
						hit = true
						break
				if not hit:
					cl.append({"n": nn, "suma": nn * area, "area": area, "c": centro * area})
	raiz.free()
	cl.sort_custom(func(a, b): return float(a["area"]) > float(b["area"]))
	var mx: float = float(cl[0]["area"]) if not cl.is_empty() else 0.0
	var caras: Array = []
	for k in cl:
		if float(k["area"]) >= mx * fraccion:
			caras.append({"n": (k["suma"] as Vector3).normalized(), "area": k["area"], "c": (k["c"] as Vector3) / float(k["area"])})
	# fusiona caras casi coplanares (misma cara partida en dos grupos, p. ej. en el zocchi de 100)
	var fusion: Array = []
	for cr in caras:
		var dup := false
		for f in fusion:
			if (f["n"] as Vector3).dot(cr["n"]) > 0.9976:   # 4 grados
				var a1: float = f["area"]
				var a2: float = cr["area"]
				f["n"] = ((f["n"] as Vector3) * a1 + (cr["n"] as Vector3) * a2).normalized()
				f["c"] = ((f["c"] as Vector3) * a1 + (cr["c"] as Vector3) * a2) / (a1 + a2)
				f["area"] = a1 + a2
				dup = true
				break
		if not dup:
			fusion.append(cr)
	caras = fusion
	# orden estable: por Y descendente, luego X, luego Z
	caras.sort_custom(func(a, b):
		var na: Vector3 = a["n"]
		var nb: Vector3 = b["n"]
		if absf(na.y - nb.y) > 0.01:
			return na.y > nb.y
		if absf(na.x - nb.x) > 0.01:
			return na.x > nb.x
		return na.z > nb.z)
	return {"caras": caras, "verts": nv, "caja": bb.size, "centro": bb.get_center(), "ruta": ruta, "todos": cl.size()}


func _hoja(tipo: String, an: Dictionary) -> void:
	var caras: Array = an["caras"]
	var n := caras.size()
	var cols := mini(n, columnas)
	var filas := ceili(float(n) / cols)
	var hoja := Image.create(cols * celda, filas * celda, false, Image.FORMAT_RGBA8)
	hoja.fill(Color(0.1, 0.1, 0.12))
	var info: Array = []
	var radio: float = (an["caja"] as Vector3).length() * 0.5
	for i in n:
		var cara: Dictionary = caras[i]
		var nrm: Vector3 = cara["n"]
		var vp := SubViewport.new()
		vp.size = Vector2i(celda, celda)
		vp.own_world_3d = true
		vp.transparent_bg = false
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.1, 0.1, 0.12)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.7, 0.7, 0.7)
		var we := WorldEnvironment.new()
		we.environment = env
		vp.add_child(we)
		var inst := (load(an["ruta"]) as PackedScene).instantiate()
		if espejo:
			(inst as Node3D).scale = Vector3(-1, 1, 1)
		vp.add_child(inst)
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = radio * vista
		vp.add_child(cam)
		var luz := DirectionalLight3D.new()
		vp.add_child(luz)
		root.add_child(vp)
		var centro: Vector3 = an["centro"]
		var arriba := Vector3.UP if absf(nrm.y) < 0.95 else Vector3.FORWARD
		cam.look_at_from_position(centro + nrm * radio * 4.0, centro, arriba)
		luz.look_at_from_position(centro + nrm * 3.0 + cam.global_transform.basis.y * 1.5, centro)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var im := vp.get_texture().get_image()
		im.convert(Image.FORMAT_RGBA8)
		_rotulo(im, str(i))
		hoja.blit_rect(im, Rect2i(0, 0, celda, celda), Vector2i((i % cols) * celda, (i / cols) * celda))
		info.append({"i": i, "n": [snappedf(nrm.x, 0.0001), snappedf(nrm.y, 0.0001), snappedf(nrm.z, 0.0001)], "area": cara["area"]})
		vp.queue_free()
	hoja.save_png("%s/%s.png" % [salida, tipo])
	var f := FileAccess.open("%s/%s.json" % [salida, tipo], FileAccess.WRITE)
	f.store_string(JSON.stringify(info, " "))
	f.close()
	print("   hoja: %s/%s.png" % [salida, tipo])


## Índice grande en la esquina (rectángulo de fondo y dígitos de 5x7 píxeles).
func _rotulo(im: Image, texto: String) -> void:
	const FUENTE := {
		"0": ["111", "101", "101", "101", "111"], "1": ["010", "110", "010", "010", "111"],
		"2": ["111", "001", "111", "100", "111"], "3": ["111", "001", "111", "001", "111"],
		"4": ["101", "101", "111", "001", "001"], "5": ["111", "100", "111", "001", "111"],
		"6": ["111", "100", "111", "101", "111"], "7": ["111", "001", "010", "010", "010"],
		"8": ["111", "101", "111", "101", "111"], "9": ["111", "101", "111", "001", "111"]}
	var k := 7
	var ancho := texto.length() * 4 * k + k
	im.fill_rect(Rect2i(0, 0, ancho + k, 7 * k), Color(0, 0, 0, 0.85))
	for ci in texto.length():
		var g: Array = FUENTE[texto[ci]]
		for y in 5:
			for x in 3:
				if (g[y] as String)[x] == "1":
					im.fill_rect(Rect2i(k + ci * 4 * k + x * k, k + y * k, k, k), Color(1, 0.85, 0.3))
