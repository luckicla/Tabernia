class_name EstiloBarra
extends RefCounted
## Piezas de estilo comunes a las barras de madera y latón (la del creador, la superior del master y la inferior de la partida).
## Todo son funciones estáticas que ponen estilos a controles ya creados: nada de cajas planas de Godot.

const TAM := 38


## Aureola dorada suave (hover y selección de los botones redondos).
static func aureola(relleno: Color, borde: Color, ancho: int, brillo: float, radio: int = 19) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = relleno
	sb.border_color = borde
	sb.set_border_width_all(ancho)
	sb.set_corner_radius_all(radio)
	sb.set_content_margin_all(3)
	sb.anti_aliasing = true
	if brillo > 0.0:
		sb.shadow_color = Color(Estilo.LATON_CLARO, brillo)
		sb.shadow_size = 7
	return sb


## Botón redondo de herramienta (el medallón es el icono): hover = aureola, seleccionado = anillo de latón.
static func herramienta(b: Button) -> void:
	var vacio := StyleBoxEmpty.new()
	vacio.set_content_margin_all(3)
	b.add_theme_stylebox_override("normal", vacio)
	b.add_theme_stylebox_override("disabled", vacio)
	b.add_theme_stylebox_override("hover", aureola(Color(Estilo.LATON_CLARO, 0.14), Color(Estilo.LATON_CLARO, 0.45), 1, 0.35))
	var sel := aureola(Color(0, 0, 0, 0.35), Estilo.LATON_CLARO, 2, 0.5)
	b.add_theme_stylebox_override("pressed", sel)
	b.add_theme_stylebox_override("hover_pressed", aureola(Color(0, 0, 0, 0.3), Color.WHITE, 2, 0.7))
	b.add_theme_stylebox_override("focus", vacio)
	b.add_theme_color_override("icon_hover_color", Color(1.2, 1.12, 0.95))
	b.add_theme_color_override("icon_pressed_color", Color(1.1, 1.05, 0.95))
	b.add_theme_color_override("icon_hover_pressed_color", Color(1.2, 1.12, 0.95))
	b.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.38))


## Botón de texto en latón y madera (Escenas, Cielo y clima, Salir).
static func laton(b: Button) -> void:
	var n := Estilo.caja(Estilo.MADERA_CLARA, Estilo.LATON_OSCURO, 2, 3)
	n.set_content_margin_all(5)
	n.content_margin_left = 14
	n.content_margin_right = 14
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Estilo.LATON_BOTON
	h.border_color = Estilo.LATON_CLARO
	var p := n.duplicate() as StyleBoxFlat
	p.bg_color = Estilo.VINO
	p.border_color = Estilo.LATON
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	var d := n.duplicate() as StyleBoxFlat
	d.bg_color = Color(Estilo.MADERA_CLARA, 0.45)
	d.border_color = Color(Estilo.LATON_OSCURO, 0.5)
	b.add_theme_stylebox_override("disabled", d)
	b.add_theme_color_override("font_disabled_color", Color(Estilo.PERGAMINO, 0.4))
	b.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.35))
	b.add_theme_stylebox_override("pressed", p)
	b.add_theme_stylebox_override("hover_pressed", p)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Estilo.PERGAMINO)
	b.add_theme_color_override("font_hover_color", Estilo.TINTA)
	b.add_theme_color_override("font_pressed_color", Estilo.PERGAMINO)
	b.add_theme_color_override("font_hover_pressed_color", Estilo.PERGAMINO)
	b.add_theme_font_size_override("font_size", 16)


## Menú desplegable con la misma caja que los botones de ventana (menú de abajo), con su icono.
static func menu_laton(m: MenuButton, icono: String = "") -> void:
	m.focus_mode = Control.FOCUS_NONE
	m.flat = false
	m.switch_on_hover = true
	laton(m)
	_compacto(m, icono)
	m.set_disable_shortcuts(true)
	popup(m.get_popup())


## Botón de acción del menú de abajo (Guardar, Salir, Plano 2D...): misma caja y mismo alto que los demás.
static func boton_menu(texto: String, tip: String, icono: String = "") -> Button:
	var b := Button.new()
	b.text = texto
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	laton(b)
	_compacto(b, icono)
	return b


static func _compacto(b: Button, icono: String) -> void:
	b.custom_minimum_size = Vector2(0, 32)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_constant_override("icon_max_width", 16)
	b.add_theme_constant_override("h_separation", 5)
	for est: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb := b.get_theme_stylebox(est) as StyleBoxFlat
		sb.content_margin_left = 9
		sb.content_margin_right = 9
	if icono != "" and Catalogo.existe(icono):
		b.icon = Catalogo.icono(icono)


## Menú desplegable de la barra (Archivo, Escena...): texto pergamino sin caja, aureola al pasar.
static func menu_boton(m: MenuButton, altura: int = TAM) -> void:
	m.focus_mode = Control.FOCUS_NONE
	m.flat = false
	m.switch_on_hover = true
	m.custom_minimum_size = Vector2(0, altura)
	m.add_theme_font_size_override("font_size", 17)
	var mv := StyleBoxEmpty.new()
	mv.set_content_margin_all(5)
	mv.content_margin_left = 10
	mv.content_margin_right = 10
	var mh := aureola(Color(Estilo.LATON_CLARO, 0.14), Color(Estilo.LATON, 0.5), 1, 0.0, 3)
	var mp := aureola(Color(0, 0, 0, 0.4), Estilo.LATON, 1, 0.0, 3)
	for sbm: StyleBoxFlat in [mh, mp]:
		sbm.content_margin_left = 10
		sbm.content_margin_right = 10
		sbm.content_margin_top = 5
		sbm.content_margin_bottom = 5
	m.add_theme_stylebox_override("normal", mv)
	m.add_theme_stylebox_override("hover", mh)
	m.add_theme_stylebox_override("pressed", mp)
	m.add_theme_stylebox_override("focus", mv)
	m.add_theme_color_override("font_color", Estilo.PERGAMINO)
	m.add_theme_color_override("font_hover_color", Color.WHITE)
	m.add_theme_color_override("font_pressed_color", Estilo.LATON_CLARO)
	m.add_theme_color_override("font_hover_pressed_color", Estilo.LATON_CLARO)
	m.set_disable_shortcuts(true)
	popup(m.get_popup())


## Aspecto de madera y latón de un menú desplegable (y de sus submenús).
static func popup(p: PopupMenu) -> void:
	var f := Estilo.caja_madera()
	f.set_texture_margin_all(3)
	f.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", f)
	p.add_theme_stylebox_override("hover", Estilo.caja(Color(Estilo.VINO, 0.85), Estilo.LATON_OSCURO, 1, 3))
	var l := StyleBoxLine.new()
	l.color = Color(Estilo.LATON_OSCURO, 0.8)
	l.thickness = 1
	p.add_theme_stylebox_override("separator", l)
	p.add_theme_color_override("font_accelerator_color", Estilo.LATON_CLARO)
	p.add_theme_color_override("font_color", Estilo.PERGAMINO)
	p.add_theme_color_override("font_hover_color", Color.WHITE)
	p.add_theme_color_override("font_disabled_color", Color(Estilo.PERGAMINO, 0.4))
	p.add_theme_font_size_override("font_size", 17)
	p.add_theme_constant_override("v_separation", 9)
	p.add_theme_constant_override("h_separation", 14)
	p.add_theme_constant_override("icon_max_width", 22)
	p.add_theme_constant_override("item_start_padding", 6)
	p.add_theme_constant_override("item_end_padding", 6)


## Marco de madera con filete de latón en el borde que da al mapa (`arriba`: el filete va en el borde de arriba, como en la barra inferior).
static func marco(p: PanelContainer, arriba: bool) -> void:
	var m := Estilo.caja_madera()
	m.set_texture_margin_all(0)
	m.set_content_margin_all(5)
	m.content_margin_left = 10
	m.content_margin_right = 10
	if arriba:
		m.content_margin_top = 9
	else:
		m.content_margin_bottom = 9
	p.add_theme_stylebox_override("panel", m)
	var f := Filete.new()
	f.arriba = arriba
	p.add_child(f)
	f.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Línea fina de latón con sombra que se dibuja sobre el borde de una barra.
class Filete extends Control:
	var arriba := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		show_behind_parent = false

	func _draw() -> void:
		var w := size.x
		var y := size.y
		if arriba:
			draw_rect(Rect2(0, 0, w, 1), Color(0, 0, 0, 0.6))
			draw_rect(Rect2(0, 1, w, 2), Estilo.LATON_OSCURO)
			draw_rect(Rect2(0, 3, w, 1), Estilo.LATON)
			draw_rect(Rect2(0, 4, w, 1), Color(Estilo.LATON_CLARO, 0.45))
			draw_rect(Rect2(0, 5, w, 5), Color(0, 0, 0, 0.22))
		else:
			draw_rect(Rect2(0, y - 6, w, 6), Color(0, 0, 0, 0.35))
			draw_rect(Rect2(0, y - 5, w, 1), Estilo.LATON_CLARO)
			draw_rect(Rect2(0, y - 4, w, 2), Estilo.LATON)
			draw_rect(Rect2(0, y - 2, w, 1), Estilo.LATON_OSCURO)
			draw_rect(Rect2(0, y - 1, w, 1), Color(0, 0, 0, 0.6))


## Separador vertical fino de latón.
class Separador extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(8, TAM)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var x := size.x * 0.5
		draw_rect(Rect2(x - 1.0, 5, 1, size.y - 10), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(x, 3, 1, size.y - 6), Estilo.LATON)
		draw_rect(Rect2(x + 1.0, 5, 1, size.y - 10), Color(Estilo.LATON_CLARO, 0.35))
