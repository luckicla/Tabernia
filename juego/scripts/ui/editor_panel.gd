extends Control
## Gestor del creador de mapas: barra superior de madera + ventanas flotantes (mismo sistema que la partida) + barra inferior de ventanas.
## Uso: var p := EditorPanel.new(); add_child(p); p.vincular(editor); p.cerrar_pedido.connect(...)

signal cerrar_pedido()
signal abrir_mapa(datos: Dictionary, nombre: String)

const BarraVent := preload("res://scripts/ui/barra_ventanas.gd")
const VClasico := preload("res://scripts/ui/creador/v_clasico.gd")
const VObjetos := preload("res://scripts/ui/creador/v_objetos.gd")
const VProps := preload("res://scripts/ui/creador/v_props.gd")
const VCapas := preload("res://scripts/ui/creador/v_capas.gd")
const VTerreno := preload("res://scripts/ui/creador/v_terreno.gd")
const VMundo := preload("res://scripts/ui/creador/v_mundo.gd")
const VAjustes := preload("res://scripts/ui/creador/v_ajustes.gd")
const VMapas := preload("res://scripts/ui/creador/v_mapas.gd")

## Ventanas: [id, titulo, icono, clase, modo]
const VENTANAS := [
	["ed_herr", "Herramientas", "seleccionar"], ["ed_obj", "Objetos", "objeto"], ["ed_props", "Propiedades", "ajustes"],
	["ed_capas", "Capas", "mapa"], ["ed_terr", "Terreno y vegetación", "movimiento"], ["ed_amb", "Ambiente, cielo y clima", "clima"],
	["ed_fondo", "Fondo 2D", "imagen"], ["ed_luces", "Luces", "luz"], ["ed_plant", "Plantillas y edición", "inicio"], ["ed_gen", "Generador", "magia"], ["ed_mapas", "Mapas", "guardar"], ["ed_ajustes", "Ajustes del creador", "ajustes"],
]

var anclar: bool = true  ## compatibilidad
var editor: Node = null
var _barra: PanelContainer
var _estado: Label
var _info: InfoTecnica
var _vent: Dictionary = {}
var _raiz_previa: Control = null
var _barra_v
var _t_auto: Timer
var _t_estado: float = 0.0
var _colocadas: Dictionary = {}


class BarraEditor extends BarraVent:
	func _entradas() -> Array:
		return super._entradas().filter(func(e: Dictionary) -> bool: return not e.has("ventana") or str((e["ventana"] as Ventana).id).begins_with("ed_"))


func _ready() -> void:
	theme = Estilo.tema
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_raiz_previa = Ventana._raiz
	Ventana.poner_raiz(self)


func _exit_tree() -> void:
	for id: String in _vent:
		var v: Ventana = _vent[id]
		if is_instance_valid(v):
			Ventana._todas.erase(v)
	if Ventana._raiz == self:
		Ventana.poner_raiz(_raiz_previa)


func vincular(ed: Node) -> void:  # (usa await: no devuelve nada)
	editor = ed
	_crear_barra()
	for d: Array in VENTANAS:
		_crear_ventana(d)
	_barra_v = BarraEditor.new()
	add_child(_barra_v)
	_info = InfoTecnica.new()
	add_child(_info)
	_info.visible = bool(AjustesCreador.v("ver_info_tecnica"))
	AjustesCreador.avisador.cambiado.connect(_al_ajuste)
	editor.mensaje.connect(func(t: String) -> void: _estado.text = t)
	_t_auto = Timer.new()
	_t_auto.timeout.connect(_autoguardar)
	add_child(_t_auto)
	_al_ajuste("guardado_minutos")
	# ventanas iniciales
	for id: String in ["ed_herr", "ed_obj"]:
		(_vent[id] as Ventana).abrir()
	await get_tree().process_frame
	(_vent["ed_herr"] as Ventana).position = Vector2(8, 52)
	(_vent["ed_obj"] as Ventana).position = Vector2(get_viewport_rect().size.x - 640, 52)


func _crear_ventana(d: Array) -> void:
	var id: String = d[0]
	var c: Control
	match id:
		"ed_herr":
			var p := VClasico.new()
			p.anclar = false
			p.cerrar_pedido.connect(func() -> void: cerrar_pedido.emit())
			var m := MarginContainer.new()
			m.add_child(p)
			c = m
			p.set_meta("pendiente", true)
		"ed_obj": c = VObjetos.new()
		"ed_props": c = VProps.new()
		"ed_capas": c = VCapas.new()
		"ed_terr": c = VTerreno.new()
		"ed_amb":
			c = VMundo.new()
			c.modo = "ambiente"
		"ed_fondo":
			c = VMundo.new()
			c.modo = "fondo2d"
		"ed_luces":
			c = VMundo.new()
			c.modo = "luces"
		"ed_plant":
			c = VMundo.new()
			c.modo = "plantillas"
		"ed_gen":
			c = VMundo.new()
			c.modo = "generador"
		"ed_mapas":
			c = VMapas.new()
			c.abrir_mapa.connect(func(dt: Dictionary, n: String) -> void: abrir_mapa.emit(dt, n))
		"ed_ajustes": c = VAjustes.new()
	var cont: Control = c
	if id != "ed_herr" and c.has_method("vincular"):
		c.vincular(editor)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(380, 420)
	cont.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(cont)
	var v := Ventana.crear(id, str(d[1]), sc, str(d[2]))
	_vent[id] = v
	v.pos_defecto = Vector2(12 + _vent.size() * 26, 54 + _vent.size() * 22)
	if id == "ed_herr":
		var pc := c.get_child(0) as PanelContainer
		pc.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		pc.custom_minimum_size = Vector2(350, 470)
		pc.call("vincular", editor)
	if id == "ed_obj":
		v.custom_minimum_size = Vector2(620, 460)


func _crear_barra() -> void:
	_barra = PanelContainer.new()
	_barra.add_theme_stylebox_override("panel", Estilo.caja(Estilo.MADERA if "MADERA" in Estilo else Color("#1a110a"), Estilo.LATON_OSCURO, 2, 3))
	_barra.position = Vector2(6, 6)
	add_child(_barra)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	_barra.add_child(h)
	h.add_child(_menu("Archivo", [["Guardar en la biblioteca", func() -> void: _abrir("ed_mapas")], ["Salir del creador", func() -> void: cerrar_pedido.emit()]]))
	var ventanas: Array = []
	for d: Array in VENTANAS:
		var id: String = d[0]
		ventanas.append([str(d[1]), func() -> void: _abrir(id)])
	h.add_child(_menu("Ventanas", ventanas))
	h.add_child(_icono("Deshacer (Ctrl+Z)", "Z", func() -> void: editor.deshacer()))
	h.add_child(_icono("Rehacer (Ctrl+Y)", "R", func() -> void: editor.rehacer()))
	h.add_child(_icono("Vista 2D / 3D (Tab)", "2D/3D", func() -> void: editor.alternar_vista()))
	_estado = Label.new()
	_estado.add_theme_color_override("font_color", Estilo.PERGAMINO)
	_estado.add_theme_font_size_override("font_size", 13)
	_estado.custom_minimum_size = Vector2(0, 0)
	_estado.clip_text = true
	_estado.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_estado.position = Vector2(8, 0)
	h.add_child(_estado)
	_estado.custom_minimum_size.x = 120
	_estado.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _menu(t: String, items: Array) -> MenuButton:
	var m := MenuButton.new()
	m.text = t
	m.flat = false
	var p := m.get_popup()
	for i in items.size():
		p.add_item(str(items[i][0]), i)
	p.id_pressed.connect(func(i: int) -> void: (items[i][1] as Callable).call())
	return m


func _icono(tip: String, t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.tooltip_text = tip
	b.pressed.connect(cb)
	return b


func _abrir(id: String) -> void:
	var v: Ventana = _vent.get(id)
	if v != null:
		v.abrir()
		v.traer_al_frente()
		if not _colocadas.has(id):
			_colocadas[id] = true
			var ancho_p := get_viewport_rect().size.x
			var derecha := id in ["ed_props", "ed_terr", "ed_amb", "ed_gen", "ed_mapas", "ed_ajustes"]
			var k := _colocadas.size()
			v.position = Vector2((ancho_p - v.size.x - 8.0 - k * 6.0) if derecha else (8.0 + k * 6.0), 52.0 + k * 6.0)
		if v.position.y < 48.0:
			v.position.y = 52.0


func abrir_ventana(id: String) -> void:
	_abrir(id)


func ventana(id: String) -> Ventana:
	return _vent.get(id)


func _al_ajuste(clave: String) -> void:
	if clave == "ver_info_tecnica" or clave == "todo":
		if _info != null:
			_info.visible = bool(AjustesCreador.v("ver_info_tecnica"))
	if clave == "guardado_minutos" or clave == "todo":
		var mnt := float(AjustesCreador.v("guardado_minutos"))
		_t_auto.stop()
		if mnt > 0.0:
			_t_auto.start(mnt * 60.0)


func _autoguardar() -> void:
	if editor == null or editor.datos.is_empty():
		return
	BibliotecaMapas.guardar("Autoguardado", OptimizarMapa.compactar(editor.datos_escena()), null, "autoguardado")


func _process(dt: float) -> void:
	_t_estado += dt
	if _t_estado < 0.5 or editor == null:
		return
	_t_estado = 0.0
	if bool(AjustesCreador.v("ver_rendimiento")):
		_estado.text = "%d FPS" % Engine.get_frames_per_second()
