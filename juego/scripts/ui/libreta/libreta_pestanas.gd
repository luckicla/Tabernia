extends Control
## Pestanas de secciones en el borde derecho del cuaderno: tiras de color con el nombre girado, la activa sobresale.
## Clic = ir a la seccion; clic derecho = menu (renombrar, color, mover, borrar); "+" = nueva seccion.

var libreta                       # Libreta
var _rects: Array = []            # [Rect2, id]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	clip_contents = true


func _ajustar(texto: String, f: Font, tam: int, ancho: float) -> String:
	if f.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x <= ancho:
		return texto
	var t := texto
	while t.length() > 1 and f.get_string_size(t + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x > ancho:
		t = t.left(t.length() - 1)
	return t + "…"


const REF_COLORES := [Color("7f302a"), Color("3d492c"), Color("2f3645"), Color("9f6c30"), Color("55374b"), Color("6f665d")]
var _desp := 0.0                  # desplazamiento cuando hay demasiadas pestanas
var _max_desp := 0.0
var _ultima := ""
var _seguir := ""               # seccion que debe quedar a la vista


func _region(col: Color) -> Rect2:
	var mejor := 0
	var dmin := 99.0
	for i in REF_COLORES.size():
		var c: Color = REF_COLORES[i]
		var d := absf(c.h - col.h) * 2.0 + absf(c.s - col.s) * 0.3 + absf(c.v - col.v) * 0.3
		if col.s < 0.2 or c.s < 0.2:
			d = absf(c.v - col.v) + (0.0 if (col.s < 0.2) == (c.s < 0.2) else 1.0)
		if d < dmin:
			dmin = d
			mejor = i
	var xs: Array = [9, 178, 347, 516, 684, 854]
	var x0: int = xs[mejor]
	return Rect2(x0, 45, 160, 163)


func _draw() -> void:
	_rects.clear()
	if libreta == null or libreta.datos == null:
		return
	var vistas: Array = libreta._secciones_vistas()
	var n := vistas.size() + 1
	var gap := 3.0
	var f := Estilo.fuente_versalitas
	var tam := 15
	var alto_mas := 40.0
	var deseados: Array = []
	var total := 0.0
	for s2 in vistas:
		var hd := clampf(f.get_string_size(str(s2["nombre"]), HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x + 34.0, 70.0, 200.0)
		deseados.append(hd)
		total += hd
	var libre := size.y - gap * (n - 1) - alto_mas
	var k := minf(1.0, libre / maxf(1.0, total))
	if k < 0.85:
		tam = 13
	var minimo := 78.0
	var sumado := 0.0
	for hd2 in deseados:
		sumado += maxf(minimo, float(hd2) * k)
	var zona := size.y - alto_mas - gap
	if libreta._seccion != _ultima:
		_ultima = libreta._seccion
		_seguir = _ultima
	_max_desp = maxf(0.0, sumado + gap * (n - 2) - zona)
	if _seguir != "":
		var yy := 0.0
		for j in vistas.size():
			var h2: float = maxf(minimo, float(deseados[j]) * k)
			if str(vistas[j]["id"]) == _seguir:
				_desp = clampf(_desp, yy + h2 - zona, yy)
			yy += h2 + gap
		_seguir = ""
	_desp = clampf(_desp, 0.0, _max_desp)
	var y := -_desp
	var tex: Texture2D = libreta.D.textura("pestanas")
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
		var w := 50.0 if sel else 42.0
		var hh: float = maxf(minimo, float(deseados[i]) * k) if not es_mas else alto_mas
		if es_mas:
			y = size.y - alto_mas
		if not es_mas and (y < -0.5 or y + hh > zona + 0.5):
			y += hh + gap
			continue
		var r := Rect2(0, y, w, hh)
		if y + hh >= 0.0 and y <= size.y and (es_mas or y + hh <= size.y - alto_mas):
			_rects.append([r, id])
		var pts := PackedVector2Array([Vector2(0, y), Vector2(w - 9, y), Vector2(w, y + 8), Vector2(w, y + hh - 8), Vector2(w - 9, y + hh), Vector2(0, y + hh)])
		if tex != null and not es_mas:
			draw_rect(Rect2(0, y + 3, w + 2, hh - 2), Color(0, 0, 0, 0.22))
			draw_set_transform(Vector2(w * 0.5, y + hh * 0.5), -PI * 0.5, Vector2.ONE)
			draw_texture_rect_region(tex, Rect2(-hh * 0.5, -w * 0.5, hh, w), _region(col), Color.WHITE if sel else Color(0.86, 0.86, 0.86))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_colored_polygon(PackedVector2Array([pts[0] + Vector2(2, 3), pts[1] + Vector2(3, 3), pts[2] + Vector2(3, 3), pts[3] + Vector2(3, 3), pts[4] + Vector2(3, 3), pts[5] + Vector2(2, 3)]), Color(0, 0, 0, 0.3))
			draw_colored_polygon(pts, col if sel else col.darkened(0.12))
			draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[4], pts[5]]), col.darkened(0.45), 1.5, true)
		if es_mas:
			draw_string(f, Vector2(0, y + hh * 0.5 + 8), "+", HORIZONTAL_ALIGNMENT_CENTER, w, 26, Estilo.PERGAMINO_CLARO)
			continue
		var txt := _ajustar(texto, f, tam, hh - 22.0)
		draw_set_transform(Vector2(w * 0.5 + 5.0, y + 12.0), PI * 0.5, Vector2.ONE)
		draw_string(f, Vector2(1, 1), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color(0, 0, 0, 0.7))
		draw_string(f, Vector2.ZERO, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color("fff4d6") if sel else Color(1, 0.96, 0.84, 0.92))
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
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and _max_desp > 0.0:
		var bb := ev as InputEventMouseButton
		if bb.button_index == MOUSE_BUTTON_WHEEL_DOWN or bb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_desp = clampf(_desp + (50.0 if bb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -50.0), 0.0, _max_desp)
			queue_redraw()
			accept_event()
			return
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
