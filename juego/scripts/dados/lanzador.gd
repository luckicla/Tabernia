extends Node3D
## Lanzador de dados físicos. Se añade a la mesa (Node3D): crea suelo y paredes invisibles, la bandeja de dados y el aviso del resultado.
##
## API:
##   tirar_formula(texto, quien, color) -> bool   "2d6+3", "d20", "1d20+1d4-1" (false si no vale o pasa de 20 dados)
##   reproducir(datos: Dictionary)                 reproduce la tirada de otro, idéntica
##   signal tirada_hecha(datos)                    {quien, formula, resultados, total, trayectoria}: mandar por red
##   signal resultado(texto_bbcode)                línea para la crónica (salta también al reproducir)
##   coger(caras) / soltar(velocidad)              lo usa la bandeja (arrastrar y soltar con el ratón)
## La física solo la calcula quien tira; los demás reproducen la trayectoria grabada a 30 Hz.

signal tirada_hecha(datos: Dictionary)
signal resultado(texto_bbcode: String)

const Dado := preload("res://scripts/dados/dado.gd")
const Bandeja := preload("res://scripts/dados/bandeja_dados.gd")

const MAX_DADOS := 20
const HZ := 30.0
const BYTES_CUERPO := 14
const OFF_POS := 32.0
const ESC_POS := 400.0
const ALTURA_MANO := 2.8
const CARAS_VALIDAS := [2, 3, 4, 6, 8, 10, 12, 20, 100]
const V_MAX := 15.0               ## límite de velocidad lineal (casillas por segundo) y angular de un dado
const W_MAX := 34.0
const TICKS_FISICA := 60         ## pasos de física por segundo (más subpasos: los dados no atraviesan ni tiemblan)
const MAX_REINTENTOS := 6

var quien: String = ""             ## nombre de quien tira desde la bandeja
var color: Color = Color("e9c477") ## color de quien tira
var material_actual: int = 0       ## 0 hueso, 1 resina, 2 latón, 3 madera
var d100_una_pieza: bool = false  ## true: d100 de una pieza (zocchi de 100 caras) si hay paquete; false: decenas + unidades
var d6_puntos: bool = false       ## true: los d6 son de puntos
var escala_dados: float = 1.5
var base_y: float = 0.0             ## altura del suelo de los dados: el terreno bajo lo que mira la cámara
var velocidad_sim: float = 1.0      ## ajuste "velocidad de animación" de los dados (solo cambia el tiempo de espera del resultado)
var tiempo_resultado: float = 3.8   ## cuánto se queda el número grande en pantalla (0 = no se muestra)
var ver_resultado_grande: bool = true
var mostrar_bandeja: bool = true
var bandeja: Control

var _tiradas: Array = []
var _suelo: StaticBody3D
var _tam_suelo := Vector2(-1, -1)
var _luz: DirectionalLight3D
var _capa: CanvasLayer
var _aviso: Control
var _aviso_nombre: Label
var _aviso_glow: Label
var _aviso_num: Label
var _aviso_sub: Label
var _tween_aviso: Tween
var _mano: Array = []
var _mano_hist: Array = []
var _mano_pos: Vector3 = Vector3.ZERO
var _mano_obj: Vector3 = Vector3.ZERO
var _mano_ang: Vector3 = Vector3.ZERO
var mano_externa: bool = false   ## true: nadie la mueve con el ratón (pruebas)


class Tirada:
	extends RefCounted
	var dados: Array = []
	var cuerpos: Array = []       # [{c, d, m}]
	var quien := ""
	var formula := ""
	var color := Color.WHITE
	var terminos: Array = []      # [{s, c, n}]
	var modificador := 0
	var local := true
	var fase := "sim"             # sim | espera | fundido | fin
	var acum := 0.0
	var quieto := 0.0
	var tiempo := 0.0
	var buffer := PackedByteArray()
	var frames := 0
	var q_prev: Array = []
	var eventos: Array = []
	var reintentos := 0
	var salidas := 0
	var resultados: Array = []
	var total := 0
	var datos := {}
	var t_repro := 0.0
	var espera := 0.0
	var f_fundido := 0.0
	var sonados: int = 0


## Ajustes del jugador (Ajustes.datos, secciones juego/graficos/dados): d100_una_pieza ("una"/"dos" o bool), d6_puntos.
func leer_ajustes() -> void:
	var u: Variant = Ajustes.valor("dados", "d100_una_pieza", null)
	if u != null:
		d100_una_pieza = bool(u) if typeof(u) == TYPE_BOOL else (str(u).to_lower() in ["una", "1", "true"])
	var p6: Variant = Ajustes.valor("dados", "d6_puntos", null)
	if p6 != null:
		d6_puntos = bool(p6)
	for sec in ["juego", "graficos", "dados"]:
		if Ajustes.propios.has("dados") and sec == "dados":
			break
		var s: Variant = Ajustes.datos.get(sec)
		if typeof(s) != TYPE_DICTIONARY:
			continue
		var sd: Dictionary = s
		if sd.has("d100_una_pieza"):
			var v: Variant = sd["d100_una_pieza"]
			d100_una_pieza = (str(v).to_lower() in ["una", "1", "true"]) if typeof(v) != TYPE_BOOL else bool(v)
		if sd.has("d6_puntos"):
			d6_puntos = bool(sd["d6_puntos"])


## Ajustes propios del juego (ventana Ajustes > Dados): se leen al arrancar y cada vez que cambian.
func aplicar_ajustes() -> void:
	leer_ajustes()
	var mat: Variant = Ajustes.valor("dados", "material", null)
	if mat != null:
		material_actual = clampi(int(mat), 0, 3)
	escala_dados = float(Ajustes.valor("dados", "tamano", 1.5))
	ver_resultado_grande = bool(Ajustes.valor("dados", "resultado_grande", true))
	tiempo_resultado = float(Ajustes.valor("dados", "tiempo_resultado", 3.8))
	velocidad_sim = float(Ajustes.valor("dados", "velocidad", 1.0))


func _d100_una() -> bool:
	return d100_una_pieza and Dado.hay_glb("d100esfera", material_actual)


func _tipo_d6() -> String:
	return "d6puntos" if d6_puntos and Dado.hay_glb("d6puntos", material_actual) else ""


func _ready() -> void:
	leer_ajustes()
	if Engine.physics_ticks_per_second < TICKS_FISICA:
		Engine.physics_ticks_per_second = TICKS_FISICA
	_luz = DirectionalLight3D.new()
	_luz.light_color = Color(1.0, 0.9, 0.74)
	_luz.light_energy = 0.3
	_luz.rotation_degrees = Vector3(-62.0, -35.0, 0.0)
	_luz.shadow_enabled = true
	_luz.shadow_opacity = 0.7
	_luz.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_luz.directional_shadow_max_distance = 60.0
	_luz.visible = false
	add_child(_luz)
	_capa = CanvasLayer.new()
	_capa.layer = 20
	add_child(_capa)
	_crear_aviso()
	if mostrar_bandeja:
		bandeja = Bandeja.new()
		_capa.add_child(bandeja)
		bandeja.coger.connect(coger)
		bandeja.material_elegido.connect(func(i: int) -> void: material_actual = i)
		bandeja.formula_pedida.connect(func(t: String) -> void: tirar_formula(t, quien, color))
		bandeja.material_elegido.emit(material_actual)
	_asegurar_suelo()


func _exit_tree() -> void:
	for t in _tiradas:
		for d in (t as Tirada).dados:
			if is_instance_valid(d):
				d.free()
	_tiradas.clear()
	_mano.clear()
	Dado.liberar_cache()


# ------------------------------------------------------------------ mesa
func _medidas() -> Vector2:
	var p := get_parent()
	var a := 24.0
	var b := 16.0
	if p:
		if "ancho" in p:
			a = float(p.ancho)
		if "alto" in p:
			b = float(p.alto)
	return Vector2(a, b)


func _centro_camara() -> Vector3:
	var p := get_parent()
	if p and "camara" in p and p.camara and "objetivo" in p.camara:
		return p.camara.objetivo
	var m := _medidas()
	return Vector3(m.x * 0.5, 0.0, m.y * 0.5)


## Altura del suelo de los dados: la del terreno bajo el punto que mira la cámara (así no quedan enterrados en mapas con relieve).
func _actualizar_base() -> void:
	var p := get_parent()
	var c := _centro_camara()
	base_y = 0.0
	if p and p.has_method("_altura"):
		base_y = float(p.call("_altura", c.x, c.z))
	if _suelo != null:
		_suelo.position.y = base_y


func _asegurar_suelo() -> void:
	var m := _medidas()
	_actualizar_base()
	if m == _tam_suelo and _suelo != null:
		return
	_tam_suelo = m
	if _suelo:
		_suelo.queue_free()
	_suelo = StaticBody3D.new()
	_suelo.collision_layer = Dado.CAPA
	_suelo.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	pm.bounce = 0.3
	_suelo.physics_material_override = pm
	var piezas := [
		[Vector3(m.x * 0.5, -1.0, m.y * 0.5), Vector3(m.x + 8.0, 2.0, m.y + 8.0)],     # suelo
		[Vector3(m.x * 0.5, 12.0, m.y * 0.5), Vector3(m.x + 8.0, 2.0, m.y + 8.0)],     # techo
		[Vector3(-1.0, 5.0, m.y * 0.5), Vector3(2.0, 14.0, m.y + 8.0)],
		[Vector3(m.x + 1.0, 5.0, m.y * 0.5), Vector3(2.0, 14.0, m.y + 8.0)],
		[Vector3(m.x * 0.5, 5.0, -1.0), Vector3(m.x + 8.0, 14.0, 2.0)],
		[Vector3(m.x * 0.5, 5.0, m.y + 1.0), Vector3(m.x + 8.0, 14.0, 2.0)],
	]
	for pz in piezas:
		var c := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = pz[1]
		c.shape = s
		c.position = pz[0]
		_suelo.add_child(c)
	add_child(_suelo)
	_suelo.position.y = base_y


# ------------------------------------------------------------------ fórmula
func _analizar(texto: String) -> Dictionary:
	var t := texto.to_lower().replace(" ", "")
	if t == "":
		return {}
	var re := RegEx.new()
	re.compile("([+-]?)(\\d*)d(\\d+)|([+-]\\d+)|^(\\d+)")
	var terminos: Array = []
	var mod := 0
	var pos := 0
	var primero := true
	while pos < t.length():
		var m := re.search(t, pos)
		if m == null or m.get_start() != pos:
			return {}
		pos = m.get_end()
		if m.get_string(3) != "":
			var n := int(m.get_string(2)) if m.get_string(2) != "" else 1
			var c := int(m.get_string(3))
			if not CARAS_VALIDAS.has(c) or n < 1 or n > MAX_DADOS:
				return {}
			if not primero and m.get_string(1) == "":
				return {}
			terminos.append({"s": -1 if m.get_string(1) == "-" else 1, "c": c, "n": n})
		elif m.get_string(4) != "":
			mod += int(m.get_string(4))
		elif m.get_string(5) != "":
			mod += int(m.get_string(5))
		else:
			return {}
		primero = false
	if terminos.is_empty():
		return {}
	var cuerpos := 0
	for tm in terminos:
		cuerpos += int(tm["n"]) * (2 if tm["c"] == 100 and not _d100_una() else 1)
	if cuerpos > MAX_DADOS:
		return {}
	return {"terminos": terminos, "mod": mod, "cuerpos": cuerpos}


func _texto_formula(terminos: Array, mod: int) -> String:
	var s := ""
	for i in terminos.size():
		var tm: Dictionary = terminos[i]
		var signo := "-" if tm["s"] < 0 else ("+" if i > 0 else "")
		s += "%s%dd%d" % [signo, tm["n"], tm["c"]]
	if mod != 0:
		s += ("+%d" % mod) if mod > 0 else ("%d" % mod)
	return s


func _dados_activos() -> int:
	var n := 0
	for t in _tiradas:
		n += (t as Tirada).dados.size()
	return n


func _hacer_sitio(necesarios: int) -> void:
	while _dados_activos() + necesarios > MAX_DADOS and not _tiradas.is_empty():
		_descartar(_tiradas[0])


func _descartar(t: Tirada) -> void:
	for d in t.dados:
		if is_instance_valid(d):
			d.queue_free()
	_tiradas.erase(t)
	_luz_visible()


func _luz_visible() -> void:
	_luz.visible = Ajustes.calidad == "alta" and not _tiradas.is_empty()


## Tira una fórmula desde el cielo con impulso aleatorio. false si no es válida.
func tirar_formula(texto: String, tira: String, col: Variant = null) -> bool:
	var f := _analizar(texto)
	if f.is_empty():
		return false
	var t := Tirada.new()
	t.quien = tira if tira != "" else quien
	t.color = _a_color(col)
	t.terminos = f["terminos"]
	t.modificador = f["mod"]
	t.formula = _texto_formula(t.terminos, t.modificador)
	_hacer_sitio(int(f["cuerpos"]))
	_asegurar_suelo()
	var especificaciones: Array = []
	for tm in t.terminos:
		for i in int(tm["n"]):
			if tm["c"] == 100 and _d100_una():
				especificaciones.append({"c": 100, "d": 0})
			elif tm["c"] == 100:
				especificaciones.append({"c": 10, "d": 1})
				especificaciones.append({"c": 10, "d": 0})
			else:
				especificaciones.append({"c": tm["c"], "d": 0, "t": _tipo_d6() if tm["c"] == 6 else ""})
	var c := _centro_camara()
	c.y = base_y
	var m := _medidas()
	c.x = clampf(c.x, 3.0, maxf(3.0, m.x - 3.0))
	c.z = clampf(c.z, 3.0, maxf(3.0, m.y - 3.0))
	var n := especificaciones.size()
	var cols := ceili(sqrt(float(n)))
	for i in n:
		var d := _crear_dado(t, especificaciones[i], material_actual)
		var gx := (i % cols) - (cols - 1) * 0.5
		var gz := (i / cols) - (ceili(float(n) / cols) - 1) * 0.5
		d.global_position = c + Vector3(gx * 1.7 + randf_range(-0.3, 0.3), 4.5 + randf() * 2.0 + i * 0.5, gz * 1.7 + randf_range(-0.3, 0.3))
		d.global_transform.basis = Basis(Quaternion(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(), randf() * TAU))
		var dir := Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized() * randf_range(2.0, 7.0)
		d.linear_velocity = dir + Vector3(0, randf_range(-2.0, 1.0), 0)
		d.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * randf_range(10.0, 24.0)
	_registrar(t)
	return true


func _a_color(c: Variant) -> Color:
	if c is Color:
		return c
	if c is String and (c as String).is_valid_html_color():
		return Color(c)
	return Color("e9c477")


func _crear_dado(t: Tirada, esp: Dictionary, mat: int) -> Dado:
	var d := Dado.new()
	d.configurar(int(esp["c"]), int(esp["d"]) == 1, mat, false, escala_dados, str(esp.get("t", "")))
	add_child(d)
	t.dados.append(d)
	t.cuerpos.append({"c": int(esp["c"]), "d": int(esp["d"]), "m": mat, "t": str(esp.get("t", ""))})
	d.body_entered.connect(_choque.bind(d, t))
	return d


func _registrar(t: Tirada) -> void:
	for d in t.dados:
		t.q_prev.append(Quaternion.IDENTITY)
	_tiradas.append(t)
	_luz_visible()
	_grabar(t)


func _choque(otro: Node, d: Dado, t: Tirada) -> void:
	if t.fase != "sim":
		return
	var v := d.velocidad_previa
	if otro is Dado:
		v = maxf(v, (otro as Dado).velocidad_previa) * 0.7
	if v < 0.9 or d.tiempo_sonido > 0.0:
		return
	d.tiempo_sonido = 0.06
	var vol := clampf(v / 14.0, 0.08, 1.0)
	Sonido.tocar("dado", vol)
	t.eventos.append(t.frames)
	t.eventos.append(int(vol * 100.0))


# ------------------------------------------------------------------ simulación
func _physics_process(delta: float) -> void:
	var m := _medidas()
	for t in _tiradas.duplicate():
		var tr: Tirada = t
		if tr.fase != "sim":
			continue
		tr.tiempo += delta
		tr.acum += delta
		var quietos := true
		for d in tr.dados:
			var dd: Dado = d
			dd.tiempo_sonido = maxf(0.0, dd.tiempo_sonido - delta)
			# límite de velocidad: ningún dado sale disparado
			if dd.linear_velocity.length() > V_MAX:
				dd.linear_velocity = dd.linear_velocity.normalized() * V_MAX
			if dd.angular_velocity.length() > W_MAX:
				dd.angular_velocity = dd.angular_velocity.normalized() * W_MAX
			# fuera de la bandeja (atravesó techo, suelo o pared): vuelve a tirarse desde arriba
			var p := dd.global_position - Vector3(0.0, base_y, 0.0)
			if p.y < -1.2 or p.y > 12.0 or p.x < -0.6 or p.x > m.x + 0.6 or p.z < -0.6 or p.z > m.y + 0.6 or not p.is_finite():
				_retirar(dd, true)
				tr.salidas += 1
				quietos = false
				continue
			if not (dd.sleeping or (dd.linear_velocity.length() < 0.06 and dd.angular_velocity.length() < 0.35)):
				quietos = false
		while tr.acum >= 1.0 / HZ:
			tr.acum -= 1.0 / HZ
			_grabar(tr)
		for d in tr.dados:
			(d as Dado).velocidad_previa = (d as Dado).linear_velocity.length()
		tr.quieto = tr.quieto + delta if quietos else 0.0
		if tr.quieto > 0.5 or tr.tiempo > 9.0:
			# de canto, ladeado o montado sobre otro: se empuja y, si sigue mal, se vuelve a tirar (la cara solo se lee con el dado plano y quieto)
			var torcidos: Array = []
			for d in tr.dados:
				if (d as Dado).planitud() < 0.985:
					torcidos.append(d)
			if not torcidos.is_empty() and tr.reintentos < MAX_REINTENTOS and tr.tiempo < 13.0:
				tr.reintentos += 1
				tr.quieto = 0.0
				for d in torcidos:
					_retirar(d, tr.reintentos >= 3)
			elif tr.quieto > 0.5 or tr.tiempo > 13.0:
				_terminar_sim(tr)


## Un dado mal caído: empujón (o, con `desde_arriba`, se coloca otra vez sobre la bandeja y vuelve a caer).
func _retirar(d: Dado, desde_arriba: bool) -> void:
	d.sleeping = false
	if desde_arriba:
		var c := _centro_camara()
		var m := _medidas()
		c.x = clampf(c.x, 3.0, maxf(3.0, m.x - 3.0))
		c.z = clampf(c.z, 3.0, maxf(3.0, m.y - 3.0))
		d.global_position = Vector3(c.x + randf_range(-1.5, 1.5), base_y + 4.0 + randf() * 1.5, c.z + randf_range(-1.5, 1.5))
		d.global_transform.basis = Basis(Quaternion(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(), randf() * TAU))
		d.linear_velocity = Vector3(randf_range(-2, 2), -1.0, randf_range(-2, 2))
		d.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 8.0
	else:
		d.apply_central_impulse(Vector3(randf_range(-0.25, 0.25), 0.55, randf_range(-0.25, 0.25)))
		d.apply_torque_impulse(Vector3(randf_range(-0.15, 0.15), randf_range(-0.05, 0.05), randf_range(-0.15, 0.15)))


func _grabar(t: Tirada) -> void:
	var ini := t.buffer.size()
	t.buffer.resize(ini + t.dados.size() * BYTES_CUERPO)
	var o := ini
	for i in t.dados.size():
		var d: Node3D = t.dados[i]
		var p := d.global_position
		var q := Quaternion(d.global_transform.basis.orthonormalized())
		if q.dot(t.q_prev[i]) < 0.0:
			q = Quaternion(-q.x, -q.y, -q.z, -q.w)
		t.q_prev[i] = q
		t.buffer.encode_u16(o, clampi(roundi((p.x + OFF_POS) * ESC_POS), 0, 65535))
		t.buffer.encode_u16(o + 2, clampi(roundi((p.y + OFF_POS) * ESC_POS), 0, 65535))
		t.buffer.encode_u16(o + 4, clampi(roundi((p.z + OFF_POS) * ESC_POS), 0, 65535))
		t.buffer.encode_s16(o + 6, roundi(q.x * 32767.0))
		t.buffer.encode_s16(o + 8, roundi(q.y * 32767.0))
		t.buffer.encode_s16(o + 10, roundi(q.z * 32767.0))
		t.buffer.encode_s16(o + 12, roundi(q.w * 32767.0))
		o += BYTES_CUERPO
	t.frames += 1


## Último recurso: un dado que sigue apoyado en otro tras varios intentos se posa plano en un hueco libre (se ve el movimiento y
## queda grabado para los demás). El número nunca se lee con el dado ladeado.
func _enderezar(t: Tirada) -> void:
	for d0 in t.dados:
		var d: Dado = d0
		if d.planitud() >= 0.985:
			continue
		d.freeze = true
		var b := d.global_transform.basis.orthonormalized()
		var final := Basis(d.giro_plano()) * b
		var bajo := INF
		for h in d.get_children():
			if h is CollisionShape3D and (h as CollisionShape3D).shape is ConvexPolygonShape3D:
				for p in ((h as CollisionShape3D).shape as ConvexPolygonShape3D).points:
					bajo = minf(bajo, (final * p).y)
		if bajo == INF:
			bajo = -0.5
		var m := _medidas()
		var ini := d.global_position
		var destino := Vector3(ini.x, base_y - bajo, ini.z)
		for k in 60:
			var r := 0.35 * sqrt(float(k)) * 1.6
			var c := Vector3(clampf(ini.x + cos(k * 2.4) * r, 1.0, m.x - 1.0), destino.y, clampf(ini.z + sin(k * 2.4) * r, 1.0, m.y - 1.0))
			var libre := true
			for x in _tiradas:
				for o in (x as Tirada).dados:
					if o != d and is_instance_valid(o) and Vector2((o as Node3D).global_position.x - c.x, (o as Node3D).global_position.z - c.z).length() < 1.15 * escala_dados:
						libre = false
			destino = c
			if libre:
				break
		var q0 := b.get_rotation_quaternion()
		var q1 := final.get_rotation_quaternion()
		for k in 8:
			var f := float(k + 1) / 8.0
			d.global_transform = Transform3D(Basis(q0.slerp(q1, f)), ini.lerp(destino, f) + Vector3.UP * sin(f * PI) * 0.6)
			_grabar(t)


func _terminar_sim(t: Tirada) -> void:
	_enderezar(t)
	_grabar(t)
	for d in t.dados:
		(d as Dado).freeze = true
	t.resultados = _calcular_resultados(t)
	t.total = _calcular_total(t)
	t.datos = {
		"quien": t.quien, "formula": t.formula, "resultados": t.resultados, "total": t.total,
		"color": "#" + t.color.to_html(false),
		"trayectoria": {
			"v": 1, "hz": int(HZ), "frames": t.frames, "cuerpos": t.cuerpos, "mod": t.modificador,
			"terminos": t.terminos, "tam": t.buffer.size(), "ev": t.eventos,
			"b64": Marshalls.raw_to_base64(t.buffer.compress(FileAccess.COMPRESSION_DEFLATE)),
		},
	}
	_terminada(t)
	tirada_hecha.emit(t.datos)


func _calcular_resultados(t: Tirada) -> Array:
	var res: Array = []
	var i := 0
	for tm in t.terminos:
		for k in int(tm["n"]):
			if tm["c"] == 100 and int(t.cuerpos[i]["c"]) == 100:
				res.append((t.dados[i] as Dado).valor_arriba())
				i += 1
			elif tm["c"] == 100:
				var dec: Dado = t.dados[i]
				var uni: Dado = t.dados[i + 1]
				i += 2
				var v: int = dec.valor_suma() + uni.valor_arriba() % 10
				res.append(100 if v == 0 else v)
			else:
				res.append((t.dados[i] as Dado).valor_arriba())
				i += 1
	return res


func _calcular_total(t: Tirada) -> int:
	var total := t.modificador
	var i := 0
	for tm in t.terminos:
		for k in int(tm["n"]):
			total += int(tm["s"]) * int(t.resultados[i])
			i += 1
	return total


# ------------------------------------------------------------------ resultado
func _terminada(t: Tirada) -> void:
	t.fase = "espera"
	t.espera = maxf(tiempo_resultado, 0.8)
	for d in t.dados:
		_brillar(d)
		var dd := d as Dado
		var n := dd.valor_arriba()
		var txt := ("%02d" % (n * 10)) if dd.decenas else str(n % 10 if int(t.terminos[0]["c"]) == 100 and dd.caras == 10 else n)
		var cn := Color("f6e3b4")
		if dd.caras_logicas == 20 and (n == 20 or n == 1):
			cn = Color("a6e39a") if n == 20 else Color("ff9080")
		dd.mostrar_numero(txt, cn)
	var natural := ""
	if t.terminos.size() == 1 and t.terminos[0]["n"] == 1 and t.terminos[0]["c"] == 20:
		if t.resultados[0] == 20:
			natural = "20"
		elif t.resultados[0] == 1:
			natural = "1"
	_mostrar_aviso(t, natural)
	var col := "#e9c477"
	if natural == "20":
		col = "#9cc79a"
	elif natural == "1":
		col = "#e07a6a"
	var detalle := ""
	if t.resultados.size() > 1 or t.modificador != 0:
		detalle = " [color=#a8916c](%s)[/color]" % ", ".join(PackedStringArray(t.resultados.map(func(n): return str(n))))
	resultado.emit("[b]%s[/b] tira %s: [color=%s][b]%d[/b][/color]%s" % [str(t.quien).replace("[", "[lb]"), t.formula, col, t.total, detalle])


func _brillar(d: Dado) -> void:
	var tw := create_tween()
	tw.tween_property(d, "brillo", 1.4, 0.12)
	tw.tween_property(d, "brillo", 0.35, 0.9).set_trans(Tween.TRANS_SINE)
	tw.tween_property(d, "brillo", 0.0, 2.0)


func _crear_aviso() -> void:
	_aviso = Control.new()
	_aviso.set_anchors_preset(Control.PRESET_FULL_RECT)
	_aviso.anchor_bottom = 0.58        # en el tercio de arriba: no tapa los dados del centro
	_aviso.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aviso.visible = false
	_capa.add_child(_aviso)
	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	centro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aviso.add_child(centro)
	var caja := VBoxContainer.new()
	caja.name = "caja"
	caja.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caja.alignment = BoxContainer.ALIGNMENT_CENTER
	centro.add_child(caja)
	_aviso_nombre = _etiqueta_aviso(34)
	caja.add_child(_aviso_nombre)
	var pila := Control.new()
	pila.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pila.custom_minimum_size = Vector2(520, 200)
	caja.add_child(pila)
	_aviso_glow = _etiqueta_aviso(170)
	_aviso_glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	pila.add_child(_aviso_glow)
	_aviso_num = _etiqueta_aviso(170)
	_aviso_num.set_anchors_preset(Control.PRESET_FULL_RECT)
	pila.add_child(_aviso_num)
	_aviso_sub = _etiqueta_aviso(30)
	caja.add_child(_aviso_sub)


func _etiqueta_aviso(tam: int) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", Estilo.fuente_titulo if tam > 100 else Estilo.fuente_ui_negrita)
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_outline_color", Color("0d0805"))
	l.add_theme_constant_override("outline_size", maxi(4, tam / 14))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_x", maxi(2, tam / 28))
	l.add_theme_constant_override("shadow_offset_y", maxi(3, tam / 20))
	return l


func _mostrar_aviso(t: Tirada, natural: String) -> void:
	if not ver_resultado_grande:
		return
	var col := Color("f0cf7d")
	if natural == "20":
		col = Color("7fe08a")
	elif natural == "1":
		col = Color("ff5a4a")
	_aviso_nombre.text = t.quien
	_aviso_nombre.add_theme_color_override("font_color", Color(t.color).lightened(0.25))
	_aviso_num.text = str(t.total)
	_aviso_num.add_theme_color_override("font_color", col)
	_aviso_glow.text = str(t.total)
	_aviso_glow.add_theme_color_override("font_color", Color(col, 0.0))
	_aviso_glow.add_theme_color_override("font_outline_color", Color(col, 0.38))
	_aviso_glow.add_theme_constant_override("outline_size", 54)
	var sub := t.formula
	if t.resultados.size() > 1 or t.modificador != 0:
		sub += "   =   " + " + ".join(PackedStringArray(t.resultados.map(func(n): return str(n))))
		if t.modificador != 0:
			sub += (" + %d" % t.modificador) if t.modificador > 0 else (" - %d" % -t.modificador)
	_aviso_sub.text = sub
	_aviso_sub.add_theme_color_override("font_color", Color("eadcbc"))
	if _tween_aviso:
		_tween_aviso.kill()
	_aviso.visible = true
	_aviso.modulate = Color(1, 1, 1, 0)
	var caja: Control = _aviso.get_node("CenterContainer/caja") if _aviso.has_node("CenterContainer/caja") else null
	if caja == null:
		caja = _aviso_num.get_parent().get_parent() as Control
	caja.pivot_offset = caja.size * 0.5
	caja.scale = Vector2(0.3, 0.3)
	_tween_aviso = create_tween().set_parallel(true)
	_tween_aviso.tween_property(_aviso, "modulate:a", 1.0, 0.12)
	_tween_aviso.tween_property(caja, "scale", Vector2(1.18, 1.18), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween_aviso.chain().tween_property(caja, "scale", Vector2(1.0, 1.0), 0.18).set_trans(Tween.TRANS_SINE)
	_aviso_num.modulate = Color(1.5, 1.5, 1.5, 1.0)
	_aviso_glow.modulate = Color(1, 1, 1, 1.0)
	_tween_aviso.parallel().tween_property(_aviso_num, "modulate", Color.WHITE, 0.45)
	_tween_aviso.chain().tween_interval(2.6)
	_tween_aviso.chain().tween_property(_aviso, "modulate:a", 0.0, 0.7)
	_tween_aviso.chain().tween_callback(func() -> void: _aviso.visible = false)


# ------------------------------------------------------------------ reproducir la tirada de otro
func reproducir(datos: Dictionary) -> void:
	var tj = datos.get("trayectoria")
	if typeof(tj) != TYPE_DICTIONARY:
		return
	var bytes: PackedByteArray = Marshalls.base64_to_raw(str(tj.get("b64", "")))
	var tam := int(tj.get("tam", 0))
	if bytes.is_empty() or tam <= 0:
		return
	bytes = bytes.decompress(tam, FileAccess.COMPRESSION_DEFLATE)
	var cuerpos: Array = tj.get("cuerpos", [])
	if bytes.size() != tam or cuerpos.is_empty() or cuerpos.size() > MAX_DADOS:
		return
	var t := Tirada.new()
	t.local = false
	t.quien = str(datos.get("quien", ""))
	t.formula = str(datos.get("formula", ""))
	t.color = _a_color(datos.get("color"))
	t.resultados = datos.get("resultados", [])
	t.total = int(datos.get("total", 0))
	t.terminos = tj.get("terminos", [])
	t.modificador = int(tj.get("mod", 0))
	t.buffer = bytes
	t.frames = int(tj.get("frames", 0))
	t.eventos = tj.get("ev", [])
	t.fase = "repro"
	_hacer_sitio(cuerpos.size())
	for c in cuerpos:
		var d := Dado.new()
		d.configurar(int(c["c"]), int(c["d"]) == 1, int(c["m"]), true, escala_dados, str(c.get("t", "")))
		add_child(d)
		t.dados.append(d)
		t.cuerpos.append(c)
	t.sonados = 0
	_tiradas.append(t)
	_luz_visible()
	_poner_frame(t, 0.0)


func _poner_frame(t: Tirada, tiempo: float) -> void:
	var f := clampf(tiempo * HZ, 0.0, float(t.frames - 1))
	var i0 := int(floor(f))
	var i1 := mini(i0 + 1, t.frames - 1)
	var a := f - i0
	var n := t.dados.size()
	for i in n:
		var p0 := _leer(t.buffer, (i0 * n + i) * BYTES_CUERPO)
		var p1 := _leer(t.buffer, (i1 * n + i) * BYTES_CUERPO)
		var d: Node3D = t.dados[i]
		d.global_position = (p0[0] as Vector3).lerp(p1[0], a)
		var q: Quaternion = (p0[1] as Quaternion).slerp(p1[1], a)
		d.global_transform.basis = Basis(q.normalized())


func _leer(b: PackedByteArray, o: int) -> Array:
	var p := Vector3(b.decode_u16(o) / ESC_POS - OFF_POS, b.decode_u16(o + 2) / ESC_POS - OFF_POS, b.decode_u16(o + 4) / ESC_POS - OFF_POS)
	var q := Quaternion(b.decode_s16(o + 6) / 32767.0, b.decode_s16(o + 8) / 32767.0, b.decode_s16(o + 10) / 32767.0, b.decode_s16(o + 12) / 32767.0)
	return [p, q]


# ------------------------------------------------------------------ bucle
func _process(delta: float) -> void:
	for t in _tiradas.duplicate():
		var tr: Tirada = t
		match tr.fase:
			"repro":
				tr.t_repro += delta
				_poner_frame(tr, tr.t_repro)
				var fa := int(tr.t_repro * HZ)
				while tr.sonados * 2 < tr.eventos.size() and int(tr.eventos[tr.sonados * 2]) <= fa:
					Sonido.tocar("dado", float(tr.eventos[tr.sonados * 2 + 1]) / 100.0)
					tr.sonados += 1
				if tr.t_repro >= float(tr.frames - 1) / HZ:
					_terminada(tr)
			"espera":
				tr.espera -= delta
				if tr.espera <= 0.0:
					tr.fase = "fundido"
			"fundido":
				tr.f_fundido += delta / 1.0
				for d in tr.dados:
					if is_instance_valid(d):
						(d as Dado).fundido = clampf(tr.f_fundido, 0.0, 1.0)
				if tr.f_fundido >= 1.0:
					_descartar(tr)
	_procesar_mano(delta)


# ------------------------------------------------------------------ coger, agitar y lanzar
func _suelo_en(pantalla: Vector2, altura: float) -> Variant:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return null
	var o := cam.project_ray_origin(pantalla)
	var n := cam.project_ray_normal(pantalla)
	return Plane(Vector3.UP, altura).intersects_ray(o, n)


func hay_mano() -> bool:
	return not _mano.is_empty()


## Coge un dado (o dos si es d100) y lo lleva con el ratón; se lanza al soltar el botón izquierdo.
func coger(caras: int, material: int = -1) -> void:
	if not CARAS_VALIDAS.has(caras) or not _mano.is_empty():
		return
	var mat := material_actual if material < 0 else material
	var una := caras == 100 and _d100_una()
	_hacer_sitio(2 if caras == 100 and not una else 1)
	var t := Tirada.new()
	t.quien = quien
	t.color = color
	t.terminos = [{"s": 1, "c": caras, "n": 1}]
	t.formula = "d%d" % caras
	var esp: Array = []
	if una:
		esp = [{"c": 100, "d": 0}]
	elif caras == 100:
		esp = [{"c": 10, "d": 1}, {"c": 10, "d": 0}]
	else:
		esp = [{"c": caras, "d": 0, "t": _tipo_d6() if caras == 6 else ""}]
	_asegurar_suelo()
	for e in esp:
		var d := _crear_dado(t, e, mat)
		d.freeze = true
		d.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		d.collision_layer = 0
		d.collision_mask = 0
		_mano.append(d)
	var c := _centro_camara()
	_mano_pos = Vector3(c.x, base_y + ALTURA_MANO, c.z)
	_mano_obj = _mano_pos
	if _suelo_en(get_viewport().get_mouse_position(), base_y + ALTURA_MANO) != null:
		_mano_obj = _suelo_en(get_viewport().get_mouse_position(), base_y + ALTURA_MANO)
		_mano_pos = _mano_obj
	_mano_hist.clear()
	_mano_ang = Vector3.ZERO
	mano_externa = false
	t.fase = "mano"
	_tiradas.append(t)
	_luz_visible()
	Sonido.tocar("dado", 0.3)


func _procesar_mano(delta: float) -> void:
	if _mano.is_empty():
		return
	if not mano_externa:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			soltar()
			return
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_key_pressed(KEY_ESCAPE):
			_cancelar_mano()
			return
		var p: Variant = _suelo_en(get_viewport().get_mouse_position(), base_y + ALTURA_MANO)
		if p != null:
			var m := _medidas()
			_mano_obj = Vector3(clampf(p.x, 0.8, m.x - 0.8), base_y + ALTURA_MANO, clampf(p.z, 0.8, m.y - 0.8))
	var antes := _mano_pos
	_mano_pos = _mano_pos.lerp(_mano_obj, 1.0 - exp(-22.0 * delta))
	var vel := (_mano_pos - antes) / maxf(delta, 0.0001)
	var ahora := Time.get_ticks_msec() / 1000.0
	_mano_hist.append([ahora, _mano_pos])
	while _mano_hist.size() > 2 and ahora - float(_mano_hist[0][0]) > 0.12:
		_mano_hist.pop_front()
	# agitar: el giro sigue a la velocidad del ratón
	var giro := Vector3(vel.z, 0.0, -vel.x) * 0.5
	_mano_ang = _mano_ang.lerp(giro + Vector3(0.0, 1.5, 0.0), 1.0 - exp(-8.0 * delta))
	var n := _mano.size()
	for i in n:
		var d: Dado = _mano[i]
		var off := Vector3((i - (n - 1) * 0.5) * 1.25, 0.0, 0.0)
		d.global_position = _mano_pos + off
		var b := d.global_transform.basis
		if _mano_ang.length() > 0.001:
			b = Basis(_mano_ang.normalized(), _mano_ang.length() * delta) * b
		d.global_transform.basis = b.orthonormalized()
	if Engine.get_physics_frames() % 6 == 0 and vel.length() > 14.0:
		Sonido.tocar("dado", clampf(vel.length() / 60.0, 0.05, 0.4))


func _cancelar_mano() -> void:
	for t in _tiradas.duplicate():
		if (t as Tirada).fase == "mano":
			_descartar(t)
	_mano.clear()


## Suelta los dados de la mano. Sin argumento usa la velocidad que lleva el ratón.
func soltar(velocidad: Variant = null) -> void:
	if _mano.is_empty():
		return
	mano_externa = false
	var v := Vector3.ZERO
	if velocidad is Vector3:
		v = velocidad
	elif _mano_hist.size() >= 2:
		var a: Array = _mano_hist[0]
		var b: Array = _mano_hist[_mano_hist.size() - 1]
		var dt := maxf(float(b[0]) - float(a[0]), 0.03)
		v = ((b[1] as Vector3) - (a[1] as Vector3)) / dt
	v.y = 0.0
	if v.length() > 30.0:
		v = v.normalized() * 30.0
	var t: Tirada = null
	for x in _tiradas:
		if (x as Tirada).fase == "mano":
			t = x
	if t == null:
		_mano.clear()
		return
	var m := _medidas()
	var n := _mano.size()
	for i in n:
		var d: Dado = _mano[i]
		d.freeze = false
		d.collision_layer = Dado.CAPA
		d.collision_mask = Dado.CAPA
		var rapido := v.length()
		d.linear_velocity = v * 0.9 + Vector3(randf_range(-0.6, 0.6), -1.0, randf_range(-0.6, 0.6)) + Vector3(0, 0, (i - (n - 1) * 0.5) * 0.8)
		var eje := Vector3.UP.cross(v)
		var giro := eje * 0.9 + _mano_ang * 0.6
		d.angular_velocity = giro + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * (4.0 + minf(rapido, 20.0) * 0.5)
	_mano.clear()
	_mano_hist.clear()
	t.fase = "sim"
	t.acum = 0.0
	t.tiempo = 0.0
	t.quieto = 0.0
	t.buffer = PackedByteArray()
	t.frames = 0
	for d in t.dados:
		t.q_prev.append(Quaternion.IDENTITY)
	_grabar(t)
	Sonido.tocar("dado", clampf(v.length() / 25.0, 0.1, 0.5))
