extends PanelContainer
## Herramientas del master, en horizontal por defecto (orientacion(false) para vertical). Solo señales: la mesa y main.gd reaccionan.

signal herramienta_elegida(nombre: String)
signal accion(nombre: String)

## [clave, icono, tooltip (qué hace), tecla de atajo]. Sin nombres visibles: el tooltip sale en 0,12 s.
const HERRAMIENTAS := [
	["seleccionar", "seleccionar", "Seleccionar: pulsa una ficha para ver su ficha y arrástrala para moverla (el master mueve todas).", KEY_1],
	["medir", "medir", "Medir: arrastra desde una casilla para ver la distancia en casillas y en pies.", KEY_2],
	["plantillas", "", "Plantillas de área: círculo, cono, línea o cubo para ver a quién alcanza un conjuro.", KEY_3],
	["dibujar", "dibujar", "Dibujar: traza a mano alzada sobre el mapa; lo ven todos.", KEY_4],
	["niebla", "", "Niebla de guerra: revelar o tapar casillas arrastrando por el mapa.", KEY_5],
	["ping", "destello_de_impacto", "Señalar: pulsa un punto y todos ven un aviso ahí.", KEY_6],
	["enemigo", "enemigo", "Enemigo rápido: pulsa una casilla para colocar un enemigo al instante.", KEY_7],
]
const PLANTILLAS := [["circulo", "Círculo"], ["cono", "Cono"], ["linea", "Línea"], ["cubo", "Cubo"]]
const NIEBLA := [["niebla_revelar", "Revelar casillas"], ["niebla_tapar", "Tapar casillas"]]
const ACCIONES := [
	["niebla_activar", "niebla", "Activar o desactivar la niebla de guerra para los jugadores.", true, KEY_N],
	["borrar_marcas", "humo_negro", "Borrar todas las marcas y dibujos de la mesa.", false, KEY_C],
	["tirada_secreta", "tirada_secreta", "Tirada secreta: solo la ves tú.", false, KEY_T],
	["forzar_camara", "grupo", "Obligar a todos a mirar donde miras tú.", false, KEY_F],
	["movimiento_libre", "movimiento", "Movimiento libre: si está activo, los jugadores andan con WASD; apagado, solo anda el master.", true, KEY_M],
	["pausa", "pausa", "Pausar la mesa: los jugadores no pueden actuar hasta reanudar.", true, KEY_P],
]
## Las herramientas se eligen con las teclas 1 a 7; las acciones, con Mayús + la letra del tooltip.

var herramienta_actual := "seleccionar"
var _grupo := ButtonGroup.new()
var _botones: Dictionary = {}   # nombre -> Button
var _menus: Dictionary = {}     # nombre del botón -> PopupMenu
var _horizontal := true
var _caja: BoxContainer


func _ready() -> void:
	add_theme_stylebox_override("panel", Estilo.caja_madera())
	_construir()


## Cambia entre barra horizontal (true, por defecto: arriba y centrada) y vertical (false).
func orientacion(horizontal: bool) -> void:
	if horizontal == _horizontal and _caja != null:
		return
	_horizontal = horizontal
	if is_node_ready():
		var actual := herramienta_actual
		_construir()
		elegir(actual)


func _construir() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_botones.clear()
	_menus.clear()
	_grupo = ButtonGroup.new()
	_caja = HBoxContainer.new() if _horizontal else VBoxContainer.new()
	_caja.add_theme_constant_override("separation", 5)
	add_child(_caja)
	for h in HERRAMIENTAS:
		_caja.add_child(_boton_herramienta(h[0], h[1] if h[1] != "" else h[0], _tip(h[2], OS.get_keycode_string(h[3]))))
	_caja.add_child(VSeparator.new() if _horizontal else HSeparator.new())
	for a in ACCIONES:
		_caja.add_child(_boton_accion(a[0], a[1], _tip(a[2], "Mayús+" + OS.get_keycode_string(a[4])), a[3]))
	elegir(herramienta_actual)


func _tip(texto: String, tecla: String) -> String:
	return "%s\nAtajo: %s" % [texto, tecla]


func _unhandled_key_input(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if k == null or not k.pressed or k.echo or not is_visible_in_tree():
		return
	if k.ctrl_pressed or k.alt_pressed or k.meta_pressed:
		return
	if not k.shift_pressed:
		for h in HERRAMIENTAS:
			if k.keycode == h[3]:
				var destino: String = h[0]
				if destino == "plantillas":
					destino = "circulo"
				elif destino == "niebla":
					destino = "niebla_revelar"
				elegir(destino)
				_elegido(destino)
				get_viewport().set_input_as_handled()
				return
	else:
		for a in ACCIONES:
			if k.keycode == a[4]:
				if a[3]:
					var b: Button = _botones[a[0]]
					b.set_pressed_no_signal(not b.button_pressed)
				accion.emit(a[0])
				get_viewport().set_input_as_handled()
				return


func _boton_herramienta(nombre: String, icono: String, tip: String) -> Button:
	var b := Estilo.boton_icono(icono, tip, 38)
	b.toggle_mode = true
	b.button_group = _grupo
	_botones[nombre] = b
	if nombre == "plantillas" or nombre == "niebla":
		var menu := PopupMenu.new()
		for it in (PLANTILLAS if nombre == "plantillas" else NIEBLA):
			menu.add_item(it[1])
			menu.set_item_metadata(menu.item_count - 1, it[0])
		menu.index_pressed.connect(func(i: int):
			_elegido(str(menu.get_item_metadata(i))))
		add_child(menu)
		_menus[nombre] = menu
		b.pressed.connect(func():
			b.set_pressed_no_signal(true)
			var r := b.get_global_rect()
			var origen := Vector2i(int(r.position.x), int(r.end.y + 6)) if _horizontal else Vector2i(int(r.end.x + 6), int(r.position.y))
			menu.popup(Rect2i(origen, Vector2i.ZERO)))
	else:
		b.pressed.connect(_elegido.bind(nombre))
	return b


func _boton_accion(nombre: String, icono: String, tip: String, alterna: bool) -> Button:
	var b := Estilo.boton_icono(icono, tip, 38)
	b.toggle_mode = alterna
	b.pressed.connect(func(): accion.emit(nombre))
	_botones[nombre] = b
	return b


func _elegido(nombre: String) -> void:
	herramienta_actual = nombre
	herramienta_elegida.emit(nombre)


## Cambia la herramienta marcada sin emitir señal (p. ej. al pulsar Escape en la mesa).
func elegir(nombre: String) -> void:
	herramienta_actual = nombre
	var boton := nombre
	if nombre in ["circulo", "cono", "linea", "cubo"]:
		boton = "plantillas"
	elif nombre.begins_with("niebla_"):
		boton = "niebla"
	if _botones.has(boton):
		(_botones[boton] as Button).set_pressed_no_signal(true)


## Marca o desmarca una acción conmutable ("niebla_activar", "pausa") sin emitir señal.
func marcar_accion(nombre: String, activa: bool) -> void:
	if _botones.has(nombre):
		(_botones[nombre] as Button).set_pressed_no_signal(activa)
