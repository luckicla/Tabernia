class_name MenuInferior
extends PanelContainer
## EL menú de abajo, uno solo, de una sola fila y el mismo en la partida, el creador y el pintor de mundos: un marco de madera con los
## botones de esa pantalla (`cabecera`, una FilaMenus); todo lo demás está en sus submenús. Armen lo quiere así: ni dos filas ni barra arriba.
## El botón de la izquierda (o Tab en la partida) lo pliega. Reserva su alto para que ninguna ventana quede debajo.
##
## Uso: var b := MenuInferior.new(); b.cabecera = fila; b.raiz_ventanas = raiz; padre.add_child(b); b.poner_estado("Conectado")

signal plegada_cambiada(plegada: bool)

var cabecera: Control = null
var raiz_ventanas: Control = null   ## las ventanas que cuelgan de aquí no se meten debajo del menú
var plegada := false
var _boton_plegar: Button
var _estado: Label


func _ready() -> void:
	name = "MenuInferior"
	theme = Estilo.tema
	var sb := Estilo.caja_madera()
	sb.set_content_margin_all(6)
	add_theme_stylebox_override("panel", sb)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 4)
	add_child(fila)
	_boton_plegar = EstiloBarra.boton_menu("▾", "Plegar o desplegar el menú")
	_boton_plegar.pressed.connect(alternar)
	fila.add_child(_boton_plegar)
	if cabecera != null:
		fila.add_child(cabecera)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	# avisos (conexión, guardado, FPS): una línea pequeña justo encima, sin caja y sin estorbar al ratón
	_estado = Label.new()
	_estado.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_estado.add_theme_font_size_override("font_size", 14)
	_estado.add_theme_color_override("font_color", Estilo.LATON_CLARO)
	Estilo.sombrear(_estado, true)
	_estado.top_level = true
	add_child(_estado)
	minimum_size_changed.connect(_colocar)
	resized.connect(_colocar)
	visibility_changed.connect(_colocar)
	if get_parent() is Control:
		(get_parent() as Control).resized.connect(_colocar)
	_colocar()


func poner_estado(t: String) -> void:
	if _estado != null and _estado.text != t:
		_estado.text = t
		_colocar()


func alternar() -> void:
	plegada = not plegada
	if cabecera != null:
		cabecera.visible = not plegada
	_boton_plegar.text = "▴" if plegada else "▾"
	_colocar()
	plegada_cambiada.emit(plegada)


func _colocar() -> void:
	_colocar_ya.call_deferred()


func _colocar_ya() -> void:
	if not is_inside_tree():
		return
	size = get_combined_minimum_size()
	var p: Vector2 = (get_parent() as Control).size if get_parent() is Control else get_viewport_rect().size
	position = Vector2(maxf((p.x - size.x) * 0.5, 0.0), p.y - size.y - 4.0)
	_estado.reset_size()
	_estado.global_position = global_position + Vector2(4.0, -_estado.size.y - 1.0)
	_estado.visible = is_visible_in_tree()
	if raiz_ventanas != null:
		Ventana.reservar_abajo(raiz_ventanas, size.y + 8.0 if is_visible_in_tree() else 0.0)


## Abre, restaura, trae al frente o cierra una ventana por su id ("v:id" también vale).
func accionar(clave: String) -> void:
	if cabecera is FilaMenus:
		(cabecera as FilaMenus).alternar_ventana(clave.trim_prefix("v:"))
