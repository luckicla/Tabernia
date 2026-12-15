extends Control
## Vista 2D del Pintor de mundos: el mapa pintado (tipos de terreno con relieve sombreado), con zoom (rueda), desplazamiento
## (botón central o Espacio + clic), ríos, lagos y aldeas encima, la cuadrícula cada 32 casillas y el cursor del pincel.
## Emite pincel(estado, pos, boton): estado 0 = pulsar, 1 = arrastrar, 2 = soltar, 3 = pasar el ratón; pos en casillas.

const PM := preload("res://scripts/mundo/pintor_mundo.gd")
const T := preload("res://scripts/mundo/pintor_tipos.gd")

signal pincel(estado: int, pos: Vector2, boton: int)
signal vista_cambiada

var modelo: PM = null
var tex: ImageTexture = null
var escala := 1.0              ## píxeles de pantalla por casilla
var origen := Vector2.ZERO     ## dónde cae la casilla (0,0) en este control
var radio := 10.0              ## radio del pincel (casillas)
var dureza := 0.7
var color_cursor := Color("e0c48a")
var cursor_activo := true
var trazo: Array = []          ## trazo en curso (ríos, caminos, acantilados), en casillas
var trazo_color := Color("8fd0ff")
var circulo_previo: Array = [] ## [centro Vector2, radio] para el lago mientras se arrastra
var rect_previo := Rect2()     ## rectángulo de la aldea mientras se arrastra
var camara_pos := Vector2(-1, -1)
var camara_yaw := 0.0
var mostrar_camara := false

var _raton := Vector2(-1, -1)
var _dentro := false
var _paneando := false
var _pulsado := 0
var _espacio := false


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK


func poner_modelo(m: PM) -> void:
	modelo = m
	tex = ImageTexture.create_from_image(m.mapa)
	encajar()


func actualizar() -> void:
	if modelo != null and tex != null:
		tex.update(modelo.mapa)
	queue_redraw()


func encajar() -> void:
	if modelo == null or size.x < 10:
		return
	escala = minf(size.x / float(modelo.ancho + 1), size.y / float(modelo.alto + 1)) * 0.96
	origen = (size - Vector2(modelo.ancho, modelo.alto) * escala) * 0.5
	vista_cambiada.emit()
	queue_redraw()


func a_mundo(p: Vector2) -> Vector2:
	return (p - origen) / escala


func a_pantalla(c: Vector2) -> Vector2:
	return origen + c * escala


func centrar_en(c: Vector2) -> void:
	origen = size * 0.5 - c * escala
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and modelo != null:
		encajar()
	elif what == NOTIFICATION_MOUSE_EXIT:
		_dentro = false
		queue_redraw()


func _gui_input(ev: InputEvent) -> void:
	if modelo == null:
		return
	if ev is InputEventMouseButton:
		var b := ev as InputEventMouseButton
		_raton = b.position
		if b.button_index == MOUSE_BUTTON_WHEEL_UP or b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if b.pressed:
				_zoom(1.18 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.18, b.position)
			accept_event()
			return
		if b.button_index == MOUSE_BUTTON_MIDDLE:
			_paneando = b.pressed
			accept_event()
			return
		if b.button_index == MOUSE_BUTTON_LEFT or b.button_index == MOUSE_BUTTON_RIGHT:
			if b.pressed:
				grab_focus()
				if _espacio or Input.is_key_pressed(KEY_SPACE):
					_paneando = true
					_pulsado = 0
				else:
					_pulsado = b.button_index
					pincel.emit(0, a_mundo(b.position), b.button_index)
			else:
				if _paneando and b.button_index == MOUSE_BUTTON_LEFT:
					_paneando = false
				elif _pulsado == b.button_index:
					_pulsado = 0
					pincel.emit(2, a_mundo(b.position), b.button_index)
			accept_event()
	elif ev is InputEventMouseMotion:
		var mo := ev as InputEventMouseMotion
		_raton = mo.position
		_dentro = true
		if _paneando:
			origen += mo.relative
			vista_cambiada.emit()
		elif _pulsado != 0:
			pincel.emit(1, a_mundo(mo.position), _pulsado)
		else:
			pincel.emit(3, a_mundo(mo.position), 0)
		queue_redraw()


func _zoom(f: float, centro: Vector2) -> void:
	var antes := a_mundo(centro)
	escala = clampf(escala * f, 0.15, 60.0)
	origen = centro - antes * escala
	vista_cambiada.emit()
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0f0a06"))
	if modelo == null or tex == null:
		return
	var tam := Vector2(modelo.mapa_w, modelo.mapa_h) * modelo.ps * escala
	draw_texture_rect(tex, Rect2(origen - Vector2(0.5, 0.5) * modelo.ps * escala, tam), false)
	var r := Rect2(origen, Vector2(modelo.ancho, modelo.alto) * escala)
	draw_rect(r, Estilo.LATON_OSCURO, false, 2.0)
	# cuadrícula cada 32 casillas
	if escala * 32.0 >= 26.0:
		var c := Color(0, 0, 0, 0.16)
		var paso := 32 if escala * 32.0 < 120.0 else 16
		var x := 0
		while x <= modelo.ancho:
			draw_line(a_pantalla(Vector2(x, 0)), a_pantalla(Vector2(x, modelo.alto)), c, 1.0)
			x += paso
		var z := 0
		while z <= modelo.alto:
			draw_line(a_pantalla(Vector2(0, z)), a_pantalla(Vector2(modelo.ancho, z)), c, 1.0)
			z += paso
	# ríos
	for rio: Dictionary in modelo.rios:
		var ps: Array = rio.get("puntos", [])
		var ws: Array = rio.get("anchos", [])
		if ps.size() < 2:
			continue
		var linea := PackedVector2Array()
		for p: Array in ps:
			linea.append(a_pantalla(Vector2(float(p[0]), float(p[1]))))
		var ancho_px := maxf(2.0, (float(ws[0]) if not ws.is_empty() else 3.0) * escala * 0.8)
		draw_polyline(linea, Color("0e2a45", 0.85), ancho_px + 2.0, true)
		draw_polyline(linea, T.COLOR_RIO, ancho_px, true)
	for l: Dictionary in modelo.lagos:
		var pp: Array = l.get("pos", [0, 0, 0])
		var cp := a_pantalla(Vector2(float(pp[0]), float(pp[2])))
		draw_circle(cp, float(l.get("r", 4.0)) * escala, T.COLOR_LAGO)
		draw_arc(cp, float(l.get("r", 4.0)) * escala, 0.0, TAU, 40, Color("0e2a45", 0.8), 1.5, true)
	for cam: Dictionary in modelo.caminos:
		var ps2: Array = cam.get("puntos", [])
		if ps2.size() < 2:
			continue
		var l2 := PackedVector2Array()
		for p: Array in ps2:
			l2.append(a_pantalla(Vector2(float(p[0]), float(p[1]))))
		draw_polyline(l2, Color("4a3720", 0.9), maxf(1.5, float(cam.get("ancho", 2.0)) * escala * 0.6), true)
	for lg: Dictionary in modelo.lugares:
		var pl: Array = lg.get("pos", [0, 0])
		var cpl := a_pantalla(Vector2(float(pl[0]), float(pl[1])))
		draw_rect(Rect2(cpl - Vector2(4, 4), Vector2(8, 8)), Estilo.VINO)
		draw_rect(Rect2(cpl - Vector2(4, 4), Vector2(8, 8)), Estilo.LATON_CLARO, false, 1.5)
	if trazo.size() >= 2:
		var lt := PackedVector2Array()
		for p: Vector2 in trazo:
			lt.append(a_pantalla(p))
		draw_polyline(lt, trazo_color, 3.0, true)
	if circulo_previo.size() == 2:
		draw_arc(a_pantalla(circulo_previo[0]), float(circulo_previo[1]) * escala, 0.0, TAU, 48, trazo_color, 2.5, true)
	if rect_previo.size.x > 0.0:
		draw_rect(Rect2(a_pantalla(rect_previo.position), rect_previo.size * escala), trazo_color, false, 2.5)
	if mostrar_camara and camara_pos.x >= 0.0:
		var cc := a_pantalla(camara_pos)
		var dir := Vector2(sin(camara_yaw), cos(camara_yaw))
		draw_line(cc, cc - dir * 26.0, Color.WHITE, 2.0)
		draw_circle(cc, 5.0, Estilo.VINO)
		draw_arc(cc, 5.0, 0.0, TAU, 16, Color.WHITE, 1.5)
	if cursor_activo and _dentro and not _paneando:
		var rp := radio * escala
		draw_arc(_raton, rp, 0.0, TAU, 56, Color(0, 0, 0, 0.7), 4.0, true)
		draw_arc(_raton, rp, 0.0, TAU, 56, color_cursor, 2.0, true)
		draw_arc(_raton, rp * clampf(dureza * 0.9, 0.05, 1.0), 0.0, TAU, 40, Color(color_cursor, 0.5), 1.0, true)
		draw_circle(_raton, 2.0, color_cursor)
	# regla de escala
	var largo_c := 32.0
	while largo_c * escala < 70.0:
		largo_c *= 2.0
	var y := size.y - 18.0
	var x0 := 14.0
	draw_line(Vector2(x0, y), Vector2(x0 + largo_c * escala, y), Color(0, 0, 0, 0.8), 5.0)
	draw_line(Vector2(x0, y), Vector2(x0 + largo_c * escala, y), Estilo.PERGAMINO, 2.0)
	var metros := largo_c * 1.5
	var txt := "%d casillas (%s)" % [int(largo_c), ("%d m" % int(metros)) if metros < 1000.0 else ("%.1f km" % (metros / 1000.0))]
	draw_string(Estilo.fuente_ui, Vector2(x0, y - 6.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Estilo.PERGAMINO)
