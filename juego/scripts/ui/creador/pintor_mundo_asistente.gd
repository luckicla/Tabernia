extends PanelContainer
## Asistente de inicio del Pintor de mundos: tamaño, forma de partida con vista previa, nivel del mar y estilo de suelo.
## Un botón "Empezar". Emite empezar({"tam","forma","semilla","mar","estilo"}) o cancelado.

const PF := preload("res://scripts/mundo/pintor_forma.gd")
const GEN := preload("res://scripts/mundo/generador.gd")
const T := preload("res://scripts/mundo/pintor_tipos.gd")

signal empezar(opciones: Dictionary)
signal cancelado

const TAMANOS := [[128, "Pequeño"], [256, "Mediano"], [512, "Grande"], [1024, "Enorme"]]

var tam := 256
var forma := "blanco"
var semilla := 20261215
var mar := 0.0
var estilo := "templado"

var _prev: TextureRect
var _ayuda: Label
var _info_tam: Label
var _semilla_ed: LineEdit
var _mar_val: Label
var _t_prev := 0.0
var _prev_pendiente := false
var _botones_forma: Dictionary = {}
var _botones_tam: Dictionary = {}
var _boton_cancelar: Button


func _init() -> void:
	add_theme_stylebox_override("panel", Estilo.caja_pergamino())
	set_anchors_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(860, 560)
	_construir()


func con_cancelar(v: bool) -> void:
	if _boton_cancelar != null:
		_boton_cancelar.visible = v


func _construir() -> void:
	var raiz := VBoxContainer.new()
	raiz.add_theme_constant_override("separation", 10)
	add_child(raiz)
	raiz.add_child(Estilo.titulo("Nuevo mundo", 34))
	var sub := Label.new()
	sub.text = "Tres elecciones y a dibujar. Todo se puede cambiar después con los pinceles."
	raiz.add_child(sub)
	var cuerpo := HBoxContainer.new()
	cuerpo.add_theme_constant_override("separation", 20)
	cuerpo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	raiz.add_child(cuerpo)
	var izq := VBoxContainer.new()
	izq.add_theme_constant_override("separation", 8)
	izq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cuerpo.add_child(izq)
	izq.add_child(Estilo.etiqueta_versalitas("1. Tamaño", 18))
	var f_tam := HBoxContainer.new()
	f_tam.add_theme_constant_override("separation", 6)
	izq.add_child(f_tam)
	var g_tam := ButtonGroup.new()
	for e: Array in TAMANOS:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = g_tam
		b.focus_mode = Control.FOCUS_NONE
		b.text = "%s\n%d casillas" % [e[1], e[0]]
		b.custom_minimum_size = Vector2(0, 58)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.button_pressed = int(e[0]) == tam
		var n: int = e[0]
		b.pressed.connect(func() -> void:
			tam = n
			_actualizar_tam()
			_pedir_preview())
		f_tam.add_child(b)
		_botones_tam[n] = b
	_info_tam = Label.new()
	_info_tam.add_theme_font_size_override("font_size", 14)
	izq.add_child(_info_tam)
	izq.add_child(Estilo.etiqueta_versalitas("2. Forma de partida", 18))
	var rej := GridContainer.new()
	rej.columns = 3
	rej.add_theme_constant_override("h_separation", 6)
	rej.add_theme_constant_override("v_separation", 6)
	izq.add_child(rej)
	var g_forma := ButtonGroup.new()
	for f: String in PF.FORMAS:
		var b2 := Button.new()
		b2.toggle_mode = true
		b2.button_group = g_forma
		b2.focus_mode = Control.FOCUS_NONE
		b2.text = str(PF.NOMBRES[f])
		b2.custom_minimum_size = Vector2(0, 44)
		b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b2.button_pressed = f == forma
		b2.pressed.connect(func() -> void:
			forma = f
			_actualizar_forma()
			_pedir_preview())
		rej.add_child(b2)
		_botones_forma[f] = b2
	_ayuda = Label.new()
	_ayuda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ayuda.custom_minimum_size = Vector2(0, 40)
	izq.add_child(_ayuda)
	izq.add_child(Estilo.etiqueta_versalitas("3. Nivel del mar y suelo", 18))
	var f_mar := HBoxContainer.new()
	izq.add_child(f_mar)
	var lm := Label.new()
	lm.text = "Mar"
	lm.custom_minimum_size.x = 50
	f_mar.add_child(lm)
	var sl := HSlider.new()
	sl.min_value = -2.0
	sl.max_value = 6.0
	sl.step = 0.25
	sl.value = mar
	sl.custom_minimum_size = Vector2(240, 26)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.value_changed.connect(func(v: float) -> void:
		mar = v
		_mar_val.text = _texto_mar())
	f_mar.add_child(sl)
	_mar_val = Label.new()
	_mar_val.custom_minimum_size.x = 130
	_mar_val.text = _texto_mar()
	f_mar.add_child(_mar_val)
	var f_est := HBoxContainer.new()
	f_est.add_theme_constant_override("separation", 6)
	izq.add_child(f_est)
	var g_est := ButtonGroup.new()
	for k: String in T.ESTILOS:
		var b3 := Button.new()
		b3.toggle_mode = true
		b3.button_group = g_est
		b3.focus_mode = Control.FOCUS_NONE
		b3.text = str(T.ESTILOS[k]["nombre"])
		b3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b3.button_pressed = k == estilo
		b3.pressed.connect(func() -> void:
			estilo = k
			_pedir_preview())
		f_est.add_child(b3)
	var der := VBoxContainer.new()
	der.add_theme_constant_override("separation", 8)
	cuerpo.add_child(der)
	der.add_child(Estilo.etiqueta_versalitas("Vista previa", 18))
	var marco := PanelContainer.new()
	marco.add_theme_stylebox_override("panel", Estilo.caja(Estilo.MADERA, Estilo.LATON, 3, 3))
	der.add_child(marco)
	_prev = TextureRect.new()
	_prev.custom_minimum_size = Vector2(300, 300)
	_prev.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_prev.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_prev.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	marco.add_child(_prev)
	var f_sem := HBoxContainer.new()
	f_sem.add_theme_constant_override("separation", 6)
	der.add_child(f_sem)
	var ls := Label.new()
	ls.text = "Semilla"
	f_sem.add_child(ls)
	_semilla_ed = LineEdit.new()
	_semilla_ed.text = str(semilla)
	_semilla_ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_semilla_ed.text_submitted.connect(func(t: String) -> void:
		semilla = int(t) if t.is_valid_int() else hash(t) % 1000000
		_pedir_preview())
	_semilla_ed.focus_exited.connect(func() -> void:
		var t := _semilla_ed.text
		var nuevo := int(t) if t.is_valid_int() else hash(t) % 1000000
		if nuevo != semilla:
			semilla = nuevo
			_pedir_preview())
	f_sem.add_child(_semilla_ed)
	var dado := Button.new()
	dado.text = "Dado"
	dado.focus_mode = Control.FOCUS_NONE
	dado.pressed.connect(func() -> void:
		semilla = randi() % 90000000 + 1000
		_semilla_ed.text = str(semilla)
		_pedir_preview())
	f_sem.add_child(dado)
	var pie := HBoxContainer.new()
	pie.add_theme_constant_override("separation", 10)
	raiz.add_child(pie)
	_boton_cancelar = Button.new()
	_boton_cancelar.text = "Cancelar"
	_boton_cancelar.custom_minimum_size = Vector2(130, 46)
	_boton_cancelar.focus_mode = Control.FOCUS_NONE
	_boton_cancelar.pressed.connect(func() -> void: cancelado.emit())
	pie.add_child(_boton_cancelar)
	var esp := Control.new()
	esp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pie.add_child(esp)
	var go := Button.new()
	go.text = "Empezar"
	go.custom_minimum_size = Vector2(220, 52)
	go.focus_mode = Control.FOCUS_NONE
	go.add_theme_font_size_override("font_size", 22)
	go.pressed.connect(func() -> void:
		empezar.emit({"tam": tam, "forma": forma, "semilla": semilla, "mar": mar, "estilo": estilo}))
	pie.add_child(go)
	_actualizar_tam()
	_actualizar_forma()
	_pedir_preview()


func _texto_mar() -> String:
	if mar < -0.6:
		return "%.2f (mar bajo)" % mar
	if mar > 1.2:
		return "%.2f (mar alto)" % mar
	return "%.2f (normal)" % mar


func _actualizar_tam() -> void:
	var m := tam * 1.5
	var km := m / 1000.0
	_info_tam.text = "%d x %d casillas = %s de lado (1 casilla = 1,5 m)" % [tam, tam, ("%.2f km" % km).replace(".", ",") if km >= 0.1 else "%d m" % int(m)]
	if tam >= 1024:
		_info_tam.text += ". Tarda unos segundos en prepararse."


func _actualizar_forma() -> void:
	_ayuda.text = str(PF.AYUDA.get(forma, ""))


func _pedir_preview() -> void:
	_prev_pendiente = true
	_t_prev = 0.08


func _process(dt: float) -> void:
	if _prev_pendiente:
		_t_prev -= dt
		if _t_prev <= 0.0:
			_prev_pendiente = false
			_hacer_preview()


func _hacer_preview() -> void:
	var im: Image
	if forma == "semilla":
		var tipo := "continente"
		im = GEN.vista_previa(semilla, {"ancho": tam, "alto": tam, "tipo": tipo, "bosque": 0.6, "aldeas": 0.6, "rios": 0.5}, 192)
	else:
		im = PF.vista_previa(forma, semilla, 96, estilo == "arido")
	_prev.texture = ImageTexture.create_from_image(im)
