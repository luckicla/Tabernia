extends PanelContainer
## Barra de ventanas (como una barra de tareas), abajo en el centro y plegable con el botón o la tecla Tab.
## Lista todas las ventanas (abiertas o cerradas) y otras piezas registradas (preparación, dados...):
## pulsar una cerrada la abre; una minimizada se restaura; una abierta pasa al frente o, si ya está delante, se minimiza.
## Clic derecho o central: cerrar.
##
## Uso: var b := BarraVentanas.new(); raiz.add_child(b); b.registrar("preparacion", "Preparación", "mapa", abrir, esta_abierta, cerrar)

signal plegada_cambiada(plegada: bool)

var plegada := false
var margen_inferior := 0.0     ## sube la barra para dejar sitio a la barra inferior de la partida
var _caja: HBoxContainer
var _lista: HBoxContainer
var _boton_plegar: Button
var _extras: Array = []        # [{clave, titulo, icono, abrir, abierta, cerrar}]
var _firma := ""
var _t := 0.0
var _botones: Dictionary = {}  # clave -> Button


func _ready() -> void:
	name = "BarraVentanas"
	add_theme_stylebox_override("panel", Estilo.caja_madera())
	mouse_filter = Control.MOUSE_FILTER_STOP
	_caja = HBoxContainer.new()
	_caja.add_theme_constant_override("separation", 6)
	add_child(_caja)
	_boton_plegar = Button.new()
	_boton_plegar.focus_mode = Control.FOCUS_NONE
	_boton_plegar.text = "Ventanas (Tab)"
	_boton_plegar.add_theme_font_size_override("font_size", 15)
	_boton_plegar.tooltip_text = "Mostrar u ocultar la barra de ventanas (Tab)"
	_boton_plegar.pressed.connect(alternar)
	_caja.add_child(_boton_plegar)
	_lista = HBoxContainer.new()
	_lista.add_theme_constant_override("separation", 3)
	_caja.add_child(_lista)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_repintar()
	_poner_plegada(plegada)


## Añade una pieza que no es una Ventana (panel de preparación, bandeja de dados...).
## ventana_id: si existe una Ventana con ese id, la entrada se omite (ya sale en la lista de ventanas).
func registrar(clave: String, titulo: String, icono: String, abrir: Callable, abierta: Callable, cerrar: Callable, ventana_id: String = "") -> void:
	_extras.append({"clave": clave, "titulo": titulo, "icono": icono, "abrir": abrir, "abierta": abierta, "cerrar": cerrar, "ventana_id": ventana_id})
	_firma = ""


func alternar() -> void:
	_poner_plegada(not plegada)


func _poner_plegada(p: bool) -> void:
	plegada = p
	_lista.visible = not p
	_boton_plegar.text = "Ventanas (Tab)" if p else "Ocultar (Tab)"
	reset_size()
	_colocar()
	plegada_cambiada.emit(p)


func _colocar() -> void:
	if not is_inside_tree():
		return
	# Pegada al borde inferior, centrada.
	var pantalla := (get_parent() as Control).size if get_parent() is Control else get_viewport_rect().size
	await get_tree().process_frame
	size = get_combined_minimum_size()
	position = Vector2((pantalla.x - size.x) * 0.5, pantalla.y - size.y - 6.0 - margen_inferior)


func _process(delta: float) -> void:
	_t += delta
	if _t < 0.2:
		return
	_t = 0.0
	var f := _calcular_firma()
	if f != _firma:
		_firma = f
		_repintar()


func _entradas() -> Array:
	var r: Array = []
	for v in Ventana.todas():
		var w := v as Ventana
		r.append({"clave": "v:" + w.id, "titulo": w.titulo, "ventana": w})
	for e in _extras:
		if str(e.get("ventana_id", "")) != "" and Ventana.buscar(str(e["ventana_id"])) != null:
			continue
		r.append(e)
	return r


func _estado(e: Dictionary) -> String:
	if e.has("ventana"):
		var w: Ventana = e["ventana"]
		if not is_instance_valid(w):
			return "x"
		if not w.esta_abierta():
			return "c"
		return "m" if w.minimizada else ("M" if w.maximizada else "a")
	return "a" if bool((e["abierta"] as Callable).call()) else "c"


func _calcular_firma() -> String:
	var s := ""
	for e in _entradas():
		s += "%s=%s;" % [e["clave"], _estado(e)]
		if e.has("ventana"):
			s += (e["ventana"] as Ventana).titulo + ";"
	return s


func _repintar() -> void:
	for c in _lista.get_children():
		_lista.remove_child(c)
		c.queue_free()
	_botones.clear()
	for e in _entradas():
		var estado := _estado(e)
		if estado == "x":
			continue
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		var titulo := str(e["titulo"])
		titulo = {"Crónica de la mesa": "Crónica", "Enlaces entre escenas": "Enlaces"}.get(titulo, titulo)
		b.text = titulo if titulo.length() <= 12 else titulo.left(11) + "…"
		b.toggle_mode = true
		b.set_pressed_no_signal(estado != "c")
		b.add_theme_font_size_override("font_size", 15)
		b.add_theme_constant_override("icon_max_width", 18)
		b.add_theme_constant_override("h_separation", 4)
		var icono := ""
		if e.has("ventana"):
			var w: Ventana = e["ventana"]
			if w._icono != null:
				b.icon = w._icono.texture
		elif str(e.get("icono", "")) != "" and Catalogo.existe(str(e["icono"])):
			icono = str(e["icono"])
			b.icon = Catalogo.icono(icono)
		b.tooltip_text = {"c": "Cerrada: pulsa para abrirla", "m": "Minimizada: pulsa para restaurarla", "a": "Abierta: pulsa para traerla al frente o minimizarla",
			"M": "Maximizada: pulsa para minimizarla"}.get(estado, "") + "\n" + str(e["titulo"]) + "  (clic derecho: cerrar)"
		if estado == "c":
			b.modulate = Color(1, 1, 1, 0.62)
		b.gui_input.connect(_al_boton.bind(e))
		_lista.add_child(b)
		_botones[e["clave"]] = b
	reset_size()
	_colocar()


func _al_boton(ev: InputEvent, e: Dictionary) -> void:
	var mb := ev as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		accionar(str(e["clave"]))
		get_viewport().set_input_as_handled()
	elif mb.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		cerrar_entrada(str(e["clave"]))
		get_viewport().set_input_as_handled()


func _buscar(clave: String) -> Dictionary:
	for e in _entradas():
		if str(e["clave"]) == clave:
			return e
	return {}


## Pulsar una entrada: abrir, restaurar, traer al frente o minimizar.
func accionar(clave: String) -> void:
	var e := _buscar(clave)
	if e.is_empty():
		return
	if e.has("ventana"):
		var w: Ventana = e["ventana"]
		if not w.esta_abierta():
			w.abrir()
		elif w.compacta:
			w.cerrar()
		elif w.minimizada:
			w.alternar_minimizada()
			w.traer_al_frente()
		elif w.get_parent() != null and w.get_parent().get_child(w.get_parent().get_child_count() - 1) != w:
			w.traer_al_frente()
		else:
			w.alternar_minimizada()
	else:
		if bool((e["abierta"] as Callable).call()):
			(e["cerrar"] as Callable).call()
		else:
			(e["abrir"] as Callable).call()
	_firma = ""


func cerrar_entrada(clave: String) -> void:
	var e := _buscar(clave)
	if e.is_empty():
		return
	if e.has("ventana"):
		(e["ventana"] as Ventana).cerrar()
	elif bool((e["abierta"] as Callable).call()):
		(e["cerrar"] as Callable).call()
	_firma = ""
