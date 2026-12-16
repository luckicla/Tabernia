class_name EncuadreImagen
extends VBoxContainer
## Encuadrar una imagen antes de ponerla en una ficha (o de foto): se arrastra, se acerca con la rueda, se gira y se voltea.
## El círculo enseña lo que se verá en la ficha. También se puede soltar un archivo encima o pegar con Ctrl+V.
## Uso: EncuadreImagen.abrir("Imagen de la ficha", ruta, func(im: Image) -> void: ..., pedir_archivo)
##   pedir_archivo: Callable(cb: Callable(ruta)) que abre el selector de archivos.

const Nube := preload("res://scripts/nube.gd")
const LADO := 512
const MAX_ENTRADA := 2048
const ZOOM_MAX := 8.0

var vista: Vista
var _al_poner: Callable
var _pedir: Callable
var _zoom: HSlider
var _info: Label
var _poner: Button


class Vista extends Control:
	signal cambiada
	var img: Image
	var tex: Texture2D
	var zoom := 1.0              ## 1 = la imagen llena justo el cuadrado
	var centro := Vector2(0.5, 0.5)   ## punto de la imagen (0..1) que cae en el centro del círculo
	var _arr := false

	func _init() -> void:
		clip_contents = true
		mouse_default_cursor_shape = Control.CURSOR_MOVE

	func poner(im: Image) -> void:
		img = im
		tex = ImageTexture.create_from_image(im)
		zoom = 1.0
		# en un retrato vertical la cara suele estar arriba
		centro = Vector2(0.5, 0.5 if im.get_height() <= im.get_width() else 0.5 * im.get_width() / im.get_height())
		limitar()

	func zoom_min() -> float:   ## con este zoom se ve la imagen entera
		return float(mini(img.get_width(), img.get_height())) / float(maxi(img.get_width(), img.get_height())) if img != null else 1.0

	func lado() -> float:
		return maxf(minf(size.x, size.y) - 24.0, 40.0)

	## Píxeles de la imagen que abarca el cuadrado.
	func abarca() -> float:
		return float(mini(img.get_width(), img.get_height())) / zoom

	func limitar() -> void:
		if img == null:
			return
		zoom = clampf(zoom, zoom_min(), ZOOM_MAX)
		var t := Vector2(img.get_size())
		for e in 2:
			var m := minf(abarca() * 0.5 / t[e], 0.5)
			centro[e] = clampf(centro[e], m, 1.0 - m)
		queue_redraw()
		cambiada.emit()

	func recorte() -> Image:
		var a := abarca()
		var n := maxi(roundi(a), 1)
		var o := Vector2i((centro * Vector2(img.get_size()) - Vector2(a, a) * 0.5).round())
		var r := Image.create(n, n, false, Image.FORMAT_RGBA8)
		r.blit_rect(img, Rect2i(o, Vector2i(n, n)), Vector2i.ZERO) if o.x >= 0 and o.y >= 0 else r.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), -o)
		if n > LADO:
			r.resize(LADO, LADO, Image.INTERPOLATE_LANCZOS)
		return r

	func _gui_input(ev: InputEvent) -> void:
		if img == null:
			return
		if ev is InputEventMouseButton:
			var b := ev as InputEventMouseButton
			if b.button_index == MOUSE_BUTTON_LEFT:
				_arr = b.pressed
				accept_event()
			elif b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				zoom *= 1.1 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.1
				limitar()
				accept_event()
		elif ev is InputEventMouseMotion and _arr:
			centro -= (ev as InputEventMouseMotion).relative * (abarca() / lado()) / Vector2(img.get_size())
			limitar()
			accept_event()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Estilo.MADERA)
		if tex == null:
			return
		var k := lado() / abarca()
		var t := Vector2(img.get_size()) * k
		draw_texture_rect(tex, Rect2(size * 0.5 - centro * t, t), false)
		# fuera del círculo, oscurecido: anillo relleno con polígonos
		var r := lado() * 0.5
		var lejos := size.length()
		var tapa := Color(0, 0, 0, 0.62)
		for i in 64:
			var a := Vector2.from_angle(TAU * i / 64.0)
			var b := Vector2.from_angle(TAU * (i + 1) / 64.0)
			draw_colored_polygon(PackedVector2Array([size * 0.5 + a * r, size * 0.5 + a * lejos, size * 0.5 + b * lejos, size * 0.5 + b * r]), tapa)
		draw_arc(size * 0.5, r, 0.0, TAU, 96, Estilo.LATON, 3.0, true)


static func abrir(titulo: String, ruta: String, al_poner: Callable, pedir_archivo: Callable) -> Ventana:
	var im := Nube.leer_imagen(ruta)
	if im == null:
		return null
	var previa := Ventana.buscar("encuadre_imagen")
	if previa != null:
		Ventana._todas.erase(previa)
		previa.queue_free()
	var c := EncuadreImagen.new()
	c._al_poner = al_poner
	c._pedir = pedir_archivo
	c._construir()
	c.cargar(im)
	var v := Ventana.crear("encuadre_imagen", titulo, c, "imagen")
	v.liberar_al_cerrar = true
	v.recordar = false
	v.tam_min = Vector2(420, 420)
	v.tam_defecto = Vector2(520, 600)
	v.abrir()
	v.centrar()
	return v


func cargar(im: Image) -> void:
	im = im.duplicate()
	if im.is_compressed():
		im.decompress()
	im.clear_mipmaps()
	im.convert(Image.FORMAT_RGBA8)
	var l := maxi(im.get_width(), im.get_height())
	if l > MAX_ENTRADA:
		im.resize(maxi(im.get_width() * MAX_ENTRADA / l, 1), maxi(im.get_height() * MAX_ENTRADA / l, 1), Image.INTERPOLATE_LANCZOS)
	vista.poner(im)
	_info.text = "Arrastra para mover y usa la rueda para acercar."


func _construir() -> void:
	add_theme_constant_override("separation", 8)
	vista = Vista.new()
	vista.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vista.custom_minimum_size = Vector2(280, 220)
	add_child(vista)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_info)
	var fz := HBoxContainer.new()
	fz.add_theme_constant_override("separation", 8)
	add_child(fz)
	var lz := Label.new()
	lz.text = "Tamaño"
	fz.add_child(lz)
	_zoom = HSlider.new()
	_zoom.min_value = 0.0
	_zoom.max_value = 1.0
	_zoom.step = 0.001
	_zoom.focus_mode = Control.FOCUS_NONE
	_zoom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_zoom.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fz.add_child(_zoom)
	_zoom.value_changed.connect(func(t: float) -> void:
		vista.zoom = vista.zoom_min() * pow(ZOOM_MAX / vista.zoom_min(), t)
		vista.limitar())
	vista.cambiada.connect(func() -> void:
		_zoom.set_value_no_signal(log(vista.zoom / vista.zoom_min()) / log(ZOOM_MAX / vista.zoom_min())))
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 6)
	f.add_theme_constant_override("v_separation", 6)
	add_child(f)
	f.add_child(_boton("Girar", func() -> void:
		vista.img.rotate_90(CLOCKWISE)
		vista.poner(vista.img)))
	f.add_child(_boton("Voltear", func() -> void:
		vista.img.flip_x()
		vista.tex = ImageTexture.create_from_image(vista.img)
		vista.centro.x = 1.0 - vista.centro.x
		vista.limitar()))
	f.add_child(_boton("Entera", func() -> void:
		vista.zoom = vista.zoom_min()
		vista.limitar()))
	f.add_child(_boton("Otra imagen...", func() -> void: _pedir.call(_cargar_ruta)))
	f.add_child(_boton("Pegar", _pegar))
	_poner = _boton("Poner imagen", _hacer)
	_poner.custom_minimum_size.y = 40
	add_child(_poner)


func _boton(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	return b


func _ready() -> void:
	get_window().files_dropped.connect(_soltado)


func _soltado(rutas: PackedStringArray) -> void:
	if is_visible_in_tree() and not rutas.is_empty():
		_cargar_ruta(rutas[0])


func _cargar_ruta(ruta: String) -> void:
	var im := Nube.leer_imagen(ruta)
	if im == null:
		_info.text = "No se puede leer esa imagen. Prueba con un PNG, JPG o WebP."
		return
	cargar(im)


func _pegar() -> void:
	var im := DisplayServer.clipboard_get_image()
	if im == null or im.is_empty():
		_info.text = "No hay ninguna imagen copiada."
		return
	cargar(im)


func _unhandled_key_input(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if k != null and k.pressed and not k.echo and k.ctrl_pressed and k.keycode == KEY_V and is_visible_in_tree():
		_pegar()
		get_viewport().set_input_as_handled()


## Espera a que se guarde: si falla, la ventana sigue abierta con el encuadre hecho. al_poner devuelve "" si todo va bien o el motivo.
func _hacer() -> void:
	_poner.disabled = true
	_poner.text = "Guardando..."
	var error: String = await _al_poner.call(vista.recorte())
	if not is_inside_tree():
		return
	_poner.disabled = false
	_poner.text = "Poner imagen"
	if error != "":
		_info.text = error
		return
	var v := Ventana.buscar("encuadre_imagen")
	if v != null:
		v.cerrar()
