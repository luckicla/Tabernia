extends RigidBody3D
## Un dado físico: malla con caras biseladas, forma convexa y números de las caras con Label3D.
## Tipos: 4, 6, 8, 10, 12, 20. El d100 son dos d10 (uno con decenas: 00..90).
## Modo visual (reproducción de la tirada de otro): sin colisión, congelado, lo mueve el Lanzador.
## Con el paquete de recursos usa el GLB propio del dado (Recursos.dado(tipo, material)): forma convexa de la malla y
## lectura por las caras de res://datos/caras_dados.json. Sin paquete se queda la geometría de siempre.
## Tipos de pieza: d4 d6 d6puntos d8 d10 d100 (decenas) d12 d20 d100esfera moneda (d2) d3.

const MATERIALES := ["hueso", "resina", "laton", "madera"]
const NOMBRES_MATERIAL := ["Hueso", "Resina", "Latón", "Madera"]
const HOJA := "res://arte/ui/ui_iconos_08_texturas_para_los_dados_3d.webp"
const CASILLA_HOJA := {"hueso": 5, "resina": 11, "laton": 7, "madera": 4}
const TINTA := {"hueso": "4a1810", "resina": "f0d28a", "laton": "2b1b0e", "madera": "f1dfae"}
const RADIO := {4: 0.68, 6: 0.56, 8: 0.62, 10: 0.66, 12: 0.64, 20: 0.74}
const CAPA := 1 << 19
const RUTA_CARAS := "res://datos/caras_dados.json"
const ESC_GLB := 47.0            ## unidades por metro de modelo (un d20 de 20 mm queda como el d20 de siempre)
const CARAS_DE := {"moneda": 2, "d3": 3, "d4": 4, "d6": 6, "d6puntos": 6, "d8": 8, "d10": 10, "d100": 10, "d12": 12, "d20": 20, "d100esfera": 100}

static var _geo_cache := {}
static var _mat_cache := {}
static var _tex_cache := {}
static var _caras_json := {}
static var _hull_cache := {}

var caras: int = 6
var caras_logicas: int = 6        ## 2 y 3 sin paquete: se tiran con un d6 y se reparten los números
var tipo: String = ""
var glb: bool = false
var modo_abajo: bool = false      ## d3 y d4: vale la cara apoyada en la mesa
var _mats: Array = []             ## materiales que tocan brillo y fundido
var decenas: bool = false
var material_id: int = 0
var visual: bool = false
var valores: Array = []          ## valor mostrado por cara (o por vértice en d4)
var normales: Array = []         ## normal de cada cara (local)
var vertices_d4: PackedVector3Array = PackedVector3Array()
var etiquetas: Array[Label3D] = []
var _mallas: MeshInstance3D = MeshInstance3D.new()
var _mat: StandardMaterial3D
var _fade: float = 1.0
var brillo: float = 0.0:
	set(v):
		brillo = v
		for m: StandardMaterial3D in _mats:
			m.emission_enabled = v > 0.01
			m.emission = Color(1.0, 0.82, 0.45)
			m.emission_energy_multiplier = v * 0.35
var fundido: float = 0.0:
	set(v):
		fundido = v
		_aplicar_fundido()
var velocidad_previa: float = 0.0
var _cartel: Label3D = null
var tiempo_sonido: float = 0.0


# ------------------------------------------------------------------ geometría
static func _ordenar_cara(idx: Array, verts: PackedVector3Array, normal: Vector3) -> Array:
	var c := Vector3.ZERO
	for i in idx:
		c += verts[i]
	c /= idx.size()
	var u := (verts[idx[0]] - c).normalized()
	var w := normal.cross(u)
	var lst: Array = []
	for i in idx:
		var d := verts[i] - c
		lst.append([atan2(d.dot(w), d.dot(u)), i])
	lst.sort_custom(func(a, b): return a[0] < b[0])
	return lst.map(func(p): return p[1])


static func _casco(verts: PackedVector3Array) -> Array:
	var vistos := {}
	var res: Array = []
	var n := verts.size()
	for i in n:
		for j in range(i + 1, n):
			for k in range(j + 1, n):
				var nn := (verts[j] - verts[i]).cross(verts[k] - verts[i])
				if nn.length() < 0.0001:
					continue
				nn = nn.normalized()
				var d := nn.dot(verts[i])
				if d < 0.0:
					nn = -nn
					d = -d
				var ok := true
				var idx: Array = []
				for m in n:
					var e := nn.dot(verts[m]) - d
					if e > 0.001:
						ok = false
						break
					if absf(e) <= 0.001:
						idx.append(m)
				if not ok:
					continue
				var clave := ",".join(PackedStringArray(idx.map(func(x): return str(x))))
				if vistos.has(clave):
					continue
				vistos[clave] = true
				res.append(_ordenar_cara(idx, verts, nn))
	return res


static func _por_normales(verts: PackedVector3Array, normales_: Array) -> Array:
	var caras_: Array = []
	for n in normales_:
		var nn: Vector3 = n.normalized()
		var mx := -INF
		for v in verts:
			mx = maxf(mx, v.dot(nn))
		var idx: Array = []
		for i in verts.size():
			if absf(verts[i].dot(nn) - mx) < 0.001:
				idx.append(i)
		caras_.append(_ordenar_cara(idx, verts, nn))
	return caras_


static func poliedro(n: int) -> Dictionary:
	if _geo_cache.has(n):
		return _geo_cache[n]
	var verts := PackedVector3Array()
	var normales_: Array = []
	var phi := (1.0 + sqrt(5.0)) / 2.0
	var lista_caras: Array = []
	match n:
		4:
			verts = PackedVector3Array([Vector3(1, 1, 1), Vector3(1, -1, -1), Vector3(-1, 1, -1), Vector3(-1, -1, 1)])
			for v in verts:
				normales_.append(-v)
		6:
			for x in [-1, 1]:
				for y in [-1, 1]:
					for z in [-1, 1]:
						verts.append(Vector3(x, y, z))
			normales_ = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
		8:
			verts = PackedVector3Array([Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD])
			for x in [-1, 1]:
				for y in [-1, 1]:
					for z in [-1, 1]:
						normales_.append(Vector3(x, y, z))
		12:
			var a := 1.0 / phi
			for x in [-1, 1]:
				for y in [-1, 1]:
					for z in [-1, 1]:
						verts.append(Vector3(x, y, z))
			for s1 in [-1, 1]:
				for s2 in [-1, 1]:
					verts.append(Vector3(0, s1 * a, s2 * phi))
					verts.append(Vector3(s1 * a, s2 * phi, 0))
					verts.append(Vector3(s2 * phi, 0, s1 * a))
			for s1 in [-1, 1]:
				for s2 in [-1, 1]:
					normales_.append(Vector3(0, s1, s2 * phi))
					normales_.append(Vector3(s1, s2 * phi, 0))
					normales_.append(Vector3(s2 * phi, 0, s1))
		20:
			for s1 in [-1, 1]:
				for s2 in [-1, 1]:
					verts.append(Vector3(0, s1, s2 * phi))
					verts.append(Vector3(s1, s2 * phi, 0))
					verts.append(Vector3(s2 * phi, 0, s1))
			for x in [-1, 1]:
				for y in [-1, 1]:
					for z in [-1, 1]:
						normales_.append(Vector3(x, y, z))
			var a2 := 1.0 / phi
			for s1 in [-1, 1]:
				for s2 in [-1, 1]:
					normales_.append(Vector3(0, s1 * a2, s2 * phi))
					normales_.append(Vector3(s1 * a2, s2 * phi, 0))
					normales_.append(Vector3(s2 * phi, 0, s1 * a2))
		10:
			var z0 := 0.12
			var u0 := Vector3(1, z0, 0)
			var l0 := Vector3(cos(deg_to_rad(36.0)), -z0, sin(deg_to_rad(36.0)))
			var u1 := Vector3(cos(deg_to_rad(72.0)), z0, sin(deg_to_rad(72.0)))
			var nn := (l0 - u0).cross(u1 - u0)
			var h := nn.dot(u0) / nn.y
			verts.append(Vector3(0, h, 0))
			verts.append(Vector3(0, -h, 0))
			for k in 5:
				var an := deg_to_rad(72.0 * k)
				verts.append(Vector3(cos(an), z0, sin(an)))               # 2+k superior
			for k in 5:
				var an2 := deg_to_rad(72.0 * k + 36.0)
				verts.append(Vector3(cos(an2), -z0, sin(an2)))            # 7+k inferior
			for k in 5:
				var k1 := (k + 1) % 5
				lista_caras.append([0, 2 + k, 7 + k, 2 + k1])             # superior k, centro 72k+36
			for k in 5:
				var k1 := (k + 1) % 5
				lista_caras.append([1, 7 + k, 2 + k1, 7 + k1])            # inferior k, centro 72k+72
	# normalizar al radio 1
	var mx := 0.0
	for v in verts:
		mx = maxf(mx, v.length())
	for i in verts.size():
		verts[i] /= mx
	var cs: Array = []
	if n == 10:
		for f in lista_caras:
			cs.append(_ordenar_cara_plana(f, verts))
	else:
		cs = _casco(verts)
	var r := {"verts": verts, "caras": cs}
	_geo_cache[n] = r
	return r


static func _ordenar_cara_plana(idx: Array, verts: PackedVector3Array) -> Array:
	var nn := Vector3.ZERO
	var c := Vector3.ZERO
	for i in idx:
		c += verts[i]
	c /= idx.size()
	nn = (verts[idx[1]] - verts[idx[0]]).cross(verts[idx[2]] - verts[idx[0]]).normalized()
	if nn.dot(c) < 0.0:
		nn = -nn
	return _ordenar_cara(idx, verts, nn)


static func _normal_cara(f: Array, verts: PackedVector3Array) -> Vector3:
	var c := Vector3.ZERO
	for i in f:
		c += verts[i]
	c /= f.size()
	var nn := (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[0]]).normalized()
	if nn.dot(c) < 0.0:
		nn = -nn
	return nn


static func _poli(st: SurfaceTool, pts: Array, centro_ref: Vector3) -> void:
	# Añade un polígono convexo con normal plana, orientado hacia fuera.
	var c := Vector3.ZERO
	for p in pts:
		c += p
	c /= pts.size()
	var nn: Vector3 = (pts[1] - pts[0]).cross(pts[2] - pts[0]).normalized()
	if nn.dot(c - centro_ref) > 0.0:
		# Godot trata como frontal el sentido horario visto desde fuera
		pts = pts.duplicate()
		pts.reverse()
	else:
		nn = -nn
	for i in range(1, pts.size() - 1):
		for p in [pts[0], pts[i], pts[i + 1]]:
			st.set_normal(nn)
			st.add_vertex(p)


static func malla(n: int, escala: float) -> ArrayMesh:
	var g := poliedro(n)
	var verts: PackedVector3Array = g["verts"]
	var cs: Array = g["caras"]
	var k := 0.86 if n != 4 else 0.82
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# vértices recortados: para cada cara y cada vértice
	var ins := {}   # "cara_vert" -> Vector3
	for fi in cs.size():
		var f: Array = cs[fi]
		var c := Vector3.ZERO
		for i in f:
			c += verts[i]
		c /= f.size()
		var pts: Array = []
		for i in f:
			var p := c + (verts[i] - c) * k
			ins["%d_%d" % [fi, i]] = p * escala
			pts.append(p * escala)
		_poli(st, pts, Vector3.ZERO)
	# aristas
	var aristas := {}
	for fi in cs.size():
		var f: Array = cs[fi]
		for j in f.size():
			var a: int = f[j]
			var b: int = f[(j + 1) % f.size()]
			var clave := "%d_%d" % [mini(a, b), maxi(a, b)]
			if not aristas.has(clave):
				aristas[clave] = []
			aristas[clave].append([fi, a, b])
	for clave in aristas:
		var l: Array = aristas[clave]
		if l.size() != 2:
			continue
		var f1: int = l[0][0]
		var f2: int = l[1][0]
		var a: int = l[0][1]
		var b: int = l[0][2]
		_poli(st, [ins["%d_%d" % [f1, a]], ins["%d_%d" % [f1, b]], ins["%d_%d" % [f2, b]], ins["%d_%d" % [f2, a]]], Vector3.ZERO)
	# esquinas
	for vi in verts.size():
		var pts: Array = []
		var angs: Array = []
		var eje := verts[vi].normalized()
		var ref := eje.cross(Vector3.UP if absf(eje.y) < 0.9 else Vector3.RIGHT).normalized()
		var w := eje.cross(ref)
		for fi in cs.size():
			if (cs[fi] as Array).has(vi):
				var p: Vector3 = ins["%d_%d" % [fi, vi]]
				var d := p - eje * p.dot(eje)
				angs.append([atan2(d.dot(w), d.dot(ref)), p])
		if angs.size() < 3:
			continue
		angs.sort_custom(func(x, y): return x[0] < y[0])
		pts = angs.map(func(x): return x[1])
		_poli(st, pts, Vector3.ZERO)
	return st.commit()


# ------------------------------------------------------------------ materiales
static func liberar_cache() -> void:
	_mat_cache.clear()
	_tex_cache.clear()
	_geo_cache.clear()
	_hull_cache.clear()


static func _textura(nombre: String) -> Texture2D:
	if _tex_cache.has(nombre):
		return _tex_cache[nombre]
	var t: Texture2D = null
	if ResourceLoader.exists(HOJA):
		var hoja := load(HOJA) as Texture2D
		var im := hoja.get_image()
		if im.is_compressed():
			im.decompress()
		im.convert(Image.FORMAT_RGBA8)
		var c: int = int(CASILLA_HOJA[nombre]) - 1
		var tam := im.get_width() / 4
		var ins := int(tam * 0.14)
		var r := Rect2i((c % 4) * tam + ins, (c / 4) * tam + ins, tam - 2 * ins, tam - 2 * ins)
		var rec := im.get_region(r)
		rec.generate_mipmaps()
		t = ImageTexture.create_from_image(rec)
	_tex_cache[nombre] = t
	return t


static func material_base(id: int) -> StandardMaterial3D:
	if _mat_cache.has(id):
		return _mat_cache[id]
	var nombre: String = MATERIALES[id]
	var m := StandardMaterial3D.new()
	var t := _textura(nombre)
	m.albedo_texture = t
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 1.1
	match nombre:
		"hueso":
			m.albedo_color = Color(1.0, 0.97, 0.9)
			m.roughness = 0.5
			m.metallic_specular = 0.5
		"resina":
			m.albedo_color = Color(1.0, 0.55, 0.55)
			m.roughness = 0.16
			m.metallic_specular = 0.8
			m.clearcoat_enabled = true
			m.clearcoat = 0.8
			m.clearcoat_roughness = 0.1
			if t == null:
				m.albedo_color = Color("7a1f22")
		"laton":
			m.albedo_color = Color(1.0, 0.95, 0.8)
			m.metallic = 0.55
			m.roughness = 0.34
		"madera":
			m.albedo_color = Color(1.0, 0.95, 0.9)
			m.roughness = 0.55
	_mat_cache[id] = m
	return m


# ------------------------------------------------------------------ montaje
## Tipo de pieza por defecto de un dado lógico (c caras; decenas para el d10 de las decenas del d100).
static func tipo_de(c: int, p_decenas: bool) -> String:
	match c:
		2: return "moneda"
		3: return "d3"
		10: return "d100" if p_decenas else "d10"
		100: return "d100esfera"
	return "d%d" % c


static func _datos_caras() -> Dictionary:
	if _caras_json.is_empty():
		var f := FileAccess.open(RUTA_CARAS, FileAccess.READ)
		if f != null:
			var j: Variant = JSON.parse_string(f.get_as_text())
			if typeof(j) == TYPE_DICTIONARY:
				_caras_json = (j as Dictionary).get("tipos", {})
	return _caras_json


## true si hay GLB del dado en el paquete y sus caras en caras_dados.json.
static func _recursos() -> Node:
	var ml := Engine.get_main_loop()
	return (ml as SceneTree).root.get_node_or_null("Recursos") if ml is SceneTree else null


static func hay_glb(p_tipo: String, p_material: int) -> bool:
	var r := _recursos()
	if r == null or not _datos_caras().has(p_tipo):
		return false
	return bool(r.call("tiene_dado", p_tipo, MATERIALES[clampi(p_material, 0, MATERIALES.size() - 1)]))


func configurar(p_caras: int, p_decenas: bool, p_material: int, p_visual: bool, escala: float = 1.0, p_tipo: String = "") -> void:
	caras = p_caras
	caras_logicas = p_caras
	decenas = p_decenas
	material_id = clampi(p_material, 0, MATERIALES.size() - 1)
	visual = p_visual
	tipo = p_tipo if p_tipo != "" else tipo_de(p_caras, p_decenas)
	# d3: el modelo propio es un prisma que deja su número contra la mesa y no se ve; se usa un d6 con 1, 2 y 3 repetidos.
	glb = tipo != "d3" and hay_glb(tipo, material_id)
	if glb:
		caras = int(CARAS_DE[tipo])
		_configurar_glb(escala)
	else:
		if tipo == "d6puntos":
			tipo = "d6"
		if caras == 2 or caras == 3:
			caras = 6     # sin paquete: un d6 con los números repetidos
		elif caras == 100:
			caras = 10
			decenas = false
		_configurar_procedural(escala)
	_fisica_comun()


func _configurar_procedural(escala: float) -> void:
	var radio: float = RADIO[caras] * escala
	var g := poliedro(caras)
	var verts: PackedVector3Array = g["verts"]
	var cs: Array = g["caras"]
	_mat = material_base(material_id).duplicate()
	_mats = [_mat]
	_mallas.mesh = malla(caras, radio)
	_mallas.material_override = _mat
	_mallas.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if Ajustes.calidad == "alta" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mallas)
	if not visual:
		var sh := ConvexPolygonShape3D.new()
		var pts := PackedVector3Array()
		for v in verts:
			pts.append(v * radio * 0.97)
		sh.points = pts
		var cuerpo := CollisionShape3D.new()
		cuerpo.shape = sh
		add_child(cuerpo)
	_asignar_valores(verts, cs)
	if caras_logicas == 2 or caras_logicas == 3:
		for i in valores.size():
			valores[i] = (int(valores[i]) - 1) % caras_logicas + 1
	_poner_numeros(verts, cs, radio)


func _recoger_mallas(n: Node, xf: Transform3D, out: Array) -> void:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		out.append([n, t])
	for c in n.get_children():
		_recoger_mallas(c, t, out)


## Forma de choque exacta: el poliedro que forman las caras numeradas, sin los cientos de puntos del bisel (con ellos el dado se
## quedaba apoyado en un canto o temblaba). Vacío si no son bastantes caras (moneda) o son demasiadas (el de 100).
func _poliedro_de_caras(pts: PackedVector3Array) -> PackedVector3Array:
	var res := PackedVector3Array()
	var ns: Array = []
	for c in _datos_caras()[tipo]["caras"]:
		ns.append(Vector3(c["n"][0], c["n"][1], c["n"][2]).normalized())
	if ns.size() < 4 or ns.size() > 24:
		return res
	var ds := PackedFloat32Array()
	for n: Vector3 in ns:
		var m := -INF
		for p in pts:
			m = maxf(m, n.dot(p))
		ds.append(m)
	for i in ns.size():
		for j in range(i + 1, ns.size()):
			for k in range(j + 1, ns.size()):
				var a: Vector3 = ns[i]
				var b: Vector3 = ns[j]
				var c: Vector3 = ns[k]
				var det := a.dot(b.cross(c))
				if absf(det) < 0.02:
					continue
				var v := (b.cross(c) * ds[i] + c.cross(a) * ds[j] + a.cross(b) * ds[k]) / det
				var dentro := true
				for q in ns.size():
					if (ns[q] as Vector3).dot(v) > ds[q] + 0.004:
						dentro = false
						break
				if not dentro:
					continue
				var nuevo := true
				for r in res:
					if r.distance_to(v) < 0.012:
						nuevo = false
						break
				if nuevo:
					res.append(v)
	return res if res.size() >= 4 else PackedVector3Array()


func _configurar_glb(escala: float) -> void:
	var r := _recursos()
	_mallas.free()
	_mallas = null
	var inst := (r.call("dado", tipo, MATERIALES[material_id]) as PackedScene).instantiate() as Node3D
	var k := ESC_GLB * escala
	inst.scale = Vector3.ONE * k
	add_child(inst)
	var ms: Array = []
	_recoger_mallas(inst, Transform3D.IDENTITY, ms)
	_mats.clear()
	var sombra := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if Ajustes.calidad == "alta" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for e in ms:
		var mi: MeshInstance3D = e[0]
		mi.cast_shadow = sombra
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			if m is StandardMaterial3D:
				var c := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
				if MATERIALES[material_id] == "laton":
					c.metallic = minf(c.metallic, 0.4)   # sin reflejos de cielo un metal puro sale negro
				mi.set_surface_override_material(s, c)
				_mats.append(c)
	if not visual:
		var clave := "%s_%.3f" % [tipo, escala]
		if not _hull_cache.has(clave):
			var vistos := {}
			var pts := PackedVector3Array()
			for e in ms:
				var mi: MeshInstance3D = e[0]
				var xf: Transform3D = e[1]
				for s in mi.mesh.get_surface_count():
					var v: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
					for p in v:
						var q := xf * p   # xf ya incluye la escala de la instancia
						var h := Vector3i(roundi(q.x * 2000.0), roundi(q.y * 2000.0), roundi(q.z * 2000.0))
						if not vistos.has(h):
							vistos[h] = true
							pts.append(q)
			var limpio := _poliedro_de_caras(pts)
			var sh := ConvexPolygonShape3D.new()
			sh.points = limpio if not limpio.is_empty() else pts
			_hull_cache[clave] = sh
		var cuerpo := CollisionShape3D.new()
		cuerpo.shape = _hull_cache[clave]
		add_child(cuerpo)
	var d: Dictionary = _datos_caras()[tipo]
	modo_abajo = str(d.get("modo", "cara_arriba")) == "cara_abajo"
	normales = []
	valores = []
	for c in d["caras"]:
		var n: Array = c["n"]
		normales.append(Vector3(n[0], n[1], n[2]).normalized())
		valores.append(int(c["v"]))


func _fisica_comun() -> void:
	if not visual:
		var pm := PhysicsMaterial.new()
		pm.bounce = 0.24
		pm.friction = 0.8
		physics_material_override = pm
		mass = 0.12
		gravity_scale = 14.0
		linear_damp = 0.35
		angular_damp = 1.3
		continuous_cd = true
		can_sleep = true
		contact_monitor = true
		max_contacts_reported = 6
		collision_layer = CAPA
		collision_mask = CAPA
	else:
		freeze = true
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		collision_layer = 0
		collision_mask = 0


func _asignar_valores(verts: PackedVector3Array, cs: Array) -> void:
	normales = []
	for f in cs:
		normales.append(_normal_cara(f, verts))
	valores = []
	if caras == 4:
		for i in 4:
			valores.append(i + 1)
		return
	if caras == 10:
		valores.resize(10)
		var base := [0, 2, 4, 6, 8]
		for k in 5:
			valores[k] = base[k]
			valores[5 + (k + 2) % 5] = 9 - base[k]
		return
	valores.resize(cs.size())
	valores.fill(0)
	var sig := 1
	for i in cs.size():
		if valores[i] != 0:
			continue
		var op := -1
		for j in cs.size():
			if j != i and (normales[j] as Vector3).dot(normales[i]) < -0.99:
				op = j
		valores[i] = sig
		valores[op] = caras + 1 - sig
		sig += 1


func _etiqueta(texto: String, pos: Vector3, normal: Vector3, arriba: Vector3, tam: float) -> void:
	var l := Label3D.new()
	l.text = texto
	l.font = Estilo.fuente_titulo if Estilo.fuente_titulo else null
	l.font_size = 96
	l.pixel_size = tam / 96.0
	l.outline_size = 0
	l.modulate = Color(TINTA[MATERIALES[material_id]])
	l.double_sided = false
	l.shaded = true
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var z := normal.normalized()
	var y := (arriba - z * arriba.dot(z)).normalized()
	var x := y.cross(z)
	l.transform = Transform3D(Basis(x, y, z), pos + z * 0.004)
	add_child(l)
	etiquetas.append(l)


func _poner_numeros(verts: PackedVector3Array, cs: Array, radio: float) -> void:
	for fi in cs.size():
		var f: Array = cs[fi]
		var c := Vector3.ZERO
		for i in f:
			c += verts[i]
		c /= f.size()
		var nrm: Vector3 = normales[fi]
		# radio inscrito de la cara (distancia mínima del centro a los puntos medios de aristas)
		var ri := INF
		for j in f.size():
			var m: Vector3 = (verts[f[j]] + verts[f[(j + 1) % f.size()]]) * 0.5
			ri = minf(ri, (m - c).length())
		ri *= radio
		if caras == 4:
			for i in f:
				var v: Vector3 = verts[i]
				var hacia := (v - c).normalized()
				var pos := (c + (v - c) * 0.58) * radio
				_etiqueta(str(valores[i]), pos, nrm, hacia, ri * 0.62)
			continue
		var arriba: Vector3 = (verts[f[0]] - c).normalized()
		var centro := c * radio
		if caras == 10:
			# la cometa: el apice es el vértice 0 o 1 de la lista; el número va un poco hacia el anillo
			var apice: Vector3 = verts[0] if f.has(0) else verts[1]
			arriba = (apice - c).normalized()
			centro = (c - arriba * (apice - c).length() * 0.12) * radio
		var txt := str(valores[fi])
		var tam := ri * 0.95
		if caras == 6:
			tam = ri * 1.3
		if caras == 10:
			tam = ri * 0.85
			if decenas:
				txt = "%02d" % (valores[fi] * 10) if valores[fi] > 0 else "00"
				tam = ri * 0.62
		elif caras == 20 or caras == 8:
			tam = ri * 0.72
		elif caras == 12:
			tam = ri * 0.62
		if (caras != 10 or not decenas) and (txt == "6" or txt == "9"):
			txt += "."
		if caras == 20 and txt.length() == 2:
			tam *= 0.9
		_etiqueta(txt, centro, nrm, arriba, tam)


# ------------------------------------------------------------------ lectura
## Valor leído del dado con la orientación actual (global). d10: el 0 vale 10 salvo con decenas.
func valor_arriba() -> int:
	return _valor(global_transform.basis)


func _valor(b: Basis) -> int:
	if glb:
		var signo := -1.0 if modo_abajo else 1.0
		var mejor_g := -INF
		var ig := 0
		for i in normales.size():
			var yg: float = (b * (normales[i] as Vector3)).y * signo
			if yg > mejor_g:
				mejor_g = yg
				ig = i
		var vg: int = int(valores[ig])
		if decenas:
			return vg / 10
		if caras == 10:
			return 10 if vg == 0 else vg
		return vg
	if caras == 4:
		var g := poliedro(4)
		var mejor := -INF
		var vi := 0
		for i in 4:
			var y: float = (b * (g["verts"][i] as Vector3)).y
			if y > mejor:
				mejor = y
				vi = i
		return int(valores[vi])
	var mejor2 := -INF
	var fi := 0
	for i in normales.size():
		var y2: float = (b * (normales[i] as Vector3)).y
		if y2 > mejor2:
			mejor2 = y2
			fi = i
	var v: int = int(valores[fi])
	if caras == 10:
		return v if decenas else (10 if v == 0 else v)
	return v


## Valor numérico de este dado para sumar: decenas valen 0,10..90.
func valor_suma() -> int:
	var v := valor_arriba()
	if decenas:
		return v * 10
	return v


## Giro (en el mundo) que deja exactamente plana la cara que ahora está más arriba.
func giro_plano() -> Quaternion:
	var ns: Array = normales
	var meta := Vector3.DOWN if (glb and modo_abajo) else Vector3.UP
	if not glb and caras == 4:
		ns = Array(poliedro(4)["verts"])
	var mejor := Vector3.UP
	var m := -INF
	for n in ns:
		var v: Vector3 = (global_transform.basis * (n as Vector3)).normalized()
		if v.dot(meta) > m:
			m = v.dot(meta)
			mejor = v
	return Quaternion(mejor, meta)


## Cuanto de "plana" queda la cara de arriba (1 = perfectamente horizontal). Para detectar dados ladeados.
func planitud() -> float:
	if glb:
		var m_g := -INF
		var sg := -1.0 if modo_abajo else 1.0
		for n in normales:
			m_g = maxf(m_g, (global_transform.basis * (n as Vector3)).y * sg)
		return m_g
	if caras == 4:
		var g := poliedro(4)
		var mejor := -INF
		for i in 4:
			mejor = maxf(mejor, (global_transform.basis * (g["verts"][i] as Vector3)).y)
		return mejor
	var m := -INF
	for n in normales:
		m = maxf(m, (global_transform.basis * (n as Vector3)).y)
	return m


## El número que ha salido, flotando sobre el dado: se lee desde cualquier cámara y sin buscar la cara.
func mostrar_numero(texto: String, color: Color) -> void:
	if _cartel == null:
		_cartel = Label3D.new()
		_cartel.top_level = true
		_cartel.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_cartel.no_depth_test = true
		_cartel.fixed_size = true
		_cartel.pixel_size = 0.0017
		_cartel.font = Estilo.fuente_titulo
		_cartel.font_size = 92
		_cartel.outline_size = 30
		_cartel.outline_modulate = Color(0.08, 0.04, 0.02, 0.95)
		_cartel.render_priority = 5
		_cartel.outline_render_priority = 4
		add_child(_cartel)
	_cartel.text = texto
	_cartel.modulate = color
	_cartel.global_position = global_position + Vector3(0.0, float(RADIO.get(caras, 0.7)) * 1.5 + 0.55, 0.0)


func _aplicar_fundido() -> void:
	if _cartel != null:
		_cartel.visible = fundido < 0.5
	if _mats.is_empty():
		return
	if fundido > 0.0:
		for m: StandardMaterial3D in _mats:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var c := m.albedo_color
			c.a = 1.0 - fundido
			m.albedo_color = c
	for l in etiquetas:
		var cl := l.modulate
		cl.a = 1.0 - fundido
		l.modulate = cl
		l.visible = fundido < 0.98
	if _mallas != null:
		_mallas.visible = fundido < 0.99
	if glb:
		for h in get_children():
			if h is Node3D and not (h is CollisionShape3D):
				(h as Node3D).visible = fundido < 0.99
