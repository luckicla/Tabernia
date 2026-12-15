class_name FilaMenus
extends HBoxContainer
## Los botones del menú de abajo: una sola fila, cada botón con su submenú. La usan la partida (BarraInferior), el creador
## (BarraCreador) y el pintor de mundos. Solo emite `elegido(id)`; cada pantalla decide qué hace cada id.
##
## definicion: [{"id", "t": texto, "icono", "tip", "items": [...]}]. Con "ventana": id en vez de "items", el botón abre y cierra esa ventana.
## items: [id, texto] | [id, texto, "check"] | [id, texto, "sub", [items]] (lista vacía = la rellena `dinamicos[id]`) | ["-"] | ["-", "Título"]
## Los ids "win:<id de ventana>" abren, restauran o cierran esa ventana solos y llevan la marca puesta si está abierta.

signal elegido(id: String)
signal grupo_abierto(grupo: String)

## Icono (Catalogo) y tecla de las opciones que los tienen; la tecla sale alineada a la derecha (la gestiona cada pantalla).
var iconos: Dictionary = {}
var teclas: Dictionary = {}
var dinamicos: Dictionary = {}   # id de submenú -> items
var _definicion: Array = []
var _menus: Dictionary = {}      # grupo -> PopupMenu
var _botones: Dictionary = {}    # grupo -> Button o MenuButton
var _marcas: Dictionary = {}     # id -> bool
var _t := 0.0


func construir(definicion: Array) -> void:
	add_theme_constant_override("separation", 4)
	_definicion = definicion
	for g: Dictionary in definicion:
		var id := str(g["id"])
		if g.has("ventana"):
			var bv := EstiloBarra.boton_menu(str(g["t"]), str(g.get("tip", "")), str(g.get("icono", "")))
			bv.toggle_mode = true
			bv.pressed.connect(func() -> void:
				if Ventana.buscar(str(g["ventana"])) != null:
					alternar_ventana(str(g["ventana"]))
				else:
					elegido.emit(id)      # esa ventana no existe aquí (p. ej. Escenas sin campaña): que decida la pantalla
				_refrescar_botones())
			add_child(bv)
			_botones[id] = bv
			continue
		var b := MenuButton.new()
		b.text = str(g["t"])
		b.tooltip_text = str(g.get("tip", ""))
		EstiloBarra.menu_laton(b, str(g.get("icono", "")))
		var pm := b.get_popup()
		pm.about_to_popup.connect(func() -> void:
			grupo_abierto.emit(id)
			_rellenar(id)
			_hacia_arriba.call_deferred(b, pm))
		pm.id_pressed.connect(_al_pulsar.bind(pm))
		add_child(b)
		_menus[id] = pm
		_botones[id] = b
		_rellenar(id)


## El menú está pegado abajo: los desplegables salen hacia arriba, sin tapar la barra.
func _hacia_arriba(b: Button, pm: PopupMenu) -> void:
	if not is_instance_valid(pm) or not pm.visible:
		return
	var r := b.get_global_rect()
	var origen := Vector2.ZERO if get_viewport().gui_embed_subwindows else Vector2(get_window().position)
	var arriba := get_parent_control().get_global_rect().position.y if get_parent_control() != null else r.position.y
	var ancho := get_viewport_rect().size.x
	pm.position = Vector2i(origen + Vector2(clampf(r.position.x, 0.0, maxf(0.0, ancho - pm.size.x)), maxf(arriba - pm.size.y - 8.0, 0.0)))


## Cerrada: la abre. Minimizada: la restaura. Detrás de otras: la trae al frente. Delante: la cierra.
func alternar_ventana(id: String) -> void:
	var v := Ventana.buscar(id)
	if v == null:
		return
	if not v.esta_abierta():
		v.abrir()
	elif v.minimizada:
		v.alternar_minimizada()
		v.traer_al_frente()
	elif v.con_escape and Ventana.cima() != v:
		v.traer_al_frente()
	else:
		v.cerrar()


func marcar(id: String, v: bool) -> void:
	_marcas[id] = v
	for g: String in _menus:
		_actualizar_marca(_menus[g], id)


func _actualizar_marca(pm: PopupMenu, id: String) -> void:
	for i in pm.item_count:
		if str(pm.get_item_metadata(i)) == id and pm.is_item_checkable(i):
			pm.set_item_checked(i, bool(_marcas.get(id, false)))
		var sub := pm.get_item_submenu_node(i)
		if sub != null:
			_actualizar_marca(sub, id)


func _rellenar(grupo: String) -> void:
	var pm: PopupMenu = _menus[grupo]
	pm.clear()
	for c in pm.get_children():
		if c is PopupMenu:
			pm.remove_child(c)
			c.queue_free()
	for g: Dictionary in _definicion:
		if str(g["id"]) == grupo:
			_anadir(pm, g["items"])


func _anadir(pm: PopupMenu, items: Array) -> void:
	var n := 0
	for it: Array in items:
		var id := str(it[0])
		var i := pm.item_count
		if id == "-":
			pm.add_separator(str(it[1]) if it.size() > 1 else "")
			continue
		var tipo := str(it[2]) if it.size() > 2 else ""
		if tipo == "sub":
			var sub := PopupMenu.new()
			sub.name = "sub_%s_%d" % [id.validate_node_name().replace(":", "_"), n]
			EstiloBarra.popup(sub)
			var lista: Array = it[3] if it.size() > 3 else []
			if lista.is_empty():
				lista = dinamicos.get(id, [])
			_anadir(sub, lista)
			sub.id_pressed.connect(_al_pulsar.bind(sub))
			pm.add_child(sub)
			pm.add_submenu_node_item(str(it[1]), sub)
			pm.set_item_disabled(i, lista.is_empty())
		elif tipo == "check" or id.begins_with("win:"):
			pm.add_check_item(str(it[1]))
			var v: Ventana = Ventana.buscar(id.substr(4)) if id.begins_with("win:") else null
			pm.set_item_checked(i, v.esta_abierta() if v != null else bool(_marcas.get(id, false)))
		elif tipo == "marcado":
			pm.add_check_item(str(it[1]))
			pm.set_item_checked(i, true)
		else:
			pm.add_item(str(it[1]))
		if tipo != "sub":
			pm.set_item_metadata(i, id)
			pm.set_item_id(i, i)
		if iconos.has(id) and Catalogo.existe(str(iconos[id])):
			pm.set_item_icon(i, Catalogo.icono(str(iconos[id])))
		if teclas.has(id):
			pm.set_item_accelerator(i, teclas[id])
		n += 1


func _al_pulsar(indice: int, pm: PopupMenu) -> void:
	var m: Variant = pm.get_item_metadata(pm.get_item_index(indice))
	if m == null or str(m) == "":
		return
	if str(m).begins_with("win:"):
		alternar_ventana(str(m).substr(4))
	else:
		elegido.emit(str(m))


## Un grupo (para las pruebas): su PopupMenu ya relleno.
func menu(grupo: String) -> PopupMenu:
	return _menus.get(grupo)


func boton(grupo: String) -> Button:
	return _botones.get(grupo)


## Los botones de ventana se ven hundidos mientras su ventana está abierta, se cierre desde donde se cierre.
func _refrescar_botones() -> void:
	for g: Dictionary in _definicion:
		if g.has("ventana"):
			var v := Ventana.buscar(str(g["ventana"]))
			(_botones[str(g["id"])] as Button).set_pressed_no_signal(v != null and v.esta_abierta())


func _process(dt: float) -> void:
	_t += dt
	if _t > 0.2:
		_t = 0.0
		_refrescar_botones()
