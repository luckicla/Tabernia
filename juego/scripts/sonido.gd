extends Node
## Autoload Sonido: efectos de madera y pergamino (Kenney, CC0). Todos los botones suenan solos.
## Uso: Sonido.tocar("ficha"). Grupos: boton, ficha, soltar, dado, pergamino, dibujo, ping, turno, error, golpe, cura.

var volumen := 0.8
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
