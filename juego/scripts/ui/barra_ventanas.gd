extends PanelContainer
## Barra de ventanas (como una barra de tareas), abajo en el centro y plegable con el botón o la tecla Tab.
## Lista todas las ventanas (abiertas o cerradas) y otras piezas registradas (preparación, dados...):
## pulsar una cerrada la abre; una minimizada se restaura; una abierta pasa al frente o, si ya está delante, se minimiza.
## Clic derecho o central: cerrar.
##
## Uso: var b := BarraVentanas.new(); raiz.add_child(b); b.registrar("preparacion", "Preparación", "mapa", abrir, esta_abierta, cerrar)

signal plegada_cambiada(plegada: bool)

const ALTO_BOTON := 32
const TAM_TEXTO := 15
const MARGEN := 6.0

var plegada := false
var integrada := false          ## true: va dentro de la barra inferior (sin marco propio, sin colocarse sola, sin botón de plegar)
var margen_inferior := 0.0     ## sube la barra para dejar sitio a la barra inferior de la partida
var _caja: HBoxContainer
var _lista: HBoxContainer
var _boton_plegar: Button
var _mas: MenuButton            ## "Más": las ventanas que no caben en una fila se ofrecen aquí (nunca se cortan en el borde)
var _extras: Array = []        # [{clave, titulo, icono, abrir, abierta, cerrar}]
var _firma := ""
var _t := 0.0
var _botones: Dictionary = {}  # clave -> Button


func _ready() -> void:
	name = "BarraVentanas"
	if integrada:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		mouse_filter = Control.MOUSE_FILTER_PASS
	else:
		add_theme_stylebox_override("panel", Estilo.caja_madera())
		mouse_filter = Control.MOUSE_FILTER_STOP
	_caja = HBoxContainer.new()
	_caja.add_theme_constant_override("separation", 6)
	add_child(_caja)
	_boton_plegar = Button.new()
	_boton_plegar.focus_mode = Control.FOCUS_NONE
	_boton_plegar.text = "▾"
	_boton_plegar.custom_minimum_size = Vector2(34, ALTO_BOTON)
	_boton_plegar.add_theme_font_size_override("font_size", 16)
	_boton_plegar.tooltip_text = "Ocultar o mostrar la barra de ventanas (Tab)"
	_boton_plegar.pressed.connect(alternar)
	_boton_plegar.visible = not integrada
	_caja.add_child(_boton_plegar)
	_lista = HBoxContainer.new()
	_lista.add_theme_constant_override("separation", 4)
	_caja.add_child(_lista)
	_mas = MenuButton.new()
	_mas.text = "Más ▾"
	_mas.flat = false
	_mas.focus_mode = Control.FOCUS_NONE
	_mas.custom_minimum_size = Vector2(0, ALTO_BOTON)
	_mas.add_theme_font_size_override("font_size", TAM_TEXTO)
	_mas.visible = false
	_mas.set_disable_shortcuts(true)
	_mas.get_popup().id_pressed.connect(func(i: int) -> void:
		accionar(str(_mas.get_popup().get_item_metadata(_mas.get_popup().get_item_index(i)))))
	_caja.add_child(_mas)
	if not integrada:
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
	_boton_plegar.text = "▴" if p else "▾"
	_mas.visible = _mas.visible and not p
	reset_size()
	_colocar()
	plegada_cambiada.emit(p)


func _pantalla() -> Vector2:
	if integrada:
		return Vector2(maxf(size.x, 260.0), 0.0)
	return (get_parent() as Control).size if get_parent() is Control else get_viewport_rect().size


func _colocar() -> void:
	if integrada or not is_inside_tree():
		return
	# Pegada al borde inferior, centrada, y nunca más ancha que la pantalla.
	await get_tree().process_frame
	size = get_combined_minimum_size()
	var pantalla := _pantalla()
	position = Vector2(maxf((pantalla.x - size.x) * 0.5, MARGEN), pantalla.y - size.y - 6.0 - margen_inferior)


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
	var cima := Ventana.cima()
	var s := ("%s|%d|" % [cima.id if cima != null else "", int(_pantalla().x)])
	for e in _entradas():
		s += "%s=%s;" % [e["clave"], _estado(e)]
		if e.has("ventana"):
			s += (e["ventana"] as Ventana).titulo + ";"
	return s


func _crear_boton(e: Dictionary, estado: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.text = _corto(str(e["titulo"]))
	b.toggle_mode = true
	b.set_pressed_no_signal(estado != "c")
	b.custom_minimum_size = Vector2(0, ALTO_BOTON)
	EstiloBarra.laton(b)
	b.add_theme_font_size_override("font_size", TAM_TEXTO)
	b.add_theme_constant_override("icon_max_width", 16)
	b.add_theme_constant_override("h_separation", 5)
	if e.has("ventana"):
		var w: Ventana = e["ventana"]
		if w._icono != null:
			b.icon = w._icono.texture
	elif str(e.get("icono", "")) != "" and Catalogo.existe(str(e["icono"])):
		b.icon = Catalogo.icono(str(e["icono"]))
	b.tooltip_text = {"c": "Cerrada: pulsa para abrirla", "m": "Minimizada: pulsa para restaurarla", "a": "Abierta: pulsa para traerla al frente o minimizarla",
		"M": "Maximizada: pulsa para minimizarla"}.get(estado, "") + "\n" + str(e["titulo"]) + "  (clic derecho: cerrar)"
	if estado == "c":
		b.modulate = Color(1, 1, 1, 0.7)
	else:
		# Ventana abierta: borde de latón claro (la de delante, además, con el borde más grueso).
		var delante: bool = e.has("ventana") and Ventana.cima() == e["ventana"] and estado != "m"
		var sb := Estilo.caja(Estilo.VINO, Estilo.LATON_CLARO if delante else Estilo.LATON, 3 if delante else 2, 4)
		sb.set_content_margin_all(5)
		sb.content_margin_left = 9
		sb.content_margin_right = 9
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_stylebox_override("hover_pressed", sb)
	if integrada and b.icon != null:
		b.text = ""            # en la barra de herramientas, solo el icono (el nombre sale en el tooltip)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 26)
		b.custom_minimum_size = Vector2(40, 36)
	b.gui_input.connect(_al_boton.bind(e))
	return b


func _corto(titulo: String) -> String:
	return {"Crónica de la mesa": "Crónica", "Enlaces entre escenas": "Enlaces", "Terreno y vegetación": "Terreno", "Ambiente, cielo y clima": "Ambiente",
		"Plantillas y edición": "Plantillas", "Ajustes del creador": "Ajustes", "Fondo 2D": "Fondo"}.get(titulo, titulo)


func _repintar() -> void:
	for c in _lista.get_children():
		_lista.remove_child(c)
		c.queue_free()
	_botones.clear()
	var todas: Array = []
	for e in _entradas():
		var estado := _estado(e)
		if estado == "x":
			continue
		todas.append(e)
		var b := _crear_boton(e, estado)
		_lista.add_child(b)
		_botones[e["clave"]] = b
	# Reparto: los botones que caben en una fila (con el hueco de "Más"), el resto en el desplegable. Nunca se corta un nombre.
	var libre := _pantalla().x - 2.0 * MARGEN - 20.0 - (0.0 if integrada else _boton_plegar.get_combined_minimum_size().x) - 8.0
	var usado := 0.0
	var corte := todas.size()
	var anchos: Array = []
	for e in todas:
		anchos.append((_botones[e["clave"]] as Button).get_combined_minimum_size().x + 4.0)
	var total := 0.0
	for w: float in anchos:
		total += w
	if total > libre:
		var mas_w := 78.0
		for i in todas.size():
			if usado + float(anchos[i]) > libre - mas_w:
				corte = i
				break
			usado += float(anchos[i])
	var popup := _mas.get_popup()
	popup.clear()
	_mas.visible = corte < todas.size() and not plegada
	var alguna_abierta := false
	for i in range(corte, todas.size()):
		var e: Dictionary = todas[i]
		var b: Button = _botones[e["clave"]]
		_lista.remove_child(b)
		b.queue_free()
		_botones.erase(e["clave"])
		var estado := _estado(e)
		popup.add_check_item(str(e["titulo"]), i)
		var ix := popup.get_item_index(i)
		popup.set_item_checked(ix, estado != "c")
		popup.set_item_metadata(ix, str(e["clave"]))
		alguna_abierta = alguna_abierta or estado != "c"
	_estilizar_mas(alguna_abierta)
	reset_size()
	_colocar()


func _estilizar_mas(resaltada: bool) -> void:
	EstiloBarra.laton(_mas)
	if resaltada:
		var sb := Estilo.caja(Estilo.VINO, Estilo.LATON, 2, 3)
		sb.set_content_margin_all(5)
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		_mas.add_theme_stylebox_override("normal", sb)
	_mas.add_theme_font_size_override("font_size", TAM_TEXTO)
	EstiloBarra.popup(_mas.get_popup())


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
