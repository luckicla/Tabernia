class_name Libreta
extends Control
## La libreta de Tabernia: un cuaderno de verdad con tapa, doble pagina, pliegue, pestanas de secciones, marcapaginas
## y herramientas (texto, pluma, lapiz, goma, formas, casillas, sellos, fotos, relojes). Una para cada jugador
## ("Personal") y otra para el master ("Master", ademas de su personal). Se guarda sola en user://libreta/ y se
## sincroniza con tab_notas cuando hay conexion.
##
## Uso desde main.gd:
##   var v := Libreta.en_ventana(raiz_ui)      # Ventana "libreta" ya creada (barra de ventanas la lista)
##   var lib: Libreta = v.contenido
##   lib.iniciar()                             # toma campana y usuario de Sesion (o iniciar(campana, usuario, es_master, nombre))
##   lib.nota_recibida.connect(...)            # el master te paso una nota
##   v.abrir() / v.alternar()

const D := preload("res://scripts/ui/libreta/libreta_dibujo.gd")
const Datos := preload("res://scripts/ui/libreta/libreta_datos.gd")
const Plant := preload("res://scripts/ui/libreta/libreta_plantillas.gd")
const Hist := preload("res://scripts/ui/libreta/libreta_historial.gd")
const Vista := preload("res://scripts/ui/libreta/pagina_vista.gd")
const Pestanas := preload("res://scripts/ui/libreta/libreta_pestanas.gd")
const Nube := preload("res://scripts/nube.gd")

signal nota_recibida(titulo: String, de: String)
signal libreta_cambiada(nombre: String)
signal guardada

const TINTAS := ["#2b1b0e", "#7a1f22", "#2f4a6b", "#3f5a25", "#8c6d3c", "#a0521e", "#5a3a6b", "#6b6b6b", "#f4ead2"]
const HERRAMIENTAS := [
	["seleccionar", "Mover", "Seleccionar y mover (V). Doble clic en un texto para editarlo. Supr borra."],
	["mano", "Mano", "Arrastrar la página (H). También con el botón central o la rueda."],
	["texto", "Texto", "Escribir un bloque de texto (T)."],
	["pluma", "Pluma", "Pluma de tinta, el trazo cambia con la velocidad (P)."],
	["lapiz", "Lápiz", "Lápiz suave y translúcido (L)."],
	["goma", "Goma", "Goma: recorta trazos y borra formas y casillas (G)."],
	["linea", "Línea", "Línea recta. Mayús = ángulos de 45 grados."],
	["flecha", "Flecha", "Flecha."],
	["rect", "Rectángulo", "Rectángulo. Mayús = cuadrado."],
	["circulo", "Círculo", "Círculo desde el centro."],
	["hex", "Hexágono", "Hexágono desde el centro."],
	["casillas", "Casillas", "Rellenar casillas o hexágonos de la rejilla para dibujar mapas rápidos. Clic derecho borra."],
	["sello", "Sello", "Poner un sello o icono (calavera, puerta, cofre...)."],
	["imagen", "Foto", "Pegar una imagen del portapapeles o de un archivo, con clip de latón."],
	["reloj", "Reloj", "Reloj por segmentos: clic crea o avanza, clic derecho retrocede."],
]
const TECLAS := {KEY_V: "seleccionar", KEY_H: "mano", KEY_T: "texto", KEY_P: "pluma", KEY_L: "lapiz", KEY_G: "goma"}

var datos
var opc := LibretaOpciones.new()
var es_master := false
var libreta_actual := "personal"
var miembros: Array = []                 ## [{id, nombre, rol}]; si esta vacio se piden al servidor
var nombre_yo := "Yo"
var campana := ""
var usuario := ""

var _libros: Dictionary = {}
var _seccion := ""
var _par := 0
var _zoom := 1.0
var _pan := Vector2.ZERO
var _izq
var _der
var _activa
var _libro: Control
var _cubierta: Control
var _clip: Control
var _pliego: Control
var _tabs
var _cinta: Control
var _lbl_paginas: Label
var _lbl_estado: Label
var _lbl_zoom: Label
var _btn_herr := {}
var _btn_formas: MenuButton
var _btn_insertar: MenuButton
var _barra_opc: Control
var _muestras: Array = []
var _ctl := {}
var _capa: Control = null
var _menu_pagina: MenuButton
var _menu_tab: PopupMenu
var _tab_ctx := ""
var _girando := false
var _t_guardar := 0.0
var _sin_guardar := false
var _t_sync := 0.0
var _t_pull := 0.0
var _t_res := 0.0
var _vistas_listas := false
var _libro_tex_cache := {}
var _btn_libros: Dictionary = {}
var _grp: Dictionary = {}


# ------------------------------------------------------------------ ventana
static func en_ventana(raiz: Control = null) -> Ventana:
	if raiz != null:
		Ventana.poner_raiz(raiz)
	var l := Libreta.new()
	var v := Ventana.crear("libreta", "Libreta", l, "libreta")
	v.tam_defecto = Vector2(1180, 740)
	v.tam_min = Vector2(760, 480)
	v.pos_defecto = Vector2(60, 40)
	if "_cuerpo" in v and v._cuerpo != null:
		var sb := Estilo.caja(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0)
		sb.set_content_margin_all(0)
		v._cuerpo.add_theme_stylebox_override("panel", sb)
	l.libreta_cambiada.connect(func(n: String) -> void: v.poner_titulo("Libreta del Master" if n == "master" else "Libreta"))
	v.cerrada.connect(l.guardar_ahora)
	return v


# ------------------------------------------------------------------ construccion
func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	custom_minimum_size = Vector2(700, 440)
	focus_mode = Control.FOCUS_NONE
	opc.cambiada.connect(_al_opcion)
	_construir()
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	t.timeout.connect(_tic)
	add_child(t)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			guardar_ahora())


func _construir() -> void:
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 4
	col.offset_right = -4
	col.offset_top = 4
	col.offset_bottom = -4
	col.add_theme_constant_override("separation", 4)
	add_child(col)

	# barras de herramientas (madera con filo de laton)
	var b1 := _barra_madera()
	col.add_child(b1)
	var f1 := HFlowContainer.new()
	f1.add_theme_constant_override("h_separation", 3)
	f1.add_theme_constant_override("v_separation", 3)
	b1.add_child(f1)
	var grupo := ButtonGroup.new()
	var i := 0
	for h in HERRAMIENTAS:
		if i == 2:
			f1.add_child(_separador())
		var forma := i >= 6 and i <= 14
		if i == 6:
			_btn_formas = _menu_herramientas("Formas", "Línea, flecha, rectángulo, círculo y hexágono", 6, 10)
			f1.add_child(_btn_formas)
		if i == 11:
			_btn_insertar = _menu_herramientas("Insertar", "Casillas de mapa, sellos, fotos y relojes", 11, 14)
			f1.add_child(_btn_insertar)
		i += 1
		var b := Button.new()
		b.visible = not forma
		b.text = str(h[1])
		b.toggle_mode = true
		b.button_group = grupo
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = str(h[2])
		b.custom_minimum_size = Vector2(0, 28)
		b.add_theme_font_size_override("font_size", 14)
		if str(h[0]) == "pluma" and D.textura("pluma") != null:
			var im: Image = D.textura("pluma").get_image()
			if im != null:
				if im.is_compressed():
					im.decompress()
				im.rotate_90(COUNTERCLOCKWISE)
				im.resize(56, 14, Image.INTERPOLATE_LANCZOS)
				b.icon = ImageTexture.create_from_image(im)
		b.pressed.connect(opc.poner.bind("herramienta", str(h[0])))
		f1.add_child(b)
		_btn_herr[str(h[0])] = b
	(_btn_herr["seleccionar"] as Button).button_pressed = true
	f1.add_child(_separador())
	f1.add_child(_boton("Deshacer", "Ctrl+Z", deshacer))
	f1.add_child(_boton("Rehacer", "Ctrl+Y", rehacer))
	f1.add_child(_boton("Buscar", "Buscar en toda la libreta (Ctrl+F)", _dialogo_buscar))

	var b2 := _barra_madera()
	_barra_opc = b2
	col.add_child(b2)
	var f2 := HFlowContainer.new()
	f2.add_theme_constant_override("h_separation", 5)
	f2.add_theme_constant_override("v_separation", 3)
	b2.add_child(f2)
	_grp["tinta"] = []
	var et := _etq("Tinta")
	f2.add_child(et)
	_grp["tinta"].append(et)
	for c in TINTAS:
		var m := _muestra(str(c))
		f2.add_child(m)
		_muestras.append(m)
		_grp["tinta"].append(m)
	var cp := ColorPickerButton.new()
	cp.custom_minimum_size = Vector2(30, 26)
	cp.color = Color(opc.color)
	cp.edit_alpha = false
	cp.tooltip_text = "Otro color"
	cp.color_changed.connect(func(c: Color) -> void: opc.poner("color", "#" + c.to_html(false)))
	f2.add_child(cp)
	_grp["tinta"].append(cp)
	_ctl["picker"] = cp
	_grp["grosor"] = [_poner_en(f2, _separador()), _poner_en(f2, _etq("Grosor")), _poner_en(f2, _deslizador("grosor", 1.0, 24.0, 0.5, 80))]
	_grp["opacidad"] = [_poner_en(f2, _etq("Opacidad")), _poner_en(f2, _deslizador("opacidad", 0.1, 1.0, 0.05, 70))]
	var gt: Array = [_poner_en(f2, _separador()), _poner_en(f2, _etq("Texto")), _poner_en(f2, _deslizador("tam_texto", 12.0, 44.0, 1.0, 70))]
	for e in [["negrita", "N", "Negrita"], ["cursiva", "K", "Cursiva"]]:
		gt.append(_poner_en(f2, _conmutador(str(e[0]), str(e[1]), str(e[2]))))
	var grupo_e := ButtonGroup.new()
	for e in [["normal", "Texto"], ["titulo", "Título"], ["subtitulo", "Subt."], ["lista", "Lista"], ["numerada", "1. 2."]]:
		var b := Button.new()
		b.text = str(e[1])
		b.toggle_mode = true
		b.button_group = grupo_e
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 26)
		b.add_theme_font_size_override("font_size", 13)
		b.tooltip_text = "Estilo del bloque de texto: " + str(e[1])
		b.pressed.connect(opc.poner.bind("estilo", str(e[0])))
		if str(e[0]) == "normal":
			b.button_pressed = true
		gt.append(_poner_en(f2, b))
		_ctl["estilo_" + str(e[0])] = b
	_grp["texto"] = gt
	_grp["relleno"] = [_poner_en(f2, _check("relleno", "Relleno", "Rellenar las formas"))]
	_grp["iman"] = [_poner_en(f2, _check("iman", "Imán", "Pegar a la cuadrícula o a los hexágonos"))]
	var bs := Button.new()
	bs.text = "Sello: " + Catalogo.nombre(opc.sello).get_slice(" (", 0)
	bs.focus_mode = Control.FOCUS_NONE
	bs.custom_minimum_size = Vector2(0, 26)
	bs.add_theme_font_size_override("font_size", 13)
	bs.tooltip_text = "Elegir el sello o icono"
	bs.pressed.connect(_dialogo_sellos)
	f2.add_child(bs)
	_ctl["sello"] = bs
	_grp["sello"] = [bs]
	var ob := OptionButton.new()
	for n in [4, 6, 8, 10, 12]:
		ob.add_item("Reloj de %d" % n, n)
	ob.select(1)
	ob.focus_mode = Control.FOCUS_NONE
	ob.add_theme_font_size_override("font_size", 13)
	ob.item_selected.connect(func(ix: int) -> void: opc.poner("reloj_n", ob.get_item_id(ix)))
	f2.add_child(ob)
	_grp["reloj"] = [ob]
	_visibilidad_opciones()

	# el libro
	_libro = Control.new()
	_libro.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_libro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_libro.clip_contents = false
	col.add_child(_libro)
	_construir_libro()

	# pie
	var pie := _barra_madera()
	col.add_child(pie)
	var fp := HFlowContainer.new()
	fp.add_theme_constant_override("h_separation", 4)
	fp.add_theme_constant_override("v_separation", 3)
	pie.add_child(fp)
	if true:
		var bl := HBoxContainer.new()
		bl.add_theme_constant_override("separation", 2)
		fp.add_child(bl)
		_ctl["libros"] = bl
	fp.add_child(_boton("◄", "Página anterior (Re Pág)", func() -> void: pasar(-1)))
	_lbl_paginas = _etq("")
	_lbl_paginas.custom_minimum_size.x = 118
	_lbl_paginas.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fp.add_child(_lbl_paginas)
	fp.add_child(_boton("►", "Página siguiente (Av Pág)", func() -> void: pasar(1)))
	fp.add_child(_separador())
	fp.add_child(_boton("Nueva", "Añadir una página a esta sección", _dialogo_nueva_pagina))
	fp.add_child(_separador())
	fp.add_child(_separador())
	fp.add_child(_boton("-", "Alejar (Ctrl + rueda)", func() -> void: zoom_en(Vector2.INF, 1.0 / 1.2)))
	_lbl_zoom = _etq("100%")
	_lbl_zoom.custom_minimum_size.x = 46
	_lbl_zoom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fp.add_child(_lbl_zoom)
	fp.add_child(_boton("+", "Acercar", func() -> void: zoom_en(Vector2.INF, 1.2)))
	fp.add_child(_boton("Ajustar", "Ver la doble página entera", func() -> void:
		_zoom = 1.0
		_pan = Vector2.ZERO
		_transformar()))
	fp.add_child(_separador())
	_menu_pagina = MenuButton.new()
	_menu_pagina.text = "Páginas"
	_menu_pagina.flat = false
	_menu_pagina.focus_mode = Control.FOCUS_NONE
	_menu_pagina.add_theme_font_size_override("font_size", 14)
	_menu_pagina.get_popup().about_to_popup.connect(_rellenar_menu_pagina)
	_menu_pagina.get_popup().id_pressed.connect(_al_menu_pagina)
	fp.add_child(_menu_pagina)
	_lbl_estado = _etq("")
	_lbl_estado.add_theme_color_override("font_color", Estilo.LATON_CLARO)
	_lbl_estado.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_estado.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_estado.custom_minimum_size.x = 110
	fp.add_child(_lbl_estado)

	_menu_tab = PopupMenu.new()
	_menu_tab.id_pressed.connect(_al_menu_tab)
	add_child(_menu_tab)


func _menu_herramientas(titulo: String, tip: String, desde: int, hasta: int) -> MenuButton:
	var mb := MenuButton.new()
	mb.text = titulo
	mb.flat = false
	mb.set_meta("titulo", titulo)
	mb.set_meta("rango", [desde, hasta])
	mb.focus_mode = Control.FOCUS_NONE
	mb.tooltip_text = tip
	mb.custom_minimum_size = Vector2(0, 28)
	mb.add_theme_font_size_override("font_size", 14)
	var pm := mb.get_popup()
	for j in range(desde, hasta + 1):
		pm.add_item(str(HERRAMIENTAS[j][1]), j)
	pm.id_pressed.connect(func(id: int) -> void: elegir_herramienta(str(HERRAMIENTAS[id][0])))
	return mb


func _poner_en(cont: Control, c: Control) -> Control:
	cont.add_child(c)
	return c


## Solo se ven los ajustes que sirven a la herramienta elegida.
func _visibilidad_opciones() -> void:
	var h := opc.herramienta
	var formas := h in ["linea", "flecha", "rect", "circulo", "hex"]
	var dibujo := formas or h in ["pluma", "lapiz"]
	var ver := {
		"tinta": h not in ["goma", "mano", "imagen"],
		"grosor": dibujo or h == "goma",
		"opacidad": dibujo,
		"texto": h in ["texto", "seleccionar"],
		"relleno": h in ["rect", "circulo", "hex", "seleccionar"],
		"iman": formas or h in ["casillas", "sello", "reloj", "seleccionar"],
		"sello": h == "sello",
		"reloj": h == "reloj",
	}
	var alguno := false
	for k in _grp:
		var v: bool = bool(ver.get(k, true))
		alguno = alguno or v
		for c in _grp[k]:
			(c as Control).visible = v
	if _barra_opc != null:
		_barra_opc.visible = alguno
	_marcar_formas()


func _barra_madera() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := Estilo.caja_madera()
	sb.set_content_margin_all(4)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _separador() -> Control:
	var s := VSeparator.new()
	s.custom_minimum_size = Vector2(8, 24)
	return s


func _etq(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_color_override("font_color", Estilo.LATON_CLARO)
	l.add_theme_font_override("font", Estilo.fuente_versalitas)
	l.add_theme_font_size_override("font_size", 14)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return Estilo.sombrear(l)


func _boton(t: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 28)
	b.add_theme_font_size_override("font_size", 14)
	b.pressed.connect(cb)
	return b


func _muestra(color: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(22, 22)
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "Tinta " + color
	b.set_meta("color", color)
	b.add_theme_stylebox_override("normal", _caja_muestra(color, false))
	b.add_theme_stylebox_override("hover", _caja_muestra(color, true))
	b.add_theme_stylebox_override("pressed", _caja_muestra(color, true))
	b.pressed.connect(func() -> void: opc.poner("color", color))
	return b


func _caja_muestra(color: String, marcada: bool) -> StyleBoxFlat:
	var sb := Estilo.caja(Color(color), Estilo.PERGAMINO_CLARO if marcada else Estilo.LATON_OSCURO.darkened(0.4), 3 if marcada else 1, 3)
	sb.set_content_margin_all(0)
	return sb


func _deslizador(clave: String, mn: float, mx: float, paso: float, ancho: int) -> HSlider:
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = paso
	s.value = float(opc.get(clave))
	s.custom_minimum_size = Vector2(ancho, 22)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	s.value_changed.connect(func(v: float) -> void:
		opc.poner(clave, int(v) if clave == "tam_texto" else v))
	_ctl[clave] = s
	return s


func _conmutador(clave: String, texto: String, tip: String) -> Button:
	var b := Button.new()
	b.text = texto
	b.toggle_mode = true
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(26, 26)
	b.add_theme_font_size_override("font_size", 14)
	b.toggled.connect(func(on: bool) -> void: opc.poner(clave, on))
	_ctl[clave] = b
	return b


func _check(clave: String, texto: String, tip: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = texto
	c.tooltip_text = tip
	c.focus_mode = Control.FOCUS_NONE
	c.button_pressed = bool(opc.get(clave))
	c.add_theme_color_override("font_color", Estilo.LATON_CLARO)
	c.add_theme_color_override("font_pressed_color", Estilo.LATON_CLARO)
	c.add_theme_color_override("font_hover_color", Estilo.LATON_CLARO)
	c.add_theme_color_override("font_hover_pressed_color", Estilo.LATON_CLARO)
	c.add_theme_font_size_override("font_size", 13)
	c.toggled.connect(func(on: bool) -> void: opc.poner(clave, on))
	_ctl[clave] = c
	return c


# ------------------------------------------------------------------ el libro
func _construir_libro() -> void:
	_cubierta = Control.new()
	_cubierta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cubierta.draw.connect(_dibujar_cubierta)
	_libro.add_child(_cubierta)
	_clip = Control.new()
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_PASS
	_libro.add_child(_clip)
	_pliego = Control.new()
	_pliego.size = Vector2(D.PW * 2.0, D.PH)
	_pliego.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pliego.draw.connect(_dibujar_pliego)
	_clip.add_child(_pliego)
	_izq = Vista.new()
	_izq.opc = opc
	_izq.position = Vector2.ZERO
	_der = Vista.new()
	_der.opc = opc
	_der.position = Vector2(D.PW, 0)
	for v in [_izq, _der]:
		_pliego.add_child(v)
		v.cambiado.connect(_al_cambiar_pagina)
		v.activada.connect(func(x) -> void: _activa = x)
		v.pedir_zoom.connect(func(f: float, p: Vector2) -> void: zoom_en(p, f))
		v.pedir_pan.connect(_panear)
		v.pedir_imagen.connect(_pedir_imagen)
		v.pedir_nueva_pagina.connect(func(_l: String) -> void: _nueva_pagina("lisa", ""))
		v.pedir_copiar.connect(_copiar_recibida)
	_izq.lado = "izq"
	_der.lado = "der"
	_activa = _izq
	_tabs = Pestanas.new()
	_tabs.libreta = self
	_libro.add_child(_tabs)
	_cinta = Control.new()
	_cinta.mouse_filter = Control.MOUSE_FILTER_STOP
	_cinta.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_cinta.tooltip_text = "Marcapáginas: volver a la página marcada"
	_cinta.draw.connect(_dibujar_cinta)
	_cinta.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			ir_a_marcapaginas())
	_libro.add_child(_cinta)
	_libro.resized.connect(_recolocar)
	_clip.gui_input.connect(_al_clip)


func _libro_rects() -> Dictionary:
	## La tapa abraza la doble pagina (con la pagina entera a la vista) y se centra; las pestanas cuelgan de su borde derecho.
	var W := _libro.size.x
	var H := _libro.size.y
	var avail := Rect2(4, 4, maxf(120.0, W - 8.0 - 48.0), maxf(120.0, H - 8.0))
	var pad := clampf(minf(avail.size.x, avail.size.y) * 0.05, 16.0, 34.0)
	var s0 := maxf(0.2, minf((avail.size.x - pad * 2.0) / (D.PW * 2.0), (avail.size.y - pad * 2.0) / D.PH))
	var tam := Vector2(D.PW * 2.0, D.PH) * s0
	var pag := Rect2(avail.get_center() - tam * 0.5, tam)
	return {"cubierta": pag.grow(pad), "paginas": pag, "fit": s0}


func _recolocar() -> void:
	if _libro == null:
		return
	var r := _libro_rects()
	_cubierta.position = Vector2.ZERO
	_cubierta.size = _libro.size
	var cl := (r["cubierta"] as Rect2).grow(-8.0)
	_clip.position = cl.position
	_clip.size = cl.size
	var cub: Rect2 = r["cubierta"]
	_tabs.position = Vector2(cub.end.x - 4.0, maxf(0.0, cub.position.y + 10.0))
	_tabs.size = Vector2(minf(50.0, _libro.size.x - cub.end.x + 4.0), minf(_libro.size.y - _tabs.position.y, cub.size.y - 20.0))
	_tabs.queue_redraw()
	_transformar()
	_cubierta.queue_redraw()


func _fit() -> float:
	return float(_libro_rects()["fit"])


func _transformar() -> void:
	if _pliego == null:
		return
	var r: Rect2 = _libro_rects()["paginas"]
	var s := _fit() * _zoom
	_pliego.scale = Vector2(s, s)
	var tam := Vector2(D.PW * 2.0, D.PH) * s
	var libre := tam - r.size
	for k in 2:
		if libre[k] <= 0.0:
			_pan[k] = 0.0
		else:
			_pan[k] = clampf(_pan[k], -libre[k] * 0.5 - 30.0, libre[k] * 0.5 + 30.0)
	var centro := r.get_center() - _clip.position + _pan
	_pliego.position = centro - tam * 0.5
	if _lbl_zoom != null:
		_lbl_zoom.text = "%d%%" % int(round(_zoom * 100.0))
	_t_res = 0.3
	var rp: Rect2 = _libro_rects()["paginas"]
	var cw := clampf(rp.size.y * 0.04, 16.0, 26.0)
	_cinta.size = Vector2(cw, cw * 7.0)
	_cinta.position = Vector2(rp.get_center().x + 6.0, rp.position.y - 20.0)
	_cinta.visible = datos != null and datos.marcapaginas != ""
	_cinta.queue_redraw()


func zoom_en(punto_global: Vector2, factor: float) -> void:
	var antes := _zoom
	_zoom = clampf(_zoom * factor, 0.6, 3.5)
	if is_equal_approx(antes, _zoom):
		return
	if punto_global != Vector2.INF:
		var local: Vector2 = _pliego.get_global_transform().affine_inverse() * punto_global
		_transformar()
		var despues: Vector2 = _pliego.get_global_transform() * local
		_pan += punto_global - despues
	_transformar()


func _panear(delta: Vector2) -> void:
	_pan += delta
	_transformar()


func _al_clip(ev: InputEvent) -> void:
	# la rueda y el boton central tambien funcionan sobre el fondo del cuaderno
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
		var b := ev as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_en(b.global_position, 1.12) if b.ctrl_pressed else _panear(Vector2(0, 70))
		elif b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_en(b.global_position, 1.0 / 1.12) if b.ctrl_pressed else _panear(Vector2(0, -70))


func _madera_cruda() -> Texture2D:
	if not _libro_tex_cache.has("madera"):
		_libro_tex_cache["madera"] = load("res://arte/ui/ui_textura_madera.webp")
	return _libro_tex_cache["madera"]


func _dibujar_cubierta() -> void:
	var r: Rect2 = _libro_rects()["cubierta"]
	var master := libreta_actual == "master"
	# la mesa de madera oscura sobre la que reposa el cuaderno
	_cubierta.draw_texture_rect(_madera_cruda(), Rect2(Vector2.ZERO, _libro.size), true, Color(0.3, 0.24, 0.19))
	var tex := D.textura("tapa_cuero_master" if master else "tapa_cuero")
	_cubierta.draw_rect(Rect2(r.position + Vector2(6, 9), r.size), Color(0, 0, 0, 0.4))
	if tex != null:
		_cubierta.draw_texture_rect(tex, r, false)
	else:
		var tint := Color(0.78, 0.42, 0.3) if not master else Color(0.62, 0.24, 0.26)
		_cubierta.draw_texture_rect(_madera_cruda(), r, true, tint)
		_cubierta.draw_rect(r, Estilo.LATON_OSCURO.darkened(0.3), false, 2.0)
		_cubierta.draw_rect(r.grow(-7.0), Color(Estilo.LATON, 0.4), false, 1.0)
	var lomo := D.textura("lomo")
	var pag: Rect2 = _libro_rects()["paginas"]
	var fondo := D.textura("doble_pagina_fondo")
	if fondo != null:
		_cubierta.draw_texture_rect(fondo, pag.grow(8.0), false)
	else:
		_cubierta.draw_rect(pag.grow(6.0), Color(0.1, 0.06, 0.03, 0.85))
	if lomo != null:
		_cubierta.draw_texture_rect(lomo, Rect2(pag.get_center().x - 16.0, r.position.y, 32.0, r.size.y), false)
	# una mancha de tinta que cae de la tapa a la mesa
	var mancha := D.textura("mancha_tinta")
	if mancha != null:
		var lado := clampf(r.size.y * 0.15, 56.0, 110.0)
		_cubierta.draw_texture_rect_region(mancha, Rect2(r.position.x - lado * 0.45, r.end.y - lado * 0.7, lado, lado), Rect2(0, 0, 256, 256), Color(1, 1, 1, 0.85))


func _dibujar_pliego() -> void:
	# grosor del papel a los lados (varias hojas)
	for i in 5:
		var d := float(i) * 1.6
		var col := Color("d9c9a2") if i % 2 == 0 else Color("b9a57a")
		_pliego.draw_rect(Rect2(-d - 2.0, d + 3.0, D.PW + d, D.PH), Color(0, 0, 0, 0.08))
		_pliego.draw_rect(Rect2(-d - 1.0, d + 1.0, D.PW + d, D.PH), col)
		_pliego.draw_rect(Rect2(D.PW, d + 1.0, D.PW + d + 1.0, D.PH), col)
	_pliego.draw_rect(Rect2(0, 0, D.PW * 2.0, D.PH), Color("cdb98f"))


func _dibujar_cinta() -> void:
	var tex := D.textura("cinta_marcapaginas")
	if tex != null:
		_cinta.draw_texture_rect(tex, Rect2(Vector2.ZERO, _cinta.size), false)
		return
	var w := _cinta.size.x
	var h := _cinta.size.y
	_cinta.draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(w * 0.5, h - 12.0), Vector2(0, h)]), Estilo.VINO)
	_cinta.draw_line(Vector2(w * 0.5, 0), Vector2(w * 0.5, h - 14.0), Color(1, 1, 1, 0.12), 1.0)


# ------------------------------------------------------------------ datos e inicio
func iniciar(campana_: String = "", usuario_: String = "", master: Variant = null, nombre: String = "") -> void:
	campana = campana_ if campana_ != "" else str(Sesion.campana.get("id", "demo"))
	usuario = usuario_ if usuario_ != "" else str(Sesion.usuario.get("id", "yo"))
	es_master = Sesion.es_master() if master == null else bool(master)
	nombre_yo = nombre if nombre != "" else str(Sesion.usuario.get("nombre", "Yo"))
	_libros = {}
	_btn_libros = {}
	var caja: Control = _ctl["libros"]
	for c in caja.get_children():
		c.queue_free()
	if es_master:
		var g := ButtonGroup.new()
		for e in [["master", "Libreta Master"], ["personal", "Mi libreta"]]:
			var b := Button.new()
			b.text = str(e[1])
			b.toggle_mode = true
			b.button_group = g
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(0, 28)
			b.add_theme_font_size_override("font_size", 14)
			b.pressed.connect(func() -> void: cambiar_libreta(str(e[0])))
			caja.add_child(b)
			_btn_libros[str(e[0])] = b
		caja.add_child(_separador())
	_abrir_libro("master" if es_master else "personal")
	if es_master:
		(_btn_libros["master"] as Button).button_pressed = true
	_cargar_miembros()
	sincronizar_ya()


func _abrir_libro(nombre: String) -> void:
	libreta_actual = nombre
	if not _libros.has(nombre):
		var d = Datos.abrir(campana, usuario, nombre, nombre_yo)
		d.nombres = _mapa_nombres()
		d.estado_cambiado.connect(_al_estado)
		d.nota_recibida.connect(_al_nota_recibida)
		d.remoto_cambiado.connect(_al_remoto)
		_libros[nombre] = d
	datos = _libros[nombre]
	_seccion = str(datos.ult_seccion)
	if datos.indice_seccion(_seccion) < 0 and _seccion != "__recibidas":
		_seccion = str(datos.secciones[0]["id"]) if not datos.secciones.is_empty() else ""
	_par = datos.ult_par
	_zoom = 1.0
	_pan = Vector2.ZERO
	libreta_cambiada.emit(nombre)
	_al_estado(datos.estado)
	_cubierta.queue_redraw()
	_mostrar(false)


func cambiar_libreta(nombre: String) -> void:
	if _btn_libros.has(nombre):
		(_btn_libros[nombre] as Button).button_pressed = true
	if nombre == libreta_actual or (nombre == "master" and not es_master):
		return
	guardar_ahora()
	_abrir_libro(nombre)
	Sonido.tocar("pergamino")


func _mapa_nombres() -> Dictionary:
	var m := {}
	for x in miembros:
		m[str(x["id"])] = str(x["nombre"])
	return m


func _cargar_miembros() -> void:
	if not miembros.is_empty():
		return
	if Sesion.demo or not Datos.hay_red():
		miembros = [{"id": "j1", "nombre": "Lira", "rol": "jugador"}, {"id": "j2", "nombre": "Brom", "rol": "jugador"}, {"id": usuario, "nombre": nombre_yo, "rol": "master" if es_master else "jugador"}]
		return
	var r = await Sesion.rpc_sb("tab_libreta_miembros", {"p_campana": campana})
	if typeof(r) == TYPE_ARRAY:
		for x in r:
			miembros.append({"id": str(x["usuario"]), "nombre": str(x["nombre"]), "rol": str(x["rol"])})
		for d in _libros.values():
			d.nombres = _mapa_nombres()


func _otros() -> Array:
	var r: Array = []
	for m in miembros:
		if str(m["id"]) != usuario:
			r.append(m)
	return r


# ------------------------------------------------------------------ mostrar
func _secciones_vistas() -> Array:
	var r: Array = datos.secciones.duplicate()
	if not datos.recibidas.is_empty():
		r.append({"id": "__recibidas", "nombre": "Recibidas", "color": "#6b3a3a"})
	return r


func _mostrar(_animado: bool = true) -> void:
	if datos == null or _izq == null:
		return
	var lista: Array = datos.paginas_de(_seccion)
	var pares := maxi(1, int(ceil(lista.size() / 2.0)))
	_par = clampi(_par, 0, pares - 1)
	_poner_vista(_izq, lista, _par * 2, "izq")
	_poner_vista(_der, lista, _par * 2 + 1, "der")
	datos.ult_seccion = _seccion
	datos.ult_par = _par
	var n := lista.size()
	_lbl_paginas.text = "Páginas %d-%d de %d" % [_par * 2 + 1, mini(_par * 2 + 2, maxi(n, 1)), n] if n > 0 else "Sin páginas"
	_tabs.queue_redraw()
	_transformar()
	_activa = _izq if not (lista.size() > _par * 2) else _izq
	# las notas recibidas se marcan como vistas al verlas
	if _seccion == "__recibidas":
		for p in [_izq.pagina, _der.pagina]:
			if not p.is_empty() and not datos.visto.has(str(p["id"])):
				datos.visto[str(p["id"])] = true
				_sin_guardar = true


func _poner_vista(v, lista: Array, idx: int, lado: String) -> void:
	var p: Dictionary = lista[idx] if idx < lista.size() else {}
	var lectura := _seccion == "__recibidas"
	var marca: bool = not p.is_empty() and str(p["id"]) == datos.marcapaginas
	v.opc = opc
	v.etiqueta_autor = ""
	if lectura and not p.is_empty():
		v.etiqueta_autor = "Nota de %s (solo lectura)" % str(datos.nombres.get(str(p.get("autor", "")), "otro jugador"))
	v.asignar(p, lado, lectura, idx + 1 if not p.is_empty() else 0, marca)
	v.scale = Vector2.ONE
	v.modulate.a = 1.0


func _pagina_activa() -> Dictionary:
	if _activa != null and not _activa.pagina.is_empty():
		return _activa.pagina
	if not _izq.pagina.is_empty():
		return _izq.pagina
	return _der.pagina


func ir_a_seccion(id: String) -> void:
	if id == _seccion:
		return
	var vistas := _secciones_vistas()
	var ia := _indice_en(vistas, _seccion)
	var ib := _indice_en(vistas, id)
	_seccion = id
	_par = 0
	_animar_cambio(1 if ib > ia else -1)


func _indice_en(vistas: Array, id: String) -> int:
	for i in vistas.size():
		if str(vistas[i]["id"]) == id:
			return i
	return 0


func ir_a_pagina(id: String) -> void:
	var p: Dictionary = datos.buscar_pagina(id)
	if p.is_empty():
		return
	var sid := str(p["seccion"])
	var lista: Array = datos.paginas_de(sid)
	var i := lista.find(p)
	if i < 0:
		return
	var cambio_sec := sid != _seccion
	_seccion = sid
	_par = i / 2
	_animar_cambio(1 if cambio_sec else 0)


func ir_a_marcapaginas() -> void:
	if datos.marcapaginas != "":
		ir_a_pagina(datos.marcapaginas)


func pasar(dir: int) -> void:
	if _girando or datos == null:
		return
	var lista: Array = datos.paginas_de(_seccion)
	var pares := maxi(1, int(ceil(lista.size() / 2.0)))
	var nuevo := _par + dir
	if nuevo >= 0 and nuevo < pares:
		_par = nuevo
		_animar_cambio(dir)
		return
	var vistas := _secciones_vistas()
	var i := _indice_en(vistas, _seccion) + dir
	if i < 0 or i >= vistas.size():
		return
	_seccion = str(vistas[i]["id"])
	var l2: Array = datos.paginas_de(_seccion)
	_par = 0 if dir > 0 else maxi(0, int(ceil(l2.size() / 2.0)) - 1)
	_animar_cambio(dir)


## Pasa la pagina con una animacion rapida (la hoja se pliega sobre el lomo) y el sonido del pergamino.
func _animar_cambio(dir: int) -> void:
	_cerrar_edicion()
	if dir == 0 or not is_visible_in_tree():
		_mostrar(false)
		return
	_girando = true
	Sonido.tocar("pergamino")
	var saliente = _der if dir > 0 else _izq
	var entrante = _izq if dir > 0 else _der
	saliente.pivot_offset = Vector2(0.0 if dir > 0 else D.PW, D.PH * 0.5)
	entrante.pivot_offset = Vector2(D.PW if dir > 0 else 0.0, D.PH * 0.5)
	var t := create_tween()
	t.tween_property(saliente, "scale:x", 0.0, 0.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		_mostrar(false)
		entrante.scale.x = 0.0
		saliente.scale.x = 1.0
		saliente.modulate.a = 0.0)
	t.tween_property(entrante, "scale:x", 1.0, 0.11).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(saliente, "modulate:a", 1.0, 0.11)
	t.tween_callback(func() -> void:
		_girando = false
		_izq.scale = Vector2.ONE
		_der.scale = Vector2.ONE)


func _tic() -> void:
	if datos == null:
		return
	_t_guardar += 1.0
	_t_sync += 1.0
	_t_pull += 1.0
	if _t_res > 0.0:
		_t_res -= 1.0
		if _t_res <= 0.0:
			var s := _fit() * _zoom * get_viewport().get_final_transform().get_scale().x
			_izq.ajustar_resolucion(s)
			_der.ajustar_resolucion(s)
	if _sin_guardar and _t_guardar >= 3.0:
		guardar_ahora()
	if Datos.hay_red() and (datos.sucio and _t_sync >= 8.0 or _t_pull >= 30.0) and is_visible_in_tree():
		sincronizar_ya()


# ------------------------------------------------------------------ guardar
func _al_cambiar_pagina(p: Dictionary) -> void:
	datos.marcar_sucia(p)
	_sin_guardar = true
	_t_guardar = 0.0 if _t_guardar > 3.0 else _t_guardar
	_al_estado("pendiente")


func guardar_ahora() -> void:
	if datos == null:
		return
	for v in [_izq, _der]:
		if v != null and v.editando():
			v._cerrar_editor()
	for d in _libros.values():
		d.guardar_local()
	_sin_guardar = false
	_t_guardar = 0.0
	guardada.emit()
	if datos.estado == "pendiente" or datos.estado == "local":
		_al_estado(datos.estado if datos.estado != "pendiente" else "local")


func sincronizar_ya() -> void:
	_t_sync = 0.0
	_t_pull = 0.0
	if datos == null or not Datos.hay_red():
		return
	guardar_ahora()
	var ok: bool = await datos.sincronizar()
	if ok and is_instance_valid(self):
		_mostrar_si_libre()


func _mostrar_si_libre() -> void:
	if not (_izq.editando() or _der.editando()):
		pass


func _al_remoto() -> void:
	if not is_instance_valid(self) or _girando:
		return
	if datos.indice_seccion(_seccion) < 0 and _seccion != "__recibidas":
		_seccion = str(datos.secciones[0]["id"]) if not datos.secciones.is_empty() else ""
	if not (_izq.editando() or _der.editando()):
		_mostrar(false)
	_tabs.queue_redraw()


func _al_nota_recibida(p: Dictionary) -> void:
	var de := str(datos.nombres.get(str(p.get("autor", "")), "el Master"))
	nota_recibida.emit(str(p.get("titulo", "Nota")), de)
	_tabs.queue_redraw()


func _al_estado(e: String) -> void:
	if _lbl_estado == null:
		return
	match e:
		"ok":
			_lbl_estado.text = "Guardado y sincronizado"
		"sincronizando":
			_lbl_estado.text = "Sincronizando..."
		"sin_conexion":
			_lbl_estado.text = "Sin conexión: se subirá al volver"
		"pendiente":
			_lbl_estado.text = "Guardando..."
		_:
			_lbl_estado.text = "Guardado en este equipo" if not Datos.hay_red() else "Guardado"


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if datos != null:
			for d in _libros.values():
				d.guardar_local()


func _exit_tree() -> void:
	if datos != null:
		for d in _libros.values():
			d.guardar_local()


# ------------------------------------------------------------------ opciones y herramientas
func _al_opcion(clave: String) -> void:
	match clave:
		"herramienta":
			_visibilidad_opciones()
			if opc.herramienta == "casillas" and opc.color == TINTAS[0]:
				opc.color = "#3b6b66"
				_marcar_muestras()
			_izq.opciones_cambiadas(clave)
			_der.opciones_cambiadas(clave)
			return
		"color":
			_marcar_muestras()
		"sello":
			var bs: Button = _ctl["sello"]
			bs.text = "Sello: " + Catalogo.nombre(opc.sello).get_slice(" (", 0)
	for v in [_izq, _der]:
		if v != null:
			v.opciones_cambiadas(clave)


func _marcar_muestras() -> void:
	for m in _muestras:
		var c := str(m.get_meta("color"))
		var on := c == opc.color
		m.add_theme_stylebox_override("normal", _caja_muestra(c, on))
	var cp: ColorPickerButton = _ctl["picker"]
	if cp.color.to_html(false) != opc.color.trim_prefix("#"):
		cp.color = Color(opc.color)


func _marcar_formas() -> void:
	var h := opc.herramienta
	for mb in [_btn_formas, _btn_insertar]:
		if mb == null:
			continue
		var rango: Array = mb.get_meta("rango")
		var nombre := ""
		for j in range(int(rango[0]), int(rango[1]) + 1):
			if str(HERRAMIENTAS[j][0]) == h:
				nombre = str(HERRAMIENTAS[j][1])
		mb.text = (str(mb.get_meta("titulo")) + ": " + nombre) if nombre != "" else str(mb.get_meta("titulo"))
		if nombre != "":
			mb.add_theme_stylebox_override("normal", (_btn_herr["seleccionar"] as Button).get_theme_stylebox("pressed"))
		else:
			mb.remove_theme_stylebox_override("normal")


func elegir_herramienta(h: String) -> void:
	if _btn_herr.has(h):
		(_btn_herr[h] as Button).button_pressed = true
		opc.poner("herramienta", h)


func deshacer() -> void:
	if _activa != null and _activa.deshacer():
		return
	for v in [_izq, _der]:
		if v != _activa and v.deshacer():
			return


func rehacer() -> void:
	if _activa != null and _activa.rehacer():
		return
	for v in [_izq, _der]:
		if v != _activa and v.rehacer():
			return


func _cerrar_edicion() -> void:
	for v in [_izq, _der]:
		if v != null and v.editando():
			v._cerrar_editor()


func _unhandled_key_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or not (ev as InputEventKey).pressed or not is_visible_in_tree():
		return
	var k := ev as InputEventKey
	var foco := get_viewport().gui_get_focus_owner()
	var mio := foco != null and is_ancestor_of(foco)
	if _capa != null:
		if k.keycode == KEY_ESCAPE:
			_cerrar_dialogo()
			get_viewport().set_input_as_handled()
		return
	if not mio:
		return
	if k.ctrl_pressed:
		match k.keycode:
			KEY_Z:
				if k.shift_pressed:
					rehacer()
				else:
					deshacer()
			KEY_Y:
				rehacer()
			KEY_F:
				_dialogo_buscar()
			KEY_V:
				_pegar_portapapeles()
			KEY_S:
				guardar_ahora()
			_:
				return
		get_viewport().set_input_as_handled()
		return
	match k.keycode:
		KEY_PAGEUP:
			pasar(-1)
		KEY_PAGEDOWN:
			pasar(1)
		_:
			if TECLAS.has(k.keycode) and not k.alt_pressed:
				elegir_herramienta(str(TECLAS[k.keycode]))
			else:
				return
	get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ dialogos (hojas de pergamino sobre el cuaderno)
func _dialogo(titulo: String, cuerpo: Control, botones: Array, ancho: int = 440) -> void:
	_cerrar_dialogo()
	_cerrar_edicion()
	_capa = Control.new()
	_capa.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_capa.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_capa)
	var velo := ColorRect.new()
	velo.color = Color(0, 0, 0, 0.5)
	velo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	velo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capa.add_child(velo)
	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_capa.add_child(centro)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = ancho
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	centro.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	v.add_child(Estilo.titulo(titulo, 26))
	v.add_child(cuerpo)
	if not botones.is_empty():
		var h := HBoxContainer.new()
		h.alignment = BoxContainer.ALIGNMENT_END
		h.add_theme_constant_override("separation", 6)
		v.add_child(h)
		for bt in botones:
			var b := Button.new()
			b.text = str(bt[0])
			b.focus_mode = Control.FOCUS_NONE
			var cb: Callable = bt[1]
			var cierra: bool = bt[2]
			b.pressed.connect(func() -> void:
				if cierra:
					_cerrar_dialogo()
				if cb.is_valid():
					cb.call())
			h.add_child(b)
	_capa.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			_cerrar_dialogo())


func _cerrar_dialogo() -> void:
	if _capa != null:
		_capa.queue_free()
		_capa = null


func _dialogo_texto(titulo: String, valor: String, ok: String, cb: Callable, etiqueta: String = "") -> void:
	var le := LineEdit.new()
	le.text = valor
	le.placeholder_text = etiqueta
	le.custom_minimum_size.y = 32
	var aceptar := func() -> void:
		var t := le.text.strip_edges()
		if t != "":
			_cerrar_dialogo()
			cb.call(t)
	le.text_submitted.connect(func(_t: String) -> void: aceptar.call())
	_dialogo(titulo, le, [[ok, aceptar, false], ["Cancelar", Callable(), true]])
	le.grab_focus()
	le.select_all()


func _mensaje(titulo: String, texto: String) -> void:
	var l := Label.new()
	l.text = texto
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 380
	_dialogo(titulo, l, [["Vale", Callable(), true]])


# ------------------------------------------------------------------ secciones
func _dialogo_nueva_seccion() -> void:
	_dialogo_texto("Nueva sección", "", "Crear", func(n: String) -> void:
		var s: Dictionary = datos.crear_seccion(n)
		_seccion = str(s["id"])
		_par = 0
		_sin_guardar = true
		_animar_cambio(1), "Nombre de la sección")


func _menu_de_tab(id: String, pos: Vector2) -> void:
	_tab_ctx = id
	_menu_tab.clear()
	_menu_tab.add_item("Renombrar sección", 1)
	_menu_tab.add_item("Cambiar color", 2)
	_menu_tab.add_item("Mover arriba", 3)
	_menu_tab.add_item("Mover abajo", 4)
	_menu_tab.add_separator()
	_menu_tab.add_item("Nueva sección", 6)
	_menu_tab.add_item("Borrar sección", 5)
	_menu_tab.position = Vector2i(pos)
	_menu_tab.popup()


func _al_menu_tab(i: int) -> void:
	var s: Dictionary = datos.seccion(_tab_ctx)
	if s.is_empty():
		return
	match i:
		1:
			_dialogo_texto("Renombrar sección", str(s["nombre"]), "Guardar", func(n: String) -> void:
				s["nombre"] = n
				datos.marcar_meta()
				_sin_guardar = true
				_tabs.queue_redraw())
		2:
			var g := HFlowContainer.new()
			for c in Datos.COLORES:
				var b := Button.new()
				b.custom_minimum_size = Vector2(40, 34)
				b.add_theme_stylebox_override("normal", _caja_muestra(str(c), false))
				b.add_theme_stylebox_override("hover", _caja_muestra(str(c), true))
				b.add_theme_stylebox_override("pressed", _caja_muestra(str(c), true))
				b.pressed.connect(func() -> void:
					s["color"] = str(c)
					datos.marcar_meta()
					_sin_guardar = true
					_tabs.queue_redraw()
					_cerrar_dialogo())
				g.add_child(b)
			_dialogo("Color de la pestaña", g, [["Cerrar", Callable(), true]], 360)
		3:
			datos.mover_seccion(_tab_ctx, -1)
			_sin_guardar = true
			_tabs.queue_redraw()
		4:
			datos.mover_seccion(_tab_ctx, 1)
			_sin_guardar = true
			_tabs.queue_redraw()
		5:
			var l := Label.new()
			l.text = "Se borrará la sección «%s» con todas sus páginas." % str(s["nombre"])
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_dialogo("¿Borrar sección?", l, [["Borrar", func() -> void:
				datos.borrar_seccion(_tab_ctx)
				_sin_guardar = true
				if datos.secciones.is_empty():
					datos.crear_seccion("Notas")
				_seccion = str(datos.secciones[0]["id"])
				_par = 0
				_mostrar(false), true], ["Cancelar", Callable(), true]], 380)
		6:
			_dialogo_nueva_seccion()


# ------------------------------------------------------------------ paginas
func _dialogo_nueva_pagina() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.add_child(Estilo.etiqueta_versalitas("Papel", 15))
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 5)
	f.add_theme_constant_override("v_separation", 5)
	v.add_child(f)
	for t in Plant.TIPOS:
		var b := Button.new()
		b.text = str(Plant.NOMBRES_TIPO[t])
		b.pressed.connect(func() -> void:
			_cerrar_dialogo()
			_nueva_pagina(str(t), ""))
		f.add_child(b)
	v.add_child(Estilo.etiqueta_versalitas("Plantillas", 15))
	var f2 := HFlowContainer.new()
	f2.add_theme_constant_override("h_separation", 5)
	f2.add_theme_constant_override("v_separation", 5)
	v.add_child(f2)
	for pl in Plant.LISTA:
		if bool(pl[2]) and not es_master:
			continue
		var b := Button.new()
		b.text = str(pl[1])
		b.tooltip_text = "Papel: " + str(Plant.NOMBRES_TIPO[Plant.tipo_de(str(pl[0]))])
		b.pressed.connect(func() -> void:
			_cerrar_dialogo()
			_nueva_pagina("", str(pl[0])))
		f2.add_child(b)
	_dialogo("Nueva página", v, [["Cancelar", Callable(), true]], 520)


func _nueva_pagina(tipo: String, plantilla: String) -> void:
	var sid := _seccion
	if sid == "__recibidas" or datos.seccion(sid).is_empty():
		sid = str(datos.secciones[0]["id"])
	var lista: Array = datos.paginas_de(sid)
	var pos := lista.size() - 1
	var act := _pagina_activa()
	if not act.is_empty() and lista.has(act):
		pos = lista.find(act)
	var titulo := "Página %d" % (lista.size() + 1)
	var d: Variant = null
	if plantilla != "":
		var pl := Plant.construir(plantilla)
		titulo = str(pl["titulo"])
		tipo = str(pl["tipo_pagina"])
		d = pl["datos"]
	var p: Dictionary = datos.crear_pagina(sid, tipo, titulo, d, pos)
	_sin_guardar = true
	ir_a_pagina(str(p["id"]))


func _rellenar_menu_pagina() -> void:
	var pm := _menu_pagina.get_popup()
	pm.clear()
	for c in pm.get_children():
		c.queue_free()
	var p := _pagina_activa()
	var propia := not p.is_empty() and _seccion != "__recibidas"
	pm.add_item("Nueva página", 0)
	pm.add_item("Índice de la sección (reordenar)...", 30)
	pm.add_item("Páginas favoritas...", 31)
	pm.add_separator()
	pm.add_item("Renombrar página", 1)
	pm.add_item("Duplicar página", 2)
	pm.add_check_item("Favorita", 3)
	pm.add_check_item("Marcapáginas aquí", 4)
	pm.add_item("Etiquetas...", 9)
	pm.add_item("Compartir con jugadores...", 5)
	if es_master:
		pm.add_item("Pasar una nota a jugadores...", 6)
	pm.add_item("Exportar como imagen PNG", 7)
	var sub := PopupMenu.new()
	sub.name = "papel"
	for i in Plant.TIPOS.size():
		sub.add_radio_check_item(str(Plant.NOMBRES_TIPO[Plant.TIPOS[i]]), 20 + i)
		sub.set_item_checked(i, not p.is_empty() and str(p["tipo_pagina"]) == str(Plant.TIPOS[i]))
	sub.id_pressed.connect(_al_menu_pagina)
	pm.add_child(sub)
	pm.add_submenu_node_item("Tipo de papel", sub)
	pm.add_separator()
	pm.add_item("Borrar página", 8)
	for i in pm.item_count:
		var id := pm.get_item_id(i)
		if id in [1, 2, 3, 4, 5, 8, 9] or pm.get_item_text(i) == "Tipo de papel":
			pm.set_item_disabled(i, not propia)
		if id == 3:
			pm.set_item_checked(i, propia and bool(p["datos"].get("fav", false)))
		if id == 4:
			pm.set_item_checked(i, propia and str(p["id"]) == datos.marcapaginas)
		if id == 7:
			pm.set_item_disabled(i, p.is_empty())


func _al_menu_pagina(i: int) -> void:
	var p := _pagina_activa()
	match i:
		30:
			_dialogo_indice()
		31:
			_dialogo_favoritas()
		0:
			_dialogo_nueva_pagina()
		1:
			_dialogo_texto("Renombrar página", str(p.get("titulo", "")), "Guardar", func(n: String) -> void:
				p["titulo"] = n
				datos.marcar_sucia(p)
				_sin_guardar = true)
		2:
			var c: Dictionary = datos.duplicar_pagina(str(p["id"]))
			_sin_guardar = true
			if not c.is_empty():
				ir_a_pagina(str(c["id"]))
		3:
			p["datos"]["fav"] = not bool(p["datos"].get("fav", false))
			datos.marcar_sucia(p)
			_sin_guardar = true
			_mostrar(false)
		4:
			datos.marcapaginas = "" if datos.marcapaginas == str(p["id"]) else str(p["id"])
			datos.marcar_meta()
			_sin_guardar = true
			_mostrar(false)
		5:
			_dialogo_compartir(p)
		9:
			var act: Array = p["datos"].get("etiquetas", [])
			_dialogo_texto("Etiquetas de la página", ", ".join(PackedStringArray(act)), "Guardar", func(t: String) -> void:
				var l: Array = []
				for e in t.split(","):
					if e.strip_edges() != "":
						l.append(e.strip_edges())
				p["datos"]["etiquetas"] = l
				datos.marcar_sucia(p)
				_sin_guardar = true, "separadas por comas")
		6:
			_dialogo_pasar_nota()
		7:
			_exportar_png()
		8:
			var l := Label.new()
			l.text = "Se borrará la página «%s»." % str(p.get("titulo", ""))
			_dialogo("¿Borrar página?", l, [["Borrar", func() -> void:
				datos.borrar_pagina(str(p["id"]))
				_sin_guardar = true
				_mostrar(false), true], ["Cancelar", Callable(), true]], 360)
		_:
			if i >= 20 and i < 20 + Plant.TIPOS.size() and not p.is_empty():
				p["tipo_pagina"] = str(Plant.TIPOS[i - 20])
				datos.marcar_sucia(p)
				_sin_guardar = true
				_mostrar(false)


func _exportar_png() -> void:
	var p := _pagina_activa()
	if p.is_empty():
		return
	var nombre := str(p.get("titulo", "pagina")).validate_filename() + ".png"
	var vista = _activa if (_activa != null and _activa.pagina == p) else (_izq if _izq.pagina == p else _der)
	_elegir_archivo("Exportar página", DisplayServer.FILE_DIALOG_MODE_SAVE_FILE, PackedStringArray(["*.png;Imagen PNG"]), func(ruta: String) -> void:
		var im: Image = await vista.exportar_imagen(1.5)
		if im != null and not im.is_empty():
			if not ruta.to_lower().ends_with(".png"):
				ruta += ".png"
			im.save_png(ruta)
			_mensaje("Página exportada", "Guardada en:\n" + ruta), nombre)


func exportar_pagina_a(ruta: String) -> bool:
	## Para pruebas y para main.gd: exporta la pagina activa sin dialogo. Corrutina.
	var p := _pagina_activa()
	var vista = _activa if (_activa != null and _activa.pagina == p) else (_izq if _izq.pagina == p else _der)
	var im: Image = await vista.exportar_imagen(1.5)
	if im == null or im.is_empty():
		return false
	return im.save_png(ruta) == OK


# ------------------------------------------------------------------ indice, buscar, favoritas
func _lista_paginas(lista: Array) -> ItemList:
	var il := ItemList.new()
	il.custom_minimum_size = Vector2(400, 260)
	il.add_theme_font_size_override("font_size", 16)
	for i in lista.size():
		il.add_item("%d.  %s" % [i + 1, str(lista[i].get("titulo", ""))])
	return il


func _dialogo_indice() -> void:
	var sid := _seccion
	if sid == "__recibidas":
		var l := Label.new()
		l.text = "Las notas recibidas son de solo lectura. Puedes copiarlas a tu libreta."
		_dialogo("Índice", l, [["Cerrar", Callable(), true]])
		return
	var lista: Array = datos.paginas_de(sid)
	var il := _lista_paginas(lista)
	var refrescar := func(sel: int) -> void:
		il.clear()
		var l2: Array = datos.paginas_de(sid)
		for i in l2.size():
			il.add_item("%d.  %s" % [i + 1, str(l2[i].get("titulo", ""))])
		if sel >= 0 and sel < l2.size():
			il.select(sel)
		_mostrar(false)
	var sel := func() -> int:
		var s := il.get_selected_items()
		return s[0] if not s.is_empty() else -1
	il.item_activated.connect(func(i: int) -> void:
		_cerrar_dialogo()
		ir_a_pagina(str(datos.paginas_de(sid)[i]["id"])))
	_dialogo("Índice de «%s»" % str(datos.seccion(sid).get("nombre", "")), il, [
		["Subir", func() -> void:
			var i: int = sel.call()
			if i > 0:
				datos.mover_pagina(str(datos.paginas_de(sid)[i]["id"]), -1)
				_sin_guardar = true
				refrescar.call(i - 1), false],
		["Bajar", func() -> void:
			var i: int = sel.call()
			if i >= 0:
				datos.mover_pagina(str(datos.paginas_de(sid)[i]["id"]), 1)
				_sin_guardar = true
				refrescar.call(mini(i + 1, datos.paginas_de(sid).size() - 1)), false],
		["Renombrar", func() -> void:
			var i: int = sel.call()
			if i >= 0:
				var p: Dictionary = datos.paginas_de(sid)[i]
				_dialogo_texto("Renombrar página", str(p["titulo"]), "Guardar", func(n: String) -> void:
					p["titulo"] = n
					datos.marcar_sucia(p)
					_sin_guardar = true
					_dialogo_indice()), false],
		["Mover a...", func() -> void:
			var i: int = sel.call()
			if i >= 0:
				_dialogo_mover_a(str(datos.paginas_de(sid)[i]["id"])), false],
		["Ir", func() -> void:
			var i: int = sel.call()
			if i >= 0:
				ir_a_pagina(str(datos.paginas_de(sid)[i]["id"])), true],
		["Cerrar", Callable(), true],
	], 520)


func _dialogo_mover_a(pid: String) -> void:
	var ob := OptionButton.new()
	for s in datos.secciones:
		ob.add_item(str(s["nombre"]))
	_dialogo("Mover página a otra sección", ob, [["Mover", func() -> void:
		datos.mover_pagina_a_seccion(pid, str(datos.secciones[ob.selected]["id"]))
		_sin_guardar = true
		_mostrar(false), true], ["Cancelar", Callable(), true]], 380)


func _dialogo_buscar() -> void:
	var v := VBoxContainer.new()
	var le := LineEdit.new()
	le.placeholder_text = "Buscar en toda la libreta..."
	le.custom_minimum_size.y = 32
	v.add_child(le)
	var il := ItemList.new()
	il.custom_minimum_size = Vector2(480, 280)
	il.add_theme_font_size_override("font_size", 15)
	il.max_text_lines = 2
	v.add_child(il)
	var ids: Array = []
	le.text_changed.connect(func(t: String) -> void:
		il.clear()
		ids.clear()
		for r in datos.buscar(t):
			il.add_item("%s  (%s)\n%s" % [str(r["titulo"]), str(r["seccion"]), str(r["extracto"])])
			ids.append(str(r["id"])))
	il.item_activated.connect(func(i: int) -> void:
		_cerrar_dialogo()
		ir_a_pagina(ids[i]))
	_dialogo("Buscar", v, [["Cerrar", Callable(), true]], 560)
	le.grab_focus()


func _dialogo_favoritas() -> void:
	var fav: Array = datos.favoritas()
	if fav.is_empty():
		_mensaje("Favoritas", "Aún no hay páginas favoritas. Márcalas desde el menú Página.")
		return
	var il := _lista_paginas(fav)
	il.item_activated.connect(func(i: int) -> void:
		_cerrar_dialogo()
		ir_a_pagina(str(fav[i]["id"])))
	_dialogo("Páginas favoritas", il, [["Cerrar", Callable(), true]], 460)


# ------------------------------------------------------------------ compartir y pasar notas
func _dialogo_compartir(p: Dictionary) -> void:
	var v := VBoxContainer.new()
	var todos := CheckBox.new()
	todos.text = "Todos los de la mesa"
	todos.button_pressed = (p["compartida_con"] as Array).has(Datos.NIL_UUID)
	v.add_child(todos)
	var cbs: Array = []
	for m in _otros():
		var c := CheckBox.new()
		c.text = str(m["nombre"]) + ("  (Master)" if str(m["rol"]) == "master" else "")
		c.button_pressed = (p["compartida_con"] as Array).has(str(m["id"]))
		v.add_child(c)
		cbs.append([c, str(m["id"])])
	var nota := Label.new()
	nota.text = "Quienes elijas podrán leer esta página, no editarla. El resto no la ve."
	nota.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nota.add_theme_font_size_override("font_size", 14)
	v.add_child(nota)
	_dialogo("Compartir «%s»" % str(p.get("titulo", "")), v, [["Compartir", func() -> void:
		var ids: Array = []
		if todos.button_pressed:
			ids.append(Datos.NIL_UUID)
		else:
			for e in cbs:
				if (e[0] as CheckBox).button_pressed:
					ids.append(e[1])
		datos.compartir(str(p["id"]), ids)
		_sin_guardar = true
		sincronizar_ya(), true], ["Cancelar", Callable(), true]], 400)


func _dialogo_pasar_nota() -> void:
	if not es_master:
		return
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var le := LineEdit.new()
	le.placeholder_text = "Título de la nota"
	v.add_child(le)
	var te := TextEdit.new()
	te.custom_minimum_size = Vector2(0, 120)
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.placeholder_text = "Lo que quieres decirles..."
	v.add_child(te)
	var cbs: Array = []
	v.add_child(Estilo.etiqueta_versalitas("Para", 15))
	for m in _otros():
		var c := CheckBox.new()
		c.text = str(m["nombre"])
		c.button_pressed = true
		v.add_child(c)
		cbs.append([c, str(m["id"])])
	_dialogo("Pasar una nota", v, [["Pasar nota", func() -> void:
		var ids: Array = []
		for e in cbs:
			if (e[0] as CheckBox).button_pressed:
				ids.append(e[1])
		if ids.is_empty() or le.text.strip_edges() == "":
			return
		pasar_nota(le.text.strip_edges(), te.text, ids), true], ["Cancelar", Callable(), true]], 460)


## El master pasa una nota: pagina nueva en su libreta Master (seccion "Notas pasadas") compartida con los jugadores
## elegidos; a ellos les sale en "Recibidas" con un aviso.
func pasar_nota(titulo: String, texto: String, para: Array) -> void:
	if not es_master:
		return
	if not _libros.has("master"):
		_abrir_libro("master")
	var d = _libros["master"]
	d.pasar_nota(titulo, texto, para)
	_sin_guardar = true
	guardar_ahora()
	sincronizar_ya()
	if libreta_actual == "master":
		_mostrar(false)
		_tabs.queue_redraw()


func _copiar_recibida(p: Dictionary) -> void:
	var sid: String = str(datos.secciones[0]["id"])
	var c: Dictionary = datos.copiar_recibida(str(p["id"]), sid)
	if c.is_empty():
		return
	_sin_guardar = true
	_seccion = sid
	ir_a_pagina(str(c["id"]))
	_mensaje("Copiada", "La nota está ahora en tu sección «%s» y puedes editarla." % str(datos.seccion(sid).get("nombre", "")))


# ------------------------------------------------------------------ sellos
func _dialogo_sellos() -> void:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(540, 340)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	var grupos := [["master", "Herramientas y marcas"], ["acciones", "Acciones"], ["efectos", "Efectos"], ["dano", "Daño"], ["estados", "Estados"], ["launcher", "Otros"]]
	for g in grupos:
		v.add_child(Estilo.etiqueta_versalitas(str(g[1]), 15))
		var gc := GridContainer.new()
		gc.columns = 8
		gc.add_theme_constant_override("h_separation", 4)
		gc.add_theme_constant_override("v_separation", 4)
		v.add_child(gc)
		for k in Catalogo.claves(str(g[0])):
			var b := Button.new()
			b.icon = Catalogo.icono(str(k))
			b.expand_icon = true
			b.custom_minimum_size = Vector2(56, 56)
			b.add_theme_constant_override("icon_max_width", 44)
			b.tooltip_text = Catalogo.nombre(str(k))
			b.focus_mode = Control.FOCUS_NONE
			b.pressed.connect(func() -> void:
				opc.poner("sello", str(k))
				elegir_herramienta("sello")
				_cerrar_dialogo())
			gc.add_child(b)
	_dialogo("Elegir sello", sc, [["Cerrar", Callable(), true]], 600)


# ------------------------------------------------------------------ fotos
func _pedir_imagen(pos: Vector2) -> void:
	_pos_foto = pos
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var l := Label.new()
	l.text = "La foto se pega en la página con un clip de latón."
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var hay := DisplayServer.clipboard_has_image()
	var b1 := Button.new()
	b1.text = "Pegar imagen del portapapeles" if hay else "Portapapeles (no hay imagen copiada)"
	b1.disabled = not hay
	b1.pressed.connect(func() -> void:
		_cerrar_dialogo()
		_pegar_portapapeles(_pos_foto))
	v.add_child(b1)
	var b2 := Button.new()
	b2.text = "Elegir un archivo..."
	b2.pressed.connect(func() -> void:
		_cerrar_dialogo()
		_elegir_archivo("Elegir imagen", DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp,*.bmp;Imágenes"]), func(ruta: String) -> void:
			var im := preload("res://scripts/nube.gd").leer_imagen(ruta)
			if im != null and not im.is_empty():
				_foto_nueva(im, _pos_foto)))
	v.add_child(b2)
	_dialogo("Pegar una foto", v, [["Cancelar", Callable(), true]], 420)


var _pos_foto := Vector2(250, 300)


func _pegar_portapapeles(pos: Vector2 = Vector2(250, 300)) -> void:
	if not DisplayServer.clipboard_has_image():
		return
	var im := DisplayServer.clipboard_get_image()
	if im != null and not im.is_empty():
		_foto_nueva(im, pos)


## Guarda la imagen en la libreta (copia local reducida) y, si hay sesion, la sube con Nube.subir_imagen.
func _foto_nueva(im: Image, pos: Vector2) -> void:
	var vista = _activa if (_activa != null and not _activa.pagina.is_empty() and not _activa.solo_lectura) else _izq
	if vista.pagina.is_empty() or vista.solo_lectura:
		return
	var local: String = datos.guardar_imagen(im)
	var ref := local
	var tam := Vector2(im.get_width(), im.get_height())
	var peq := im.duplicate()
	if maxi(peq.get_width(), peq.get_height()) > 1024:
		var k := 1024.0 / maxi(peq.get_width(), peq.get_height())
		peq.resize(maxi(1, roundi(peq.get_width() * k)), maxi(1, roundi(peq.get_height() * k)), Image.INTERPOLATE_BILINEAR)
	var tex := ImageTexture.create_from_image(peq)
	Datos.texturas[local] = tex
	if Datos.hay_red():
		var r: String = await Nube.subir_imagen(local, Nube.carpeta_campana())
		if r.begins_with("sb://"):
			ref = r
			Datos.texturas[ref] = tex
	if is_instance_valid(vista) and not vista.pagina.is_empty():
		vista.anadir_imagen(ref, tam, pos)


func _elegir_archivo(titulo: String, modo: int, filtros: PackedStringArray, cb: Callable, nombre: String = "") -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		DisplayServer.file_dialog_show(titulo, "", nombre, false, modo, filtros, func(ok: bool, rutas: PackedStringArray, _f: int) -> void:
			if ok and not rutas.is_empty():
				cb.call(rutas[0]))
		return
	var fd := FileDialog.new()
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.file_mode = FileDialog.FILE_MODE_SAVE_FILE if modo == DisplayServer.FILE_DIALOG_MODE_SAVE_FILE else FileDialog.FILE_MODE_OPEN_FILE
	fd.title = titulo
	fd.filters = filtros
	fd.current_file = nombre
	fd.use_native_dialog = false
	fd.file_selected.connect(func(r: String) -> void:
		cb.call(r)
		fd.queue_free())
	fd.canceled.connect(fd.queue_free)
	add_child(fd)
	fd.popup_centered(Vector2i(720, 480))
