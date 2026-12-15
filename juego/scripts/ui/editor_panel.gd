extends Control
## Gestor del creador de mapas: ventanas flotantes (la de Herramientas incluida) y el menú de abajo, igual que en la partida.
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
const BarraCrea := preload("res://scripts/ui/creador/barra_creador.gd")
const VCielo := preload("res://scripts/ui/ventana_cielo.gd")
const ARRIBA := 8.0   ## margen de las ventanas con el borde de arriba

## Ventanas: [id, titulo, icono, clase, modo]
const VENTANAS := [
	["ed_herr", "Opciones", "seleccionar"], ["ed_obj", "Objetos", "objeto"], ["ed_props", "Propiedades", "ajustes"],
	["ed_capas", "Capas", "mapa"], ["ed_terr", "Terreno", "movimiento"], ["ed_amb", "Ambiente", "clima"], ["ed_cielo", "Cielo y clima", "clima"],
	["ed_fondo", "Fondo", "imagen"], ["ed_luces", "Luces", "luz"], ["ed_plant", "Plantillas", "inicio"], ["ed_gen", "Generador", "magia"], ["ed_mapas", "Mapas", "guardar"], ["ed_ajustes", "Ajustes", "ajustes"],
]

var anclar: bool = true  ## compatibilidad
var editor: Node = null
var _barra: BarraCrea
var _mapa_id := ""          ## mapa de la biblioteca que se está editando (para Guardar)
var _dlg: FileDialog
var _modo_dlg := ""
var _info: InfoTecnica
var _vent: Dictionary = {}
var _raiz_previa: Control = null
var _barra_v
var _t_auto: Timer
var _t_estado: float = 0.0
var _colocadas: Dictionary = {}


func _ready() -> void:
	theme = Estilo.tema
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_raiz_previa = Ventana._raiz
	Ventana.poner_raiz(self)


func _al_cerrar_ventana(_v: Ventana = null) -> void:
	if editor != null and is_instance_valid(editor) and str(editor.herramienta) != "seleccionar":
		editor.elegir_herramienta("seleccionar")


func _exit_tree() -> void:
	Ventana.al_cerrar_alguna.erase(Callable(self, "_al_cerrar_ventana"))
	for id: String in _vent:
		var v: Ventana = _vent[id]
		if is_instance_valid(v):
			Ventana._todas.erase(v)
	if Ventana._raiz == self:
		Ventana.poner_raiz(_raiz_previa)


func vincular(ed: Node) -> void:  # (usa await: no devuelve nada)
	editor = ed
	Ventana.al_cerrar_alguna.append(Callable(self, "_al_cerrar_ventana"))
	_crear_barra()
	for d: Array in VENTANAS:
		_crear_ventana(d)
	var capa := Control.new()          # el menú de abajo, por encima de todas las ventanas
	capa.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	capa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capa.z_index = 50
	add_child(capa)
	_barra_v = BarraVent.new()
	_barra_v.cabecera = _barra
	_barra_v.raiz_ventanas = self
	capa.add_child(_barra_v)
	_info = InfoTecnica.new()
	add_child(_info)
	_info.visible = bool(AjustesCreador.v("ver_info_tecnica"))
	AjustesCreador.avisador.cambiado.connect(_al_ajuste)
	editor.mensaje.connect(func(t: String) -> void: _barra_v.poner_estado(t))
	editor.herramienta_cambiada.connect(_al_herramienta)
	editor.editar_pedido.connect(func() -> void: _abrir("ed_props"))
	_t_auto = Timer.new()
	_t_auto.timeout.connect(_autoguardar)
	add_child(_t_auto)
	_al_ajuste("guardado_minutos")
	AjustesCreador.aplicar_sonido()
	if bool(AjustesCreador.v("snd_musica_editar")):
		_al_ajuste("snd_musica_editar")
	# ventanas iniciales
	(_vent["ed_obj"] as Ventana).abrir()
	await get_tree().process_frame
	(_vent["ed_obj"] as Ventana).position = Vector2(get_viewport_rect().size.x - (_vent["ed_obj"] as Ventana).size.x - 8.0, ARRIBA if get_viewport_rect().size.x >= 1460.0 else 172.0)
	(_vent["ed_obj"] as Ventana)._reencajar()


## Añade una ventana de fuera (la tira de escenas de la partida): sale en el menú Ventanas y arranca abierta bajo la barra, sin tapar nada.
func agregar_ventana(id: String, titulo: String, icono: String, contenido: Control, tam: Vector2) -> Ventana:
	var v := Ventana.crear(id, titulo, contenido, icono)
	v.tam_defecto = tam
	v.tam_min = Vector2(300, 150)
	v.pos_defecto = Vector2(12, 180)      # bajo las herramientas
	_vent[id] = v
	v.abrir()
	return v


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
		"ed_cielo":
			c = VCielo.new()
			c.configurar(func() -> Dictionary: return editor.datos.get("ambiente", {}),
				func(cambios: Dictionary, quitar: Array) -> void: editor.aplicar_ambiente(cambios, quitar))
			editor.estado_cambiado.connect(func() -> void: if is_instance_valid(c): c.refrescar())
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
			c.abrir_mapa.connect(func(dt: Dictionary, n: String) -> void:
				_mapa_id = n
				abrir_mapa.emit(dt, n))
		"ed_ajustes": c = VAjustes.new()
	var cont: Control = c
	if id != "ed_herr" and c.has_method("vincular"):
		c.vincular(editor)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(260, 140)
	cont.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if id in ["ed_obj", "ed_mapas", "ed_herr", "ed_capas"]:
		cont.size_flags_vertical = Control.SIZE_EXPAND_FILL      # llenan la ventana al agrandarla
	sc.add_child(cont)
	var v := Ventana.crear(id, str(d[1]), sc, str(d[2]))
	_vent[id] = v
	v.tam_defecto = Vector2(440, 500)
	v.tam_min = Vector2(290, 200)
	v.custom_minimum_size = v.tam_min
	v.pos_defecto = Vector2(12 + _vent.size() * 26, ARRIBA + 8.0 + _vent.size() * 22)
	if id == "ed_herr":
		var pc := c.get_child(0) as PanelContainer
		pc.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		pc.custom_minimum_size = Vector2(250, 120)
		pc.call("vincular", editor)
	if id == "ed_obj":
		v.tam_min = Vector2(560, 300)
		v.custom_minimum_size = v.tam_min
		v.tam_defecto = Vector2(800, 540)


func _crear_barra() -> void:
	_barra = BarraCrea.new()
	_barra.vincular(editor)
	_barra.accion.connect(_accion)
	_barra.salir_pedido.connect(func() -> void: cerrar_pedido.emit())
	var vh := Ventana.crear_herramientas("ed_herramientas", _barra.herramientas, 624.0, 8.0, 816.0)
	_vent["ed_herramientas"] = vh
	vh.abrir()


## Al elegir una herramienta con opciones (materiales, tamaño...) se abre la ventana "Opciones".
func _al_herramienta(h: String) -> void:
	if h in ["suelo", "muro", "habitacion", "hueco", "calle", "interior", "imagen", "luz"]:
		_abrir("ed_herr")


func _accion(nombre: String) -> void:
	match nombre:
		"nuevo":
			_autoguardar()
			_mapa_id = ""
			abrir_mapa.emit({"suelos": {}, "muros": [], "huecos": [], "objetos": [], "imagenes": [], "luces": [], "caminos": [],
				"ancho": 32, "alto": 24, "ambiente": {"hora": 18.0, "cielo": "", "niebla": 0.0, "interior": false}}, "")
		"nuevo_grande": abrir_pintor(true)
		"pintor": abrir_pintor(false)
		"abrir": _abrir("ed_mapas")
		"cielo": _abrir("ed_cielo")
		"escenas": _abrir("ed_escenas" if _vent.has("ed_escenas") else "ed_mapas")
		"guardar": guardar()
		"guardar_como": _pedir_nombre("Guardar como", _nombre_actual(), func(n: String) -> void: guardar(n, true))
		"exportar": _dialogo("exportar")
		"importar": _dialogo("importar")
		"optimizar":
			var esc: Dictionary = editor.datos_escena()
			editor.mensaje.emit("Optimizado: " + str(OptimizarMapa.informe(esc).get("texto", "")))
			_autoguardar()
		"salir": cerrar_pedido.emit()
		"deshacer": editor.deshacer()
		"rehacer": editor.rehacer()
		"copiar": editor.copiar()
		"pegar": editor.pegar()
		"duplicar": editor.duplicar()
		"borrar": editor.borrar()
		"todo": editor.seleccionar_todo()
		"vista_2d3d": editor.alternar_vista()
		"atajos": _ver_atajos()
		"vent_cerrar": Ventana.cerrar_todas()


## Abre el Pintor de mundos sobre el mapa actual (o, con `nuevo`, sobre uno vacío que enseña el asistente).
func abrir_pintor(nuevo: bool = false) -> Node:
	if editor == null:
		return null
	if nuevo:
		_autoguardar()
	var base: Dictionary = {} if nuevo else editor.datos
	return PintorMundoUI.abrir(self, base, func(m: Dictionary) -> void: editor.aplicar_pintado(m),
		{"calidad": int(AjustesCreador.v("rend_calidad"))})


func _nombre_actual() -> String:
	for m: Variant in BibliotecaMapas.listar():
		if str((m as Dictionary).get("id", "")) == _mapa_id:
			return str((m as Dictionary).get("nombre", ""))
	return "Mapa sin nombre"


## Guarda en la biblioteca. Sin nombre ni mapa abierto pregunta el nombre.
func guardar(nombre: String = "", como_nuevo: bool = false) -> String:
	if editor == null:
		return ""
	if nombre == "" and _mapa_id == "":
		_pedir_nombre("Guardar mapa", "Mapa sin nombre", func(n: String) -> void: guardar(n, true))
		return ""
	var esc: Dictionary = editor.datos_escena()
	var n := nombre if nombre != "" else _nombre_actual()
	_mapa_id = BibliotecaMapas.guardar(n, OptimizarMapa.compactar(esc), editor.miniatura(), "" if como_nuevo else _mapa_id)
	editor.mensaje.emit("Mapa guardado: " + n)
	if _vent.has("ed_mapas") and (_vent["ed_mapas"] as Ventana).contenido != null:
		var c: Node = (_vent["ed_mapas"] as Ventana).contenido
		for h in c.find_children("*", "", true, false):
			if h.has_method("refrescar") and h.get_script() == VMapas:
				h.call("refrescar")
	return _mapa_id


func _dialogo(modo: String) -> void:
	if _dlg == null:
		_dlg = FileDialog.new()
		_dlg.access = FileDialog.ACCESS_FILESYSTEM
		_dlg.use_native_dialog = true
		_dlg.filters = PackedStringArray(["*.tabmap,*.tabmapa ; Mapa de Tabernia"])
		add_child(_dlg)
		_dlg.file_selected.connect(func(r: String) -> void:
			if _modo_dlg == "exportar":
				exportar_a(r)
			else:
				importar_de(r))
	_modo_dlg = modo
	_dlg.title = "Exportar mapa" if modo == "exportar" else "Importar mapa"
	_dlg.file_mode = FileDialog.FILE_MODE_SAVE_FILE if modo == "exportar" else FileDialog.FILE_MODE_OPEN_FILE
	_dlg.current_file = (_nombre_actual().validate_filename() + ".tabmap") if modo == "exportar" else ""
	_dlg.popup_centered(Vector2i(760, 520))


## Exporta el mapa que se está editando a un .tabmap que otra persona puede importar. Devuelve true si se escribió.
func exportar_a(ruta: String) -> bool:
	if not ruta.ends_with(".tabmap"):
		ruta += ".tabmap"
	var r := BibliotecaMapas.exportar("", ruta, editor.datos_escena(), _nombre_actual())
	editor.mensaje.emit(("Mapa exportado: " + ruta.get_file()) if bool(r.get("ok", false)) else "No se pudo exportar el mapa.")
	return bool(r.get("ok", false))


## Importa un .tabmap: lo añade a la biblioteca y lo abre. Devuelve el id nuevo o "".
func importar_de(ruta: String) -> String:
	var id := BibliotecaMapas.importar(ruta)
	if id == "":
		editor.mensaje.emit("Ese archivo no es un mapa de Tabernia.")
		return ""
	_mapa_id = id
	abrir_mapa.emit(BibliotecaMapas.leer(id), id)
	editor.mensaje.emit("Mapa importado a la biblioteca.")
	return id


# ------------------------------------------------------------------ ventanas auxiliares (nombre, atajos)
func _pedir_nombre(titulo: String, inicial: String, cb: Callable) -> void:
	var v: Ventana = Ventana.buscar("ed_nombre")
	if v != null:
		_todo_fuera(v)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 10)
	caja.custom_minimum_size = Vector2(360, 0)
	var l := LineEdit.new()
	l.text = inicial
	l.placeholder_text = "Nombre del mapa"
	caja.add_child(l)
	var ok := Button.new()
	ok.text = "Guardar"
	ok.focus_mode = Control.FOCUS_NONE
	caja.add_child(ok)
	var m := MarginContainer.new()
	for k in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + k, 10)
	m.add_child(caja)
	v = Ventana.crear("ed_nombre", titulo, m, "guardar")
	v.liberar_al_cerrar = true
	v.redimensionable = false
	var hecho := func() -> void:
		var n := l.text.strip_edges()
		if n != "":
			cb.call(n)
		v.cerrar()
	ok.pressed.connect(hecho)
	l.text_submitted.connect(func(_t: String) -> void: hecho.call())
	v.position = (get_viewport_rect().size - Vector2(420, 160)) * 0.5
	v.abrir()
	l.grab_focus()
	l.select_all()


func _todo_fuera(v: Ventana) -> void:
	Ventana._todas.erase(v)
	v.queue_free()


func _ver_atajos() -> void:
	var v: Ventana = Ventana.buscar("ed_atajos")
	if v == null:
		var t := RichTextLabel.new()
		t.bbcode_enabled = true
		t.fit_content = false
		t.custom_minimum_size = Vector2(420, 360)
		t.add_theme_color_override("default_color", Estilo.TINTA)
		t.add_theme_font_size_override("normal_font_size", 16)
		t.text = "[b]Herramientas[/b]\nV seleccionar, F suelo, M muro, H habitación, P puerta o ventana, O objeto, I imagen, L luz, C calle, N interior\n\n" \
			+ "[b]Lo seleccionado[/b]\nG mover, T girar, E escalar. Flechas: empujar. Re Pág y Av Pág: altura. Mayús: fino. Supr: borrar\n\n" \
			+ "[b]Edición[/b]\nCtrl+Z deshacer, Ctrl+Y rehacer, Ctrl+C copiar, Ctrl+V pegar, Ctrl+D duplicar, Ctrl+A seleccionar todo\n\n" \
			+ "[b]Mapa[/b]\nRueda: zoom. Clic derecho sobre un objeto, una luz, un muro o una puerta: sus ajustes. Con un pincel: quita lo que pone (baja el terreno, borra el suelo...). Botón central: desplazar (2D) o girar (3D); con Mayús, desplazar en 3D. Tab: 2D / 3D. Ctrl+S guardar, Ctrl+O abrir"
		v = Ventana.crear("ed_atajos", "Atajos", t, "reglas")
		v.position = Vector2(get_viewport_rect().size.x * 0.5 - 240, ARRIBA + 20.0)
	v.abrir()


func _unhandled_key_input(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	var foco := get_viewport().gui_get_focus_owner()
	if foco is LineEdit or foco is TextEdit or foco is SpinBox:
		return
	if (k.ctrl_pressed or k.meta_pressed) and k.keycode == KEY_S:
		_accion("guardar_como" if k.shift_pressed else "guardar")
		get_viewport().set_input_as_handled()
	elif (k.ctrl_pressed or k.meta_pressed) and k.keycode == KEY_O:
		_accion("abrir")
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_F1:
		_accion("atajos")
		get_viewport().set_input_as_handled()


func _abrir(id: String) -> void:
	var v: Ventana = _vent.get(id)
	if v != null:
		v.abrir()
		v.traer_al_frente()
		if not _colocadas.has(id):
			_colocadas[id] = true
			var ancho_p := get_viewport_rect().size.x
			var derecha := id in ["ed_props", "ed_terr", "ed_amb", "ed_cielo", "ed_gen", "ed_mapas", "ed_ajustes"]
			var k := _colocadas.size()
			v.position = Vector2((ancho_p - v.size.x - 8.0 - k * 6.0) if derecha else (8.0 + k * 6.0), ARRIBA + 6.0 + k * 6.0)


func abrir_ventana(id: String) -> void:
	_abrir(id)


func ventana(id: String) -> Ventana:
	return _vent.get(id)


func _al_ajuste(clave: String) -> void:
	if clave == "ver_info_tecnica" or clave == "todo":
		if _info != null:
			_info.visible = bool(AjustesCreador.v("ver_info_tecnica"))
	if clave.begins_with("snd_") or clave == "todo":
		AjustesCreador.aplicar_sonido()
		if clave == "snd_musica_editar" or clave == "todo":
			if bool(AjustesCreador.v("snd_musica_editar")):
				var m: Dictionary = editor.datos.get("ambiente", {})
				Sonido.musica(str(m.get("musica", AjustesCreador.v("snd_pista"))), float(m.get("volumen_musica", 1.0)), float(m.get("fundido_musica", 2.0)))
			else:
				Sonido.musica("silencio")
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
		_barra_v.poner_estado("%d FPS" % Engine.get_frames_per_second())
