extends Control
## Ventana grande para la imagen que el master enseña a todos. Sin red.
## Uso: var v := VisorImagen.new(); capa.add_child(v); v.mostrar(url, titulo)
## Se cierra con el botón, con Escape o pulsando fuera del marco. `url` puede ser http(s) o res://.

signal cerrado()

const TAM_MAX := Vector2(0.78, 0.78)   # fracción de la ventana que puede ocupar el marco

var _velo: ColorRect
var _marco: PanelContainer
var _imagen: TextureRect
var _titulo: Label
var _estado: Label
var _cerrando := false
var _generacion := 0


func _ready() -> void:
	theme = Estilo.tema   # bajo un CanvasLayer no se hereda el tema de la ventana
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	_velo = ColorRect.new()
	_velo.color = Color(0.04, 0.025, 0.012, 0.78)
	_velo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_velo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_velo)

	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centro)

	_marco = PanelContainer.new()
	_marco.add_theme_stylebox_override("panel", Estilo.caja_pergamino())
	centro.add_child(_marco)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_marco.add_child(col)

	var cab := HBoxContainer.new()
	col.add_child(cab)
	_titulo = Estilo.titulo("", 30)
	_titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_titulo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_titulo.custom_minimum_size.x = 200
	cab.add_child(_titulo)
	var cerrar := Button.new()
	cerrar.text = "Cerrar"
	cerrar.icon = Catalogo.icono("salir")
	cerrar.add_theme_constant_override("icon_max_width", 22)
	cerrar.focus_mode = Control.FOCUS_NONE
	cerrar.pressed.connect(cerrar_visor)
	cab.add_child(cerrar)

	col.add_child(HSeparator.new())
	_imagen = TextureRect.new()
	_imagen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_imagen.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_imagen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	col.add_child(_imagen)
	_estado = Label.new()
	_estado.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_estado.visible = false
	col.add_child(_estado)


## Abre el visor con animación. Devuelve cuando la imagen ya está cargada (o ha fallado).
func mostrar(url: String, titulo: String = "") -> void:
	_generacion += 1
	var mia := _generacion
	_cerrando = false
	_titulo.text = titulo
	_titulo.visible = titulo != ""
	_imagen.texture = null
	_estado.text = "Cargando la imagen..."
	_estado.visible = true
	_imagen.custom_minimum_size = _tam_para(Vector2(1000, 640))
	_abrir()
	var tex: Texture2D = null
	if url.begins_with("res://"):
		if ResourceLoader.exists(url):
			tex = load(url)
	elif url.begins_with("http"):
		tex = await Sesion.imagen(url)
	if mia != _generacion or _cerrando:
		return
	if tex == null:
		_estado.text = "No se ha podido cargar la imagen."
		return
	_estado.visible = false
	_imagen.texture = tex
	_imagen.custom_minimum_size = _tam_para(tex.get_size())
	_marco.reset_size()
	_centrar_pivote()


func _tam_para(origen: Vector2) -> Vector2:
	var maxi := get_viewport_rect().size * TAM_MAX - Vector2(80, 150)
	var f := minf(minf(maxi.x / origen.x, maxi.y / origen.y), 1.6)
	return (origen * maxf(f, 0.05)).floor()


func _centrar_pivote() -> void:
	_marco.pivot_offset = _marco.size / 2.0


func _abrir() -> void:
	visible = true
	_velo.modulate.a = 0.0
	_marco.modulate.a = 0.0
	_marco.scale = Vector2(0.9, 0.9)
	_marco.reset_size()
	_centrar_pivote()
	Sonido.tocar("pergamino", 0.8)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_velo, "modulate:a", 1.0, 0.25)
	tw.tween_property(_marco, "modulate:a", 1.0, 0.25)
	tw.tween_property(_marco, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func cerrar_visor() -> void:
	if _cerrando or not visible:
		return
	_cerrando = true
	_generacion += 1
	Sonido.tocar("pergamino", 0.5)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_velo, "modulate:a", 0.0, 0.2)
	tw.tween_property(_marco, "modulate:a", 0.0, 0.2)
	tw.tween_property(_marco, "scale", Vector2(0.94, 0.94), 0.2)
	await tw.finished
	visible = false
	cerrado.emit()


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and not _marco.get_global_rect().has_point(ev.global_position):
		cerrar_visor()
		accept_event()


func _unhandled_key_input(ev: InputEvent) -> void:
	if visible and ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		cerrar_visor()
		get_viewport().set_input_as_handled()
