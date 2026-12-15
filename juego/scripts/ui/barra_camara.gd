extends PanelContainer
## Botones de perspectiva de la cámara. Señal: modo_elegido("cenital"|"libre"|"seguir"|"tercera"|"primera").

signal modo_elegido(m: String)

const MODOS := [
	["cenital", "mapa", "Vista 2D (desde arriba)"],
	["libre", "plantillas", "Vista 3D (cámara libre)"],
	["seguir", "movimiento", "Seguir a mi personaje"],
	["tercera", "correr", "Tercera persona: andar con WASD detrás de mi personaje"],
	["primera", "buscar", "Primera persona: andar con WASD desde los ojos de mi personaje"],
]

var modo_actual := "cenital"
var _grupo := ButtonGroup.new()
var _botones: Dictionary = {}


func _ready() -> void:
	add_theme_stylebox_override("panel", Estilo.caja_madera())
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 6)
	add_child(fila)
	for m in MODOS:
		var b := Estilo.boton_icono(m[1], m[2], 38)
		b.toggle_mode = true
		b.button_group = _grupo
		b.pressed.connect(func():
			modo_actual = m[0]
			modo_elegido.emit(m[0]))
		fila.add_child(b)
		_botones[m[0]] = b
	elegir("cenital")


## Marca un modo sin emitir señal (cuando el master obliga a cambiar la cámara).
func elegir(m: String) -> void:
	if m == "iso":
		m = "libre"
	modo_actual = m
	if _botones.has(m):
		(_botones[m] as Button).set_pressed_no_signal(true)
