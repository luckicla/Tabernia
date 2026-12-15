extends PanelContainer
## Crónica de la mesa: registro de chat y tiradas con una línea para escribir.
## apuntar(bbcode) añade una línea; la señal escrito(texto) sale al pulsar Intro o un dado.

signal escrito(texto: String)

## Los colores pensados para madera oscura no se leen sobre el pergamino: aquí pasan a su versión de tinta.
const TINTAS := {"#e9c477": "#8a4b0f", "#9cc79a": "#2f6b2a", "#e07a6a": "#a3201c", "#a8916c": "#6b5638", "#c9a56a": "#7a4e12", "#8c6d3c": "#6b5638"}
const DADOS := [4, 6, 8, 10, 12, 20, 100]  # el d20 lleva icono

## true cuando vive dentro de una Ventana (sin marco propio ni título).
var en_ventana := false

var tam_texto := 17
var marcas_tiempo := false
var ver_tiradas := true
var ver_chat := true
var ver_sistema := true
var sonido_mensajes := true
var _registro: RichTextLabel
var _entrada: LineEdit


## Lo llama Ventana.crear(): quita el marco y el título propios.
func para_ventana() -> void:
	en_ventana = true


func _ready() -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	add_child(col)
	if en_ventana:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		var sb := Estilo.caja_pergamino()
		sb.content_margin_left = 26
		sb.content_margin_right = 26
		sb.content_margin_top = 20
		sb.content_margin_bottom = 20
		add_theme_stylebox_override("panel", sb)
		col.add_child(Estilo.titulo("Crónica de la mesa", 24))
	_registro = RichTextLabel.new()
	_registro.bbcode_enabled = true
	_registro.scroll_following = true
	_registro.add_theme_color_override("default_color", Estilo.TINTA)
	_registro.selection_enabled = true
	_registro.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_registro.custom_minimum_size = Vector2(0 if en_ventana else 240, 50)
	col.add_child(_registro)

	var dados := HBoxContainer.new()
	dados.add_theme_constant_override("separation", 4)
	col.add_child(dados)
	var d20 := Estilo.boton_icono("dado", "Tirar 1d20", 36)
	d20.pressed.connect(func(): escrito.emit("1d20"))
	dados.add_child(d20)
	for c in DADOS:
		if c == 20:
			continue
		var b := Button.new()
		b.text = "d%d" % c
		b.tooltip_text = "Tirar 1d%d" % c
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 15)
		b.custom_minimum_size.x = 0
		for est in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			var sb2 := Estilo.tema.get_stylebox(est, "Button").duplicate() as StyleBoxFlat
			sb2.content_margin_left = 4
			sb2.content_margin_right = 4
			b.add_theme_stylebox_override(est, sb2)
		b.pressed.connect(func(): escrito.emit("1d%d" % c))
		dados.add_child(b)
	_entrada = LineEdit.new()
	_entrada.placeholder_text = "Escribe o tira: 2d6+3"
	_entrada.text_submitted.connect(_al_enviar)
	col.add_child(_entrada)


func _al_enviar(t: String) -> void:
	t = t.strip_edges()
	_entrada.clear()
	if t != "":
		escrito.emit(t)


## Añade una línea a la crónica (admite BBCode).
func apuntar(bbcode: String) -> void:
	var tipo := "sistema"
	if bbcode.contains(" tira ") and bbcode.contains("[b]"):
		tipo = "tirada"
	elif bbcode.begins_with("[b]") and bbcode.contains(":[/b]"):
		tipo = "chat"
	if (tipo == "tirada" and not ver_tiradas) or (tipo == "chat" and not ver_chat) or (tipo == "sistema" and not ver_sistema):
		return
	for c: String in TINTAS:
		bbcode = bbcode.replace(c, TINTAS[c])
	if marcas_tiempo:
		var t := Time.get_time_dict_from_system()
		bbcode = "[color=#6b5638][%02d:%02d][/color] %s" % [t["hour"], t["minute"], bbcode]
	_registro.append_text(bbcode + "\n")
	if sonido_mensajes and tipo == "chat" and is_inside_tree():
		Sonido.tocar("pergamino", 0.35)


func aplicar_ajustes(d: Dictionary) -> void:
	tam_texto = int(d.get("tam", 17))
	marcas_tiempo = bool(d.get("marcas_tiempo", false))
	ver_tiradas = bool(d.get("ver_tiradas", true))
	ver_chat = bool(d.get("ver_chat", true))
	ver_sistema = bool(d.get("ver_sistema", true))
	sonido_mensajes = bool(d.get("sonido", true))
	if _registro != null:
		for k in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size"]:
			_registro.add_theme_font_size_override(k, tam_texto)


func limpiar() -> void:
	_registro.clear()
