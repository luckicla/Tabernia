class_name PintorMundoUI
extends Control
## Pintor de mundos: la herramienta grande para crear mundos dibujándolos. Cinco modos con pestañas grandes:
##   Dibujar (tipos de terreno sobre un mapa 2D pintado), Esculpir, Texturas, Agua y Vida.
## Vista 2D, 3D o partida (Tab). Deshacer y rehacer por trazo entero. Se abre con PintorMundoUI.abrir(...).
##
## Uso:
##   PintorMundoUI.abrir(raiz_de_la_interfaz, datos_mundo, func(m: Dictionary) -> void: ..., {"calidad": 1})
## datos_mundo es datos["mundo"] de la escena (puede estar vacío: sale el asistente). Al guardar se escribe ahí mismo
## (terreno, bosque, lagos, dispersion, caminos, objetos, luces, lugares y pintor) y se llama al callback con ese diccionario.

const PM := preload("res://scripts/mundo/pintor_mundo.gd")
const PF := preload("res://scripts/mundo/pintor_forma.gd")
const T := preload("res://scripts/mundo/pintor_tipos.gd")
const ESC := preload("res://scripts/mundo/pintor_esculpir.gd")
const AGUA := preload("res://scripts/mundo/pintor_agua.gd")
const VIDA := preload("res://scripts/mundo/pintor_vida.gd")
const VISTA2D := preload("res://scripts/ui/creador/pintor_mundo_vista2d.gd")
const VISTA3D := preload("res://scripts/ui/creador/pintor_mundo_vista3d.gd")
const PALETA := preload("res://scripts/ui/creador/pintor_mundo_paleta.gd")
const ASISTENTE := preload("res://scripts/ui/creador/pintor_mundo_asistente.gd")

signal aplicado(mundo: Dictionary)
signal cerrado
signal listo_para_pintar

const MODOS := [
	["dibujar", "Dibujar mapa", "dibujar"],
	["esculpir", "Esculpir", "muros"],
	["texturas", "Texturas", "imagen"],
	["agua", "Agua", "clima"],
	["vida", "Vida", "objeto"],
]
const AYUDAS := {
	"tipo": "Elige un tipo de terreno y pinta como en un mapa de papel: el relieve 3D y la textura se crean solos.",
	"rio": "Río: arrastra desde la montaña hacia el mar. Si el trazo acaba en tierra, el río sigue cuesta abajo él solo.",
	"lago": "Lago: clic en el centro y arrastra para fijar el tamaño. Excava la cuenca y la llena de agua.",
	"subir": "Sube el terreno donde pintes. Ctrl baja.",
	"bajar": "Baja el terreno donde pintes. Ctrl sube.",
	"alisar": "Suaviza las irregularidades del terreno.",
	"aplanar": "Aplana a la altura del primer punto del trazo. Con Alt+clic se toma una altura fija.",
	"montana": "Montaña: un clic y sale una montaña con crestas. El radio es su base y la altura su pico.",
	"colina": "Colina: un clic levanta una loma redondeada.",
	"crater": "Cráter: un clic hunde el centro y levanta el borde.",
	"valle": "Valle: un clic hunde el terreno con una cuenca suave.",
	"acantilado": "Acantilado: arrastra una línea; el lado izquierdo del trazo sube formando una pared (altura negativa, baja).",
	"terraza": "Terrazas: convierte la ladera en escalones.",
	"ruido": "Ruido: añade relieve irregular fino, como roca y tierra.",
	"erosion": "Erosión: desmorona las pendientes fuertes y rellena los pies de ladera.",
	"capa": "Pinta la textura de la capa elegida. Los filtros limitan dónde actúa (pendiente y altura).",
	"mar": "Sube o baja el nivel del mar: lo que queda por debajo se inunda.",
	"bosque": "Pincel de bosque: pinta árboles con la densidad elegida (solo crecen en suelo llano y sobre el agua).",
	"quitar_arboles": "Quita los árboles del círculo.",
	"rocas": "Esparce rocas por el terreno.",
	"hierba": "Esparce hierba alta, arbustos y flores.",
	"quitar_vida": "Quita las rocas y la hierba alta del círculo.",
	"aldea": "Aldea rápida: arrastra un rectángulo; aplana el suelo y coloca casas, calles, plaza y farolas.",
	"camino": "Camino rápido: arrastra el trazo del camino; se pega al terreno.",
}
const NOMBRES_HERR := {"subir": "Subir", "bajar": "Bajar", "alisar": "Alisar", "aplanar": "Aplanar", "montana": "Montaña (sello)",
	"colina": "Colina", "crater": "Cráter", "valle": "Valle", "acantilado": "Acantilado", "terraza": "Terraza", "ruido": "Ruido", "erosion": "Erosión"}

var modelo: PM = null
var datos_mundo: Dictionary = {}
var calidad := 1
var modo := "dibujar"
var herr := "tipo"
var tipo_sel := T.LLANURA
var radio := 10.0
var dureza := 0.7
var fuerza := 6.0
var altura_sello := 18.0
var capa_sel := 0
var dens_veg := 0.7
var paso_terraza := 2.0
var ancho_rio := 3.0
var hondo_rio := 0.6
var prof_lago := 2.0
var aplanar_fijo := false
var aplanar_alt := 2.0
var f_pend := false
var f_pend_min := 0.0
var f_pend_max := 90.0
var f_alt := false
var f_alt_min := 0.0
var f_alt_max := 30.0
var borrar_pintura := false
var vista := "partida"
var ultimo_trazo_ms := 0.0
var ultimo_3d_ms := 0.0
var ultimo_paso_ms := 0.0     ## coste medio de CPU de un paso (fotograma) del último trazo
var max_paso_ms := 0.0        ## el paso más caro del último trazo
var prof_us: Dictionary = {}  ## microsegundos acumulados por fase mientras hay un trazo activo (herramienta, relieve, mapa2d, mallas3d, vegetacion)
var pasos_ms: Array = []      ## coste de cada paso del trazo en curso o del último
var trazos_ms: Array = []

var _al_aplicar := Callable()
var _v2d
var _v3d
var _lat: VBoxContainer
var _paleta
var _estado: Label
var _ayuda: Label
var _btn_modos: Dictionary = {}
var _btn_vistas: Dictionary = {}
var _btn_undo: Button
var _btn_redo: Button
var _asistente
var _progreso: Control
var _prog_barra: ProgressBar
var _prog_txt: Label
var _centro: HBoxContainer
var _pulsado := 0
var _ultimo := Vector2.ZERO
var _pos := Vector2.ZERO
var _trazo: Array = []
var _inicio := Vector2.ZERO
var _t3 := 0.0
var _int3 := 0.1
var _t_extras := 0.0
var _extras_sucio := false
var _masc_rect := Rect2i()
var _masc_hay := false
var _t_trazo_us := 0
var _cola: Array = []          ## bandas de pincel por aplicar (los sellos grandes se reparten entre fotogramas)
var _cierre_ui := false
var _jobs: Array = []          ## ríos y lagos por etapas (se reparten entre fotogramas)
var _fijo_sucio := false
var _cuenta_fijo := 0
var _masc_cuenta := 0
var _us_paso := 0
var _en_marcha := false
var _inv := false
var _lat_extra: Dictionary = {}
var _swatches: Dictionary = {}
var _hover_tipo := ""


static func abrir(padre: Node, datos: Dictionary = {}, al_aplicar: Callable = Callable(), opciones: Dictionary = {}) -> PintorMundoUI:
	var p := PintorMundoUI.new()
	p.datos_mundo = datos
	p._al_aplicar = al_aplicar
	p.calidad = int(opciones.get("calidad", _calidad_ajustes()))
	padre.add_child(p)
	return p


static func _calidad_ajustes() -> int:
	var arbol := Engine.get_main_loop() as SceneTree
	if arbol == null:
		return 1
	var aj = arbol.root.get_node_or_null("Ajustes")
	if aj == null:
		return 1
	return int({"baja": 0, "media": 1, "alta": 2}.get(str(aj.get("calidad")), 1))


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	theme = Estilo.tema
	_construir_base()
	if bool(datos_mundo.get("terreno", {}).get("activo", false)):
		_abrir_existente()
	else:
		_mostrar_asistente(false)


# ------------------------------------------------------------------ construcción de la ventana
func _construir_base() -> void:
	var fondo := ColorRect.new()
	fondo.color = Estilo.MADERA
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fondo)
	var raiz := VBoxContainer.new()
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.add_theme_constant_override("separation", 4)
	add_child(raiz)
	# barra superior
	var barra := Estilo.panel_madera()
	raiz.add_child(barra)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 5)
	barra.add_child(hb)
	var tit := Estilo.titulo("Pintor de mundos", 23, Estilo.PERGAMINO)
	hb.add_child(tit)
	var sp0 := Control.new()
	sp0.custom_minimum_size.x = 14
	hb.add_child(sp0)
	var g := ButtonGroup.new()
	for m: Array in MODOS:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = g
		b.focus_mode = Control.FOCUS_NONE
		b.text = " " + str(m[1])
		b.icon = Catalogo.icono(str(m[2]))
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 30)
		b.custom_minimum_size = Vector2(118, 50)
		b.add_theme_font_size_override("font_size", 17)
		b.button_pressed = str(m[0]) == modo
		var id: String = m[0]
		b.pressed.connect(func() -> void: poner_modo(id))
		hb.add_child(b)
		_btn_modos[id] = b
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(sp)
	var gv := ButtonGroup.new()
	for v: Array in [["mapa", "Mapa"], ["partida", "Partida"], ["3d", "3D"]]:
		var bv := Button.new()
		bv.toggle_mode = true
		bv.button_group = gv
		bv.focus_mode = Control.FOCUS_NONE
		bv.text = str(v[1])
		bv.custom_minimum_size = Vector2(68, 44)
		bv.tooltip_text = "Vista (Tab cambia de vista)"
		bv.button_pressed = str(v[0]) == vista
		var vid: String = v[0]
		bv.pressed.connect(func() -> void: poner_vista(vid))
		hb.add_child(bv)
		_btn_vistas[vid] = bv
	_btn_undo = Button.new()
	_btn_undo.text = "Deshacer"
	_btn_undo.focus_mode = Control.FOCUS_NONE
	_btn_undo.custom_minimum_size = Vector2(84, 44)
	_btn_undo.tooltip_text = "Deshacer el último trazo (Ctrl+Z)"
	_btn_undo.pressed.connect(deshacer)
	hb.add_child(_btn_undo)
	_btn_redo = Button.new()
	_btn_redo.text = "Rehacer"
	_btn_redo.focus_mode = Control.FOCUS_NONE
	_btn_redo.custom_minimum_size = Vector2(78, 44)
	_btn_redo.tooltip_text = "Rehacer (Ctrl+Y)"
	_btn_redo.pressed.connect(rehacer)
	hb.add_child(_btn_redo)
	var b_nuevo := Button.new()
	b_nuevo.text = "Nuevo"
	b_nuevo.focus_mode = Control.FOCUS_NONE
	b_nuevo.custom_minimum_size = Vector2(70, 44)
	b_nuevo.tooltip_text = "Empezar otro mundo (abre el asistente)"
	b_nuevo.pressed.connect(func() -> void: _mostrar_asistente(true))
	hb.add_child(b_nuevo)
	var b_ap := Button.new()
	b_ap.text = "Guardar"
	b_ap.focus_mode = Control.FOCUS_NONE
	b_ap.custom_minimum_size = Vector2(80, 44)
	b_ap.tooltip_text = "Escribe el mundo en el mapa y sigue pintando"
	b_ap.pressed.connect(func() -> void: aplicar(false))
	hb.add_child(b_ap)
	var b_ce := Button.new()
	b_ce.text = "Guardar y salir"
	b_ce.focus_mode = Control.FOCUS_NONE
	b_ce.custom_minimum_size = Vector2(120, 44)
	b_ce.pressed.connect(func() -> void: aplicar(true))
	hb.add_child(b_ce)
	var b_x := Button.new()
	b_x.text = "Salir"
	b_x.focus_mode = Control.FOCUS_NONE
	b_x.custom_minimum_size = Vector2(60, 44)
	b_x.tooltip_text = "Salir sin guardar los cambios (Esc)"
	b_x.pressed.connect(cerrar)
	hb.add_child(b_x)
	# cuerpo
	_centro = HBoxContainer.new()
	_centro.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_centro.add_theme_constant_override("separation", 4)
	raiz.add_child(_centro)
	var lateral := Estilo.panel_pergamino()
	lateral.custom_minimum_size = Vector2(420, 0)
	_centro.add_child(lateral)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lateral.add_child(scroll)
	_lat = VBoxContainer.new()
	_lat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lat.add_theme_constant_override("separation", 7)
	scroll.add_child(_lat)
	var vistas := HBoxContainer.new()
	vistas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vistas.add_theme_constant_override("separation", 4)
	_centro.add_child(vistas)
	_v2d = VISTA2D.new()
	_v2d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_v2d.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_v2d.custom_minimum_size = Vector2(300, 200)
	_v2d.pincel.connect(pincel_evento)
	vistas.add_child(_v2d)
	_v3d = VISTA3D.new()
	_v3d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_v3d.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_v3d.custom_minimum_size = Vector2(300, 200)
	_v3d.pincel.connect(pincel_evento)
	vistas.add_child(_v3d)
	# barra inferior
	var pie := Estilo.panel_madera()
	raiz.add_child(pie)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	pie.add_child(vb)
	_ayuda = Label.new()
	_ayuda.add_theme_color_override("font_color", Estilo.PERGAMINO)
	_ayuda.add_theme_font_size_override("font_size", 16)
	vb.add_child(_ayuda)
	Estilo.sombrear(_ayuda, true)
	_estado = Label.new()
	_estado.add_theme_color_override("font_color", Estilo.LATON_CLARO)
	_estado.add_theme_font_size_override("font_size", 14)
	vb.add_child(_estado)
	Estilo.sombrear(_estado, true)
	# progreso
	_progreso = ColorRect.new()
	(_progreso as ColorRect).color = Color(0, 0, 0, 0.65)
	_progreso.set_anchors_preset(Control.PRESET_FULL_RECT)
	_progreso.mouse_filter = Control.MOUSE_FILTER_STOP
	_progreso.visible = false
	add_child(_progreso)
	var cp := CenterContainer.new()
	cp.set_anchors_preset(Control.PRESET_FULL_RECT)
	_progreso.add_child(cp)
	var pp := Estilo.panel_pergamino()
	pp.custom_minimum_size = Vector2(520, 130)
	cp.add_child(pp)
	var vpp := VBoxContainer.new()
	vpp.add_theme_constant_override("separation", 10)
	pp.add_child(vpp)
	_prog_txt = Estilo.titulo("Preparando el mundo", 24)
	vpp.add_child(_prog_txt)
	_prog_barra = ProgressBar.new()
	_prog_barra.custom_minimum_size = Vector2(0, 24)
	_prog_barra.max_value = 1.0
	vpp.add_child(_prog_barra)
	_actualizar_botones()


func _mostrar_progreso(v: bool, f: float = 0.0, txt: String = "") -> void:
	_progreso.visible = v
	if v:
		_prog_barra.value = f
		if txt != "":
			_prog_txt.text = txt


func _prog(f: float, txt: String) -> void:
	_mostrar_progreso(true, f, txt)


# ------------------------------------------------------------------ asistente y arranque
func _mostrar_asistente(con_cancelar: bool) -> void:
	if _asistente != null and is_instance_valid(_asistente):
		return
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	var fondo := ColorRect.new()
	fondo.color = Color(0, 0, 0, 0.55)
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fondo.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(fondo)
	fondo.add_child(cc)
	_asistente = ASISTENTE.new()
	_asistente.con_cancelar(con_cancelar)
	cc.add_child(_asistente)
	_asistente.empezar.connect(func(op: Dictionary) -> void:
		fondo.queue_free()
		_asistente = null
		_crear(op))
	_asistente.cancelado.connect(func() -> void:
		fondo.queue_free()
		_asistente = null
		if modelo == null:
			cerrar())


func _crear(op: Dictionary) -> void:
	_mostrar_progreso(true, 0.0, "Preparando el mundo")
	_limpiar_vistas()
	var m := PM.new()
	var tam: int = int(op.get("tam", 256))
	var forma: String = str(op.get("forma", "blanco"))
	if forma == "semilla":
		var ok: bool = await PF.desde_generador(m, tam, int(op.get("semilla", 1)), "continente", str(op.get("estilo", "templado")), get_tree(), _prog)
		if not ok:
			_mostrar_progreso(false)
			_mostrar_asistente(false)
			return
		m.mar = float(m.mar)
	else:
		await PF.crear(m, forma, tam, tam, int(op.get("semilla", 1)), float(op.get("mar", 0.0)), str(op.get("estilo", "templado")), get_tree(), _prog)
	modelo = m
	await _arrancar_vistas()


func _abrir_existente() -> void:
	_mostrar_progreso(true, 0.0, "Abriendo el terreno")
	await get_tree().process_frame
	var m := PM.new()
	if not m.desde_mundo(datos_mundo):
		_mostrar_progreso(false)
		_mostrar_asistente(false)
		return
	modelo = m
	await _arrancar_vistas()


func _limpiar_vistas() -> void:
	if _v3d != null and _v3d.vp != null:
		for h in _v3d.get_children():
			h.queue_free()
		_v3d.vp = null
		_v3d.mundo = null
		_v3d.terreno = null
		_v3d.cam = null


func _arrancar_vistas() -> void:
	_prog(0.0, "Dibujando el mapa")
	await get_tree().process_frame
	_v2d.poner_modelo(modelo)
	_prog(0.35, "Montando el terreno 3D")
	await get_tree().process_frame
	_v3d.montar(modelo, calidad)
	await get_tree().process_frame
	_prog(0.8, "Plantando la vegetación")
	_v3d.actualizar_vegetacion(Rect2i(0, 0, modelo.w1, modelo.alto + 1), true)
	_v3d.reconstruir_extras()
	modelo.meta_cambiada.connect(func() -> void: _extras_sucio = true)
	_v3d.camara_movida.connect(_al_mover_camara)
	await get_tree().process_frame
	_mostrar_progreso(false)
	_en_marcha = true
	var ancho_ok := size.x >= 1100.0
	poner_vista("partida" if ancho_ok else "mapa")
	poner_modo("dibujar")
	await get_tree().process_frame
	_v3d.encuadrar_todo(false)
	listo_para_pintar.emit()


func _al_mover_camara() -> void:
	if _v3d.cam != null:
		var p: Vector3 = _v3d.pos_camara()
		_v2d.camara_pos = Vector2(_v3d.foco.x, _v3d.foco.z)
		_v2d.camara_yaw = _v3d.yaw
		_v2d.mostrar_camara = true
		_v2d.queue_redraw()


# ------------------------------------------------------------------ modos y vistas
func poner_modo(m: String) -> void:
	modo = m
	if _btn_modos.has(m):
		(_btn_modos[m] as Button).set_pressed_no_signal(true)
	match m:
		"dibujar":
			if not (herr == "tipo" or herr == "rio" or herr == "lago"):
				herr = "tipo"
		"esculpir":
			if not ESC.HERRAMIENTAS.has(herr):
				herr = "subir"
		"texturas":
			herr = "capa"
		"agua":
			if not (herr == "rio" or herr == "lago" or herr == "mar"):
				herr = "mar"
		"vida":
			if not (herr in ["bosque", "quitar_arboles", "rocas", "hierba", "quitar_vida", "aldea", "camino"]):
				herr = "bosque"
	_reconstruir_panel()
	_actualizar_ayuda()
	_sincronizar_pinceles()


func poner_herramienta(h: String) -> void:
	herr = h
	_trazo.clear()
	_pulsado = 0
	_actualizar_ayuda()
	_sincronizar_pinceles()


func poner_vista(v: String) -> void:
	vista = v
	if _btn_vistas.has(v):
		(_btn_vistas[v] as Button).set_pressed_no_signal(true)
	_v2d.visible = v != "3d"
	_v3d.visible = v != "mapa"
	if _v3d.vp != null:
		_v3d.activa(v != "mapa")
	if v == "partida":
		_v2d.size_flags_stretch_ratio = 1.0
		_v3d.size_flags_stretch_ratio = 1.0
	if v != "3d" and modelo != null:
		_v2d.actualizar()
	_v2d.refrescar_fijo()


func ciclar_vista() -> void:
	var orden := ["mapa", "3d", "partida"]
	poner_vista(orden[(orden.find(vista) + 1) % orden.size()])


func _actualizar_botones() -> void:
	if _btn_undo == null:
		return
	_btn_undo.disabled = modelo == null or not modelo.puede_deshacer()
	_btn_redo.disabled = modelo == null or not modelo.puede_rehacer()


func _actualizar_ayuda() -> void:
	var t := str(AYUDAS.get(herr, ""))
	_ayuda.text = t + "   |   Rueda: zoom al cursor. Central: mover (doble clic: centrar). 3D: derecho gira, WASD mueve. F: encuadrar todo. [ ] radio. Tab: vista. Ctrl+Z / Ctrl+Y."


func _sincronizar_pinceles() -> void:
	if _v2d == null:
		return
	_v2d.radio = radio
	_v2d.dureza = dureza
	_v3d.radio = radio
	_v3d.dureza = dureza
	var col := Estilo.LATON_CLARO
	if herr == "capa":
		col = Color("a8e07a")
	elif herr in ["bosque", "rocas", "hierba"]:
		col = Color("7ad47a")
	elif herr in ["quitar_arboles", "quitar_vida", "bajar"]:
		col = Color("ff9a7a")
	elif herr == "tipo":
		col = T.color(tipo_sel).lightened(0.35)
	_v2d.color_cursor = col
	_v3d.color_cursor = col
	var sin_cursor := herr in ["rio", "camino", "aldea", "acantilado", "mar"]
	_v2d.cursor_activo = not sin_cursor
	_v3d.cursor_activo = not sin_cursor
	_v2d.queue_redraw()


# ------------------------------------------------------------------ piezas de interfaz del panel lateral
func _limpiar_lat() -> void:
	for h in _lat.get_children():
		_lat.remove_child(h)
		h.queue_free()
	_paleta = null


func _tit(t: String) -> Label:
	return Estilo.etiqueta_versalitas(t, 18)


func _txt(t: String, tam: int = 14) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", tam)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size.x = 100
	return l


func _slider(nombre: String, mn: float, mx: float, paso: float, valor: float, formato: Callable, cb: Callable) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	var h := HBoxContainer.new()
	v.add_child(h)
	var l := Label.new()
	l.text = nombre
	l.add_theme_font_size_override("font_size", 16)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var lv := Label.new()
	lv.add_theme_font_size_override("font_size", 16)
	lv.add_theme_color_override("font_color", Estilo.VINO)
	h.add_child(lv)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = paso
	s.custom_minimum_size = Vector2(0, 28)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.focus_mode = Control.FOCUS_NONE
	s.value = valor
	lv.text = str(formato.call(valor))
	s.value_changed.connect(func(x: float) -> void:
		lv.text = str(formato.call(x))
		cb.call(x))
	v.add_child(s)
	v.set_meta("slider", s)
	return v


func _fmt_casillas(v: float) -> String:
	return "%d casillas (%d m)" % [roundi(v), roundi(v * 1.5)]


func _fmt_num(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")


func _fmt_pct(v: float) -> String:
	return "%d %%" % roundi(v * 100.0)


func _fmt_m(v: float) -> String:
	return "%s casillas (%s m)" % [_fmt_num(v), _fmt_num(v * 1.5)]


func _swatch(c: Color) -> Texture2D:
	var k := c.to_html()
	if _swatches.has(k):
		return _swatches[k]
	var im := Image.create(28, 28, false, Image.FORMAT_RGBA8)
	im.fill(Estilo.TINTA)
	for y in range(2, 26):
		for x in range(2, 26):
			im.set_pixel(x, y, c)
	var t := ImageTexture.create_from_image(im)
	_swatches[k] = t
	return t


## Rejilla de botones de herramienta (uno solo pulsado). items: [id, texto, Color o null].
func _rejilla_herr(items: Array, actual: String, cols: int, cb: Callable) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 5)
	g.add_theme_constant_override("v_separation", 5)
	var grupo := ButtonGroup.new()
	for it: Array in items:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grupo
		b.focus_mode = Control.FOCUS_NONE
		b.text = " " + str(it[1])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 46)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 15)
		if it.size() > 2 and it[2] is Color:
			b.icon = _swatch(it[2])
		b.tooltip_text = str(AYUDAS.get(str(it[0]), ""))
		b.button_pressed = str(it[0]) == actual
		var id: String = it[0]
		b.pressed.connect(func() -> void: cb.call(id))
		g.add_child(b)
	return g


func _sliders_pincel(con_fuerza: bool, etiqueta_fuerza: String = "Fuerza") -> void:
	_lat.add_child(_tit("Pincel"))
	_lat.add_child(_slider("Radio", 1.0, 80.0, 0.5, radio, _fmt_casillas, func(v: float) -> void:
		radio = v
		_sincronizar_pinceles()))
	_lat.add_child(_slider("Dureza del borde", 0.0, 1.0, 0.05, dureza, _fmt_pct, func(v: float) -> void:
		dureza = v
		_sincronizar_pinceles()))
	if con_fuerza:
		_lat.add_child(_slider(etiqueta_fuerza, 0.5, 30.0, 0.5, fuerza, _fmt_num, func(v: float) -> void: fuerza = v))


func _reconstruir_panel() -> void:
	_limpiar_lat()
	match modo:
		"dibujar": _panel_dibujar()
		"esculpir": _panel_esculpir()
		"texturas": _panel_texturas()
		"agua": _panel_agua()
		"vida": _panel_vida()


func _panel_dibujar() -> void:
	_lat.add_child(_tit("Tipo de terreno"))
	_lat.add_child(_txt("Elige un tipo y pinta el mapa. El relieve y la textura se hacen solos.", 14))
	var items: Array = []
	for i in T.n():
		items.append([str(i), str(T.DEFS[i]["nombre"]), T.DEFS[i]["color"]])
	items.append(["rio", "Río (trazo)", T.COLOR_RIO])
	items.append(["lago", "Lago", T.COLOR_LAGO])
	var actual := str(tipo_sel) if herr == "tipo" else herr
	_lat.add_child(_rejilla_herr(items, actual, 2, func(id: String) -> void:
		if id == "rio" or id == "lago":
			poner_herramienta(id)
			_reconstruir_panel()
		else:
			tipo_sel = int(id)
			herr = "tipo"
			poner_herramienta("tipo")
			_info_tipo.call_deferred()))
	_lat_extra["info_tipo"] = _txt("", 14)
	_lat.add_child(_lat_extra["info_tipo"])
	_info_tipo()
	_sliders_pincel(false)
	_lat.add_child(_slider("Suavidad de costas y bordes", 2.0, 14.0, 1.0, float(modelo.suavidad) if modelo != null else 6.0, func(v: float) -> String: return "%d casillas" % roundi(v), func(v: float) -> void:
		if modelo != null:
			modelo.suavidad = roundi(v)))
	if herr == "rio":
		_lat.add_child(_tit("Río"))
		_lat.add_child(_slider("Anchura", 1.0, 14.0, 0.5, ancho_rio, _fmt_m, func(v: float) -> void: ancho_rio = v))
		_lat.add_child(_slider("Profundidad del cauce", 0.2, 3.0, 0.1, hondo_rio, _fmt_num, func(v: float) -> void: hondo_rio = v))
	elif herr == "lago":
		_lat.add_child(_tit("Lago"))
		_lat.add_child(_slider("Profundidad", 0.5, 8.0, 0.25, prof_lago, _fmt_num, func(v: float) -> void: prof_lago = v))
	_lat.add_child(_tit("Todo el mapa"))
	var b := Button.new()
	b.text = "Rellenar todo con el tipo elegido"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 42)
	b.pressed.connect(rellenar_todo)
	_lat.add_child(b)


func _info_tipo() -> void:
	var l = _lat_extra.get("info_tipo")
	if l == null or not is_instance_valid(l):
		return
	if herr == "tipo":
		var d: Dictionary = T.DEFS[tipo_sel]
		l.text = "%s: %s Altura media %s m." % [str(d["nombre"]), str(d["ayuda"]), _fmt_num(float(d["base"]) * 1.5)]
	elif herr == "rio":
		l.text = str(AYUDAS["rio"])
	else:
		l.text = str(AYUDAS["lago"])


func _panel_esculpir() -> void:
	_lat.add_child(_tit("Herramienta"))
	var items: Array = []
	for h: String in ESC.HERRAMIENTAS:
		items.append([h, str(NOMBRES_HERR[h])])
	_lat.add_child(_rejilla_herr(items, herr, 2, func(id: String) -> void:
		poner_herramienta(id)
		_reconstruir_panel()))
	_lat.add_child(_txt(str(AYUDAS.get(herr, "")), 14))
	_sliders_pincel(not herr in ["montana", "colina", "crater", "valle", "acantilado"], "Fuerza (casillas por segundo)")
	if herr in ["montana", "colina", "crater", "valle"]:
		var mx := 60.0 if herr == "montana" else 24.0
		_lat.add_child(_slider("Altura" if herr != "crater" and herr != "valle" else "Profundidad", 1.0, mx, 0.5, altura_sello, _fmt_m, func(v: float) -> void: altura_sello = v))
	if herr == "acantilado":
		_lat.add_child(_slider("Altura de la pared (negativa baja)", -30.0, 30.0, 0.5, altura_sello, _fmt_m, func(v: float) -> void: altura_sello = v))
	if herr == "terraza":
		_lat.add_child(_slider("Alto de cada escalón", 0.5, 8.0, 0.25, paso_terraza, _fmt_num, func(v: float) -> void: paso_terraza = v))
	if herr == "aplanar":
		var c := CheckBox.new()
		c.text = "Aplanar a una altura fija"
		c.button_pressed = aplanar_fijo
		c.focus_mode = Control.FOCUS_NONE
		c.toggled.connect(func(v: bool) -> void: aplanar_fijo = v)
		_lat.add_child(c)
		_lat.add_child(_slider("Altura fija", -10.0, 60.0, 0.25, aplanar_alt, _fmt_m, func(v: float) -> void: aplanar_alt = v))
		_lat.add_child(_txt("Alt+clic sobre el mapa toma la altura de ese punto.", 13))


func _panel_texturas() -> void:
	var pal = PALETA.new()
	_paleta = pal
	pal.capa = capa_sel
	pal.construir(modelo)
	pal.capa_elegida.connect(func(c: int) -> void:
		capa_sel = c
		borrar_pintura = false)
	pal.textura_cambiada.connect(func(_c: int, _id: String) -> void: _al_cambiar_textura())
	_lat.add_child(pal)
	_lat.add_child(_tit("Pincel de textura"))
	var ch := CheckBox.new()
	ch.text = "Borrar pintura (vuelve a lo automático)"
	ch.button_pressed = borrar_pintura
	ch.focus_mode = Control.FOCUS_NONE
	ch.toggled.connect(func(v: bool) -> void: borrar_pintura = v)
	_lat.add_child(ch)
	_sliders_pincel(true, "Fuerza")
	_lat.add_child(_tit("Dónde actúa"))
	var c1 := CheckBox.new()
	c1.text = "Solo en pendientes"
	c1.button_pressed = f_pend
	c1.focus_mode = Control.FOCUS_NONE
	c1.toggled.connect(func(v: bool) -> void: f_pend = v)
	_lat.add_child(c1)
	_lat.add_child(_slider("Pendiente mínima", 0.0, 85.0, 1.0, f_pend_min, func(v: float) -> String: return "%d grados" % roundi(v), func(v: float) -> void: f_pend_min = v))
	_lat.add_child(_slider("Pendiente máxima", 1.0, 90.0, 1.0, f_pend_max, func(v: float) -> String: return "%d grados" % roundi(v), func(v: float) -> void: f_pend_max = v))
	var c2 := CheckBox.new()
	c2.text = "Solo entre dos alturas"
	c2.button_pressed = f_alt
	c2.focus_mode = Control.FOCUS_NONE
	c2.toggled.connect(func(v: bool) -> void: f_alt = v)
	_lat.add_child(c2)
	_lat.add_child(_slider("Por encima de", -10.0, 70.0, 0.5, f_alt_min, _fmt_m, func(v: float) -> void: f_alt_min = v))
	_lat.add_child(_slider("Por debajo de", -10.0, 70.0, 0.5, f_alt_max, _fmt_m, func(v: float) -> void: f_alt_max = v))
	_lat.add_child(_tit("Estilo de suelo"))
	var f := HFlowContainer.new()
	for k: String in T.ESTILOS:
		var b := Button.new()
		b.text = str(T.ESTILOS[k]["nombre"])
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 38)
		b.pressed.connect(func() -> void:
			modelo.poner_estilo(k)
			_al_cambiar_textura())
		f.add_child(b)
	_lat.add_child(f)


func _al_cambiar_textura() -> void:
	if _paleta != null and is_instance_valid(_paleta):
		_paleta.refrescar()


func _panel_agua() -> void:
	_lat.add_child(_tit("Nivel del mar"))
	var sl := _slider("Nivel del mar", -4.0, 14.0, 0.25, modelo.mar if modelo != null else 0.0, _fmt_m, func(v: float) -> void:
		if modelo != null:
			modelo.poner_mar(v)
			_v2d.actualizar())
	_lat.add_child(sl)
	_lat.add_child(_txt("Sube el mar para inundar valles y crear bahías; bájalo para dejar bajíos al descubierto.", 13))
	_lat.add_child(_tit("Herramienta"))
	_lat.add_child(_rejilla_herr([["rio", "Río con curva", T.COLOR_RIO], ["lago", "Lago", T.COLOR_LAGO]], herr if herr != "mar" else "", 2, func(id: String) -> void:
		poner_herramienta(id)
		_reconstruir_panel()))
	_lat.add_child(_txt(str(AYUDAS.get(herr, "")), 14))
	if herr == "rio":
		_lat.add_child(_slider("Anchura del río", 1.0, 14.0, 0.5, ancho_rio, _fmt_m, func(v: float) -> void: ancho_rio = v))
		_lat.add_child(_slider("Profundidad del cauce", 0.2, 3.0, 0.1, hondo_rio, _fmt_num, func(v: float) -> void: hondo_rio = v))
	if herr == "lago":
		_lat.add_child(_slider("Profundidad del lago", 0.5, 8.0, 0.25, prof_lago, _fmt_num, func(v: float) -> void: prof_lago = v))
		_lat.add_child(_slider("Radio mínimo", 2.0, 80.0, 0.5, radio, _fmt_casillas, func(v: float) -> void:
			radio = v
			_sincronizar_pinceles()))
	_lat_extra["agua_info"] = _txt("", 14)
	_lat.add_child(_lat_extra["agua_info"])
	_info_agua()


func _info_agua() -> void:
	var l = _lat_extra.get("agua_info")
	if l != null and is_instance_valid(l) and modelo != null:
		l.text = "En este mundo: %d ríos y %d lagos. Deshacer (Ctrl+Z) quita el último." % [modelo.rios.size(), modelo.lagos.size()]


func _panel_vida() -> void:
	_lat.add_child(_tit("Herramienta"))
	_lat.add_child(_rejilla_herr([["bosque", "Bosque"], ["quitar_arboles", "Quitar árboles"], ["rocas", "Rocas"], ["hierba", "Hierba alta"],
		["quitar_vida", "Quitar rocas y hierba"], ["aldea", "Aldea rápida"], ["camino", "Camino rápido"]], herr, 2, func(id: String) -> void:
		poner_herramienta(id)
		_reconstruir_panel()))
	_lat.add_child(_txt(str(AYUDAS.get(herr, "")), 14))
	if herr in ["bosque", "quitar_arboles", "rocas", "hierba", "quitar_vida"]:
		_sliders_pincel(false)
	if herr in ["bosque", "rocas", "hierba"]:
		_lat.add_child(_slider("Densidad", 0.05, 1.0, 0.05, dens_veg, _fmt_pct, func(v: float) -> void: dens_veg = v))
	if herr == "camino":
		_lat.add_child(_slider("Anchura del camino", 1.0, 6.0, 0.5, 2.0, _fmt_m, func(_v: float) -> void: pass))


# ------------------------------------------------------------------ entrada de pincel
## estado: 0 pulsar, 1 arrastrar, 2 soltar, 3 pasar. pos en casillas.
func pincel_evento(estado: int, pos: Vector2, boton: int = 1) -> void:
	if modelo == null or not _en_marcha:
		return
	var t0 := Time.get_ticks_usec()
	_pos = pos
	match estado:
		3:
			_actualizar_estado(pos)
		0:
			if boton == MOUSE_BUTTON_RIGHT and herr in ["tipo", "capa", "bosque"]:
				_inv = true
			_empezar(pos)
		1:
			_actualizar_estado(pos)
			if _pulsado != 0:
				_arrastrar(pos)
		2:
			if _pulsado != 0:
				_terminar(pos)
	if estado != 3 and (_pulsado != 0 or _cierre_ui):
		_t_trazo_us += Time.get_ticks_usec() - t0


func _es_gesto() -> bool:
	return herr in ["rio", "lago", "aldea", "camino", "acantilado"]


func _es_sello() -> bool:
	return herr in ["montana", "colina", "crater", "valle"]


func _es_continua() -> bool:
	return (modo == "esculpir" and ESC.continua(herr)) or herr == "capa"


func _empezar(pos: Vector2) -> void:
	if herr == "aplanar" and Input.is_key_pressed(KEY_ALT):
		aplanar_alt = modelo.alt_en(pos.x, pos.y)
		aplanar_fijo = true
		_reconstruir_panel()
		return
	if herr == "mar":
		return
	_pulsado = MOUSE_BUTTON_LEFT
	_ultimo = pos
	_inicio = pos
	_trazo = [pos]
	_t_trazo_us = 0
	_us_paso = 0
	pasos_ms = []
	if not _inv:
		_inv = Input.is_key_pressed(KEY_CTRL)
	modelo.iniciar_trazo(herr)
	if _es_gesto():
		_actualizar_previo()
		return
	if _es_sello() or herr in ["tipo", "bosque", "quitar_arboles", "rocas", "hierba", "quitar_vida"]:
		_aplicar_en(pos, 0.016)
	elif _es_continua():
		_aplicar_en(pos, 0.016)


func _arrastrar(pos: Vector2) -> void:
	if _es_gesto():
		if herr == "rio" or herr == "camino" or herr == "acantilado":
			if (_trazo[_trazo.size() - 1] as Vector2).distance_to(pos) >= 1.0:
				_trazo.append(pos)
		_actualizar_previo()


func _terminar(pos: Vector2) -> void:
	if _es_gesto():
		_trazo.append(pos)
		match herr:
			"rio":
				_jobs.append(AGUA.RioJob.new(modelo, _trazo.duplicate(), ancho_rio, hondo_rio))
			"lago":
				var r := maxf(_inicio.distance_to(pos), radio if _inicio.distance_to(pos) < 3.0 else 0.0)
				_jobs.append(AGUA.LagoJob.new(modelo, _inicio, maxf(r, 3.0), prof_lago))
			"camino":
				VIDA.camino(modelo, _trazo, 2.0)
			"aldea":
				var r2 := Rect2(Vector2(minf(_inicio.x, pos.x), minf(_inicio.y, pos.y)), (pos - _inicio).abs())
				VIDA.aldea(modelo, r2, int(Time.get_ticks_msec()), _v3d.mundo, 0.8)
				_masc_rect = Rect2i(0, 0, modelo.w1, modelo.alto + 1)
				_masc_hay = true
			"acantilado":
				if _trazo.size() >= 2:
					ESC.acantilado(modelo, _inicio, pos, altura_sello, 8.0)
		_trazo = []
		_v2d.trazo = []
		_v2d.circulo_previo = []
		_v2d.rect_previo = Rect2()
		_v2d.queue_redraw()
		_extras_sucio = true
	else:
		_aplicar_ultimos(pos)
	_pulsado = 0
	_inv = false
	# el trazo se cierra (historial, estadísticas) cuando no quede nada en cola: soltar el ratón nunca cuesta más que un paso
	_cierre_ui = true
	_actualizar_estado(pos)


## true mientras haya trabajo pendiente del pincel (bandas en cola, relieve por recalcular, trazo por cerrar o mallas 3D).
func ocupado() -> bool:
	return _pulsado != 0 or not _cola.is_empty() or not _jobs.is_empty() or _cierre_ui or (modelo != null and (modelo.hay_trabajo_pendiente() or modelo.hay_pendiente_3d()))


## Espera (en fotogramas) a que acabe todo el trabajo pendiente. Para pruebas.
func esperar_fin() -> void:
	var n := 0
	while ocupado() and n < 3000:
		await get_tree().process_frame
		n += 1


func _cerrar_trazo_ui() -> void:
	_cierre_ui = false
	modelo.fin_trazo()
	_v2d.actualizar()
	_v2d.refrescar_fijo()
	_cerrar_paso()
	ultimo_trazo_ms = float(_t_trazo_us) / 1000.0
	trazos_ms.append(ultimo_trazo_ms)
	if not pasos_ms.is_empty():
		var suma := 0.0
		max_paso_ms = 0.0
		for v: float in pasos_ms:
			suma += v
			max_paso_ms = maxf(max_paso_ms, v)
		ultimo_paso_ms = suma / float(pasos_ms.size())
	_actualizar_botones()
	_actualizar_estado(_pos)
	_info_agua()


func _aplicar_ultimos(pos: Vector2) -> void:
	var d := _ultimo.distance_to(pos)
	if d >= maxf(1.0, radio * 0.15) and _pulsado != 0 and not _es_sello():
		_estampar_camino(_ultimo, pos, 0.016)
		_ultimo = pos


func _tick(dt: float) -> void:
	if _es_gesto() or _es_sello():
		return
	var d := _ultimo.distance_to(_pos)
	var esp := maxf(1.0, radio * 0.3)
	if _es_continua():
		var n := maxi(int(d / esp), 1)
		_estampar_camino(_ultimo, _pos, dt)
		_ultimo = _pos
		return
	if d >= esp:
		_estampar_camino(_ultimo, _pos, dt)
		_ultimo = _pos


func _estampar_camino(a: Vector2, b: Vector2, dt: float) -> void:
	var esp := maxf(1.0, radio * 0.3)
	var d := a.distance_to(b)
	var n := maxi(int(d / esp), 1)
	var dt_i := dt / float(n) if _es_continua() else dt
	for i in n:
		_aplicar_en(a.lerp(b, float(i + 1) / float(n)), dt_i)


const VERTS_BANDA := 1800        ## vértices por banda de pincel (unos 4 ms): el pincel ancho se reparte en bandas entre fotogramas
const PRESUP_HERRAMIENTA_MS := 4.0
const PRESUP_RELIEVE_MS := 2.0
const PRESUP_FOTOGRAMA_MS := 12.0

func _aplicar_en(p: Vector2, dt: float) -> void:
	var sem := int(Time.get_ticks_msec() % 100000)
	var rb := modelo.rect_vertices(p, radio + 2.0, 1)
	var por_banda := maxi(4, int(float(VERTS_BANDA) / maxf(float(rb.size.x), 1.0)))
	if rb.size.y <= por_banda or herr in ["rocas", "hierba", "quitar_vida"] or _herr_envuelta():
		_ejecutar(p, dt, sem, -1, -1)
		return
	if _cola.size() > 120:
		return   # el pincel va por detrás del ratón: se descartan los sellos intermedios
	var z := rb.position.y
	while z < rb.end.y:
		_cola.append([p, dt, sem, z, mini(z + por_banda, rb.end.y)])
		z += por_banda


## Herramientas que trabajan sobre una copia entera del terreno (no se reparten en bandas).
func _herr_envuelta() -> bool:
	return false


func _ejecutar(p: Vector2, dt: float, sem: int, z0: int, z1: int) -> void:
	match herr:
		"tipo":
			modelo.pintar_tipo(tipo_sel, p, radio, dureza, z0, z1)
			var rb := modelo.rect_vertices(p, radio + 2.0, 1)
			if z0 >= 0:
				rb = Rect2i(rb.position.x, maxi(rb.position.y, z0), rb.size.x, maxi(mini(rb.end.y, z1) - maxi(rb.position.y, z0), 0))
			_masc_rect = rb if not _masc_hay else _masc_rect.merge(rb)
			_masc_hay = true
		"capa":
			var filtro := {}
			if f_pend:
				filtro["pend_min"] = tan(deg_to_rad(f_pend_min))
				filtro["pend_max"] = tan(deg_to_rad(f_pend_max))
			if f_alt:
				filtro["h_min"] = f_alt_min
				filtro["h_max"] = f_alt_max
			var capa := -1 if (borrar_pintura or _inv) else capa_sel
			modelo.pintar_capa(capa, p, radio, clampf(fuerza / 10.0, 0.05, 3.0), dureza, dt, filtro, z0, z1)
		"bosque", "quitar_arboles":
			var r := modelo.pintar_arboles(p, radio, dens_veg, dureza, herr == "quitar_arboles" or _inv, z0, z1)
			_masc_rect = r if not _masc_hay else _masc_rect.merge(r)
			_masc_hay = true
		"rocas":
			_extras_anadir(VIDA.esparcir(modelo, VIDA.modelos_disponibles(VIDA.MODELOS_ROCA), p, radio, dens_veg, 0.7, 1.6, sem))
		"hierba":
			_extras_anadir(VIDA.esparcir(modelo, VIDA.modelos_hierba(), p, radio, dens_veg, 0.8, 1.4, sem, 0.7))
		"quitar_vida":
			if VIDA.quitar_dispersion(modelo, p, radio) > 0:
				var ex = _extras_nodo()
				if ex != null:
					ex.borrar_en(p, radio)
				_fijo_sucio = true
		_:
			if modo == "esculpir":
				var op := {"altura": altura_sello, "semilla": sem, "paso": paso_terraza}
				if herr == "aplanar" and aplanar_fijo:
					op["altura"] = aplanar_alt
				elif herr == "aplanar":
					op["altura"] = NAN
				var f := fuerza
				if _inv and herr in ["subir", "bajar"]:
					f = -f
				ESC.banda = Vector2i(z0, z1)
				ESC.aplicar(modelo, herr, p, radio, f, dureza, dt, op)
				ESC.banda = Vector2i(-1, -1)


func _extras_nodo() -> Node:
	if _v3d == null or _v3d.mundo == null:
		return null
	var ex = _v3d.mundo.get("_extras")
	return ex if ex != null and is_instance_valid(ex) else null


## Pasa a Extras las instancias nuevas (modelo -> array) sin rehacer el resto: solo se reconstruyen los chunks que tocan.
func _extras_anadir(nuevos: Dictionary) -> void:
	var ex = _extras_nodo()
	if ex != null:
		for id: String in nuevos:
			ex.agregar(id, nuevos[id], false)
	_fijo_sucio = true


func _actualizar_previo() -> void:
	_v2d.trazo_color = Color("8fd0ff")
	match herr:
		"rio", "camino", "acantilado":
			_v2d.trazo = _trazo.duplicate()
		"lago":
			_v2d.circulo_previo = [_inicio, maxf(_inicio.distance_to(_pos), radio if _inicio.distance_to(_pos) < 3.0 else 0.0)]
		"aldea":
			_v2d.rect_previo = Rect2(Vector2(minf(_inicio.x, _pos.x), minf(_inicio.y, _pos.y)), (_pos - _inicio).abs())
	_v2d.queue_redraw()


func _actualizar_estado(pos: Vector2) -> void:
	if modelo == null:
		return
	var x := clampi(roundi(pos.x), 0, modelo.ancho)
	var z := clampi(roundi(pos.y), 0, modelo.alto)
	var k := z * modelo.w1 + x
	var t := modelo.tipos[k]
	var nombre := "sin tipo (relieve existente)" if t == T.LIBRE else str(T.DEFS[t]["nombre"])
	var h := modelo.alt[k]
	_estado.text = "x %d  z %d   |   altura %s m (%s casillas)   |   %s   |   paso: %s ms (máx. %s)   |   trazo: %s ms" % [x, z,
		_fmt_num(h * 1.5), _fmt_num(h), nombre, _fmt_num(ultimo_paso_ms), _fmt_num(max_paso_ms), _fmt_num(ultimo_trazo_ms)]


# ------------------------------------------------------------------ bucle
func _process(dt: float) -> void:
	if modelo == null or not _en_marcha:
		return
	var t_ini := Time.get_ticks_usec()
	var activo := _pulsado != 0 or not _cola.is_empty() or not _jobs.is_empty() or _cierre_ui
	if _pulsado != 0:
		_tick(dt)
	# 1. herramienta: las bandas que quepan en su presupuesto (siempre una)
	var t0 := Time.get_ticks_usec()
	while not _cola.is_empty():
		var j: Array = _cola.pop_front()
		_ejecutar(j[0], j[1], j[2], j[3], j[4])
		if float(Time.get_ticks_usec() - t0) / 1000.0 >= PRESUP_HERRAMIENTA_MS:
			break
	if not _jobs.is_empty():
		var job = _jobs[0]
		if job.paso(PRESUP_HERRAMIENTA_MS):
			_jobs.pop_front()
			_extras_sucio = true
	var t1 := Time.get_ticks_usec()
	# 2. relieve derivado de los tipos (por bandas, con presupuesto)
	modelo.procesar(PRESUP_RELIEVE_MS)
	var t2 := Time.get_ticks_usec()
	# 3. mapa 2D: solo subir los datos cambiados a la GPU
	var r := modelo.actualizar_mapa()
	if r.size.x > 0 and _v2d.is_visible_in_tree():
		_v2d.actualizar()
	var t3 := Time.get_ticks_usec()
	# 4. mallas 3D: chunks pendientes, con lo que quede del presupuesto del fotograma
	if modelo.hay_pendiente_3d() and vista != "mapa":
		ultimo_3d_ms = modelo.actualizar_3d(false, maxf(2.0, PRESUP_FOTOGRAMA_MS - float(Time.get_ticks_usec() - t_ini) / 1000.0))
	var t4 := Time.get_ticks_usec()
	if _masc_hay and vista != "mapa" and (_pulsado == 0 or _masc_cuenta <= 0):
		_masc_hay = false
		_masc_cuenta = 4
		_v3d.actualizar_vegetacion(_masc_rect)
	_masc_cuenta -= 1
	var t5 := Time.get_ticks_usec()
	if activo:
		for par: Array in [["herramienta", t1 - t0], ["relieve", t2 - t1], ["mapa2d", t3 - t2], ["mallas3d", t4 - t3], ["vegetacion", t5 - t4]]:
			prof_us[par[0]] = int(prof_us.get(par[0], 0)) + int(par[1])
		prof_us["pasos"] = int(prof_us.get("pasos", 0)) + 1
	_t_extras += dt
	if _extras_sucio and _pulsado == 0 and _t_extras > 0.35 and vista != "mapa":
		_extras_sucio = false
		_t_extras = 0.0
		_v3d.reconstruir_extras()
		_fijo_sucio = true
	if _fijo_sucio:
		_cuenta_fijo += 1
		if _pulsado == 0 or _cuenta_fijo >= 6:
			_fijo_sucio = false
			_cuenta_fijo = 0
			_v2d.refrescar_fijo()
	if activo:
		_t_trazo_us += Time.get_ticks_usec() - t_ini
		_cerrar_paso()
	if _cierre_ui and _pulsado == 0 and _cola.is_empty() and _jobs.is_empty():
		_cerrar_trazo_ui()
	_actualizar_botones()


## Apunta el coste de CPU del paso (fotograma) que acaba: lo que se gastó desde el anterior.
func _cerrar_paso() -> void:
	var d := float(_t_trazo_us - _us_paso) / 1000.0
	_us_paso = _t_trazo_us
	if d > 0.0:
		pasos_ms.append(d)


# ------------------------------------------------------------------ acciones
func deshacer() -> void:
	if modelo != null and modelo.deshacer():
		_tras_deshacer()


func rehacer() -> void:
	if modelo != null and modelo.rehacer():
		_tras_deshacer()


func _tras_deshacer() -> void:
	modelo.procesar()
	_v2d.actualizar()
	_masc_hay = true
	_masc_rect = modelo.rect_restaurado if modelo.rect_restaurado.size.x > 0 else Rect2i(0, 0, modelo.w1, modelo.alto + 1)
	_extras_sucio = true
	_actualizar_botones()
	_info_agua()
	_v2d.queue_redraw()
	_v2d.refrescar_fijo()


func rellenar_todo() -> void:
	if modelo == null:
		return
	modelo.iniciar_trazo("rellenar")
	var paso := maxi(int(radio), 16)
	var z := 0
	while z <= modelo.alto:
		var x := 0
		while x <= modelo.ancho:
			modelo.pintar_tipo(tipo_sel, Vector2(x, z), float(paso) * 1.0, 1.0)
			x += paso
		z += paso
	modelo.procesar()
	modelo.fin_trazo()
	_masc_rect = Rect2i(0, 0, modelo.w1, modelo.alto + 1)
	_masc_hay = true
	_v2d.actualizar()


func aplicar(salir: bool) -> void:
	if modelo == null:
		return
	_mostrar_progreso(true, 0.1, "Guardando el mundo")
	await get_tree().process_frame
	modelo.volcar_en(datos_mundo)
	_prog(0.9, "Guardando el mundo")
	await get_tree().process_frame
	_mostrar_progreso(false)
	if _al_aplicar.is_valid():
		_al_aplicar.call(datos_mundo)
	aplicado.emit(datos_mundo)
	if salir:
		cerrar()


func cerrar() -> void:
	cerrado.emit()
	queue_free()


func _unhandled_key_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or not (ev as InputEventKey).pressed or (ev as InputEventKey).echo:
		return
	var k := ev as InputEventKey
	if _asistente != null and is_instance_valid(_asistente):
		return
	if k.ctrl_pressed and k.keycode == KEY_Z:
		if k.shift_pressed:
			rehacer()
		else:
			deshacer()
	elif k.ctrl_pressed and k.keycode == KEY_Y:
		rehacer()
	elif k.keycode == KEY_TAB:
		ciclar_vista()
	elif k.keycode == KEY_F and not k.ctrl_pressed:
		_v2d.encajar(true)
		_v3d.encuadrar_todo(true)
	elif k.keycode == KEY_ESCAPE:
		if _pulsado != 0:
			_pulsado = 0
			modelo.fin_trazo()
			_trazo = []
		else:
			cerrar()
	elif k.keycode == KEY_BRACKETLEFT:
		radio = maxf(1.0, radio * 0.85)
		_sincronizar_pinceles()
		_reconstruir_panel()
	elif k.keycode == KEY_BRACKETRIGHT:
		radio = minf(80.0, radio * 1.18)
		_sincronizar_pinceles()
		_reconstruir_panel()
	elif k.keycode >= KEY_1 and k.keycode <= KEY_5 and not k.ctrl_pressed:
		poner_modo(MODOS[k.keycode - KEY_1][0])
	else:
		return
	get_viewport().set_input_as_handled()
