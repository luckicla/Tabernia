extends PanelContainer
## Barra inferior de la partida: un desplegable por grupo. El master ve escena, criaturas, mundo, luz y clima, sonido, dados,
## sesión y ventanas; el jugador, una más básica (mi personaje, dados, notas y vista).
## Solo emite `elegido(id)`; main.gd decide qué hace cada id. Los elementos con casilla se marcan con `marcar(id, bool)`.
## Cada grupo se reconstruye al abrirse (`preparar_grupo`), así los datos dinámicos (fondos, ventanas, pistas) están al día.

signal elegido(id: String)
signal grupo_abierto(grupo: String)

const ALTO := 46

var es_master := false
var _caja: HBoxContainer
var _menus: Dictionary = {}      # grupo -> PopupMenu
var _botones: Dictionary = {}    # grupo -> MenuButton
var _marcas: Dictionary = {}     # id -> bool
var _definicion: Array = []
var _items_por_id: Dictionary = {}


func _ready() -> void:
	name = "BarraInferior"
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = Estilo.tema
	add_theme_stylebox_override("panel", Estilo.caja_madera())
	_caja = HBoxContainer.new()
	_caja.add_theme_constant_override("separation", 4)
	add_child(_caja)
	_definicion = definicion_master() if es_master else definicion_jugador()
	for g: Dictionary in _definicion:
		var b := MenuButton.new()
		b.text = str(g["t"])
		b.flat = false
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 16)
		b.tooltip_text = str(g.get("tip", ""))
		b.custom_minimum_size = Vector2(0, 32)
		var pm := b.get_popup()
		pm.add_theme_font_size_override("font_size", 16)
		pm.about_to_popup.connect(_preparar.bind(str(g["id"])))
		pm.id_pressed.connect(_al_pulsar.bind(str(g["id"])))
		_caja.add_child(b)
		_menus[str(g["id"])] = pm
		_botones[str(g["id"])] = b
		_rellenar(str(g["id"]))


## Las definiciones son listas de [id, texto] o ["-"] (separador) o [id, texto, "check"] o [id, texto, "sub", [items]].
static func definicion_master() -> Array:
	return [
		{"id": "escena", "t": "Escena", "tip": "Mapa, fondo, música y tira de escenas", "items": [
			["tira", "Tira de escenas", "check"], ["prep", "Preparar escenas y encuentros"], ["enlaces", "Enlaces entre escenas"], ["construir", "Construir el mapa (B)"],
			["llevar", "Llevar al grupo a esta escena"], ["-"],
			["fondo", "Fondo de la escena", "sub", []], ["musica", "Música de la escena", "sub", []],
			["biblioteca", "Importar un mapa de mi biblioteca", "sub", []],
			["-"], ["guardar", "Guardar ahora"]]},
		{"id": "criaturas", "t": "Criaturas", "tip": "Bestiario, iniciativa y selección", "items": [
			["bestiario", "Bestiario"], ["prehechos", "Enemigos prehechos (con modelo 3D)", "sub", []], ["enemigo", "Enemigo rápido (clic en una casilla)"], ["-"],
			["ini_tirar", "Tirar iniciativa de todos"], ["ini_sig", "Siguiente turno"], ["ini_fin", "Terminar el combate"], ["-"],
			["sel_todos", "Seleccionar todas las fichas"], ["sel_ninguna", "Quitar la selección"], ["sel_ocultar", "Ocultar o mostrar la selección"], ["sel_quitar", "Quitar de la mesa la selección"]]},
		{"id": "mundo", "t": "Mundo", "tip": "Gizmo, cuadrícula, niebla, medir y marcar", "items": [
			["h_seleccionar", "Seleccionar y mover fichas (1)"], ["gizmo", "Gizmo de objetos, paredes, luces y fichas (8)"],
			["gz_mover", "Gizmo: mover (G)"], ["gz_rotar", "Gizmo: rotar (R)"], ["gz_escalar", "Gizmo: escalar (E)"], ["-"],
			["cuadricula", "Cuadrícula (G)", "check"], ["niebla", "Niebla de guerra", "check"], ["h_niebla_revelar", "Revelar casillas"], ["h_niebla_tapar", "Tapar casillas"], ["-"],
			["h_medir", "Medir (2)"], ["h_circulo", "Plantilla: círculo"], ["h_cono", "Plantilla: cono"], ["h_linea", "Plantilla: línea"], ["h_cubo", "Plantilla: cubo"],
			["h_dibujar", "Dibujar (4)"], ["h_ping", "Señalar (6)"], ["borrar_marcas", "Borrar marcas y dibujos"]]},
		{"id": "luz", "t": "Luz y clima", "tip": "Hora, clima y preajustes del cielo", "items": [
			["hora", "Hora del día", "sub", [["hora:6", "Amanecer (6:00)"], ["hora:12", "Mediodía (12:00)"], ["hora:18", "Atardecer (18:00)"], ["hora:22", "Noche (22:00)"], ["hora:2", "Madrugada (2:00)"]]],
			["clima", "Clima", "sub", [["clima:despejado", "Despejado"], ["clima:lluvia", "Lluvia"], ["clima:nieve", "Nieve"], ["clima:niebla", "Niebla"]]],
			["cielo", "Preajustes del cielo", "sub", []], ["cielo_rec", "Cielos del paquete (panorámicos)", "sub", []], ["-"],
			["relampagos", "Relámpagos", "check"], ["interior", "Escena interior (sin cielo)", "check"]]},
		{"id": "sonido", "t": "Sonido", "tip": "Efectos para todos y volumen", "items": [
			["snd:campana", "Efecto para todos: campana"], ["snd:golpe", "Efecto para todos: golpe"], ["snd:critico", "Efecto para todos: crítico"], ["snd:abrir", "Efecto para todos: puerta"], ["-"],
			["ajustes_sonido", "Volumen y música..."]]},
		{"id": "dados", "t": "Dados", "tip": "Tiradas rápidas y la bandeja", "items": [
			["d:1d20", "d20"], ["d:2d20", "Ventaja y desventaja: 2d20"], ["d:1d4", "d4"], ["d:1d6", "d6"], ["d:1d8", "d8"], ["d:1d10", "d10"], ["d:1d12", "d12"], ["d:1d100", "d100"], ["-"],
			["secreta", "Tirada secreta"], ["bandeja", "Bandeja de dados", "check"]]},
		{"id": "sesion", "t": "Sesión", "tip": "Pausa, movimiento libre y cámara de todos", "items": [
			["pausa", "Pausar la mesa", "check"], ["mov_libre", "Movimiento libre de los jugadores", "check"], ["forzar_camara", "Obligar a todos a mirar aquí"], ["-"],
			["ajustes", "Ajustes del juego..."]]},
		{"id": "libreta", "t": "Libreta", "tip": "Tu libreta y la del master (tecla N)", "items": [["libreta", "Abrir o cerrar la libreta (N)", "check"]]},
		{"id": "vista", "t": "Vista", "tip": "Cámara", "items": [
			["cam:cenital", "Cenital (2D)"], ["cam:libre", "Libre (3D)"], ["cam:seguir", "Seguir mi ficha"], ["cam:tercera", "Tercera persona"], ["cam:primera", "Primera persona"]]},
		{"id": "ventanas", "t": "Ventanas", "tip": "Abrir, cerrar y ordenar ventanas", "items": []},
	]


static func definicion_jugador() -> Array:
	return [
		{"id": "personaje", "t": "Mi personaje", "tip": "Tu ficha y tu posición", "items": [
			["mi_ficha", "Abrir mi ficha"], ["mirar_mi", "Centrar la vista en mi personaje"], ["cam:tercera", "Verlo desde atrás (tercera persona)"], ["cam:primera", "Ver con sus ojos"]]},
		{"id": "dados", "t": "Dados", "tip": "Tiradas rápidas y la bandeja", "items": [
			["d:1d20", "d20"], ["d:2d20", "Ventaja y desventaja: 2d20"], ["d:1d4", "d4"], ["d:1d6", "d6"], ["d:1d8", "d8"], ["d:1d10", "d10"], ["d:1d12", "d12"], ["d:1d100", "d100"], ["-"],
			["bandeja", "Bandeja de dados", "check"]]},
		{"id": "notas", "t": "Notas", "tip": "Crónica de la mesa y detalles", "items": [
			["libreta", "Libreta (N)", "check"], ["cronica", "Crónica de la mesa", "check"], ["iniciativa", "Orden de iniciativa", "check"], ["stats", "Detalles", "check"]]},
		{"id": "vista", "t": "Vista", "tip": "Cámara, cuadrícula y ajustes", "items": [
			["cam:cenital", "Cenital (2D)"], ["cam:libre", "Libre (3D)"], ["cam:seguir", "Seguir mi ficha"], ["-"],
			["cuadricula", "Cuadrícula (G)", "check"], ["ajustes", "Ajustes del juego..."]]},
	]


func marcar(id: String, v: bool) -> void:
	_marcas[id] = v
	for g in _menus:
		_actualizar_marca(_menus[g], id)


func _actualizar_marca(pm: PopupMenu, id: String) -> void:
	for i in pm.item_count:
		if str(pm.get_item_metadata(i)) == id and pm.is_item_checkable(i):
			pm.set_item_checked(i, bool(_marcas.get(id, false)))
		var sub := pm.get_item_submenu_node(i)
		if sub != null:
			_actualizar_marca(sub, id)


## Items que main rellena al abrir un grupo: lista de [id, texto] (o con "sub").
var dinamicos: Dictionary = {}   # clave del submenú ("fondo", "musica", "cielo", "ventanas") -> Array de items


func _preparar(grupo: String) -> void:
	grupo_abierto.emit(grupo)
	_rellenar(grupo)


func _rellenar(grupo: String) -> void:
	var pm: PopupMenu = _menus[grupo]
	pm.clear()
	for c in pm.get_children():
		if c is PopupMenu:
			pm.remove_child(c)
			c.queue_free()
	var items: Array = []
	for g: Dictionary in _definicion:
		if str(g["id"]) == grupo:
			items = (g["items"] as Array).duplicate(true)
	if grupo == "ventanas":
		items = (dinamicos.get("ventanas", []) as Array).duplicate(true)
	_anadir(pm, items, grupo)


func _anadir(pm: PopupMenu, items: Array, grupo: String) -> void:
	var n := 0
	for it: Array in items:
		if it[0] == "-":
			pm.add_separator()
			continue
		var id := str(it[0])
		var tipo := str(it[2]) if it.size() > 2 else ""
		if tipo == "sub":
			var sub := PopupMenu.new()
			sub.name = "sub_%s_%d" % [id.replace(":", "_"), n]
			sub.add_theme_font_size_override("font_size", 16)
			var lista: Array = it[3] if it.size() > 3 else []
			if lista.is_empty():
				lista = dinamicos.get(id, [])
			_anadir(sub, lista, grupo)
			sub.id_pressed.connect(_al_pulsar_sub.bind(sub))
			pm.add_child(sub)
			pm.add_submenu_node_item(str(it[1]), sub)
		elif tipo == "check":
			pm.add_check_item(str(it[1]))
			var i := pm.item_count - 1
			pm.set_item_metadata(i, id)
			pm.set_item_checked(i, bool(_marcas.get(id, false)))
			pm.set_item_id(i, i)
		else:
			pm.add_item(str(it[1]))
			var j := pm.item_count - 1
			pm.set_item_metadata(j, id)
			pm.set_item_id(j, j)
			if it.size() > 2 and str(it[2]) == "marcado":
				pm.set_item_checked(j, true)
		n += 1


func _al_pulsar(indice: int, grupo: String) -> void:
	var pm: PopupMenu = _menus[grupo]
	var i := pm.get_item_index(indice)
	var id := str(pm.get_item_metadata(i))
	if id != "" and id != "<null>":
		elegido.emit(id)


func _al_pulsar_sub(indice: int, sub: PopupMenu) -> void:
	var i := sub.get_item_index(indice)
	var id := str(sub.get_item_metadata(i))
	if id != "" and id != "<null>":
		elegido.emit(id)


## Abre un grupo por código (para pruebas): devuelve el PopupMenu.
func menu(grupo: String) -> PopupMenu:
	return _menus.get(grupo)


func boton(grupo: String) -> MenuButton:
	return _botones.get(grupo)
