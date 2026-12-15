extends Node3D
## Criatura 3D animada (paquete de ChatGPT). Uso: const Criatura3D := preload("res://scripts/comun/criatura3d.gd")
##   var c := Criatura3D.new(); add_child(c); c.poner("trasgo", 2)   # id de criatura y variante (1 o 2)
##   c.animar("atacar")      # acción: suena una vez y vuelve a reposo/andar/correr con fundido
##   c.mover(velocidad)      # unidades por segundo: 0 reposo, hasta 3 andar, más correr (volar si es voladora y en_vuelo)
##   c.estado(pg_relativo)   # 0..1: si baja anima recibir_golpe, a 0 morir (se queda tumbada), si sube desde 0 se levanta
## También: atacar() (alterna atacar y atacar_2), tiene_animacion(n), tam_casillas, mide_casillas().
## Tamaño D&D en casillas: Pequeño y Mediano 1, Grande 2, Enorme 3, Gargantuesco 4 (1 casilla = 1 unidad = 1,5 m).
## Rendimiento (N95): sin animar si está lejos (distancia_anim) o fuera de pantalla (VisibleOnScreenNotifier3D), LODs de malla
## generados al importar, sombras fuera en calidad baja. Sin paquete de recursos no hace nada y no da error.

signal accion_terminada(nombre: String)
signal murio

const CASILLAS := {"Diminuto": 1, "Pequeño": 1, "Mediano": 1, "Grande": 2, "Enorme": 3, "Gargantuesco": 4}
const BUCLE := ["reposo", "andar", "correr", "volar", "planear"]
const METROS_POR_UNIDAD := 1.5
const FUNDIDO := 0.2

var id_criatura := ""
var variante := 1
var tam_casillas := 1
var en_vuelo := false           ## true: con velocidad 0 usa "volar" (si la criatura vuela) en vez de reposo
var distancia_anim := 45.0      ## más lejos de la cámara no se anima (en calidad baja se divide por dos al poner)
var velocidad_andar := 0.15     ## por debajo de esto, reposo
var velocidad_correr := 3.0     ## desde aquí, correr
var muerta := false
var escala_extra := 1.0         ## factor propio (modelos de usuario); se multiplica por el ajuste al tamaño D&D

var _modelo: Node3D
var _anim: AnimationPlayer
var _notif: VisibleOnScreenNotifier3D
var _ficha := {}
var _base := "reposo"
var _accion := ""
var _pg := 1.0
var _alterna := false
var _en_pantalla := true
var _lejos := false
var _reloj := 0.0


## Carga la criatura (id de criatura "trasgo" o de modelo "trasgo_v2") y la escala al tamaño D&D. Devuelve false si no hay modelo.
func poner(id: String, var_: int = 1) -> bool:
	_vaciar()
	var rec := _recursos()
	if rec == null:
		return false
	var mid := ""
	if rec.criatura(id).is_empty():
		var m: Dictionary = rec.datos_modelo(id)  # quizá ya es un id de modelo ("trasgo_v2")
		if m.has("criatura"):
			id = m["criatura"]
			var_ = int(m.get("variante", var_))
	mid = rec.modelo_criatura(id, var_)
	if mid == "":
		return false
	var nodo: Node3D = rec.instanciar(mid)
	if nodo == null:
		return false
	id_criatura = id
	variante = var_
	_ficha = rec.criatura(id)
	_modelo = nodo
	add_child(nodo)
	tam_casillas = int(CASILLAS.get(str(_ficha.get("tamano_dnd", "Mediano")), 1))
	_escalar()
	_buscar_animador()
	_preparar_rendimiento(rec)
	muerta = false
	_pg = 1.0
	_base = ""
	_accion = ""
	_elegir_base(true)
	return true


const ALIAS := {
	"reposo": ["idle", "stand", "reposo"], "andar": ["walk", "andar"], "correr": ["run", "correr"], "volar": ["fly", "volar"],
	"atacar": ["attack", "atacar"], "recibir_golpe": ["hit", "hurt", "damage", "recibir"], "morir": ["death", "die", "dead", "morir", "muerte"]}


## Pone un modelo propio ya instanciado (GLB subido por un usuario, p. ej. tab_criaturas). `tamano` es el tamaño D&D.
## Las animaciones con nombres en inglés (idle, walk, attack, hit, death...) se enlazan con las nuestras.
func poner_modelo(nodo: Node3D, tamano: String = "Mediano", escala: float = 1.0) -> bool:
	_vaciar()
	if nodo == null:
		return false
	var rec := _recursos()
	id_criatura = "propia"
	_modelo = nodo
	add_child(nodo)
	tam_casillas = int(CASILLAS.get(tamano, 1))
	var caja := _caja_visual(nodo)
	_ficha = {"tamano_dnd": tamano, "medidas_m": {"x": maxf(caja.size.x, 0.1), "z": maxf(caja.size.z, 0.1)}}
	escala_extra = escala
	_escalar()
	_buscar_animador()
	if _anim != null:
		_enlazar_alias()
	_preparar_rendimiento(rec if rec != null else self)
	muerta = false
	_pg = 1.0
	_base = ""
	_accion = ""
	_elegir_base(true)
	return true


func _enlazar_alias() -> void:
	var lib: AnimationLibrary = _anim.get_animation_library("")
	if lib == null:
		return
	var nombres := _anim.get_animation_list()
	for propio: String in ALIAS:
		if lib.has_animation(propio):
			continue
		for n: StringName in nombres:
			var m := String(n).to_lower()
			var hallada := false
			for a: String in ALIAS[propio]:
				if m.contains(a):
					hallada = true
					break
			if hallada:
				var anim := lib.get_animation(String(n)).duplicate()
				anim.loop_mode = Animation.LOOP_LINEAR if BUCLE.has(propio) else Animation.LOOP_NONE
				lib.add_animation(propio, anim)
				break


func _recursos() -> Node:
	return get_node_or_null("/root/Recursos")


func _vaciar() -> void:
	if _modelo != null:
		_modelo.queue_free()
	if _notif != null:
		_notif.queue_free()
	_modelo = null
	_anim = null
	_notif = null
	_ficha = {}


## Escala para que la criatura quepa en su tamaño D&D: tamaño real (1 unidad = 1,5 m) con la huella entre el 50 % y el 95 % de las casillas.
func _escalar() -> void:
	var med: Dictionary = _ficha.get("medidas_m", {})
	var huella := maxf(float(med.get("x", 1.0)), float(med.get("z", 1.0)))
	# La huella real de la malla manda sobre la de la ficha técnica (algunos modelos miden más de lo que dicen).
	_modelo.scale = Vector3.ONE
	var cj := _caja_visual(_modelo)
	if maxf(cj.size.x, cj.size.z) > 0.05:
		huella = maxf(cj.size.x, cj.size.z)
	if huella <= 0.01:
		huella = 1.0
	var s := 1.0 / METROS_POR_UNIDAD
	s = minf(s, float(tam_casillas) * 0.95 / huella)
	s = maxf(s, float(tam_casillas) * 0.5 / huella)
	_modelo.scale = Vector3.ONE * s * escala_extra


## Altura de la criatura ya escalada, en unidades (para colocar nombre y barra de la ficha).
func altura() -> float:
	if _modelo == null:
		return 1.0
	return _caja_visual(_modelo).end.y


## Cambia el tamaño en casillas (la ficha puede agrandarse con el gizmo) y vuelve a ajustar la escala.
func ajustar_a(casillas: int) -> void:
	if _modelo == null or casillas == tam_casillas:
		return
	tam_casillas = maxi(casillas, 1)
	_escalar()


func mide_casillas() -> int:
	return tam_casillas


func _buscar_animador() -> void:
	var l := _modelo.find_children("*", "AnimationPlayer", true, false)
	if l.is_empty():
		return
	_anim = l[0]
	_anim.playback_default_blend_time = FUNDIDO
	for n in _anim.get_animation_list():
		var a := _anim.get_animation(n)
		a.loop_mode = Animation.LOOP_LINEAR if BUCLE.has(String(n)) else Animation.LOOP_NONE
	if not _anim.animation_finished.is_connected(_al_terminar):
		_anim.animation_finished.connect(_al_terminar)


func _preparar_rendimiento(rec: Node) -> void:
	var alta: bool = bool(rec.get("calidad_alta")) if rec != null else true
	distancia_anim = 45.0 if alta else 22.0
	var caja := _caja_visual(_modelo)
	if caja.size == Vector3.ZERO:
		caja = AABB(Vector3(-0.5, 0, -0.5), Vector3.ONE)
	_notif = VisibleOnScreenNotifier3D.new()
	_notif.aabb = caja.grow(caja.get_longest_axis_size() * 0.15)
	add_child(_notif)
	_notif.screen_entered.connect(func(): _en_pantalla = true; _actualizar_activo())
	_notif.screen_exited.connect(func(): _en_pantalla = false; _actualizar_activo())
	if not alta:
		_poner_sombras(_modelo, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


func _poner_sombras(n: Node, modo: int) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = modo
	for h in n.get_children():
		_poner_sombras(h, modo)


## Caja que envuelve las mallas, en el espacio de este nodo (la escala del modelo ya está aplicada).
func _caja_visual(n: Node) -> AABB:
	var caja := AABB()
	var primera := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var local := _modelo.transform * _transform_hasta(mi, _modelo)
		var b := local * mi.get_aabb()
		if primera:
			caja = b
			primera = false
		else:
			caja = caja.merge(b)
	return caja


func _transform_hasta(n: Node3D, tope: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var a: Node = n
	while a != null and a != tope:
		if a is Node3D:
			t = (a as Node3D).transform * t
		a = a.get_parent()
	return t


func tiene_animacion(nombre: String) -> bool:
	return _anim != null and _anim.has_animation(nombre)


func animaciones() -> PackedStringArray:
	return PackedStringArray(_ficha.get("animaciones", []))


## Reproduce una animación por nombre. Las de bucle (reposo, andar, correr, volar, planear) pasan a ser la base;
## las demás suenan una vez y se vuelve a la base. "morir" deja la criatura tumbada.
func animar(nombre: String) -> void:
	if _anim == null:
		return
	if nombre == "morir":
		_morir()
		return
	if muerta:
		return
	if BUCLE.has(nombre):
		_base = ""
		_poner_base(nombre)
		return
	if not _anim.has_animation(nombre):
		return
	_accion = nombre
	_anim.play(nombre, FUNDIDO)
	_anim.speed_scale = 1.0


func atacar() -> void:
	_alterna = not _alterna
	if _alterna and tiene_animacion("atacar_2"):
		animar("atacar_2")
	else:
		animar("atacar")


## Velocidad de movimiento (unidades/s): elige reposo, andar o correr (o volar si vuela).
func mover(velocidad: float) -> void:
	if muerta:
		return
	var n := "reposo"
	if velocidad >= velocidad_correr and tiene_animacion("correr"):
		n = "correr"
	elif velocidad >= velocidad_andar and tiene_animacion("andar"):
		n = "andar"
	if en_vuelo and tiene_animacion("volar"):
		n = "volar"
	_poner_base(n)


## PG actuales entre 0 y 1. Si bajan: recibir_golpe; a 0: morir; si suben desde 0: se levanta.
func estado(pg_relativo: float) -> void:
	var nuevo := clampf(pg_relativo, 0.0, 1.0)
	var antes := _pg
	_pg = nuevo
	if nuevo <= 0.0:
		if not muerta:
			_morir()
		return
	if muerta:
		muerta = false
		_accion = ""
		_base = ""
		_elegir_base(true)
		return
	if nuevo < antes and tiene_animacion("recibir_golpe"):
		animar("recibir_golpe")


func _morir() -> void:
	if muerta:
		return
	muerta = true
	_accion = "morir"
	if tiene_animacion("morir"):
		_anim.play("morir", FUNDIDO)
		_anim.speed_scale = 1.0
	murio.emit()


func _poner_base(nombre: String) -> void:
	if not tiene_animacion(nombre):
		nombre = "reposo"
	if nombre == _base:
		return
	_base = nombre
	if _accion == "" and _anim != null:
		_anim.play(nombre, FUNDIDO)


func _elegir_base(forzar := false) -> void:
	if _anim == null:
		return
	var n := "volar" if (en_vuelo and tiene_animacion("volar")) else "reposo"
	if forzar:
		_base = ""
	_poner_base(n)


func _al_terminar(nombre: StringName) -> void:
	if String(nombre) == "morir" or muerta:
		return
	if _accion == String(nombre):
		var fin := _accion
		_accion = ""
		if _anim != null and _anim.has_animation(_base):
			_anim.play(_base, FUNDIDO)
		accion_terminada.emit(fin)


# --------------------------------------------------------------- rendimiento
func _process(delta: float) -> void:
	_reloj += delta
	if _reloj < 0.3 or _anim == null:
		return
	_reloj = 0.0
	var cam := get_viewport().get_camera_3d()
	var lejos := false
	if cam != null:
		lejos = cam.global_position.distance_squared_to(global_position) > distancia_anim * distancia_anim
	if lejos != _lejos:
		_lejos = lejos
		_actualizar_activo()


func _actualizar_activo() -> void:
	if _anim == null:
		return
	_anim.active = _en_pantalla and not _lejos
