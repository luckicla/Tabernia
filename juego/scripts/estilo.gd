extends Node
## Estilo de Tabernia: colores, tipografías, Theme global y paneles hechos con el arte
## de arte/ui (marco de madera, pergamino y madera). Autoload "Estilo".

const MADERA := Color("1a110a")
const PERGAMINO := Color("eadcbc")
const LATON := Color("c9a56a")
const VINO := Color("7a1f22")
const TINTA := Color("2b1b0e")

const MADERA_CLARA := Color("3a2412")
const LATON_OSCURO := Color("8c6d3c")
const LATON_CLARO := Color("e0c48a")
const PERGAMINO_CLARO := Color("f4ead2")
const PERGAMINO_OSCURO := Color("cdb98f")
const VERDE := Color("3f5a25")
const AMBAR := Color("7a5410")
## Marrón oscuro opaco para texto desactivado o de ayuda sobre pergamino (contraste mayor de 4,5:1).
const TINTA_SUAVE := Color("4a3720")
const LATON_BOTON := Color("b99556")

const ETIQUETA_PESO := 0x77676874  # "wght"
const RUTA_UI := "res://arte/ui/"
const TAM_MARCO := 288
const MARGEN_PERGAMINO := 14      ## aire entre el borde de un panel de pergamino y lo que lleva dentro

var fuente_titulo: Font    ## Grenze Gotisch (títulos)
var fuente_texto: Font     ## Alegreya (lectura, crónica)
var fuente_cursiva: Font
var fuente_negrita: Font
var fuente_negrita_cursiva: Font
var fuente_ui: Font        ## Alegreya Sans (botones, campos)
var fuente_ui_negrita: Font
var fuente_versalitas: Font  ## Alegreya SC (etiquetas pequeñas)

var tema: Theme
var familia := "alegreya"
var tam_base := 16
var tex_pergamino: Texture2D
var tex_madera: Texture2D
var emblema: Texture2D


func _init() -> void:
	_cargar_fuentes()
	_preparar_texturas()
	tema = _crear_tema()


const FAMILIAS := {
	"alegreya": "Alegreya",
	"alegreya_sans": "Alegreya Sans",
	"alegreya_sc": "Alegreya SC",
	"grenze": "Grenze Gotisch",
	"legible": "Sans legible",
}


## Cambia la tipografía y el tamaño del texto de toda la interfaz y regenera el Theme al momento.
func aplicar_texto(fam: String, tam: int) -> void:
	tam = clampi(tam, 12, 26)
	if fam == familia and tam == tam_base:
		return
	familia = fam if FAMILIAS.has(fam) else "alegreya"
	tam_base = tam
	_cargar_fuentes()
	var nuevo := _crear_tema()
	tema.clear()
	tema.merge_with(nuevo)
	tema.default_font_size = tam_base
	if is_inside_tree():
		get_tree().root.theme = null
		get_tree().root.theme = tema


func _ready() -> void:
	get_tree().root.theme = tema


# ------------------------------------------------------------------ fuentes
func _cargar_fuentes() -> void:
	var grenze: Font = load("res://fuentes/GrenzeGotisch.ttf")
	var alegreya: Font = load("res://fuentes/Alegreya.ttf")
	var alegreya_i: Font = load("res://fuentes/Alegreya-Italic.ttf")
	fuente_titulo = _peso(grenze, 700)
	fuente_texto = alegreya
	fuente_cursiva = alegreya_i
	fuente_negrita = _peso(alegreya, 700)
	fuente_negrita_cursiva = _peso(alegreya_i, 700)
	fuente_ui = load("res://fuentes/AlegreyaSans-Regular.ttf")
	fuente_ui_negrita = load("res://fuentes/AlegreyaSans-Bold.ttf")
	fuente_versalitas = load("res://fuentes/AlegreyaSC-Bold.ttf")
	match familia:
		"alegreya_sans":
			fuente_texto = fuente_ui
			fuente_cursiva = fuente_ui
			fuente_negrita = fuente_ui_negrita
			fuente_negrita_cursiva = fuente_ui_negrita
		"alegreya_sc":
			fuente_texto = load("res://fuentes/AlegreyaSC-Regular.ttf")
			fuente_cursiva = fuente_texto
			fuente_negrita = fuente_versalitas
			fuente_negrita_cursiva = fuente_versalitas
			fuente_ui = fuente_texto
			fuente_ui_negrita = fuente_versalitas
		"grenze":
			fuente_texto = fuente_titulo
			fuente_cursiva = fuente_titulo
			fuente_negrita = fuente_titulo
			fuente_negrita_cursiva = fuente_titulo
			fuente_ui = fuente_titulo
			fuente_ui_negrita = fuente_titulo
		"legible":
			var sans: Font = ThemeDB.fallback_font
			fuente_texto = sans
			fuente_cursiva = sans
			fuente_negrita = _peso(sans, 700)
			fuente_negrita_cursiva = _peso(sans, 700)
			fuente_ui = sans
			fuente_ui_negrita = _peso(sans, 700)


func _peso(base: Font, peso: int) -> Font:
	var f := FontVariation.new()
	f.base_font = base
	f.variation_opentype = {ETIQUETA_PESO: peso}
	return f


# ------------------------------------------------------------------ texturas
func _imagen(nombre: String) -> Image:
	var t: Texture2D = load(RUTA_UI + nombre)
	var im := t.get_image()
	if im.is_compressed():
		im.decompress()
	im.convert(Image.FORMAT_RGBA8)
	return im


func _preparar_texturas() -> void:
	var s := TAM_MARCO
	# Pergamino del catálogo, aclarado para que el texto se lea, bajo el marco.
	var perg := _imagen("ui_textura_pergamino.webp")
	perg.resize(s, s, Image.INTERPOLATE_LANCZOS)
	var velo := Image.create(s, s, false, Image.FORMAT_RGBA8)
	velo.fill(Color(PERGAMINO, 0.8))
	perg.blend_rect(velo, Rect2i(0, 0, s, s), Vector2i.ZERO)
	# sin marco decorado (Armen no lo quiere): pergamino liso con un filo fino de latón
	for g: Array in [[0, LATON_OSCURO], [1, LATON]]:
		var i: int = g[0]
		perg.fill_rect(Rect2i(i, i, s - 2 * i, 1), g[1])
		perg.fill_rect(Rect2i(i, s - 1 - i, s - 2 * i, 1), g[1])
		perg.fill_rect(Rect2i(i, i, 1, s - 2 * i), g[1])
		perg.fill_rect(Rect2i(s - 1 - i, i, 1, s - 2 * i), g[1])
	tex_pergamino = ImageTexture.create_from_image(perg)

	# Madera oscurecida con un filo de latón.
	var m := 128
	var mad := _imagen("ui_textura_madera.webp")
	mad.resize(m, m, Image.INTERPOLATE_LANCZOS)
	var sombra := Image.create(m, m, false, Image.FORMAT_RGBA8)
	sombra.fill(Color(MADERA, 0.45))
	mad.blend_rect(sombra, Rect2i(0, 0, m, m), Vector2i.ZERO)
	mad.fill_rect(Rect2i(0, 0, m, 1), LATON_OSCURO)
	mad.fill_rect(Rect2i(0, m - 1, m, 1), LATON_OSCURO)
	mad.fill_rect(Rect2i(0, 0, 1, m), LATON_OSCURO)
	mad.fill_rect(Rect2i(m - 1, 0, 1, m), LATON_OSCURO)
	mad.fill_rect(Rect2i(1, 1, m - 2, 1), LATON)
	mad.fill_rect(Rect2i(1, 1, 1, m - 2), LATON)
	tex_madera = ImageTexture.create_from_image(mad)

	emblema = load(RUTA_UI + "ui_emblema.webp")


func caja_pergamino() -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex_pergamino
	sb.set_texture_margin_all(3)
	sb.set_content_margin_all(MARGEN_PERGAMINO)
	return sb


func caja_madera() -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex_madera
	sb.set_texture_margin_all(3)
	sb.set_content_margin_all(8)
	return sb


func caja(fondo: Color, borde: Color, ancho: int = 2, radio: int = 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fondo
	sb.border_color = borde
	sb.set_border_width_all(ancho)
	sb.set_corner_radius_all(radio)
	sb.set_content_margin_all(6)
	return sb


# ------------------------------------------------------------------ piezas
func panel_pergamino() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", caja_pergamino())
	return p


func panel_madera() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", caja_madera())
	return p


func boton_icono(clave: String, tooltip: String = "", tam: int = 44) -> Button:
	var b := Button.new()
	b.icon = Catalogo.icono(clave)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(tam, tam)
	b.tooltip_text = tooltip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_constant_override("icon_max_width", tam - 10)
	b.add_theme_stylebox_override("normal", _boton_icono_caja(LATON_BOTON, LATON_OSCURO.darkened(0.5)))
	b.add_theme_stylebox_override("hover", _boton_icono_caja(LATON_CLARO, LATON_OSCURO))
	b.add_theme_stylebox_override("pressed", _boton_icono_caja(VINO, LATON))
	b.add_theme_stylebox_override("hover_pressed", _boton_icono_caja(VINO.lightened(0.12), LATON_CLARO))
	return b


func _boton_icono_caja(fondo: Color, borde: Color) -> StyleBoxFlat:
	var sb := caja(fondo, borde, 2, 4)
	sb.set_content_margin_all(4)
	return sb


## Sombra y contorno sutiles para texto claro sobre madera o fondos con textura.
## Se aplica sola cuando el color es claro (luminosidad alta); el texto oscuro sobre pergamino no la necesita.
func sombrear(l: Label, forzar: bool = false) -> Label:
	var c: Color = l.get_theme_color("font_color") if l.has_theme_color_override("font_color") else TINTA
	if forzar or c.get_luminance() > 0.45:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
		l.add_theme_constant_override("shadow_offset_x", 1)
		l.add_theme_constant_override("shadow_offset_y", 2)
		l.add_theme_color_override("font_outline_color", MADERA)
		l.add_theme_constant_override("outline_size", 3)
	return l


func titulo(texto: String, tam: int = 24, color: Color = TINTA) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_override("font", fuente_titulo)
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", color)
	return sombrear(l)


func etiqueta_versalitas(texto: String, tam: int = 15, color: Color = VINO) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_override("font", fuente_versalitas)
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", color)
	return sombrear(l)


# ------------------------------------------------------------------ iconos funcionales (formas planas)
func _icono_casilla(marcada: bool) -> Texture2D:
	# Casilla de latón de la hoja botones_ventana.png (vacía o con la cruz roja).
	return load(RUTA_UI + "botones/casilla_%s_22.png" % ("marcada" if marcada else "vacia"))


func _icono_flecha(w: int, h: int, hacia_abajo: bool, color: Color) -> Image:
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var fila := y if not hacia_abajo else h - 1 - y
		var ancho := int(round(float(w) * (1.0 - float(fila) / float(h))))
		var x0 := (w - ancho) / 2
		for x in ancho:
			im.set_pixel(x0 + x, y, color)
	return im


func _icono_updown() -> Texture2D:
	var im := Image.create(14, 20, false, Image.FORMAT_RGBA8)
	im.blit_rect(_icono_flecha(10, 6, false, TINTA), Rect2i(0, 0, 10, 6), Vector2i(2, 2))
	im.blit_rect(_icono_flecha(10, 6, true, TINTA), Rect2i(0, 0, 10, 6), Vector2i(2, 12))
	return ImageTexture.create_from_image(im)


# ------------------------------------------------------------------ Theme global
func _crear_tema() -> Theme:
	var t := Theme.new()
	t.default_font = fuente_texto
	t.default_font_size = tam_base

	# Etiquetas
	t.set_color("font_color", "Label", TINTA)
	t.set_font("font", "Label", fuente_texto)
	t.set_font_size("font_size", "Label", tam_base)

	# Paneles
	t.set_stylebox("panel", "PanelContainer", caja_pergamino())
	t.set_stylebox("panel", "Panel", caja_pergamino())

	# Botones de latón
	var normal := caja(LATON_BOTON, LATON_OSCURO.darkened(0.5), 2, 4)
	var hover := caja(LATON_CLARO, LATON_OSCURO, 2, 4)
	var pulsado := caja(VINO, LATON, 2, 4)
	var desactivado := caja(PERGAMINO_OSCURO, LATON_OSCURO.darkened(0.2), 2, 4)  # texto TINTA_SUAVE: 5,9:1
	var foco := caja(Color(0, 0, 0, 0), VINO, 2, 4)
	for tipo in ["Button", "OptionButton", "CheckBox", "MenuButton"]:
		t.set_font("font", tipo, fuente_ui_negrita)
		t.set_font_size("font_size", tipo, tam_base + 1)
		t.set_color("font_color", tipo, TINTA)
		t.set_color("font_hover_color", tipo, TINTA)
		t.set_color("font_pressed_color", tipo, PERGAMINO)
		t.set_color("font_hover_pressed_color", tipo, PERGAMINO)
		t.set_color("font_focus_color", tipo, TINTA)
		t.set_color("font_disabled_color", tipo, TINTA_SUAVE)
		t.set_color("icon_normal_color", tipo, Color.WHITE)
		t.set_color("icon_hover_color", tipo, Color(1.15, 1.15, 1.15))
		t.set_color("icon_pressed_color", tipo, Color.WHITE)
		t.set_color("icon_disabled_color", tipo, Color(1, 1, 1, 0.55))
		t.set_color("font_outline_color", tipo, Color(0, 0, 0, 0))
		t.set_constant("h_separation", tipo, 6)
	for tipo in ["Button", "OptionButton", "MenuButton"]:
		for estado in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			var sb: StyleBoxFlat
			match estado:
				"normal": sb = normal.duplicate()
				"hover": sb = hover.duplicate()
				"pressed": sb = pulsado.duplicate()
				"hover_pressed": sb = pulsado.duplicate()
				"disabled": sb = desactivado.duplicate()
				_: sb = foco.duplicate()
			sb.content_margin_left = 12
			sb.content_margin_right = 12
			sb.content_margin_top = 5
			sb.content_margin_bottom = 5
			t.set_stylebox(estado, tipo, sb)
	t.set_icon("arrow", "OptionButton", load(RUTA_UI + "botones/abajo_16.png"))
	t.set_constant("arrow_margin", "OptionButton", 8)

	# CheckBox: texto sobre pergamino, casilla plana de tinta y vino
	var vacio := StyleBoxEmpty.new()
	for estado in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		t.set_stylebox(estado, "CheckBox", vacio)
	var casilla_off := _icono_casilla(false)
	var casilla_on := _icono_casilla(true)
	t.set_icon("unchecked", "CheckBox", casilla_off)
	t.set_icon("checked", "CheckBox", casilla_on)
	t.set_icon("unchecked_disabled", "CheckBox", casilla_off)
	t.set_icon("checked_disabled", "CheckBox", casilla_on)
	t.set_color("font_pressed_color", "CheckBox", TINTA)
	t.set_color("font_hover_pressed_color", "CheckBox", TINTA)

	# Deslizadores: carril de madera con borde de latón y gema roja de la hoja de botones
	var carril_d := caja(MADERA, LATON_OSCURO, 1, 3)
	carril_d.content_margin_top = 3
	carril_d.content_margin_bottom = 3
	var relleno_d := caja(VINO, LATON_OSCURO, 1, 3)
	relleno_d.content_margin_top = 3
	relleno_d.content_margin_bottom = 3
	var gema: Texture2D = load(RUTA_UI + "botones/gema_20.png")
	var gema_hl: Texture2D = load(RUTA_UI + "botones/gema_hl_20.png")
	for tipo in ["HSlider", "VSlider"]:
		t.set_stylebox("slider", tipo, carril_d)
		t.set_stylebox("grabber_area", tipo, relleno_d)
		t.set_stylebox("grabber_area_highlight", tipo, relleno_d)
		t.set_icon("grabber", tipo, gema)
		t.set_icon("grabber_highlight", tipo, gema_hl)
		t.set_icon("grabber_disabled", tipo, gema)

	# Campos de texto
	var campo := caja(PERGAMINO_CLARO, LATON_OSCURO, 2, 3)
	campo.content_margin_left = 8
	campo.content_margin_right = 8
	var campo_foco := campo.duplicate()
	campo_foco.border_color = VINO
	t.set_stylebox("normal", "LineEdit", campo)
	t.set_stylebox("focus", "LineEdit", campo_foco)
	var campo_ro := campo.duplicate()
	campo_ro.bg_color = PERGAMINO_OSCURO
	t.set_stylebox("read_only", "LineEdit", campo_ro)
	t.set_font("font", "LineEdit", fuente_ui)
	t.set_font_size("font_size", "LineEdit", tam_base + 1)
	t.set_color("font_color", "LineEdit", TINTA)
	t.set_color("font_uneditable_color", "LineEdit", TINTA_SUAVE)
	t.set_color("font_placeholder_color", "LineEdit", Color("5b4630"))
	t.set_color("caret_color", "LineEdit", VINO)
	t.set_color("selection_color", "LineEdit", Color(VINO, 0.35))
	t.set_icon("updown", "SpinBox", _icono_updown())

	# Texto enriquecido
	t.set_font("normal_font", "RichTextLabel", fuente_texto)
	t.set_font("bold_font", "RichTextLabel", fuente_negrita)
	t.set_font("italics_font", "RichTextLabel", fuente_cursiva)
	t.set_font("bold_italics_font", "RichTextLabel", fuente_negrita_cursiva)
	t.set_font_size("normal_font_size", "RichTextLabel", tam_base + 1)
	t.set_font_size("bold_font_size", "RichTextLabel", tam_base + 1)
	t.set_font_size("italics_font_size", "RichTextLabel", tam_base + 1)
	t.set_font_size("bold_italics_font_size", "RichTextLabel", tam_base + 1)
	t.set_color("default_color", "RichTextLabel", TINTA)
	t.set_color("selection_color", "RichTextLabel", Color(VINO, 0.3))
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	t.set_stylebox("focus", "RichTextLabel", StyleBoxEmpty.new())
	t.set_constant("line_separation", "RichTextLabel", 2)

	# Barras de desplazamiento
	var carril := caja(Color(MADERA, 0.55), Color(0, 0, 0, 0), 0, 4)
	carril.set_content_margin_all(5)
	var asa := caja(LATON_OSCURO, LATON_OSCURO.darkened(0.4), 1, 4)
	asa.set_content_margin_all(5)
	var asa_alta := asa.duplicate()
	asa_alta.bg_color = LATON
	var asa_pulsada := asa.duplicate()
	asa_pulsada.bg_color = VINO
	for tipo in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", tipo, carril)
		t.set_stylebox("scroll_focus", tipo, carril)
		t.set_stylebox("grabber", tipo, asa)
		t.set_stylebox("grabber_highlight", tipo, asa_alta)
		t.set_stylebox("grabber_pressed", tipo, asa_pulsada)

	# Barra de progreso (PG)
	t.set_stylebox("background", "ProgressBar", caja(MADERA, LATON_OSCURO, 2, 3))
	t.set_stylebox("fill", "ProgressBar", caja(VINO, VINO, 0, 2))
	t.set_color("font_color", "ProgressBar", PERGAMINO_CLARO)
	t.set_color("font_outline_color", "ProgressBar", MADERA)
	t.set_constant("outline_size", "ProgressBar", 3)
	t.set_font("font", "ProgressBar", fuente_ui_negrita)

	# Pestañas: la elegida es pergamino con tinta; las demás, madera con pergamino.
	var tab_sel := caja(PERGAMINO_CLARO, LATON_OSCURO, 2, 4)
	tab_sel.border_width_bottom = 0
	tab_sel.corner_radius_bottom_left = 0
	tab_sel.corner_radius_bottom_right = 0
	tab_sel.content_margin_left = 14
	tab_sel.content_margin_right = 14
	tab_sel.content_margin_top = 5
	tab_sel.content_margin_bottom = 5
	var tab_no := caja(MADERA_CLARA, LATON_OSCURO, 2, 4)
	tab_no.corner_radius_bottom_left = 0
	tab_no.corner_radius_bottom_right = 0
	tab_no.content_margin_left = 14
	tab_no.content_margin_right = 14
	tab_no.content_margin_top = 4
	tab_no.content_margin_bottom = 4
	var tab_hover := tab_no.duplicate()
	tab_hover.bg_color = LATON_OSCURO.darkened(0.25)
	for tipo in ["TabContainer", "TabBar"]:
		t.set_stylebox("tab_selected", tipo, tab_sel)
		t.set_stylebox("tab_unselected", tipo, tab_no)
		t.set_stylebox("tab_hovered", tipo, tab_hover)
		t.set_stylebox("tab_focus", tipo, StyleBoxEmpty.new())
		t.set_stylebox("tab_disabled", tipo, tab_no)
		t.set_color("font_selected_color", tipo, TINTA)
		t.set_color("font_unselected_color", tipo, PERGAMINO)
		t.set_color("font_hovered_color", tipo, PERGAMINO_CLARO)
		t.set_color("font_disabled_color", tipo, PERGAMINO_OSCURO)
		t.set_font("font", tipo, fuente_ui_negrita)
		t.set_font_size("font_size", tipo, tam_base + 1)
		t.set_constant("h_separation", tipo, 4)
	var panel_tabs := StyleBoxFlat.new()
	panel_tabs.bg_color = Color(PERGAMINO_CLARO, 0.55)
	panel_tabs.border_color = LATON_OSCURO
	panel_tabs.set_border_width_all(2)
	panel_tabs.set_content_margin_all(8)
	t.set_stylebox("panel", "TabContainer", panel_tabs)

	# Texto de varias líneas (notas)
	t.set_stylebox("normal", "TextEdit", campo)
	t.set_stylebox("focus", "TextEdit", campo_foco)
	t.set_stylebox("read_only", "TextEdit", campo_ro)
	t.set_font("font", "TextEdit", fuente_texto)
	t.set_font_size("font_size", "TextEdit", tam_base + 1)
	t.set_color("font_color", "TextEdit", TINTA)
	t.set_color("font_readonly_color", "TextEdit", TINTA_SUAVE)
	t.set_color("font_placeholder_color", "TextEdit", Color("5b4630"))
	t.set_color("caret_color", "TextEdit", VINO)
	t.set_color("selection_color", "TextEdit", Color(VINO, 0.35))

	# Separadores
	var linea := StyleBoxLine.new()
	linea.color = LATON_OSCURO
	linea.thickness = 1
	t.set_stylebox("separator", "HSeparator", linea)
	var linea_v := StyleBoxLine.new()
	linea_v.color = LATON_OSCURO
	linea_v.thickness = 1
	linea_v.vertical = true
	t.set_stylebox("separator", "VSeparator", linea_v)

	# Tooltip
	var tip := caja(MADERA, LATON, 2, 4)
	tip.set_content_margin_all(8)
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", PERGAMINO)
	t.set_font("font", "TooltipLabel", fuente_ui)
	t.set_font_size("font_size", "TooltipLabel", tam_base)

	# Menús desplegables
	var menu := caja(MADERA, LATON, 2, 4)
	menu.set_content_margin_all(6)
	t.set_stylebox("panel", "PopupMenu", menu)
	t.set_stylebox("hover", "PopupMenu", caja(VINO, VINO, 0, 3))
	t.set_stylebox("separator", "PopupMenu", linea)
	t.set_font("font", "PopupMenu", fuente_ui)
	t.set_font_size("font_size", "PopupMenu", tam_base + 1)
	t.set_color("font_color", "PopupMenu", PERGAMINO)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_color("font_disabled_color", "PopupMenu", PERGAMINO_OSCURO)
	t.set_color("font_separator_color", "PopupMenu", LATON)
	t.set_constant("v_separation", "PopupMenu", 6)
	t.set_constant("h_separation", "PopupMenu", 8)
	t.set_constant("icon_max_width", "PopupMenu", 22)
	t.set_icon("checked", "PopupMenu", casilla_on)
	t.set_icon("unchecked", "PopupMenu", casilla_off)
	return t
