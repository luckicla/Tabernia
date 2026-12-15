class_name Ventana
extends PanelContainer
## Ventana flotante al estilo de World of Warcraft: barra de título de madera con icono, candado,
## minimizar y cerrar; se arrastra por la barra (con imán a los bordes y a otras ventanas), se
## redimensiona por la esquina, sube al frente al pulsarla, se abre y se cierra con una animación
## suave y recuerda su sitio y su tamaño por id en user://ventanas.json.
##
## Uso:
##   Ventana.poner_raiz(raiz_de_la_interfaz)      # una vez; las ventanas se añaden solas ahí
##   var v := Ventana.crear("cronica", "Crónica", contenido, "chat")
##   v.abrir(); v.cerrar(); v.alternar()
## Escape cierra la ventana de más arriba.

signal cerrada
signal abierta

const ARCHIVO := "user://ventanas.json"
const IMAN := 14.0
const GROSOR_BORDE := 6.0         ## franja de cada lado desde la que se cambia el tamaño (en las esquinas, más)
const DURACION := 0.16

static var _todas: Array = []
## Quien quiera enterarse de que se cerró cualquier ventana (Callable(ventana)): main y el creador vuelven a la herramienta Seleccionar.
static var al_cerrar_alguna: Array = []
static var _raiz: Control = null
static var _guardado: Dictionary = {}
static var _cargado := false
static var _cascada := 0

var id := ""
var titulo := ""
var contenido: Control = null
var tam_min := Vector2(220, 110)
var tam_defecto := Vector2(380, 420)
var pos_defecto := Vector2(-1, -1)  ## (-1, -1) = en cascada
var fijada := false
var minimizada := false
var cerrable := true
var liberar_al_cerrar := false      ## true para las ventanas de criatura: se destruyen al cerrar
var redimensionable := true
var en_barra := false                ## ventana compacta que también sale en la barra de ventanas (se cierra y se reabre desde ahí)
var compacta := false                ## sin título ni pergamino: solo un asa para arrastrar (barras de herramientas)
var acoplable := false               ## se puede pegar arriba, a lo ancho (la ventana de herramientas)
var acoplada := false
var con_escape := true               ## false: Escape no la cierra (la ventana de herramientas)
var recordar := true                ## false: no guarda posición ni tamaño (ventanas de criatura)

var _barra: PanelContainer
var _etq_titulo: Label
var _icono: TextureRect
var _b_fijar: TextureButton
var _b_min: TextureButton
var _b_max: TextureButton
var maximizada := false
var _rect_previo := Rect2()
var _b_cerrar: TextureButton
var _cuerpo: PanelContainer
var _bordes: Control
var _desplazamiento: ScrollContainer
var _arrastrando := false
var _desfase := Vector2.ZERO
var _alto_previo := 0.0
var _tween: Tween
var _cerrando := false
var _ajustando_contenido := false
var _inicializada := false
var _vis_contenido := true


# ------------------------------------------------------------------ API estática
static func poner_raiz(raiz: Control) -> void:
	_raiz = raiz


## Alto que ocupa el menú de abajo de esa raíz: ninguna ventana se mete debajo. Recoloca las que ya están abiertas.
static func reservar_abajo(raiz: Control, alto: float) -> void:
	if raiz == null or not is_instance_valid(raiz) or is_equal_approx(float(raiz.get_meta("reserva_abajo", 0.0)), alto):
		return
	raiz.set_meta("reserva_abajo", alto)
	for v in _todas:
		if is_instance_valid(v) and (v as Ventana).get_parent() == raiz:
			(v as Ventana)._reencajar()


## Igual, arriba: lo que ocupa la ventana de herramientas cuando está pegada.
static func _reservar_arriba(raiz: Control, alto: float) -> void:
	if raiz == null or not is_instance_valid(raiz) or is_equal_approx(float(raiz.get_meta("reserva_arriba", 0.0)), alto):
		return
	raiz.set_meta("reserva_arriba", alto)
	for v in _todas:
		if is_instance_valid(v) and (v as Ventana).get_parent() == raiz and not (v as Ventana).acoplada:
			(v as Ventana)._reencajar()


## true si la ventana pertenece a la interfaz que está delante (con el creador abierto, las de la partida no cuentan).
static func _de_la_raiz(w: Ventana) -> bool:
	return _raiz == null or not is_instance_valid(_raiz) or w.get_parent() == _raiz


## Todas las ventanas normales (sin las barras compactas), abiertas o cerradas.
static func todas() -> Array:
	var r: Array = []
	for v in _todas:
		if is_instance_valid(v) and (not (v as Ventana).compacta or (v as Ventana).en_barra):
			r.append(v)
	return r


static func buscar(id_: String) -> Ventana:
	for v in _todas:
		if is_instance_valid(v) and (v as Ventana).id == id_:
			return v
	return null


static func crear(id_: String, titulo_: String, contenido_: Control, icono_clave: String = "") -> Ventana:
	var v := Ventana.new()
	v.id = id_
	v.titulo = titulo_
	v.contenido = contenido_
	v._construir(icono_clave)
	v.visible = false
	_todas.append(v)
	if _raiz != null:
		_raiz.add_child(v)
	return v


## Confirmación con el estilo de las demás ventanas (nunca ConfirmationDialog de Godot). `al_aceptar` se llama sin argumentos.
## Devuelve la ventana; sus botones se llaman "ok" y "cancelar" (lo usan las pruebas).
static func confirmar(titulo_: String, texto: String, al_aceptar: Callable, etiqueta_ok: String = "Aceptar", icono_clave: String = "mapa") -> Ventana:
	var previa := buscar("confirmar")
	if previa != null:
		_todas.erase(previa)
		previa.queue_free()
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 12)
	caja.custom_minimum_size = Vector2(380, 0)
	var l := Label.new()
	l.text = texto
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", Estilo.TINTA)
	l.add_theme_font_size_override("font_size", 17)
	l.custom_minimum_size = Vector2(380, 0)
	caja.add_child(l)
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 10)
	fila.alignment = BoxContainer.ALIGNMENT_END
	caja.add_child(fila)
	var cancelar := Button.new()
	cancelar.name = "cancelar"
	cancelar.text = "Cancelar"
	cancelar.focus_mode = Control.FOCUS_NONE
	fila.add_child(cancelar)
	var ok := Button.new()
	ok.name = "ok"
	ok.text = etiqueta_ok
	ok.focus_mode = Control.FOCUS_NONE
	fila.add_child(ok)
	var m := MarginContainer.new()
	for k in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + k, 10)
	m.add_child(caja)
	var v := crear("confirmar", titulo_, m, icono_clave)
	v.liberar_al_cerrar = true
	v.redimensionable = false
	v.recordar = false
	v.tam_min = Vector2(300, 100)
	ok.pressed.connect(func() -> void:
		v.cerrar()
		al_aceptar.call())
	cancelar.pressed.connect(func() -> void: v.cerrar())
	if v.get_parent() == null:       # sin raíz de ventanas (pruebas sueltas): cuelga de la raíz del árbol
		var arbol := Engine.get_main_loop() as SceneTree
		if arbol != null:
			arbol.root.add_child(v)
	v.abrir()
	v.centrar()
	return v


## desde_x / libre_derecha: lo que ocupan las ventanas de los lados, para no taparlas.
## La ventana "Herramientas" de cada pantalla: título y botones como todas, cuerpo de madera, arriba en el centro; Escape no la cierra.
static func crear_herramientas(id_: String, contenido_: Control, ancho: float, desde_x: float = 0.0, libre_derecha: float = 0.0) -> Ventana:
	var v := crear(id_, "Herramientas", contenido_, "seleccionar")
	v.con_escape = false
	v.acoplable = true
	v._b_max.tooltip_text = "Pegar arriba (o arrástrala hasta el borde de arriba)"
	contenido_.mouse_filter = Control.MOUSE_FILTER_PASS
	for h in contenido_.find_children("*", "Container", true, false):
		(h as Control).mouse_filter = Control.MOUSE_FILTER_PASS
	v.poner_cuerpo_madera()
	v.tam_min = Vector2(250, 0)
	v.custom_minimum_size = v.tam_min
	v.tam_defecto = Vector2(ancho, 126.0)
	var pant := v._pantalla().x if v.get_parent() != null else 1280.0
	v.pos_defecto = Vector2(clampf((pant - ancho) * 0.5, desde_x, maxf(desde_x, pant - ancho - libre_derecha)), 8.0)
	# el alto va siempre pegado a los iconos: una fila si es ancha, varias si se estrecha
	var pegar := func() -> void:
		if is_instance_valid(v) and not v.maximizada and not v.minimizada:
			v.size.y = v.get_combined_minimum_size().y
			if v.acoplada and v.visible:
				Ventana._reservar_arriba(v.get_parent() as Control, v.size.y + 4.0)
	contenido_.resized.connect(func() -> void: pegar.call_deferred())
	contenido_.minimum_size_changed.connect(func() -> void: pegar.call_deferred())
	v.resized.connect(func() -> void: pegar.call_deferred())
	return v


## Ventana compacta sin título para una barra de herramientas: asa fina para arrastrar y nada más.
## pos: posición inicial; x = -2 centra horizontalmente; x = -3 pega a la derecha.
static func crear_barra(id_: String, contenido_: Control, pos: Vector2 = Vector2(-1, -1)) -> Ventana:
	var v := Ventana.new()
	v.id = id_
	v.contenido = contenido_
	v.compacta = true
	v.cerrable = false
	v.redimensionable = false
	v.tam_min = Vector2.ZERO
	v.pos_defecto = pos
	v._construir("")
	v.visible = false
	_todas.append(v)
	if _raiz != null:
		_raiz.add_child(v)
	return v


## Vuelve a ajustar la ventana compacta a su contenido (tras cambiar la orientación de la barra).
func reajustar() -> void:
	if compacta:
		size = Vector2.ZERO
		size = get_combined_minimum_size()


static func cerrar_todas() -> void:
	for v in _todas.duplicate():
		if is_instance_valid(v) and (v as Ventana).visible and _de_la_raiz(v as Ventana):
			(v as Ventana).cerrar()


## La ventana visible que está más arriba (la que cierra Escape).
static func cima() -> Ventana:
	var mejor: Ventana = null
	for v in _todas:
		var w := v as Ventana
		if not is_instance_valid(w) or not w.visible or w._cerrando or not w.cerrable or not w.con_escape or not _de_la_raiz(w):
			continue
		if mejor == null or w.get_index() > mejor.get_index():
			mejor = w
	return mejor


static func _cima_en(p: Vector2) -> Ventana:
	var mejor: Ventana = null
	for v in _todas:
		var w := v as Ventana
		if not is_instance_valid(w) or not w.visible or w._cerrando or not _de_la_raiz(w):
			continue
		if not w.get_global_rect().has_point(p):
			continue
		if mejor == null or w.get_index() > mejor.get_index():
			mejor = w
	return mejor


## Ayuda para main.gd: mete iniciativa, crónica y panel de ficha en ventanas ya colocadas y
## devuelve {"iniciativa": Ventana, "cronica": Ventana, "ficha": Ventana}.
## Los tres nodos NO deben añadirse antes a ningún padre: esta función los añade dentro de las ventanas.
## Las ventanas de iniciativa y crónica se abren solas (la ficha se abre al llamar a panel.mostrar()).
static func montar_paneles(raiz: Control, iniciativa: Control, cronica: Control, panel_ficha: Control,
		abrir_iniciativa: bool = true, barra_master: Control = null, barra_camara: Control = null) -> Dictionary:
	poner_raiz(raiz)
	var r := {}
	var pantalla := raiz.get_viewport_rect().size
	var vi := crear("iniciativa", "Iniciativa", iniciativa, "encuentro")
	vi.tam_defecto = Vector2(300, 380)
	vi.pos_defecto = Vector2(12, 246 if abrir_iniciativa else 12)
	vi.tam_min = Vector2(250, 150)
	vi.hacer_desplazable()
	r["iniciativa"] = vi
	var vc := crear("cronica", "Crónica de la mesa", cronica, "chat")
	vc.tam_defecto = Vector2(360, 300)
	vc.pos_defecto = Vector2(pantalla.x - 372, pantalla.y)
	vc.tam_min = Vector2(260, 190)
	r["cronica"] = vc
	var vf := crear("ficha", "Ficha", panel_ficha, "grupo")
	vf.tam_defecto = Vector2(360, 380)
	vf.pos_defecto = Vector2(pantalla.x - 372, 8)
	vf.tam_min = Vector2(300, 200)
	vf.hacer_desplazable()
	r["ficha"] = vf
	vc.abrir()
	if abrir_iniciativa:
		vi.abrir()
	return r


# ------------------------------------------------------------------ construcción
func _construir(icono_clave: String) -> void:
	name = "Ventana_" + id.validate_node_name()
	theme = Estilo.tema       # todo lo de dentro, con el estilo del juego (nunca los botones grises de Godot)
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = tam_min
	var marco := Estilo.caja(Estilo.MADERA, Estilo.LATON_OSCURO, 2, 6)
	marco.set_content_margin_all(2)
	marco.shadow_color = Color(0, 0, 0, 0.55)
	marco.shadow_size = 10
	marco.shadow_offset = Vector2(0, 4)
	add_theme_stylebox_override("panel", marco)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	add_child(col)
	if compacta:
		_construir_compacta(col)
		return

	# Barra de título
	_barra = PanelContainer.new()
	var sb := Estilo.caja_madera()
	sb.content_margin_left = 10
	sb.content_margin_right = 6
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	_barra.add_theme_stylebox_override("panel", sb)
	_barra.mouse_filter = Control.MOUSE_FILTER_STOP
	_barra.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_barra.gui_input.connect(_al_barra)
	col.add_child(_barra)
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 6)
	fila.mouse_filter = Control.MOUSE_FILTER_PASS
	_barra.add_child(fila)
	if icono_clave != "" and Catalogo.existe(icono_clave):
		_icono = TextureRect.new()
		_icono.texture = Catalogo.icono(icono_clave)
		_icono.custom_minimum_size = Vector2(28, 28)
		_icono.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icono.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_icono.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fila.add_child(_icono)
	_etq_titulo = Label.new()
	_etq_titulo.text = titulo
	_etq_titulo.clip_text = true
	_etq_titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_etq_titulo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_etq_titulo.add_theme_font_override("font", Estilo.fuente_titulo)
	_etq_titulo.add_theme_font_size_override("font_size", 23)
	_etq_titulo.add_theme_color_override("font_color", Estilo.LATON_CLARO)
	_etq_titulo.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_etq_titulo.add_theme_constant_override("shadow_offset_x", 1)
	_etq_titulo.add_theme_constant_override("shadow_offset_y", 2)
	_etq_titulo.add_theme_color_override("font_outline_color", Estilo.MADERA)
	_etq_titulo.add_theme_constant_override("outline_size", 3)
	fila.add_child(_etq_titulo)

	_b_fijar = _boton_barra("candado_abierto", "candado_abierto_hl")
	_b_fijar.texture_pressed = _pieza("candado")
	_b_fijar.toggle_mode = true
	_b_fijar.tooltip_text = "Fijar la ventana (candado): no se puede mover"
	_b_fijar.toggled.connect(_al_fijar)
	fila.add_child(_b_fijar)
	_b_min = _boton_barra("minimizar", "minimizar_hl")
	_b_min.tooltip_text = "Minimizar"
	_b_min.pressed.connect(alternar_minimizada)
	fila.add_child(_b_min)
	_b_max = _boton_barra("maximizar", "maximizar_hl")
	_b_max.tooltip_text = "Maximizar"
	_b_max.pressed.connect(alternar_maximizada)
	fila.add_child(_b_max)
	_b_cerrar = _boton_barra("cerrar", "cerrar_hl")
	_b_cerrar.tooltip_text = "Cerrar (Esc)"
	_b_cerrar.pressed.connect(cerrar)
	fila.add_child(_b_cerrar)

	# Cuerpo de pergamino
	_cuerpo = PanelContainer.new()
	var pg := Estilo.caja_pergamino()
	pg.set_content_margin_all(12)
	_cuerpo.add_theme_stylebox_override("panel", pg)
	_cuerpo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_cuerpo)
	if contenido != null:
		_poner_contenido(contenido)

	# cambiar de tamaño desde los cuatro lados y las cuatro esquinas
	_bordes = Control.new()
	_bordes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bordes)
	for l: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
		_bordes.add_child(Borde.new(self, l))

	if contenido != null and compacta:
		contenido.minimum_size_changed.connect(reajustar)
	if contenido != null:
		_vis_contenido = contenido.visible
		contenido.visibility_changed.connect(_al_visibilidad_contenido)
		if contenido.has_signal("pedir_abrir"):
			contenido.connect("pedir_abrir", abrir)
	_inicializada = true


func _construir_compacta(col: VBoxContainer) -> void:
	custom_minimum_size = Vector2.ZERO
	var marco := StyleBoxEmpty.new()
	add_theme_stylebox_override("panel", marco)
	_barra = PanelContainer.new()
	var sb := Estilo.caja_madera()
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	_barra.add_theme_stylebox_override("panel", sb)
	_barra.mouse_filter = Control.MOUSE_FILTER_STOP
	_barra.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_barra.tooltip_text = "Arrastra para mover la barra"
	_barra.gui_input.connect(_al_barra)
	col.add_child(_barra)
	var asa := Asa.new()
	_barra.add_child(asa)
	_cuerpo = PanelContainer.new()
	_cuerpo.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	col.add_child(_cuerpo)
	if contenido != null:
		_poner_contenido(contenido)
		contenido.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		contenido.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_inicializada = true


func _poner_contenido(c: Control) -> void:
	if c.has_method("para_ventana"):
		c.call("para_ventana")
	elif c is PanelContainer and not compacta:
		c.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	if c.get_parent() != null:
		c.get_parent().remove_child(c)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var destino: Control = _desplazamiento if _desplazamiento != null else _cuerpo
	destino.add_child(c)


## Cuerpo de madera con poco margen (para la ventana de herramientas: solo iconos, sin pergamino).
func poner_cuerpo_madera() -> void:
	var sb := Estilo.caja_madera()
	sb.set_content_margin_all(7)
	_cuerpo.add_theme_stylebox_override("panel", sb)


## La pone en el centro de la zona útil.
func centrar() -> void:
	var a := _pantalla()
	_inicializada_posicion = true
	position = ((a - size) * 0.5).max(Vector2.ZERO) + Vector2(0.0, _arriba())


## Envuelve el contenido en un ScrollContainer (para fichas largas).
func hacer_desplazable() -> void:
	if _desplazamiento != null or contenido == null:
		return
	_desplazamiento = ScrollContainer.new()
	_desplazamiento.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_desplazamiento.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_desplazamiento.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cuerpo.add_child(_desplazamiento)
	contenido.get_parent().remove_child(contenido)
	_desplazamiento.add_child(contenido)
	contenido.size_flags_vertical = Control.SIZE_EXPAND_FILL


const LADO_BOTON := 20  ## botones redondos de la barra de título (hoja botones_ventana.png)

static var _piezas: Dictionary = {}


## Suelta las texturas guardadas en estáticos antes de cerrar (si no, el motor avisa de recursos en uso al salir).
static func liberar_piezas() -> void:
	_piezas.clear()
	_todas.clear()


static func _pieza(nombre: String) -> Texture2D:
	if not _piezas.has(nombre):
		_piezas[nombre] = load("res://arte/ui/botones/%s.png" % nombre)
	return _piezas[nombre]


## Botón pequeño y redondo hecho con una pieza de la hoja (normal e iluminada).
func _boton_barra(normal: String, iluminada: String) -> TextureButton:
	var b := TextureButton.new()
	b.focus_mode = Control.FOCUS_NONE
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.custom_minimum_size = Vector2(LADO_BOTON, LADO_BOTON)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_poner_piezas(b, normal, iluminada)
	return b


func _poner_piezas(b: TextureButton, normal: String, iluminada: String) -> void:
	b.texture_normal = _pieza(normal)
	b.texture_hover = _pieza(iluminada)
	b.texture_pressed = _pieza(iluminada)
	b.texture_disabled = _pieza(normal)


# ------------------------------------------------------------------ abrir y cerrar
func esta_abierta() -> bool:
	return visible and not _cerrando


func poner_titulo(t: String) -> void:
	titulo = t
	if _etq_titulo != null:
		_etq_titulo.text = t


func abrir() -> void:
	if _raiz == null and get_parent() == null:
		push_warning("Ventana: llama antes a Ventana.poner_raiz()")
		return
	if get_parent() == null:
		_raiz.add_child(self)
	if esta_abierta():
		traer_al_frente()
		return
	if _tween != null:
		_tween.kill()
	_cerrando = false
	if contenido != null and not contenido.visible:
		_ajustando_contenido = true
		contenido.visible = true
		_vis_contenido = true
		_ajustando_contenido = false
	_aplicar_posicion_inicial()
	visible = true
	traer_al_frente()
	pivot_offset = size * 0.5
	modulate.a = 0.0
	scale = Vector2(0.92, 0.92)
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, DURACION)
	_tween.tween_property(self, "scale", Vector2.ONE, DURACION).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_sonar("pergamino")
	abierta.emit()


func cerrar() -> void:
	if not visible or _cerrando:
		return
	_guardar()
	_cerrando = true
	if _tween != null:
		_tween.kill()
	pivot_offset = size * 0.5
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 0.0, DURACION)
	_tween.tween_property(self, "scale", Vector2(0.92, 0.92), DURACION).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(_terminar_cierre)


func _terminar_cierre() -> void:
	if acoplada:
		Ventana._reservar_arriba(get_parent() as Control, 0.0)
	visible = false
	_cerrando = false
	modulate.a = 1.0
	scale = Vector2.ONE
	cerrada.emit()
	for cb: Variant in al_cerrar_alguna.duplicate():
		if (cb as Callable).is_valid():
			(cb as Callable).call(self)
		else:
			al_cerrar_alguna.erase(cb)
	if liberar_al_cerrar:
		_todas.erase(self)
		queue_free()


func alternar() -> void:
	if esta_abierta():
		cerrar()
	else:
		abrir()


func _sonar(grupo: String) -> void:
	var s := get_node_or_null("/root/Sonido")
	if s != null and s.has_method("tocar"):
		s.call("tocar", grupo)


func traer_al_frente() -> void:
	var p := get_parent()
	if p != null and p.get_child(p.get_child_count() - 1) != self:
		p.move_child(self, -1)


func alternar_minimizada() -> void:
	if maximizada:
		alternar_maximizada()
	minimizada = not minimizada
	_aplicar_minimizada()
	_guardar()


## Maximiza (o restaura) la ventana: ocupa toda la pantalla.
func alternar_maximizada() -> void:
	if compacta or not redimensionable:
		return
	if acoplable:
		if acoplada:
			desacoplar()
		else:
			acoplar()
		return
	if minimizada:
		alternar_minimizada()
	var pantalla := _pantalla()
	if not maximizada:
		_rect_previo = Rect2(position, size)
		maximizada = true
		position = Vector2(0.0, _arriba())
		if get_combined_minimum_size().y > pantalla.y:
			hacer_desplazable()
		size = pantalla
		_poner_piezas(_b_max, "restaurar", "restaurar_hl")
		_b_max.tooltip_text = "Restaurar tamaño"
		traer_al_frente()
	else:
		maximizada = false
		position = _rect_previo.position
		size = _rect_previo.size
		_poner_piezas(_b_max, "maximizar", "maximizar_hl")
		_b_max.tooltip_text = "Maximizar"
		_encajar_en_pantalla(pantalla)
	_b_min.disabled = maximizada


func _aplicar_minimizada() -> void:
	_cuerpo.visible = not minimizada
	if minimizada:
		_alto_previo = size.y
		custom_minimum_size.y = 0
		size.y = 0
	else:
		custom_minimum_size = tam_min
		size.y = maxf(_alto_previo, tam_min.y)
		_encajar_en_pantalla(_pantalla())
	_b_min.modulate = Color(1, 1, 1, 0.75) if minimizada else Color.WHITE
	_b_min.tooltip_text = "Restaurar" if minimizada else "Minimizar"


func _al_fijar(f: bool) -> void:
	fijada = f
	_guardar()


func _al_visibilidad_contenido() -> void:
	# visibility_changed también salta cuando se oculta la propia ventana: solo cuenta si cambió
	# la marca "visible" del contenido (p. ej. panel.ocultar() o panel.visible = true desde main.gd).
	if contenido == null or not _inicializada:
		return
	var v := contenido.visible
	if v == _vis_contenido:
		return
	_vis_contenido = v
	if _ajustando_contenido:
		return
	if v and not visible:
		abrir()
	elif not v and visible and not _cerrando:
		cerrar()


# ------------------------------------------------------------------ posición, tamaño y memoria
static func _cargar_archivo() -> void:
	if _cargado:
		return
	_cargado = true
	if not FileAccess.file_exists(ARCHIVO):
		return
	var f := FileAccess.open(ARCHIVO, FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	# Las posiciones de antes del menú de abajo (formato 1) se olvidan una vez: así todo sale ordenado por zonas.
	if typeof(d) == TYPE_DICTIONARY and int((d as Dictionary).get("_formato", 1)) >= 2:
		_guardado = d


func _aplicar_posicion_inicial() -> void:
	if _arrastrando:
		return
	_cargar_archivo()
	var pantalla := _pantalla()
	var g: Dictionary = _guardado.get(id, {}) if recordar else {}
	if not g.is_empty() and not _inicializada_posicion and compacta:
		position = Vector2(float(g.get("x", 40)), float(g.get("y", 8)))
		size = get_combined_minimum_size()
		_inicializada_posicion = true
	if not g.is_empty() and not _inicializada_posicion:
		size = Vector2(float(g.get("w", tam_defecto.x)), float(g.get("h", tam_defecto.y)))
		position = Vector2(float(g.get("x", 40)), float(g.get("y", 60)))
		fijada = bool(g.get("fijada", false))
		_b_fijar.set_pressed_no_signal(fijada)
		minimizada = bool(g.get("min", false))
		if minimizada:
			_alto_previo = size.y
	elif not _inicializada_posicion and compacta:
		size = Vector2.ZERO
		size = get_combined_minimum_size()
		position = pos_defecto
		if pos_defecto.x == -2.0:
			position.x = (pantalla.x - size.x) * 0.5
		elif pos_defecto.x == -3.0:
			position.x = pantalla.x - size.x - 12.0
		if position.y < 0.0:
			position.y = 8.0
	elif not _inicializada_posicion:
		size = tam_defecto
		if pos_defecto.x >= 0:
			position = pos_defecto
		else:
			position = _hueco_libre(pantalla)
	_inicializada_posicion = true
	if compacta:
		size = get_combined_minimum_size()
	size = size.max(tam_min)
	_encajar_en_pantalla(pantalla)
	if minimizada:
		_aplicar_minimizada_inicial()
	if acoplable and not acoplada and bool(g.get("arriba", false)) and not _restaurada:
		acoplar.call_deferred()
	elif acoplada:
		_reencajar.call_deferred()
	_restaurada = true


var _inicializada_posicion := false
var _restaurada := false


func _aplicar_minimizada_inicial() -> void:
	_cuerpo.visible = false
	custom_minimum_size.y = 0
	size.y = 0
	_b_min.modulate = Color(1, 1, 1, 0.75)
	_b_min.tooltip_text = "Restaurar"


## Zona útil: la pantalla menos el menú de abajo.
func _pantalla() -> Vector2:
	if get_parent() is Control:
		var p := get_parent() as Control
		return Vector2(p.size.x, maxf(p.size.y - float(p.get_meta("reserva_abajo", 0.0)) - _arriba(), 120.0))
	return get_viewport_rect().size


## Dónde empieza la zona útil (debajo de las herramientas pegadas arriba).
func _arriba() -> float:
	if acoplada or not (get_parent() is Control):
		return 0.0
	return float(get_parent().get_meta("reserva_arriba", 0.0))


## Sitio para una ventana nueva: en cascada y donde menos tape a las que ya están abiertas.
func _hueco_libre(pantalla: Vector2) -> Vector2:
	var mejor := Vector2(60, 40)
	var menos := INF
	for k in 8:
		var arr := fposmod(40.0 + 30.0 * ((_cascada + k) % 8), maxf(pantalla.y - size.y, 1.0))
		for fx: float in [0.05, 0.3, 0.55, 0.8, 1.0]:
			var p := Vector2(maxf(pantalla.x - size.x, 0.0) * fx, arr + _arriba())
			var tapa := float(k) * 400.0
			for v in _todas:
				var o := v as Ventana
				if is_instance_valid(o) and o != self and o.visible and not o._cerrando and o.get_parent() == get_parent():
					tapa += Rect2(p, size).intersection(Rect2(o.position, o.size)).get_area()
					if o.position.distance_to(p) < 24.0:
						tapa += 1e5
			if tapa < menos:
				menos = tapa
				mejor = p
	_cascada += 1
	return mejor


## Mete la ventana entera en la zona útil: si no cabe, encoge; si el contenido no deja encoger, pasa a tener scroll dentro.
func _encajar_en_pantalla(pantalla: Vector2) -> void:
	if not compacta and not minimizada:
		if _desplazamiento == null and contenido != null and get_combined_minimum_size().y > pantalla.y:
			hacer_desplazable()
		if custom_minimum_size.y > pantalla.y or custom_minimum_size.x > pantalla.x:
			custom_minimum_size = custom_minimum_size.min(pantalla)
	var s := size.min(pantalla)
	if s != size:
		size = s
	var sup := Vector2(0.0, _arriba())
	position = position.clamp(sup, (pantalla - size).max(Vector2.ZERO) + sup)


## Al cambiar la resolución, el menú de abajo o el contenido.
func _reencajar() -> void:
	if not is_inside_tree() or not visible or _arrastrando or not _inicializada_posicion:
		return
	if acoplada:
		position = Vector2.ZERO
		size = Vector2(_pantalla().x, get_combined_minimum_size().y)
		Ventana._reservar_arriba(get_parent() as Control, size.y + 4.0)
	elif maximizada:
		position = Vector2(0.0, _arriba())
		size = _pantalla()
	else:
		_encajar_en_pantalla(_pantalla())


func _enter_tree() -> void:
	if get_parent() is Control and not (get_parent() as Control).resized.is_connected(_reencajar):
		(get_parent() as Control).resized.connect(_reencajar)
	if not resized.is_connected(_pedir_reencajar):
		resized.connect(_pedir_reencajar)


func _pedir_reencajar() -> void:
	_reencajar.call_deferred()


func _guardar() -> void:
	if id == "" or not _inicializada_posicion or not recordar:
		return
	_cargar_archivo()
	var r := _rect_previo if maximizada or acoplada else Rect2(position, size)
	_guardado[id] = {
		"x": int(r.position.x), "y": int(r.position.y),
		"w": int(r.size.x), "h": int(_alto_previo if minimizada else r.size.y),
		"fijada": fijada, "min": minimizada, "arriba": acoplada,
	}
	_guardado["_formato"] = 2
	var f := FileAccess.open(ARCHIVO, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_guardado))


func _mover_a(destino: Vector2) -> void:
	var pantalla := _pantalla()
	var x := destino.x
	var y := destino.y
	var sup := _arriba()
	var xs: Array = [0.0, pantalla.x - size.x]
	var ys: Array = [sup, sup + pantalla.y - size.y]
	for v in _todas:
		var o := v as Ventana
		if o == self or not is_instance_valid(o) or not o.visible or o._cerrando:
			continue
		xs.append_array([o.position.x + o.size.x, o.position.x - size.x, o.position.x, o.position.x + o.size.x - size.x])
		ys.append_array([o.position.y + o.size.y, o.position.y - size.y, o.position.y, o.position.y + o.size.y - size.y])
	for t in xs:
		if absf(x - float(t)) < IMAN:
			x = float(t)
			break
	for t in ys:
		if absf(y - float(t)) < IMAN:
			y = float(t)
			break
	# Siempre entera dentro de la zona útil.
	x = clampf(x, 0.0, maxf(0.0, pantalla.x - size.x))
	y = clampf(y, sup, maxf(sup, sup + pantalla.y - size.y))
	position = Vector2(x, y)


func _al_barra(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				traer_al_frente()
				if mb.double_click and not compacta:
					alternar_minimizada()
					return
				if not fijada:
					_arrastrando = true
					_desfase = mb.global_position - global_position
			else:
				if _arrastrando:
					_arrastrando = false
					if acoplable and _aviso_acople != null and _aviso_acople.visible:
						acoplar()
					_guardar()
				_ver_aviso_acople(false)
	elif ev is InputEventMouseMotion and _arrastrando:
		var mm := ev as InputEventMouseMotion
		var origen := Vector2.ZERO
		if get_parent() is Control:
			origen = (get_parent() as Control).global_position
		_mover_a(mm.global_position - _desfase - origen)
		if acoplable:
			_ver_aviso_acople(mm.global_position.y - origen.y < 14.0)


# ------------------------------------------------------------------ pegar arriba (herramientas)
var _aviso_acople: Panel = null
var _b_despegar: TextureButton = null
var _ini_despegar := Vector2.INF


## Franja que enseña dónde va a quedar al soltar, como en Windows.
func _ver_aviso_acople(v: bool) -> void:
	if _aviso_acople == null:
		if not v:
			return
		_aviso_acople = Panel.new()
		_aviso_acople.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_aviso_acople.add_theme_stylebox_override("panel", Estilo.caja(Color(Estilo.LATON_CLARO, 0.25), Estilo.LATON_CLARO, 2, 4))
		get_parent().add_child(_aviso_acople)
	if v:
		_aviso_acople.position = Vector2.ZERO
		_aviso_acople.size = Vector2((get_parent() as Control).size.x, 58.0)
	_aviso_acople.visible = v


## Pega la ventana al borde de arriba, a lo ancho y sin barra de título. Se despega arrastrándola o con el botón de la derecha.
func acoplar() -> void:
	if acoplada or not acoplable or not (get_parent() is Control):
		return
	if minimizada:
		alternar_minimizada()
	_rect_previo = Rect2(Vector2(position.x, maxf(position.y, 8.0)), size)
	acoplada = true
	_vestir_acoplada()
	_guardar()


func desacoplar() -> void:
	if not acoplada:
		return
	acoplada = false
	_vestir_acoplada()
	Ventana._reservar_arriba(get_parent() as Control, 0.0)
	size = _rect_previo.size
	position = _rect_previo.position
	_encajar_en_pantalla(_pantalla())
	_guardar()


func _vestir_acoplada() -> void:
	_barra.visible = not acoplada
	if contenido is FlowContainer:
		(contenido as FlowContainer).alignment = FlowContainer.ALIGNMENT_CENTER if acoplada else FlowContainer.ALIGNMENT_BEGIN
	if _b_despegar == null:
		_b_despegar = _boton_barra("restaurar", "restaurar_hl")
		_b_despegar.tooltip_text = "Despegar (o arrastra la barra hacia abajo)"
		_b_despegar.size_flags_horizontal = Control.SIZE_SHRINK_END
		_b_despegar.pressed.connect(desacoplar)
		_cuerpo.add_child(_b_despegar)
		_cuerpo.gui_input.connect(_al_cuerpo_acoplado)
	_b_despegar.visible = acoplada
	_cuerpo.mouse_default_cursor_shape = Control.CURSOR_MOVE if acoplada else Control.CURSOR_ARROW
	_reencajar()


## Arrastrar cualquier hueco de la barra pegada la despega y la lleva con el ratón.
func _al_cuerpo_acoplado(ev: InputEvent) -> void:
	if not acoplada:
		if ev is InputEventMouseButton and not (ev as InputEventMouseButton).pressed and _arrastrando:
			_al_barra(ev)
		elif ev is InputEventMouseMotion and _arrastrando:
			_al_barra(ev)
		return
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_ini_despegar = (ev as InputEventMouseButton).global_position if (ev as InputEventMouseButton).pressed else Vector2.INF
	elif ev is InputEventMouseMotion and _ini_despegar != Vector2.INF:
		var g := (ev as InputEventMouseMotion).global_position
		if g.y - _ini_despegar.y > 16.0:
			_ini_despegar = Vector2.INF
			desacoplar()
			_desfase = Vector2(size.x * 0.5, 18.0)
			_arrastrando = true
			_al_barra(ev)


func redimensionar_a(nuevo: Vector2) -> void:
	if maximizada:
		return
	var pantalla := _pantalla()
	nuevo = nuevo.max(tam_min)
	nuevo.x = minf(nuevo.x, pantalla.x - position.x)
	nuevo.y = minf(nuevo.y, _arriba() + pantalla.y - position.y)
	size = nuevo


func _input(ev: InputEvent) -> void:
	if not visible:
		return
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
		var p := (ev as InputEventMouseButton).global_position
		if get_global_rect().has_point(p) and Ventana._cima_en(p) == self:
			traer_al_frente()
	elif ev is InputEventKey:
		var k := ev as InputEventKey
		if k.pressed and not k.echo and k.keycode == KEY_ESCAPE and cerrable and Ventana.cima() == self:
			cerrar()
			get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	if get_parent() is Control and (get_parent() as Control).resized.is_connected(_reencajar):
		(get_parent() as Control).resized.disconnect(_reencajar)
	if liberar_al_cerrar:
		_todas.erase(self)


# ------------------------------------------------------------------ asa de las barras
class Asa extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(40, 12)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		# Cuatro puntos de latón en el centro (forma funcional, no arte).
		var c := size * 0.5
		for i in 5:
			draw_circle(Vector2(c.x + (float(i) - 2.0) * 7.0, c.y), 1.8, Estilo.LATON)


# ------------------------------------------------------------------ bordes para cambiar el tamaño
## Mueve los lados que dice `lado` (-1 izquierda o arriba, 1 derecha o abajo) hasta el ratón, sin salir de la zona útil ni bajar del mínimo.
func _estirar(desde: Rect2, lado: Vector2i, d: Vector2) -> void:
	var mn := tam_min.max(get_combined_minimum_size())
	var pant := _pantalla()
	var sup := _arriba()
	var a := desde.position
	var b := desde.end
	if lado.x < 0:
		a.x = clampf(a.x + d.x, 0.0, b.x - mn.x)
	elif lado.x > 0:
		b.x = clampf(b.x + d.x, a.x + mn.x, maxf(pant.x, a.x + mn.x))
	if lado.y < 0:
		a.y = clampf(a.y + d.y, sup, b.y - mn.y)
	elif lado.y > 0:
		b.y = clampf(b.y + d.y, a.y + mn.y, maxf(sup + pant.y, a.y + mn.y))
	position = a
	size = b - a


class Borde extends Control:
	var ventana: Ventana
	var lado: Vector2i
	var _ini := Vector2.INF
	var _rect := Rect2()

	func _init(v: Ventana, l: Vector2i) -> void:
		ventana = v
		lado = l
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_VSIZE if l.x == 0 else (Control.CURSOR_HSIZE if l.y == 0 else (Control.CURSOR_FDIAGSIZE if l.x == l.y else Control.CURSOR_BDIAGSIZE))
		var g := Ventana.GROSOR_BORDE
		var e := g * 2.4 if l.x != 0 and l.y != 0 else g
		anchor_left = 1.0 if l.x > 0 else 0.0
		anchor_right = 0.0 if l.x < 0 else 1.0
		anchor_top = 1.0 if l.y > 0 else 0.0
		anchor_bottom = 0.0 if l.y < 0 else 1.0
		# la franja queda a caballo del borde: un poco por fuera y otro poco por dentro
		offset_left = -e * 0.5 if l.x > 0 else (-g if l.x < 0 else 0.0)
		offset_right = e * 0.5 if l.x < 0 else (g if l.x > 0 else 0.0)
		offset_top = -e * 0.5 if l.y > 0 else (-g if l.y < 0 else 0.0)
		offset_bottom = e * 0.5 if l.y < 0 else (g if l.y > 0 else 0.0)

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			if (ev as InputEventMouseButton).pressed:
				_ini = (ev as InputEventMouseButton).global_position
				_rect = Rect2(ventana.position, ventana.size)
				ventana.traer_al_frente()
			elif _ini != Vector2.INF:
				_ini = Vector2.INF
				ventana._guardar()
			accept_event()
		elif ev is InputEventMouseMotion and _ini != Vector2.INF:
			ventana._estirar(_rect, lado, (ev as InputEventMouseMotion).global_position - _ini)
			accept_event()

	func _process(_dt: float) -> void:
		visible = ventana.redimensionable and not ventana.minimizada and not ventana.maximizada and not ventana.acoplada and not ventana.fijada
