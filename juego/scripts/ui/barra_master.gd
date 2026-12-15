extends PanelContainer
## Herramientas del master, en vertical. Solo señales: la mesa y main.gd reaccionan.

signal herramienta_elegida(nombre: String)
signal accion(nombre: String)

## Herramienta -> [icono, texto]
const HERRAMIENTAS := [
	["seleccionar", "seleccionar", "Seleccionar y mover fichas"],
	["medir", "medir", "Medir distancias"],
	["plantillas", "", "Plantillas de área"],
	["dibujar", "dibujar", "Dibujar a mano alzada"],
	["niebla", "", "Niebla de guerra: revelar o tapar"],
	["ping", "destello_de_impacto", "Señalar un punto a todos"],
	["enemigo", "enemigo", "Enemigo rápido"],
]
const PLANTILLAS := [["circulo", "Círculo"], ["cono", "Cono"], ["linea", "Línea"], ["cubo", "Cubo"]]
const NIEBLA := [["niebla_revelar", "Revelar casillas"], ["niebla_tapar", "Tapar casillas"]]
const ACCIONES := [
	["niebla_activar", "niebla", "Activar o desactivar la niebla de guerra", true],
	["borrar_marcas", "humo_negro", "Borrar todas las marcas y dibujos", false],
	["tirada_secreta", "tirada_secreta", "Tirada secreta del master", false],
	["forzar_camara", "grupo", "Obligar a todos a mirar donde miras", false],
	["pausa", "pausa", "Pausar la mesa", true],
]

var herramienta_actual := "seleccionar"
var _grupo := ButtonGroup.new()
var _botones: Dictionary = {}   # nombre -> Button
var _menus: Dictionary = {}     # nombre del botón -> PopupMenu


func _ready() -> void:
	add_theme_stylebox_override("panel", Estilo.caja_madera())
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	for h in HERRAMIENTAS:
		col.add_child(_boton_herramienta(h[0], h[1] if h[1] != "" else h[0], h[2]))
	col.add_child(HSeparator.new())
	for a in ACCIONES:
		col.add_child(_boton_accion(a[0], a[1], a[2], a[3]))
	elegir("seleccionar")


func _boton_herramienta(nombre: String, icono: String, tip: String) -> Button:
	var b := Estilo.boton_icono(icono, tip)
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
			menu.popup(Rect2i(Vector2i(int(r.end.x + 6), int(r.position.y)), Vector2i.ZERO)))
	else:
		b.pressed.connect(_elegido.bind(nombre))
	return b


func _boton_accion(nombre: String, icono: String, tip: String, alterna: bool) -> Button:
	var b := Estilo.boton_icono(icono, tip)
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
