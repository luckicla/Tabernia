class_name EscenaImagen
extends VBoxContainer
## "Nueva escena desde una imagen": se ve la imagen con la cuadrícula encima y se decide cuántos píxeles mide cada casilla
## (o cuántas casillas hay a lo ancho: un número cambia el otro). La imagen se recorta a casillas enteras.
## Uso: EscenaImagen.abrir(ruta, func(nombre: String, imagen: Image, ancho: int, alto: int) -> void: ...)

const MAX_CASILLAS := 200
const MAX_LADO := 4096

var _img: Image
var _al_crear: Callable
var _nombre: LineEdit
var _px: SpinBox
var _ancho: SpinBox
var _info: Label
var _vista: Vista
var _crear: Button
var _sync := false


class Vista extends Control:
	var tex: Texture2D
	var px := 70.0          ## píxeles de la imagen por casilla
	var color := Color(0.95, 0.85, 0.5, 0.75)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Estilo.MADERA)
		if tex == null:
			return
		var t := tex.get_size()
		var k := minf(size.x / t.x, size.y / t.y)
		var r := Rect2((size - t * k) * 0.5, t * k)
		draw_texture_rect(tex, r, false)
		var nx := int(t.x / px)
		var ny := int(t.y / px)
		var paso := px * k
		var fin := r.position + Vector2(nx, ny) * paso
		if paso >= 3.0:
			for i in nx + 1:
				draw_line(r.position + Vector2(i * paso, 0), Vector2(r.position.x + i * paso, fin.y), color, 1.0)
			for j in ny + 1:
				draw_line(r.position + Vector2(0, j * paso), Vector2(fin.x, r.position.y + j * paso), color, 1.0)
		# lo que no llega a una casilla entera se recorta
		var tapa := Color(0, 0, 0, 0.6)
		draw_rect(Rect2(fin.x, r.position.y, r.end.x - fin.x, r.size.y), tapa)
		draw_rect(Rect2(r.position.x, fin.y, fin.x - r.position.x, r.end.y - fin.y), tapa)


static func abrir(ruta: String, al_crear: Callable) -> Ventana:
	var im := preload("res://scripts/nube.gd").leer_imagen(ruta)
	if im == null or im.is_empty():
		return null
	if im.is_compressed():
		im.decompress()
	var lado := maxi(im.get_width(), im.get_height())
	if lado > MAX_LADO:
		var k := float(MAX_LADO) / lado
		im.resize(int(im.get_width() * k), int(im.get_height() * k), Image.INTERPOLATE_LANCZOS)
	var c := EscenaImagen.new()
	c._img = im
	c._al_crear = al_crear
	c._construir(ruta.get_file().get_basename().replace("_", " ").capitalize())
	var previa := Ventana.buscar("escena_imagen")
	if previa != null:
		Ventana._todas.erase(previa)
		previa.queue_free()
	var v := Ventana.crear("escena_imagen", "Escena desde una imagen", c, "imagen")
	v.liberar_al_cerrar = true
	v.recordar = false
	v.tam_min = Vector2(460, 360)
	v.tam_defecto = Vector2(760, 600)
	v.abrir()
	v.centrar()
	return v


func _construir(nombre: String) -> void:
	add_theme_constant_override("separation", 8)
	_nombre = LineEdit.new()
	_nombre.text = nombre
	_nombre.placeholder_text = "Nombre de la escena"
	add_child(_nombre)
	_vista = Vista.new()
	_vista.tex = ImageTexture.create_from_image(_img)
	_vista.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vista.custom_minimum_size = Vector2(300, 160)
	add_child(_vista)
	var f := HBoxContainer.new()
	f.add_theme_constant_override("separation", 8)
	add_child(f)
	var l := Label.new()
	l.text = "Píxeles por casilla"
	f.add_child(l)
	_px = _num(minf(8.0, _minimo_px()), maxi(_img.get_width(), _img.get_height()), 1.0)
	_px.value_changed.connect(func(v: float) -> void: _poner_px(v))
	f.add_child(_px)
	var l2 := Label.new()
	l2.text = "   o casillas a lo ancho"
	f.add_child(l2)
	_ancho = _num(1, MAX_CASILLAS, 1)
	_ancho.value_changed.connect(func(v: float) -> void:
		if not _sync:
			_poner_px(float(_img.get_width()) / v))
	f.add_child(_ancho)
	_info = Label.new()
	_info.add_theme_color_override("font_color", Estilo.VINO)
	add_child(_info)
	_crear = Button.new()
	_crear.text = "Crear la escena"
	_crear.focus_mode = Control.FOCUS_NONE
	_crear.custom_minimum_size.y = 40
	_crear.pressed.connect(_hacer)
	add_child(_crear)
	# de partida: 70 px (lo habitual en mapas de rol) si sale una cuadrícula razonable; si no, 24 casillas a lo ancho
	var n := float(_img.get_width()) / 70.0
	_poner_px(70.0 if n >= 10.0 and n <= 60.0 else maxf(float(_img.get_width()) / 24.0, _minimo_px()))


func _num(mn: float, mx: float, paso: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = mn
	s.max_value = mx
	s.step = paso
	s.custom_minimum_size.x = 90
	s.select_all_on_focus = true
	return s


## Con menos píxeles que esto la cuadrícula pasaría de MAX_CASILLAS.
func _minimo_px() -> float:
	return maxf(float(maxi(_img.get_width(), _img.get_height())) / float(MAX_CASILLAS), 2.0)


func _poner_px(v: float) -> void:
	if _sync:
		return
	_sync = true
	_vista.px = clampf(v, _minimo_px(), float(mini(_img.get_width(), _img.get_height())))
	_px.value = _vista.px
	var c := casillas()
	_ancho.value = c.x
	_info.text = "Cuadrícula de %d x %d casillas (%s x %s m). Imagen de %d x %d píxeles." % [c.x, c.y, _m(c.x), _m(c.y), _img.get_width(), _img.get_height()]
	_vista.queue_redraw()
	_sync = false


func _m(n: int) -> String:
	return ("%.1f" % (n * 1.5)).trim_suffix(".0").replace(".", ",")


func casillas() -> Vector2i:
	return Vector2i(maxi(int(_img.get_width() / _vista.px + 0.001), 1), maxi(int(_img.get_height() / _vista.px + 0.001), 1))


func _hacer() -> void:
	var c := casillas()
	var rec := Vector2i(mini(roundi(c.x * _vista.px), _img.get_width()), mini(roundi(c.y * _vista.px), _img.get_height()))
	var im := _img.get_region(Rect2i(Vector2i.ZERO, rec))
	_crear.disabled = true
	_al_crear.call(_nombre.text.strip_edges(), im, c.x, c.y)
	var v := Ventana.buscar("escena_imagen")
	if v != null:
		v.cerrar()
