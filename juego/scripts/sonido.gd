extends Node
## Autoload Sonido: efectos de madera y pergamino (Kenney, CC0). Todos los botones suenan solos.
## Uso: Sonido.tocar("ficha"). Grupos: boton, ficha, soltar, dado, pergamino, dibujo, ping, turno, error, golpe, cura.

var volumen := 0.8
var volumen_musica := 0.5
var _musica: Array[AudioStreamPlayer] = []
var _pista := ""
var _vol_mapa := 1.0
var _fundido := 2.0
var _activa := 0
var _sonidos := {}
var _voces: Array[AudioStreamPlayer] = []
var _siguiente := 0


func _ready() -> void:
	var dir := DirAccess.open("res://sonidos")
	if dir:
		for f in dir.get_files():
			var nombre := f.trim_suffix(".import")
			if not nombre.ends_with(".ogg"):
				continue
			var grupo := nombre.get_slice("_", 0)
			if not _sonidos.has(grupo):
				_sonidos[grupo] = []
			var s = load("res://sonidos/" + nombre)
			if s and not _sonidos[grupo].has(s):
				_sonidos[grupo].append(s)
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voces.append(p)
	get_tree().node_added.connect(_al_anadir)
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.volume_db = -80.0
		add_child(m)
		_musica.append(m)


## Pistas de ambiente disponibles (las de Vesperial en res://musica).
const PISTAS := ["hoguera", "tienda", "bazar", "batalla", "batalla_jefe", "menu"]


## Música de ambiente con fundido cruzado: una de PISTAS o "" / "silencio" para callar. Solo la usan los mapas.
## vol_mapa (0 a 1, el "volumen_musica" del mapa) multiplica el volumen de los ajustes; fundido en segundos (el "fundido_musica" del mapa).
func musica(nombre: String, vol_mapa: float = 1.0, fundido: float = 2.0) -> void:
	if nombre == "silencio":
		nombre = ""
	_vol_mapa = clampf(vol_mapa, 0.0, 1.0)
	_fundido = maxf(fundido, 0.05)
	if nombre == _pista:
		aplicar_volumen_musica()
		return
	_pista = nombre
	var vieja := _musica[_activa]
	_activa = 1 - _activa
	var nueva := _musica[_activa]
	var tw := create_tween().set_parallel(true)
	tw.tween_property(vieja, "volume_db", -80.0, _fundido)
	if nombre != "" and ResourceLoader.exists("res://musica/%s.ogg" % nombre):
		var st = load("res://musica/%s.ogg" % nombre)
		if st is AudioStreamOggVorbis:
			st.loop = true
		nueva.stream = st
		nueva.volume_db = -80.0
		nueva.play()
		tw.tween_property(nueva, "volume_db", _db_musica(), _fundido)


func pista_actual() -> String:
	return _pista


func _db_musica() -> float:
	var v := volumen_musica * _vol_mapa
	return linear_to_db(maxf(v, 0.001)) if v > 0.0 else -80.0


## Tras cambiar volumen_musica en los ajustes: se oye al momento.
func aplicar_volumen_musica() -> void:
	var p := _musica[_activa]
	if p.playing:
		p.volume_db = _db_musica()

func tocar(grupo: String, vol := 1.0) -> void:
	var lista: Array = _sonidos.get(grupo, [])
	if lista.is_empty() or volumen <= 0.0:
		return
	var p := _voces[_siguiente]
	_siguiente = (_siguiente + 1) % _voces.size()
	p.stream = lista[randi() % lista.size()]
	p.pitch_scale = randf_range(0.93, 1.07)
	p.volume_db = linear_to_db(clampf(volumen * vol, 0.001, 1.0))
	p.play()


func _al_anadir(n: Node) -> void:
	if n is BaseButton and not n.has_meta("sin_sonido"):
		n.pressed.connect(func() -> void: tocar("boton", 0.7))


func _exit_tree() -> void:
	# Suelta los flujos al salir para que Godot no avise de recursos en uso.
	for p in _musica:
		p.stop()
		p.stream = null
	for p in _voces:
		p.stop()
		p.stream = null
	_sonidos.clear()
	OS.delay_msec(60)  # deja que el hilo de audio suelte las reproducciones antes de salir
