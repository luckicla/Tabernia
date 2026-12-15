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
const ALTO_PIE := 18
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
var _pie: PanelContainer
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
	var pant := v._pantalla()
	v.position = ((pant - v.size) * 0.5).max(Vector2.ZERO)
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
		if is_instance_valid(v) and (v as Ventana).visible:
			(v as Ventana).cerrar()


## La ventana visible que está más arriba (la que cierra Escape).
static func cima() -> Ventana:
	var mejor: Ventana = null
	for v in _todas:
		var w := v as Ventana
		if not is_instance_valid(w) or not w.visible or w._cerrando or not w.cerrable:
			continue
		if mejor == null or w.get_index() > mejor.get_index():
			mejor = w
	return mejor


static func _cima_en(p: Vector2) -> Ventana:
	var mejor: Ventana = null
	for v in _todas:
		var w := v as Ventana
		if not is_instance_valid(w) or not w.visible or w._cerrando:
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
	vi.pos_defecto = Vector2(12, 80)
	vi.tam_min = Vector2(250, 150)
	vi.hacer_desplazable()
	r["iniciativa"] = vi
	var vc := crear("cronica", "Crónica de la mesa", cronica, "chat")
	vc.tam_defecto = Vector2(360, 300)
	vc.pos_defecto = Vector2(pantalla.x - 372, pantalla.y - 312)
	vc.tam_min = Vector2(260, 190)
	r["cronica"] = vc
	var vf := crear("ficha", "Ficha", panel_ficha, "grupo")
	vf.tam_defecto = Vector2(360, 380)
	vf.pos_defecto = Vector2(pantalla.x - 372, 70)
	vf.tam_min = Vector2(300, 200)
	vf.hacer_desplazable()
	r["ficha"] = vf
	# Las barras de herramientas ya no son ventanas (sin asa de puntos): main.gd las coloca arriba, fijas.
	vc.abrir()
	if abrir_iniciativa:
		vi.abrir()
	return r


# ------------------------------------------------------------------ construcción
func _construir(icono_clave: String) -> void:
	name = "Ventana_" + id.validate_node_name()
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
	pg.content_margin_left = 30
	pg.content_margin_right = 30
	pg.content_margin_top = 30
	pg.content_margin_bottom = 28
	_cuerpo.add_theme_stylebox_override("panel", pg)
	_cuerpo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_cuerpo)
	if contenido != null:
		_poner_contenido(contenido)

	# Pie con el agarre de redimensionado
	_pie = PanelContainer.new()
	var spie := Estilo.caja_madera()
	spie.content_margin_top = 1
	spie.content_margin_bottom = 1
	_pie.add_theme_stylebox_override("panel", spie)
	col.add_child(_pie)
	var fp := HBoxContainer.new()
	_pie.add_child(fp)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.custom_minimum_size.y = ALTO_PIE
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fp.add_child(sp)
	var agarre := Agarre.new()
	agarre.ventana = self
	fp.add_child(agarre)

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
	_pie = PanelContainer.new()
	_pie.visible = false
	col.add_child(_pie)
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
	if minimizada:
		alternar_minimizada()
	var pantalla := _pantalla()
	if not maximizada:
		_rect_previo = Rect2(position, size)
		maximizada = true
		position = Vector2.ZERO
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
	_pie.visible = not minimizada
	if minimizada:
		_alto_previo = size.y
		custom_minimum_size.y = 0
		size.y = 0
	else:
		custom_minimum_size = tam_min
		size.y = maxf(_alto_previo, tam_min.y)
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
	if typeof(d) == TYPE_DICTIONARY:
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
			position = Vector2(60 + 34 * (_cascada % 8), 70 + 30 * (_cascada % 8))
			_cascada += 1
	_inicializada_posicion = true
	if compacta:
		size = get_combined_minimum_size()
	size = size.max(tam_min)
	_encajar_en_pantalla(pantalla)
	if minimizada:
		_aplicar_minimizada_inicial()


var _inicializada_posicion := false


func _aplicar_minimizada_inicial() -> void:
	_cuerpo.visible = false
	_pie.visible = false
	custom_minimum_size.y = 0
	size.y = 0
	_b_min.modulate = Color(1, 1, 1, 0.75)
	_b_min.tooltip_text = "Restaurar"


func _pantalla() -> Vector2:
	if get_parent() is Control:
		return (get_parent() as Control).size
	return get_viewport_rect().size


func _encajar_en_pantalla(pantalla: Vector2) -> void:
	size.x = minf(size.x, pantalla.x)
	size.y = minf(size.y, pantalla.y)
	position.x = clampf(position.x, 0.0, maxf(0.0, pantalla.x - minf(size.x, 120.0)))
	position.y = clampf(position.y, 0.0, maxf(0.0, pantalla.y - 40.0))
	# Si se sale por abajo y cabe entera, súbela; si no cabe, recorta la altura.
	if position.y + size.y > pantalla.y:
		position.y = maxf(0.0, pantalla.y - size.y)
		if position.y + size.y > pantalla.y:
			size.y = pantalla.y - position.y


func _guardar() -> void:
	if id == "" or not _inicializada_posicion or not recordar:
		return
	_cargar_archivo()
	var r := _rect_previo if maximizada else Rect2(position, size)
	_guardado[id] = {
		"x": int(r.position.x), "y": int(r.position.y),
		"w": int(r.size.x), "h": int(_alto_previo if minimizada else r.size.y),
		"fijada": fijada, "min": minimizada,
	}
	var f := FileAccess.open(ARCHIVO, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_guardado))


func _mover_a(destino: Vector2) -> void:
	var pantalla := _pantalla()
	var x := destino.x
	var y := destino.y
	var xs: Array = [0.0, pantalla.x - size.x]
	var ys: Array = [0.0, pantalla.y - size.y]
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
	# Que la barra de título nunca quede fuera de la pantalla.
	x = clampf(x, minf(0.0, -size.x + 120.0), maxf(0.0, pantalla.x - 120.0))
	y = clampf(y, 0.0, maxf(0.0, pantalla.y - 38.0))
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
					_guardar()
	elif ev is InputEventMouseMotion and _arrastrando:
		var mm := ev as InputEventMouseMotion
		var origen := Vector2.ZERO
		if get_parent() is Control:
			origen = (get_parent() as Control).global_position
		_mover_a(mm.global_position - _desfase - origen)


func redimensionar_a(nuevo: Vector2) -> void:
	if maximizada:
		return
	var pantalla := _pantalla()
	nuevo = nuevo.max(tam_min)
	nuevo.x = minf(nuevo.x, pantalla.x - position.x)
	nuevo.y = minf(nuevo.y, pantalla.y - position.y)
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


# ------------------------------------------------------------------ agarre de la esquina
class Agarre extends Control:
	var ventana: Ventana
	var _activo := false
	var _sobre := false
	var _inicio := Vector2.ZERO
	var _tam_inicial := Vector2.ZERO

	func _init() -> void:
		custom_minimum_size = Vector2(22, ALTO_PIE)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
		tooltip_text = "Arrastra para cambiar el tamaño"

	func _gui_input(ev: InputEvent) -> void:
		if ventana == null or not ventana.redimensionable:
			return
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_activo = (ev as InputEventMouseButton).pressed
			if _activo:
				_inicio = (ev as InputEventMouseButton).global_position
				_tam_inicial = ventana.size
				ventana.traer_al_frente()
			else:
				ventana._guardar()
		elif ev is InputEventMouseMotion and _activo:
			var d := (ev as InputEventMouseMotion).global_position - _inicio
			ventana.redimensionar_a(_tam_inicial + d)

	func _draw() -> void:
		# Asa de redimensionar: pieza de la hoja, iluminada al pasar el ratón.
		var t := Ventana._pieza("asa_hl" if (_sobre or _activo) else "asa")
		var l := minf(size.y, 20.0)
		draw_texture_rect(t, Rect2(size.x - l - 2.0, size.y - l, l, l), false)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_ENTER:
			_sobre = true
			queue_redraw()
		elif what == NOTIFICATION_MOUSE_EXIT:
			_sobre = false
			queue_redraw()
