extends Control
## Pestanas de secciones en el borde derecho del cuaderno: tiras de color con el nombre girado, la activa sobresale.
## Clic = ir a la seccion; clic derecho = menu (renombrar, color, mover, borrar); "+" = nueva seccion.

var libreta                       # Libreta
var _rects: Array = []            # [Rect2, id]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS


func _ajustar(texto: String, f: Font, tam: int, ancho: float) -> String:
	if f.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x <= ancho:
		return texto
	var t := texto
	while t.length() > 1 and f.get_string_size(t + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x > ancho:
		t = t.left(t.length() - 1)
	return t + "…"


func _draw() -> void:
	_rects.clear()
	if libreta == null or libreta.datos == null:
		return
	var vistas: Array = libreta._secciones_vistas()
	var n := vistas.size() + 1
	var gap := 4.0
	var f := Estilo.fuente_versalitas
	var tam := 15
	# alto deseado de cada pestana segun su nombre; si no caben, se encogen
	var alto_mas := 34.0
	var deseados: Array = []
	var total := 0.0
	for s2 in vistas:
		var hd := clampf(f.get_string_size(str(s2["nombre"]), HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x + 26.0, 44.0, 150.0)
		deseados.append(hd)
		total += hd
	var libre := size.y - gap * (n - 1) - alto_mas
	var k := minf(1.0, libre / maxf(1.0, total))
	if k < 0.82:
		tam = 12
	var y := 0.0
	var tex := load("res://arte/libreta/pestanas.png") if ResourceLoader.exists("res://arte/libreta/pestanas.png") else null
	for i in n:
		var es_mas := i == vistas.size()
		var sel := false
		var col := Color(Estilo.LATON_OSCURO)
		var texto := "+"
		var id := "+"
		if not es_mas:
			var s: Dictionary = vistas[i]
			id = str(s["id"])
			sel = id == libreta._seccion
			col = Color(str(s["color"]))
			texto = str(s["nombre"])
		var w := 52.0 if sel else 42.0
		var hh: float = maxf(34.0, float(deseados[i]) * k) if not es_mas else alto_mas
		var r := Rect2(0, y, w, hh)
		_rects.append([r, id])
		var pts := PackedVector2Array([Vector2(0, y), Vector2(w - 9, y), Vector2(w, y + 8), Vector2(w, y + hh - 8), Vector2(w - 9, y + hh), Vector2(0, y + hh)])
		draw_colored_polygon(PackedVector2Array([pts[0] + Vector2(2, 3), pts[1] + Vector2(3, 3), pts[2] + Vector2(3, 3), pts[3] + Vector2(3, 3), pts[4] + Vector2(3, 3), pts[5] + Vector2(2, 3)]), Color(0, 0, 0, 0.3))
		if tex != null:
			draw_texture_rect(tex, r, false, col)
		else:
			draw_colored_polygon(pts, col if sel else col.darkened(0.12))
			draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[4], pts[5]]), col.darkened(0.45), 1.5, true)
			draw_line(Vector2(1, y + 2), Vector2(w - 9, y + 2), Color(1, 1, 1, 0.22), 1.5)
		if es_mas:
			draw_string(f, Vector2(0, y + hh * 0.5 + 8), "+", HORIZONTAL_ALIGNMENT_CENTER, w, 24, Estilo.PERGAMINO_CLARO)
			continue
		var txt := _ajustar(texto, f, tam, hh - 18.0)
		draw_set_transform(Vector2(w * 0.5 + 6.0, y + 9.0), PI * 0.5, Vector2.ONE)
		draw_string(f, Vector2(1, 1), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color(0, 0, 0, 0.55))
		draw_string(f, Vector2.ZERO, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Estilo.PERGAMINO_CLARO if sel else Color(Estilo.PERGAMINO_CLARO, 0.9))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if id == "__recibidas":
			var nuevas: int = libreta.datos.nuevas_recibidas()
			if nuevas > 0:
				draw_circle(Vector2(w - 11, y + hh - 14), 9.0, Estilo.LATON_CLARO)
				draw_string(Estilo.fuente_ui_negrita, Vector2(w - 11 - 4, y + hh - 9), str(nuevas), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Estilo.VINO)
		y += hh + gap


func _en(p: Vector2) -> String:
	for r in _rects:
		if (r[0] as Rect2).has_point(p):
			return str(r[1])
	return ""


func _get_tooltip(at: Vector2) -> String:
	var id := _en(at)
	if id == "" or id == "+":
		return "Nueva sección" if id == "+" else ""
	var s: Dictionary = libreta.datos.seccion(id)
	return str(s.get("nombre", "Notas recibidas"))


func _gui_input(ev: InputEvent) -> void:
	if not (ev is InputEventMouseButton) or not (ev as InputEventMouseButton).pressed:
		return
	var b := ev as InputEventMouseButton
	var id := _en(b.position)
	if id == "":
		return
	if b.button_index == MOUSE_BUTTON_LEFT:
		if id == "+":
			libreta._dialogo_nueva_seccion()
		else:
			libreta.ir_a_seccion(id)
		accept_event()
	elif b.button_index == MOUSE_BUTTON_RIGHT and id != "+" and id != "__recibidas":
		libreta._menu_de_tab(id, b.global_position)
		accept_event()
