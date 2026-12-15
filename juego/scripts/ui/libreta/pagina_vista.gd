class_name PaginaVista
extends Control
## Una pagina de la libreta: fondo (rejilla), una textura con todo el contenido (SubViewport que solo se repinta
## cuando algo cambia) y una capa ligera encima para lo que se esta haciendo (trazo en curso, seleccion, goma).
## Los elementos son datos (trazos vectoriales, formas, sellos...) en pagina["datos"]; no hay un nodo por elemento.

const D := preload("res://scripts/ui/libreta/libreta_dibujo.gd")
const Datos := preload("res://scripts/ui/libreta/libreta_datos.gd")
const Hist := preload("res://scripts/ui/libreta/libreta_historial.gd")
const Lienzo := preload("res://scripts/ui/libreta/libreta_lienzo.gd")

signal cambiado(pagina: Dictionary)
signal activada(vista: Control)
signal pedir_zoom(factor: float, pos_global: Vector2)
signal pedir_pan(delta: Vector2)
signal pedir_imagen(pos: Vector2)
signal pedir_nueva_pagina(lado: String)
signal pedir_copiar(pagina: Dictionary)
signal pedir_hoja_en_blanco

var pagina: Dictionary = {}
var opc: LibretaOpciones
var lado := "izq"
var solo_lectura := false
var numero := 0
var marcada := false         ## tiene el marcapaginas
var etiqueta_autor := ""

var _sv: SubViewport
var _lienzo: Node2D
var _tr: TextureRect
var _sobre: Control
var _pliegue: Control
var _boton_nueva: Button
var _boton_copiar: Button
var _escala_raster := 1.0
var _en_vuelo := false
var _hop := 0
var _ciclo_completo := false
var _completo_pend := false
var _cola: Array = []
var _omitir: Dictionary = {}
var _sel: Array = []                  # [[lista, id], ...]
var _arr := {}                        # arrastre en curso
var _mouse := Vector2(-100, -100)
var _te: TextEdit = null
var _te_id := ""
var _te_nuevo := false
var _te_antes := ""
var _t_redib := 0
var _redib_pend := false
var _hist_clave := ""
var _hist_t := 0
var _mov_delta := Vector2.ZERO
var _trazo_pts: Array = []
var _trazo_t := 0
var _trazo_f := 1.0
var _forma_vivo: Dictionary = {}
var _marq := Rect2()
var _cache_bb := {}


func _init() -> void:
	custom_minimum_size = Vector2(D.PW, D.PH)
	size = Vector2(D.PW, D.PH)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK
	clip_contents = true


func _ready() -> void:
	_sv = SubViewport.new()
	_sv.transparent_bg = true
	_sv.disable_3d = true
	_sv.gui_disable_input = true
	_sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_sv.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_poner_tam_raster(1.0)
	add_child(_sv)
	_lienzo = Lienzo.new()
	_sv.add_child(_lienzo)
	_tr = TextureRect.new()
	_tr.texture = _sv.get_texture()
	_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tr.stretch_mode = TextureRect.STRETCH_SCALE
	_tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_tr.size = Vector2(D.PW, D.PH)
	_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tr)
	_pliegue = Control.new()
	_pliegue.size = Vector2(D.PW, D.PH)
	_pliegue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pliegue.draw.connect(_dibujar_pliegue)
	add_child(_pliegue)
	_sobre = Control.new()
	_sobre.size = Vector2(D.PW, D.PH)
	_sobre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sobre.draw.connect(_dibujar_sobre)
	add_child(_sobre)
	_boton_nueva = Button.new()
	_boton_nueva.text = "Añadir página aquí"
	_boton_nueva.pressed.connect(func() -> void: pedir_nueva_pagina.emit(lado))
	_boton_nueva.position = Vector2(D.PW * 0.5 - 90, D.PH * 0.5 - 18)
	_boton_nueva.custom_minimum_size = Vector2(180, 36)
	_boton_nueva.visible = false
	add_child(_boton_nueva)
	_boton_copiar = Button.new()
	_boton_copiar.text = "Copiar a mi libreta"
	_boton_copiar.pressed.connect(func() -> void: pedir_copiar.emit(pagina))
	_boton_copiar.position = Vector2(D.PW * 0.5 - 90, D.PH - 64)
	_boton_copiar.custom_minimum_size = Vector2(180, 32)
	_boton_copiar.visible = false
	add_child(_boton_copiar)


func _poner_tam_raster(e: float) -> void:
	_escala_raster = e
	_sv.size = Vector2i(int(D.PW * e), int(D.PH * e))
	_sv.size_2d_override = Vector2i(int(D.PW), int(D.PH))
	_sv.size_2d_override_stretch = true


## Resolucion de la textura segun el zoom efectivo en pantalla (1, 1,5 o 2 veces el tamano logico).
func ajustar_resolucion(zoom_pantalla: float) -> void:
	var e := 1.0 if zoom_pantalla <= 1.05 else (1.5 if zoom_pantalla <= 1.6 else 2.0)
	if e != _escala_raster:
		_poner_tam_raster(e)
		redibujar()


# ------------------------------------------------------------------ pagina asignada
func tipo() -> String:
	return str(pagina.get("tipo_pagina", "lisa"))


func contexto() -> Dictionary:
	return {"omitir": _omitir, "texturas": Datos.texturas}


func asignar(p: Dictionary, lado_: String, lectura: bool, num: int, tiene_marca: bool) -> void:
	_cerrar_editor()
	_sel.clear()
	_omitir = {}
	_arr = {}
	_cache_bb.clear()
	pagina = p
	lado = lado_
	solo_lectura = lectura
	numero = num
	marcada = tiene_marca
	_boton_nueva.visible = p.is_empty()
	_boton_copiar.visible = lectura and not p.is_empty()
	_tr.visible = not p.is_empty()
	_actualizar_cursor()
	if not p.is_empty():
		_pedir_texturas()
		_tr.modulate.a = 0.0
		redibujar()
	else:
		_tr.modulate.a = 0.0
	queue_redraw()
	_pliegue.queue_redraw()
	_sobre.queue_redraw()


func _pedir_texturas() -> void:
	for im in pagina["datos"].get("imagenes", []):
		var ref := str(im.get("ref", ""))
		if ref != "" and not Datos.texturas.has(ref):
			Datos.pedir_textura(ref, func() -> void:
				if is_instance_valid(self) and not pagina.is_empty():
					redibujar())


func _draw() -> void:
	if pagina.is_empty():
		D.dibujar_fondo(self, "lisa")
	else:
		D.dibujar_fondo(self, tipo())
	var f := Estilo.fuente_versalitas
	var txt := "%d" % numero if numero > 0 else ""
	if txt != "":
		draw_string(f, Vector2(0, D.PH - 16), txt, HORIZONTAL_ALIGNMENT_CENTER, D.PW, 15, Color(Estilo.TINTA_SUAVE, 0.8))


func _dibujar_pliegue() -> void:
	var w := 38.0
	var n := 12
	for i in n:
		var a := 0.26 * pow(1.0 - float(i) / n, 2.0)
		var x := (D.PW - w + w * i / n) if lado == "izq" else (w * (n - 1 - i) / n)
		_pliegue.draw_rect(Rect2(x, 0, w / n + 0.6, D.PH), Color(0.12, 0.06, 0.02, a))
	# luz leve en el borde exterior
	var xe := 0.0 if lado == "izq" else D.PW - 2.0
	_pliegue.draw_rect(Rect2(xe, 0, 2.0, D.PH), Color(0.2, 0.1, 0.04, 0.12))


# ------------------------------------------------------------------ raster
## La textura de la pagina se actualiza en "ciclos" (dibujar + renderizar, esperando dos fotogramas): un ciclo completo
## repinta todo; uno incremental solo anade lo nuevo sobre lo que ya hay (el SubViewport no se borra). Mientras hay un
## ciclo en vuelo, los cambios se encolan, asi no se pierde ninguno.
func redibujar() -> void:
	if _sv == null or pagina.is_empty():
		return
	_t_redib = Time.get_ticks_msec()
	_redib_pend = false
	_completo_pend = true
	_cola.clear()
	_arrancar_ciclo()


func _incremental(lista: String, e: Dictionary) -> void:
	if _sv == null or _completo_pend:
		return   # el repintado completo que viene ya lo incluye
	_cola.append([lista, e])
	_arrancar_ciclo()


func _arrancar_ciclo() -> void:
	if _en_vuelo or _sv == null:
		return
	_en_vuelo = true
	_hop = 0
	var l: Variant = _lienzo
	l.pagina = pagina
	l.contexto = contexto()
	if _completo_pend:
		_completo_pend = false
		_ciclo_completo = true
		l.modo = "completo"
		l.extras = []
		_sv.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	else:
		_ciclo_completo = false
		l.modo = "incremental"
		l.extras = _cola
		_cola = []
		_sv.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	_lienzo.queue_redraw()
	_sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.frame_post_draw.connect(_tras_dibujo, CONNECT_ONE_SHOT)


func _tras_dibujo() -> void:
	if _sv == null:
		return
	_hop += 1
	if _hop < 2:
		RenderingServer.frame_post_draw.connect(_tras_dibujo, CONNECT_ONE_SHOT)
		return
	_en_vuelo = false
	if _ciclo_completo:
		_sv.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		if not pagina.is_empty():
			_tr.modulate.a = 1.0
	if _completo_pend or not _cola.is_empty():
		_arrancar_ciclo()


func _pedir_redibujo() -> void:
	if Time.get_ticks_msec() - _t_redib >= 45:
		redibujar()
	else:
		_redib_pend = true
		set_process(true)


func _process(_dt: float) -> void:
	if _redib_pend and Time.get_ticks_msec() - _t_redib >= 45:
		redibujar()
	if not _redib_pend:
		set_process(false)


# ------------------------------------------------------------------ datos
func _datos() -> Dictionary:
	return pagina["datos"]


func _buscar(lista: String, id: String) -> Dictionary:
	for e in _datos().get(lista, []):
		if str(e.get("id", "")) == id:
			return e
	return {}


func _historial(clave: String = "") -> void:
	## Guarda el estado anterior para deshacer. Con clave, agrupa cambios seguidos del mismo ajuste.
	if clave != "" and clave == _hist_clave and Time.get_ticks_msec() - _hist_t < 1200:
		_hist_t = Time.get_ticks_msec()
		return
	_hist_clave = clave
	_hist_t = Time.get_ticks_msec()
	Hist.empujar(str(pagina["id"]), _datos())


func _hubo_cambio() -> void:
	cambiado.emit(pagina)
	_sobre.queue_redraw()


func puede_editar() -> bool:
	return not pagina.is_empty() and not solo_lectura


func deshacer() -> bool:
	if pagina.is_empty() or solo_lectura:
		return false
	_cerrar_editor()
	if Hist.deshacer(str(pagina["id"]), _datos()):
		_sel.clear()
		_cache_bb.clear()
		redibujar()
		_hubo_cambio()
		return true
	return false


func rehacer() -> bool:
	if pagina.is_empty() or solo_lectura:
		return false
	_cerrar_editor()
	if Hist.rehacer(str(pagina["id"]), _datos()):
		_sel.clear()
		_cache_bb.clear()
		redibujar()
		_hubo_cambio()
		return true
	return false


# ------------------------------------------------------------------ cursor y teclas
func _actualizar_cursor() -> void:
	if pagina.is_empty() or solo_lectura or opc == null:
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		return
	match opc.herramienta:
		"texto":
			mouse_default_cursor_shape = Control.CURSOR_IBEAM
		"seleccionar":
			mouse_default_cursor_shape = Control.CURSOR_ARROW
		"mano":
			mouse_default_cursor_shape = Control.CURSOR_DRAG
		_:
			mouse_default_cursor_shape = Control.CURSOR_CROSS


func herramienta_cambiada() -> void:
	_cerrar_editor()
	_arr = {}
	_forma_vivo = {}
	_trazo_pts = []
	_marq = Rect2()
	if opc.herramienta != "seleccionar":
		_sel.clear()
	_actualizar_cursor()
	_sobre.queue_redraw()


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var b := ev as InputEventMouseButton
		if b.pressed and (b.button_index == MOUSE_BUTTON_WHEEL_UP or b.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var arriba := b.button_index == MOUSE_BUTTON_WHEEL_UP
			if b.ctrl_pressed:
				pedir_zoom.emit(1.12 if arriba else 1.0 / 1.12, b.global_position)
			else:
				pedir_pan.emit(Vector2(0, 70.0 if arriba else -70.0))
			accept_event()
			return
		if b.button_index == MOUSE_BUTTON_MIDDLE:
			_arr = {"t": "pan"} if b.pressed else {}
			accept_event()
			return
		if b.button_index == MOUSE_BUTTON_LEFT or b.button_index == MOUSE_BUTTON_RIGHT:
			activada.emit(self)
			if b.pressed:
				grab_focus()
				_pulsar(b)
			else:
				_soltar(b)
			accept_event()
	elif ev is InputEventMouseMotion:
		_mover_raton(ev as InputEventMouseMotion)
	elif ev is InputEventKey and (ev as InputEventKey).pressed:
		_tecla(ev as InputEventKey)


func _tecla(k: InputEventKey) -> void:
	if not puede_editar() or _te != null:
		return
	match k.keycode:
		KEY_DELETE, KEY_BACKSPACE:
			if not _sel.is_empty():
				borrar_seleccion()
				accept_event()
		KEY_ESCAPE:
			_sel.clear()
			_sobre.queue_redraw()
		KEY_D:
			if k.ctrl_pressed:
				duplicar_seleccion()
				accept_event()
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
			if not _sel.is_empty():
				var paso := 10.0 if k.shift_pressed else 1.0
				var d := Vector2(float(k.keycode == KEY_RIGHT) - float(k.keycode == KEY_LEFT), float(k.keycode == KEY_DOWN) - float(k.keycode == KEY_UP)) * paso
				_historial("flechas")
				for s in _sel:
					D.mover(str(s[0]), _buscar(str(s[0]), str(s[1])), d)
				_cache_bb.clear()
				redibujar()
				_hubo_cambio()
				accept_event()


# ------------------------------------------------------------------ pulsar
func _snap(p: Vector2) -> Vector2:
	if opc.iman and D.tiene_celdas(tipo()):
		return D.iman_a(tipo(), p)
	return p


func _pulsar(b: InputEventMouseButton) -> void:
	if pagina.is_empty():
		return
	var p := b.position
	if solo_lectura:
		return
	var der := b.button_index == MOUSE_BUTTON_RIGHT
	var h := opc.herramienta
	if h == "mano":
		_arr = {"t": "pan"}
		return
	match h:
		"texto":
			if der:
				return
			var id := _bloque_en(p)
			if id != "":
				_editar(id, false)
			else:
				_nuevo_bloque(p)
		"pluma", "lapiz":
			if der:
				return
			_trazo_pts = [Vector3(p.x, p.y, _factor_inicial(h))]
			_trazo_t = Time.get_ticks_msec()
			_trazo_f = _factor_inicial(h)
			_arr = {"t": "trazo"}
			_sobre.queue_redraw()
		"goma":
			_historial()
			_arr = {"t": "goma", "cambio": false}
			_borrar_en(p)
		"linea", "flecha", "rect", "circulo", "hex":
			if der:
				return
			var a := _snap(p)
			_arr = {"t": "forma", "a": a}
			_forma_vivo = _hacer_forma(h, a, a)
		"casillas":
			if not D.tiene_celdas(tipo()):
				return
			_historial()
			_arr = {"t": "casillas", "borrar": der, "cambio": false}
			_pintar_casilla(p, der)
		"sello":
			if der:
				return
			var c := _snap(p)
			if D.tiene_celdas(tipo()) and opc.iman:
				var cc := D.celda_de(tipo(), p)
				if cc.x >= 0:
					c = D.centro_de(tipo(), cc)
			_historial()
			var s := {"id": D.nuevo_id(), "k": opc.sello, "x": snappedf(c.x, 0.1), "y": snappedf(c.y, 0.1), "s": 44.0}
			_datos()["sellos"].append(s)
			_incremental("sellos", s)
			_sel = [["sellos", s["id"]]]
			_hubo_cambio()
		"imagen":
			if not der:
				pedir_imagen.emit(p)
		"reloj":
			_pulsar_reloj(p, der)
		"seleccionar":
			_pulsar_seleccion(b)


func _factor_inicial(h: String) -> float:
	return 0.8 if h == "pluma" else 0.95


func _hacer_forma(t: String, a: Vector2, b: Vector2) -> Dictionary:
	return {"id": D.nuevo_id(), "t": t, "a": [snappedf(a.x, 0.1), snappedf(a.y, 0.1)], "b": [snappedf(b.x, 0.1), snappedf(b.y, 0.1)],
		"c": opc.color, "g": opc.grosor, "o": opc.opacidad, "r": opc.relleno}


# ------------------------------------------------------------------ movimiento del raton
func _mover_raton(m: InputEventMouseMotion) -> void:
	_mouse = m.position
	if _arr.is_empty():
		if pagina != {} and opc != null and opc.herramienta == "goma":
			_sobre.queue_redraw()
		return
	var p := m.position
	match str(_arr["t"]):
		"pan":
			pedir_pan.emit(m.relative * get_global_transform().get_scale())
		"trazo":
			_alargar_trazo(m)
		"goma":
			_borrar_en(p)
			_sobre.queue_redraw()
		"forma":
			var q := _snap(p)
			if m.shift_pressed:
				q = _restringir(str(opc.herramienta), _arr["a"], q)
			_forma_vivo = _hacer_forma(opc.herramienta, _arr["a"], q)
			_sobre.queue_redraw()
		"casillas":
			_pintar_casilla(p, bool(_arr["borrar"]))
		"mover":
			_mover_seleccion(p)
		"marquesina":
			_marq = Rect2(_arr["a"], p - Vector2(_arr["a"])).abs()
			_sobre.queue_redraw()
		"redim":
			_redimensionar(p)


func _restringir(h: String, a: Vector2, q: Vector2) -> Vector2:
	var d := q - a
	if h == "rect":
		var m := maxf(absf(d.x), absf(d.y))
		return a + Vector2(signf(d.x) * m, signf(d.y) * m)
	var ang := snappedf(d.angle(), PI / 4.0)
	return a + Vector2(cos(ang), sin(ang)) * d.length()


func _alargar_trazo(m: InputEventMouseMotion) -> void:
	var ult: Vector3 = _trazo_pts[_trazo_pts.size() - 1]
	var d := Vector2(ult.x, ult.y).distance_to(m.position)
	if d < 1.6 or _trazo_pts.size() > 3000:
		return
	var ahora := Time.get_ticks_msec()
	var dt := maxf(1.0, float(ahora - _trazo_t))
	_trazo_t = ahora
	var objetivo: float
	if m.pressure > 0.0 and m.pressure < 0.99:
		objetivo = 0.35 + m.pressure * 0.95            # tableta: presion real
	else:
		var v := d / dt * 1000.0                         # pixeles por segundo
		var rapido := clampf((v - 80.0) / 1500.0, 0.0, 1.0)
		objetivo = lerpf(1.25, 0.5, rapido) if opc.herramienta == "pluma" else lerpf(1.05, 0.8, rapido)
	_trazo_f = lerpf(_trazo_f, objetivo, 0.3)
	_trazo_pts.append(Vector3(m.position.x, m.position.y, _trazo_f))
	_sobre.queue_redraw()


func _trazo_dict(pts: Array) -> Dictionary:
	var lapiz := opc.herramienta == "lapiz"
	return {"id": D.nuevo_id(), "t": "lapiz" if lapiz else "pluma", "c": opc.color,
		"g": opc.grosor * (0.7 if lapiz else 1.0), "o": minf(opc.opacidad, 0.88) if lapiz else opc.opacidad, "p": D.a_plano(pts)}


# ------------------------------------------------------------------ soltar
func _soltar(_b: InputEventMouseButton) -> void:
	if _arr.is_empty():
		return
	var t := str(_arr["t"])
	match t:
		"trazo":
			var pts: Array = D.suavizar(_trazo_pts)
			var tz := _trazo_dict(pts)
			_historial()
			_datos()["trazos"].append(tz)
			_incremental("trazos", tz)
			_trazo_pts = []
			_hubo_cambio()
		"forma":
			var f := _forma_vivo
			if not f.is_empty() and Vector2(f["a"][0], f["a"][1]).distance_to(Vector2(f["b"][0], f["b"][1])) > 3.0:
				_historial()
				_datos()["formas"].append(f)
				_incremental("formas", f)
				_hubo_cambio()
			_forma_vivo = {}
		"goma":
			if bool(_arr.get("cambio", false)):
				redibujar()
				_hubo_cambio()
			else:
				Hist.descartar_ultimo(str(pagina["id"]))
		"casillas":
			if bool(_arr.get("cambio", false)):
				if bool(_arr["borrar"]):
					redibujar()
				_hubo_cambio()
			else:
				Hist.descartar_ultimo(str(pagina["id"]))
		"mover":
			_terminar_mover()
		"marquesina":
			_terminar_marquesina()
		"redim":
			_omitir = {}
			redibujar()
			_hubo_cambio()
	_arr = {}
	_sobre.queue_redraw()


# ------------------------------------------------------------------ goma y casillas
func _borrar_en(p: Vector2) -> void:
	var radio := maxf(6.0, opc.grosor * 3.0)
	if D.borrar_en(_datos(), p, radio, tipo()):
		_arr["cambio"] = true
		_cache_bb.clear()
		_pedir_redibujo()


func _pintar_casilla(p: Vector2, borrar: bool) -> void:
	var c := D.celda_de(tipo(), p)
	if c.x < 0:
		return
	var k := "%d,%d" % [c.x, c.y]
	var cas: Dictionary = _datos()["casillas"]
	if borrar:
		if cas.has(k):
			cas.erase(k)
			_arr["cambio"] = true
			_pedir_redibujo()
		return
	if str(cas.get(k, "")) == opc.color:
		return
	cas[k] = opc.color
	_arr["cambio"] = true
	_incremental("casillas", {"k": k, "c": opc.color})


# ------------------------------------------------------------------ relojes
func _pulsar_reloj(p: Vector2, der: bool) -> void:
	for r in _datos()["relojes"]:
		if D.distancia_a("relojes", r, p, tipo()) <= 0.0:
			_historial()
			var n := int(r["n"])
			r["v"] = clampi(int(r["v"]) + (-1 if der else 1), 0, n)
			redibujar()
			_hubo_cambio()
			return
	if der:
		return
	_historial()
	var c := _snap(p)
	var r2 := {"id": D.nuevo_id(), "x": snappedf(c.x, 0.1), "y": snappedf(c.y, 0.1), "r": 48.0, "n": opc.reloj_n, "v": 0, "c": "#7a1f22"}
	_datos()["relojes"].append(r2)
	_incremental("relojes", r2)
	_sel = [["relojes", r2["id"]]]
	_hubo_cambio()


# ------------------------------------------------------------------ seleccion
func _bbox(lista: String, e: Dictionary) -> Rect2:
	return D.bbox_de(lista, e, tipo())


func _elemento_en(p: Vector2) -> Array:
	var tol := 7.0
	# de arriba abajo
	for lista in ["trazos", "formas", "sellos", "relojes", "bloques", "imagenes", "tablas"]:
		var arr: Array = _datos().get(lista, [])
		for i in range(arr.size() - 1, -1, -1):
			var e: Dictionary = arr[i]
			var lim := tol if lista in ["trazos", "formas"] else 2.0
			if D.distancia_a(lista, e, p, tipo()) <= lim:
				return [lista, str(e["id"])]
	return []


func _pulsar_seleccion(b: InputEventMouseButton) -> void:
	var p := b.position
	if b.button_index == MOUSE_BUTTON_RIGHT:
		return
	# asa de redimensionar
	if _sel.size() == 1:
		var e := _buscar(str(_sel[0][0]), str(_sel[0][1]))
		if not e.is_empty() and str(_sel[0][0]) in ["sellos", "imagenes", "bloques"]:
			var bb := _bbox(str(_sel[0][0]), e)
			if bb.end.distance_to(p) < 10.0:
				_historial()
				_arr = {"t": "redim", "lista": _sel[0][0], "id": _sel[0][1]}
				_omitir = {str(_sel[0][1]): true}
				redibujar()
				return
	var hit := _elemento_en(p)
	if hit.is_empty():
		if not b.shift_pressed:
			_sel.clear()
		_arr = {"t": "marquesina", "a": p}
		_marq = Rect2(p, Vector2.ZERO)
		_sobre.queue_redraw()
		return
	if b.double_click:
		if hit[0] == "bloques":
			_editar(str(hit[1]), false)
			return
		if hit[0] == "relojes":
			var r := _buscar("relojes", str(hit[1]))
			_historial()
			r["v"] = clampi(int(r["v"]) + (-1 if b.shift_pressed else 1), 0, int(r["n"]))
			redibujar()
			_hubo_cambio()
			return
	var ya := false
	for s in _sel:
		if s[0] == hit[0] and s[1] == hit[1]:
			ya = true
	if b.shift_pressed:
		if ya:
			_sel = _sel.filter(func(s): return not (s[0] == hit[0] and s[1] == hit[1]))
		else:
			_sel.append(hit)
	elif not ya:
		_sel = [hit]
	_arr = {"t": "mover", "ini": b.position, "movido": false}
	_mov_delta = Vector2.ZERO
	_sobre.queue_redraw()


func _mover_seleccion(p: Vector2) -> void:
	var d: Vector2 = p - Vector2(_arr["ini"])
	if not bool(_arr["movido"]):
		if d.length() < 3.0:
			return
		_arr["movido"] = true
		_historial()
		_omitir = {}
		for s in _sel:
			_omitir[str(s[1])] = true
		redibujar()
	_mov_delta = d
	_sobre.queue_redraw()


func _terminar_mover() -> void:
	if bool(_arr.get("movido", false)):
		var d := _mov_delta
		if opc.iman and D.tiene_celdas(tipo()) and _sel.size() == 1 and str(_sel[0][0]) in ["sellos", "relojes"]:
			var e0 := _buscar(str(_sel[0][0]), str(_sel[0][1]))
			var destino := D.iman_a(tipo(), Vector2(float(e0["x"]), float(e0["y"])) + d)
			if str(_sel[0][0]) == "sellos" or str(_sel[0][0]) == "relojes":
				var cc := D.celda_de(tipo(), Vector2(float(e0["x"]), float(e0["y"])) + d)
				if cc.x >= 0:
					destino = D.centro_de(tipo(), cc)
			d = destino - Vector2(float(e0["x"]), float(e0["y"]))
		for s in _sel:
			var e := _buscar(str(s[0]), str(s[1]))
			if not e.is_empty():
				if str(s[0]) == "bloques":
					D.mover("bloques", e, d)
					e["y"] = D.snap_y_texto(float(e["y"]), e, tipo())
				else:
					D.mover(str(s[0]), e, d)
		_omitir = {}
		_mov_delta = Vector2.ZERO
		_cache_bb.clear()
		redibujar()
		_hubo_cambio()
	_omitir = {}


func _terminar_marquesina() -> void:
	if _marq.size.length() > 4.0:
		var vistos := {}
		for s in _sel:
			vistos[str(s[1])] = true
		for lista in ["trazos", "formas", "sellos", "relojes", "bloques", "imagenes", "tablas"]:
			for e in _datos().get(lista, []):
				if _marq.intersects(_bbox(lista, e)) and not vistos.has(str(e["id"])):
					_sel.append([lista, str(e["id"])])
	_marq = Rect2()


func _redimensionar(p: Vector2) -> void:
	var lista := str(_arr["lista"])
	var e := _buscar(lista, str(_arr["id"]))
	if e.is_empty():
		return
	match lista:
		"sellos":
			var d := Vector2(float(e["x"]), float(e["y"])).distance_to(p)
			e["s"] = clampf(d * 1.4142, 16.0, 260.0)
		"imagenes":
			var w := maxf(30.0, (p.x - (float(e["x"]) - float(e["w"]) * 0.5)) - 6.0)
			var k := float(e["h"]) / maxf(1.0, float(e["w"]))
			var cx0 := float(e["x"]) - float(e["w"]) * 0.5
			var cy0 := float(e["y"]) - float(e["h"]) * 0.5
			e["w"] = clampf(w, 30.0, 460.0)
			e["h"] = float(e["w"]) * k
			e["x"] = cx0 + float(e["w"]) * 0.5
			e["y"] = cy0 + float(e["h"]) * 0.5
		"bloques":
			e["w"] = clampf(p.x - float(e["x"]), 60.0, D.PW - float(e["x"]) - 6.0)
	_cache_bb.clear()
	_sobre.queue_redraw()


func borrar_seleccion() -> void:
	if _sel.is_empty() or not puede_editar():
		return
	_historial()
	var ids := {}
	for s in _sel:
		ids[str(s[1])] = true
	for lista in ["trazos", "formas", "sellos", "imagenes", "relojes", "bloques", "tablas"]:
		_datos()[lista] = (_datos()[lista] as Array).filter(func(e): return not ids.has(str(e["id"])))
	_sel.clear()
	redibujar()
	_hubo_cambio()


func duplicar_seleccion() -> void:
	if _sel.is_empty() or not puede_editar():
		return
	_historial()
	var nuevas: Array = []
	for s in _sel:
		var e := _buscar(str(s[0]), str(s[1]))
		if e.is_empty():
			continue
		var c := e.duplicate(true)
		c["id"] = D.nuevo_id()
		D.mover(str(s[0]), c, Vector2(18, 18))
		_datos()[str(s[0])].append(c)
		nuevas.append([str(s[0]), c["id"]])
	_sel = nuevas
	redibujar()
	_hubo_cambio()


func seleccion_vacia() -> bool:
	return _sel.is_empty()


# ------------------------------------------------------------------ texto
func _bloque_en(p: Vector2) -> String:
	var arr: Array = _datos()["bloques"]
	for i in range(arr.size() - 1, -1, -1):
		var bb := _bbox("bloques", arr[i]).grow(4.0)
		if bb.has_point(p):
			return str(arr[i]["id"])
	return ""


func _celda_de_tabla(p: Vector2) -> Rect2:
	for t in _datos()["tablas"]:
		var r := Rect2(float(t["x"]), float(t["y"]), float(t["w"]), float(t["h"]))
		if r.has_point(p):
			var cw := r.size.x / int(t["cols"])
			var ch := r.size.y / int(t["rows"])
			return Rect2(r.position.x + floorf((p.x - r.position.x) / cw) * cw, r.position.y + floorf((p.y - r.position.y) / ch) * ch, cw, ch)
	return Rect2()


func _nuevo_bloque(p: Vector2) -> void:
	_historial()
	var b := {"id": D.nuevo_id(), "x": p.x, "y": p.y, "w": minf(300.0, D.PW - p.x - 18.0), "t": "", "tam": opc.tam_texto, "c": opc.color,
		"e": opc.estilo, "b": opc.negrita, "i": opc.cursiva}
	var celda := _celda_de_tabla(p)
	if celda.size.x > 0.0:
		b["x"] = celda.position.x + 6.0
		b["y"] = celda.position.y + (celda.size.y - D.paso_de(b, tipo())) * 0.5
		b["w"] = celda.size.x - 12.0
	else:
		b["x"] = snappedf(clampf(p.x, 8.0, D.PW - 80.0), 0.5)
		b["y"] = D.snap_y_texto(p.y - 10.0, b, tipo())
		b["w"] = minf(300.0, D.PW - float(b["x"]) - 18.0)
	_datos()["bloques"].append(b)
	_editar(str(b["id"]), true, false)


## Crea un bloque con texto sin pasar por el raton (plantillas, pruebas).
func anadir_bloque(x: float, y: float, texto: String, estilo := "normal", tam := 20, ancho := 300.0) -> Dictionary:
	_historial()
	var b := {"id": D.nuevo_id(), "x": x, "y": y, "w": ancho, "t": texto, "tam": tam, "c": opc.color, "e": estilo, "b": opc.negrita, "i": opc.cursiva}
	_datos()["bloques"].append(b)
	_incremental("bloques", b)
	_hubo_cambio()
	return b


func _editar(id: String, nuevo: bool, guardar_historial: bool = true) -> void:
	_cerrar_editor()
	var b := _buscar("bloques", id)
	if b.is_empty():
		return
	if guardar_historial:
		_historial()
	_te_id = id
	_te_nuevo = nuevo
	_te_antes = str(b["t"])
	_omitir = {id: true}
	_sel = [["bloques", id]]
	redibujar()
	_te = TextEdit.new()
	_te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_te.scroll_fit_content_height = true
	_te.scroll_fit_content_width = false
	_te.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_te.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_te.add_theme_stylebox_override("read_only", StyleBoxEmpty.new())
	_te.add_theme_color_override("caret_color", Estilo.VINO)
	_te.add_theme_color_override("selection_color", Color(Estilo.VINO, 0.3))
	_te.add_theme_color_override("background_color", Color(1, 1, 1, 0.0))
	_te.text = _te_antes
	_te.position = Vector2(float(b["x"]), float(b["y"]))
	_estilo_editor(b)
	add_child(_te)
	_te.grab_focus()
	var ult := _te.get_line_count() - 1
	_te.set_caret_line(ult)
	_te.set_caret_column(_te.get_line(ult).length())
	_te.text_changed.connect(_al_escribir)
	_te.focus_exited.connect(_cerrar_editor)
	_te.gui_input.connect(_tecla_editor)
	_sobre.queue_redraw()


func _estilo_editor(b: Dictionary) -> void:
	if _te == null:
		return
	var f := D.fuente_de(b)
	var tam := D.tam_de(b)
	_te.add_theme_font_override("font", f)
	_te.add_theme_font_size_override("font_size", tam)
	_te.add_theme_color_override("font_color", Color(str(b.get("c", "#2b1b0e"))))
	var paso := D.paso_de(b, tipo())
	_te.add_theme_constant_override("line_spacing", int(paso - f.get_height(tam)))
	_te.size = Vector2(float(b["w"]) + 4.0, paso)
	_te.custom_minimum_size = Vector2(float(b["w"]) + 4.0, paso)
	# misma posicion que el texto dibujado
	_te.position = Vector2(float(b["x"]), float(b["y"]))


func _tecla_editor(ev: InputEvent) -> void:
	if ev is InputEventKey and (ev as InputEventKey).pressed and (ev as InputEventKey).keycode == KEY_ESCAPE:
		_cerrar_editor()
		accept_event()


func _al_escribir() -> void:
	var b := _buscar("bloques", _te_id)
	if b.is_empty() or _te == null:
		return
	b["t"] = _te.text
	cambiado.emit(pagina)
	_sobre.queue_redraw()


func editando() -> bool:
	return _te != null


func _cerrar_editor() -> void:
	if _te == null:
		return
	var te := _te
	_te = null
	var id := _te_id
	_te_id = ""
	var b := _buscar("bloques", id)
	if not b.is_empty():
		b["t"] = te.text
		if te.text.strip_edges() == "":
			_datos()["bloques"] = (_datos()["bloques"] as Array).filter(func(e): return str(e["id"]) != id)
			if _te_nuevo:
				Hist.descartar_ultimo(str(pagina["id"]))
			else:
				pass
		elif te.text == _te_antes and not _te_nuevo:
			Hist.descartar_ultimo(str(pagina["id"]))
	te.queue_free()
	_omitir = {}
	_sel.clear()
	_cache_bb.clear()
	if not pagina.is_empty():
		redibujar()
		cambiado.emit(pagina)
	_sobre.queue_redraw()


# ------------------------------------------------------------------ cambios de opciones sobre lo seleccionado
func opciones_cambiadas(clave: String) -> void:
	if pagina.is_empty() or solo_lectura:
		return
	if clave == "herramienta":
		herramienta_cambiada()
		return
	var cambio := false
	var ids: Array = []
	for s in _sel:
		ids.append(s)
	if _te != null:
		ids = [["bloques", _te_id]]
	if ids.is_empty():
		return
	var mapa := {"color": "c", "tam_texto": "tam", "negrita": "b", "cursiva": "i", "estilo": "e"}
	for s in ids:
		var e := _buscar(str(s[0]), str(s[1]))
		if e.is_empty():
			continue
		match str(s[0]):
			"bloques":
				if mapa.has(clave):
					if cambio == false:
						_historial("op_" + clave)
					e[mapa[clave]] = opc.get(clave)
					cambio = true
			"formas":
				if clave in ["color", "grosor", "opacidad", "relleno"]:
					if cambio == false:
						_historial("op_" + clave)
					var k: String = {"color": "c", "grosor": "g", "opacidad": "o", "relleno": "r"}[clave]
					e[k] = opc.get(clave)
					cambio = true
			"trazos":
				if clave in ["color", "opacidad"]:
					if cambio == false:
						_historial("op_" + clave)
					e[{"color": "c", "opacidad": "o"}[clave]] = opc.get(clave)
					cambio = true
			"relojes":
				if clave == "color":
					if cambio == false:
						_historial("op_" + clave)
					e["c"] = opc.color
					cambio = true
				elif clave == "reloj_n":
					if cambio == false:
						_historial("op_" + clave)
					e["n"] = opc.reloj_n
					e["v"] = mini(int(e["v"]), int(e["n"]))
					cambio = true
	if cambio:
		_cache_bb.clear()
		if _te != null:
			_estilo_editor(_buscar("bloques", _te_id))
		redibujar()
		_hubo_cambio()


# ------------------------------------------------------------------ capa superior
func _dibujar_sobre() -> void:
	if pagina.is_empty():
		return
	# aviso de nota pasada
	var aviso := str(_datos().get("aviso", ""))
	if aviso != "":
		_sobre.draw_rect(Rect2(0, 0, D.PW, 30), Color(Estilo.VINO, 0.92))
		_sobre.draw_string(Estilo.fuente_versalitas, Vector2(0, 21), aviso, HORIZONTAL_ALIGNMENT_CENTER, D.PW, 16, Estilo.PERGAMINO_CLARO)
	if solo_lectura and etiqueta_autor != "":
		_sobre.draw_string(Estilo.fuente_cursiva, Vector2(0, D.PH - 76), etiqueta_autor, HORIZONTAL_ALIGNMENT_CENTER, D.PW, 15, Estilo.TINTA_SUAVE)
	# marcapaginas en la esquina exterior
	if marcada:
		var x := D.PW - 46.0 if lado == "der" else 22.0
		_sobre.draw_colored_polygon(PackedVector2Array([Vector2(x, 0), Vector2(x + 22, 0), Vector2(x + 22, 52), Vector2(x + 11, 42), Vector2(x, 52)]), Estilo.VINO)
	if bool(_datos().get("fav", false)):
		var cx := 24.0 if lado == "der" else D.PW - 24.0
		_sobre.draw_string(Estilo.fuente_titulo, Vector2(cx - 8, 30), "*", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Estilo.LATON_OSCURO)
	var t := tipo()
	# elementos que se estan moviendo
	if not _arr.is_empty() and str(_arr["t"]) == "mover" and bool(_arr.get("movido", false)):
		var ids := {}
		for s in _sel:
			ids[str(s[1])] = true
		_sobre.draw_set_transform(_mov_delta, 0.0, Vector2.ONE)
		D.dibujar_contenido(_sobre, _datos(), t, {"solo": ids, "texturas": Datos.texturas})
		_sobre.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# trazo en curso
	if not _trazo_pts.is_empty():
		D.dibujar_trazo(_sobre, _trazo_dict(D.suavizar(_trazo_pts)))
	if not _forma_vivo.is_empty():
		D.dibujar_forma(_sobre, _forma_vivo)
	# seleccion
	var mov := _mov_delta if not _arr.is_empty() and str(_arr["t"]) == "mover" else Vector2.ZERO
	for s in _sel:
		var e := _buscar(str(s[0]), str(s[1]))
		if e.is_empty():
			continue
		var bb := _bbox(str(s[0]), e)
		bb.position += mov
		_sobre.draw_rect(bb.grow(3.0), Color(Estilo.VINO, 0.9), false, 1.5)
		if _sel.size() == 1 and str(s[0]) in ["sellos", "imagenes", "bloques"]:
			_sobre.draw_rect(Rect2(bb.end - Vector2(5, 5), Vector2(10, 10)), Estilo.VINO)
			_sobre.draw_rect(Rect2(bb.end - Vector2(3, 3), Vector2(6, 6)), Estilo.LATON_CLARO)
	if _marq.size.length() > 2.0:
		_sobre.draw_rect(_marq, Color(Estilo.VINO, 0.12))
		_sobre.draw_rect(_marq, Color(Estilo.VINO, 0.8), false, 1.0)
	# goma
	if opc != null and opc.herramienta == "goma" and not solo_lectura and Rect2(Vector2.ZERO, size).has_point(_mouse):
		var rad := maxf(6.0, opc.grosor * 3.0)
		_sobre.draw_arc(_mouse, rad, 0, TAU, 32, Color(Estilo.VINO, 0.9), 1.5, true)
	# cursor de casillas
	if opc != null and opc.herramienta == "casillas" and D.tiene_celdas(t) and not solo_lectura:
		var c := D.celda_de(t, _mouse)
		if c.x >= 0:
			var poly := D.poligono_de(t, c)
			_sobre.draw_colored_polygon(poly, Color(Color(opc.color), 0.35))
	# casilla de edicion de texto
	if _te != null:
		var b := _buscar("bloques", _te_id)
		if not b.is_empty():
			var r := Rect2(float(b["x"]) - 4, float(b["y"]) - 2, float(b["w"]) + 8, maxf(_te.size.y, D.paso_de(b, t)) + 4)
			_sobre.draw_rect(r, Color(Estilo.VINO, 0.5), false, 1.0)


# ------------------------------------------------------------------ fotos y exportar
func anadir_imagen(ref: String, tam_px: Vector2, pos: Vector2) -> void:
	if not puede_editar() or ref == "":
		return
	var w := 180.0
	var h := w * tam_px.y / maxf(1.0, tam_px.x)
	if h > 230.0:
		h = 230.0
		w = h * tam_px.x / maxf(1.0, tam_px.y)
	_historial()
	var im := {"id": D.nuevo_id(), "ref": ref, "x": clampf(pos.x, w * 0.5 + 10.0, D.PW - w * 0.5 - 10.0), "y": clampf(pos.y, h * 0.5 + 30.0, D.PH - h * 0.5 - 30.0),
		"w": w, "h": h, "rot": snappedf(randf_range(-3.0, 3.0), 0.1)}
	_datos()["imagenes"].append(im)
	_sel = [["imagenes", im["id"]]]
	_pedir_texturas()
	redibujar()
	_hubo_cambio()


## Imagen de la pagina (con fondo) a escala 1,5; corrutina: await.
func exportar_imagen(escala: float = 1.5) -> Image:
	if pagina.is_empty():
		return null
	var sv := SubViewport.new()
	sv.size = Vector2i(int(D.PW * escala), int(D.PH * escala))
	sv.size_2d_override = Vector2i(int(D.PW), int(D.PH))
	sv.size_2d_override_stretch = true
	sv.transparent_bg = false
	sv.disable_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	var l: Node2D = Lienzo.new()
	l.pagina = pagina
	l.contexto = {"texturas": Datos.texturas}
	l.con_fondo = true
	sv.add_child(l)
	add_child(sv)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var im := sv.get_texture().get_image()
	sv.queue_free()
	return im
