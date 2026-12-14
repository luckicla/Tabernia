extends Node2D
## Tablero con cuadrícula y fichas. Se mueve con clic derecho o central, se acerca con la rueda
## y las fichas se arrastran con clic izquierdo y encajan en su casilla.

signal ficha_movida(id: String, x: int, y: int)
signal ficha_encima(id: String)

const CASILLA := 64

var ancho := 24
var alto := 16
var fichas := {}
var fondo: Texture2D = null
var puede_mover: Callable = func(_id: String) -> bool: return false
var camara := Camera2D.new()

var _arrastrando: Ficha = null
var _desfase := Vector2.ZERO
var _origen := Vector2i.ZERO
var _paneando := false
var _encima := ""


class Ficha extends Node2D:
	const LADO := 64
	var id := ""
	var nombre := ""
	var color := Color.WHITE
	var casilla := Vector2i.ZERO
	var _sprite := Sprite2D.new()
	var _inicial := Label.new()
	var _nombre := Label.new()

	func _init(p_id: String, p_nombre: String, p_color: Color) -> void:
		id = p_id
		nombre = p_nombre
		color = p_color
		var mat := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = "shader_type canvas_item;\nvoid fragment() { if (length(UV - vec2(0.5)) > 0.5) { discard; } COLOR = texture(TEXTURE, UV); }"
		mat.shader = sh
		_sprite.material = mat
		add_child(_sprite)
		_inicial.text = p_nombre.left(1).to_upper()
		_inicial.add_theme_font_size_override("font_size", 26)
		_inicial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_inicial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_inicial.size = Vector2(LADO, LADO)
		_inicial.position = -Vector2(LADO, LADO) / 2
		add_child(_inicial)
		_nombre.text = p_nombre
		_nombre.add_theme_font_size_override("font_size", 13)
		_nombre.add_theme_color_override("font_outline_color", Color.BLACK)
		_nombre.add_theme_constant_override("outline_size", 4)
		_nombre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_nombre.size = Vector2(120, 18)
		_nombre.position = Vector2(-60, LADO * 0.45)
		add_child(_nombre)

	func poner_textura(t: Texture2D) -> void:
		_sprite.texture = t
		_inicial.visible = t == null
		if t:
			_sprite.scale = Vector2.ONE * (LADO * 0.84) / maxf(t.get_width(), t.get_height())

	func _draw() -> void:
		draw_circle(Vector2(0, 5), LADO * 0.46, Color(0, 0, 0, 0.55))
		if _sprite.texture == null:
			draw_circle(Vector2.ZERO, LADO * 0.42, color.darkened(0.55))
		draw_arc(Vector2.ZERO, LADO * 0.44, 0.0, TAU, 48, color, 4.0, true)


func _ready() -> void:
	add_child(camara)
	camara.position = Vector2(ancho, alto) * CASILLA / 2.0


func configurar(p_ancho: int, p_alto: int) -> void:
	ancho = maxi(p_ancho, 1)
	alto = maxi(p_alto, 1)
	camara.position = Vector2(ancho, alto) * CASILLA / 2.0
	queue_redraw()


func centro(c: Vector2i) -> Vector2:
	return Vector2(c) * CASILLA + Vector2.ONE * CASILLA / 2.0


func poner_ficha(id: String, nombre: String, color: Color, c: Vector2i) -> Ficha:
	var f: Ficha = fichas.get(id)
	if f == null:
		f = Ficha.new(id, nombre, color)
		add_child(f)
		fichas[id] = f
	f.casilla = c
	f.position = centro(c)
	f.queue_redraw()
	return f


func mover_ficha(id: String, c: Vector2i) -> void:
	var f: Ficha = fichas.get(id)
	if f == null or f == _arrastrando:
		return
	f.casilla = c
	var t := create_tween()
	t.tween_property(f, "position", centro(c), 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _ficha_en(p: Vector2) -> Ficha:
	for f in fichas.values():
		if (f as Ficha).position.distance_to(p) < CASILLA * 0.45:
			return f
	return null


func _draw() -> void:
	var tam := Vector2(ancho, alto) * CASILLA
	draw_rect(Rect2(Vector2.ZERO, tam), Color("3a2c1c"))
	if fondo:
		draw_texture_rect(fondo, Rect2(Vector2.ZERO, tam), false)
	var linea := Color(0, 0, 0, 0.28)
	for x in range(ancho + 1):
		draw_line(Vector2(x * CASILLA, 0), Vector2(x * CASILLA, tam.y), linea, 1.0)
	for y in range(alto + 1):
		draw_line(Vector2(0, y * CASILLA), Vector2(tam.x, y * CASILLA), linea, 1.0)
	draw_rect(Rect2(Vector2.ZERO, tam), Color("120b06"), false, 4.0)


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var b := ev as InputEventMouseButton
		if b.pressed and b.button_index == MOUSE_BUTTON_WHEEL_UP:
			camara.zoom = (camara.zoom * 1.1).clamp(Vector2(0.25, 0.25), Vector2(3, 3))
		elif b.pressed and b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camara.zoom = (camara.zoom / 1.1).clamp(Vector2(0.25, 0.25), Vector2(3, 3))
		elif b.button_index == MOUSE_BUTTON_RIGHT or b.button_index == MOUSE_BUTTON_MIDDLE:
			_paneando = b.pressed
		elif b.button_index == MOUSE_BUTTON_LEFT:
			var p := get_global_mouse_position()
			if b.pressed:
				var f := _ficha_en(p)
				if f and puede_mover.call(f.id):
					_arrastrando = f
					_desfase = f.position - p
					_origen = f.casilla
					f.z_index = 10
			elif _arrastrando:
				var f := _arrastrando
				_arrastrando = null
				var c := Vector2i((f.position / CASILLA).floor())
				c = c.clamp(Vector2i.ZERO, Vector2i(ancho - 1, alto - 1))
				f.casilla = c
				f.position = centro(c)
				f.z_index = 0
				if c != _origen:
					ficha_movida.emit(f.id, c.x, c.y)
	elif ev is InputEventMouseMotion:
		var m := ev as InputEventMouseMotion
		if _paneando:
			camara.position -= m.relative / camara.zoom
		elif _arrastrando:
			_arrastrando.position = get_global_mouse_position() + _desfase
		else:
			var f := _ficha_en(get_global_mouse_position())
			var id := f.id if f else ""
			if id != _encima:
				_encima = id
				ficha_encima.emit(id)
