extends VBoxContainer
## Ajustes del juego: pestañas y subpestañas al estilo antiguo. Todo se guarda en user://ajustes_juego.json (Ajustes.poner)
## y se aplica al momento: los demás scripts leen Ajustes.valor(seccion, clave, defecto) o escuchan Ajustes.cambiado.
## Los valores del launcher (--ajustes) son solo el valor inicial.
## Uso: Ventana.crear("ajustes", "Ajustes", VentanaAjustes.new(), "reglas"); la propiedad `es_master` muestra la pestaña Master.

const ESQUEMAS := [["laton", "Latón"], ["hierro", "Hierro"], ["madera", "Madera"], ["oro_elfico", "Oro élfico"]]

## Una fila: {k, t, tipo: rango|bool|opciones|color|texto, def, ...}. Cada subpestaña guarda en su sección `sec`.
static func definicion(es_master: bool) -> Array:
	var d: Array = [
		{"id": "interfaz", "t": "Interfaz", "sub": [
			{"id": "texto", "t": "Texto", "sec": "interfaz", "filas": [
				{"k": "fuente", "t": "Tipografía", "tipo": "opciones", "def": "alegreya", "op": [["alegreya", "Alegreya"], ["alegreya_sans", "Alegreya Sans"], ["alegreya_sc", "Alegreya SC"], ["grenze", "Grenze Gotisch"], ["legible", "Sans legible"]],
					"ayuda": "Los títulos de las ventanas siempre usan Grenze Gotisch."},
				{"k": "tam_texto", "t": "Tamaño del texto", "tipo": "rango", "min": 12, "max": 26, "paso": 1, "def": 16},
				{"k": "escala", "t": "Escala de la interfaz", "tipo": "rango", "min": 70, "max": 160, "paso": 5, "def": 100, "suf": "%"},
			]},
			{"id": "ventanas", "t": "Ventanas", "sec": "interfaz", "filas": [
				{"k": "barra_ventanas_plegada", "t": "Barra de ventanas plegada al empezar", "tipo": "bool", "def": false},
				{"k": "ayuda_herramientas", "t": "Mostrar la ayuda de cada herramienta", "tipo": "bool", "def": true},
			]},
		]},
		{"id": "mesa", "t": "Mesa", "sub": [
			{"id": "cuadricula", "t": "Cuadrícula", "sec": "mesa", "filas": [
				{"k": "grid_color", "t": "Color de la cuadrícula", "tipo": "color", "def": "#f5e6bd"},
				{"k": "grid_opacidad", "t": "Opacidad", "tipo": "rango", "min": 10, "max": 100, "paso": 5, "def": 62, "suf": "%"},
				{"k": "grid_grosor", "t": "Grosor (solo cenital)", "tipo": "rango", "min": 1, "max": 4, "paso": 1, "def": 1},
				{"k": "grid_2d", "t": "Mostrar en la vista 2D (cenital)", "tipo": "bool", "def": true},
				{"k": "grid_3d", "t": "Mostrar en las vistas 3D", "tipo": "bool", "def": true},
				{"k": "grid_coordenadas", "t": "Coordenadas en los bordes", "tipo": "bool", "def": false},
				{"k": "medida", "t": "Medida de la regla", "tipo": "opciones", "def": "casillas", "op": [["casillas", "Casillas"], ["metros", "Metros"], ["pies", "Pies"]]},
			]},
			{"id": "fichas", "t": "Fichas", "sec": "mesa", "filas": [
				{"k": "tam_etiquetas", "t": "Tamaño de nombres, barras y estados", "tipo": "rango", "min": 40, "max": 250, "paso": 10, "def": 100, "suf": "%"},
				{"k": "ver_nombres", "t": "Mostrar nombres", "tipo": "bool", "def": true},
				{"k": "ver_barras", "t": "Mostrar barras de vida", "tipo": "bool", "def": true},
				{"k": "ver_estados", "t": "Mostrar estados", "tipo": "bool", "def": true},
				{"k": "estilo_ficha", "t": "Estilo de ficha", "tipo": "opciones", "def": "ambos", "op": [["ambos", "Token y figura"], ["standee", "Figura de pie"], ["incrustado", "Retrato en el token"]]},
				{"k": "criaturas", "t": "Criaturas en la mesa", "tipo": "opciones", "def": "3d", "op": [["3d", "3D (modelo animado)"], ["2d", "2D (imagen, más ligero)"]]},
				{"k": "contorno_hover", "t": "Contorno al pasar el ratón", "tipo": "bool", "def": true},
				{"k": "animar_movimiento", "t": "Animar el movimiento de las fichas", "tipo": "bool", "def": true},
			]},
			{"id": "pings", "t": "Pings y marcas", "sec": "mesa", "filas": [
				{"k": "ping_color", "t": "Color propio de mis pings y marcas", "tipo": "color", "def": "#c9a56a"},
				{"k": "ping_color_propio", "t": "Usar ese color (si no, el de mi ficha)", "tipo": "bool", "def": false},
				{"k": "ping_duracion", "t": "Duración de los pings", "tipo": "rango", "min": 1, "max": 10, "paso": 1, "def": 3, "suf": " s"},
				{"k": "ping_sonido", "t": "Sonido al señalar", "tipo": "bool", "def": true},
			]},
		]},
		{"id": "camara", "t": "Cámara", "sub": [
			{"id": "movimiento", "t": "Movimiento", "sec": "camara", "filas": [
				{"k": "velocidad", "t": "Velocidad de la cámara", "tipo": "rango", "min": 40, "max": 250, "paso": 10, "def": 100, "suf": "%"},
				{"k": "sensibilidad", "t": "Sensibilidad del ratón", "tipo": "rango", "min": 30, "max": 250, "paso": 10, "def": 100, "suf": "%"},
				{"k": "invertir_y", "t": "Invertir el eje vertical", "tipo": "bool", "def": false},
				{"k": "suavizado", "t": "Suavizado", "tipo": "rango", "min": 30, "max": 250, "paso": 10, "def": 100, "suf": "%"},
			]},
			{"id": "vista", "t": "Vista", "sec": "camara", "filas": [
				{"k": "fov", "t": "Campo de visión (tercera persona)", "tipo": "rango", "min": 40, "max": 110, "paso": 1, "def": 62, "suf": "°"},
				{"k": "zoom_min", "t": "Zoom mínimo", "tipo": "rango", "min": 1, "max": 20, "paso": 1, "def": 3},
				{"k": "zoom_max", "t": "Zoom máximo (0 = según el mapa)", "tipo": "rango", "min": 0, "max": 300, "paso": 10, "def": 0},
				{"k": "vista_inicial", "t": "Vista inicial", "tipo": "opciones", "def": "cenital", "op": [["cenital", "Cenital"], ["libre", "Libre 3D"], ["seguir", "Seguir mi ficha"], ["tercera", "Tercera persona"]]},
				{"k": "seguir_turno", "t": "Mirar al personaje del turno automáticamente", "tipo": "bool", "def": false},
			]},
		]},
		{"id": "dados", "t": "Dados", "sub": [
			{"id": "aspecto", "t": "Aspecto", "sec": "dados", "filas": [
				{"k": "material", "t": "Material", "tipo": "opciones", "def": 0, "op": [[0, "Hueso"], [1, "Resina"], [2, "Latón"], [3, "Madera"]]},
				{"k": "tamano", "t": "Tamaño de los dados", "tipo": "rango", "min": 10, "max": 25, "paso": 1, "def": 15, "div": 10},
				{"k": "velocidad", "t": "Velocidad de la animación", "tipo": "rango", "min": 5, "max": 20, "paso": 1, "def": 10, "div": 10},
			]},
			{"id": "resultado", "t": "Resultado", "sec": "dados", "filas": [
				{"k": "resultado_grande", "t": "Mostrar el resultado en grande", "tipo": "bool", "def": true},
				{"k": "tiempo_resultado", "t": "Tiempo en pantalla", "tipo": "rango", "min": 1, "max": 10, "paso": 1, "def": 4, "suf": " s"},
				{"k": "en_bandeja", "t": "Tirar en la bandeja (si no, sobre la mesa)", "tipo": "bool", "def": false},
				{"k": "d100_una_pieza", "t": "d100 de una pieza", "tipo": "bool", "def": false},
				{"k": "d6_puntos", "t": "d6 de puntos", "tipo": "bool", "def": false},
			]},
		]},
		{"id": "cronica", "t": "Crónica", "sub": [
			{"id": "texto", "t": "Texto", "sec": "cronica", "filas": [
				{"k": "tam", "t": "Tamaño del texto", "tipo": "rango", "min": 12, "max": 28, "paso": 1, "def": 17},
				{"k": "marcas_tiempo", "t": "Marcas de tiempo", "tipo": "bool", "def": false},
				{"k": "sonido", "t": "Sonido al llegar un mensaje", "tipo": "bool", "def": true},
			]},
			{"id": "filtros", "t": "Filtros", "sec": "cronica", "filas": [
				{"k": "ver_tiradas", "t": "Mostrar tiradas", "tipo": "bool", "def": true},
				{"k": "ver_chat", "t": "Mostrar chat", "tipo": "bool", "def": true},
				{"k": "ver_sistema", "t": "Mostrar avisos del sistema", "tipo": "bool", "def": true},
			]},
		]},
		{"id": "graficos", "t": "Gráficos", "sub": [
			{"id": "calidad", "t": "Calidad", "sec": "graficos", "filas": [
				{"k": "calidad", "t": "Calidad general", "tipo": "opciones", "def": "media", "op": [["muy_baja", "Muy baja (PC modesto)"], ["baja", "Baja"], ["media", "Media"], ["alta", "Alta"]]},
				{"k": "escala_3d", "t": "Escala de render 3D", "tipo": "rango", "min": 40, "max": 100, "paso": 5, "def": 100, "suf": "%"},
				{"k": "sombras", "t": "Sombras", "tipo": "bool", "def": true},
				{"k": "distancia_vista", "t": "Distancia de vista", "tipo": "rango", "min": 40, "max": 400, "paso": 10, "def": 150},
			]},
			{"id": "pantalla", "t": "Pantalla", "sec": "graficos", "filas": [
				{"k": "limite_fps", "t": "FPS máximos (0 = sin límite)", "tipo": "rango", "min": 0, "max": 240, "paso": 10, "def": 60},
				{"k": "vsync", "t": "Sincronía vertical", "tipo": "bool", "def": true},
				{"k": "pantalla_completa", "t": "Pantalla completa", "tipo": "bool", "def": false},
			]},
		]},
		{"id": "sonido", "t": "Sonido", "sub": [
			{"id": "volumen", "t": "Volumen", "sec": "sonido", "filas": [
				{"k": "general", "t": "Volumen general", "tipo": "rango", "min": 0, "max": 100, "paso": 5, "def": 80, "suf": "%"},
				{"k": "efectos", "t": "Efectos (clics, dados, fichas)", "tipo": "rango", "min": 0, "max": 100, "paso": 5, "def": 80, "suf": "%"},
				{"k": "musica", "t": "Música de los mapas", "tipo": "rango", "min": 0, "max": 100, "paso": 5, "def": 60, "suf": "%"},
			]},
		]},
		{"id": "controles", "t": "Controles", "sub": [
			{"id": "mesa", "t": "Mesa", "sec": "controles", "info": [
				["1 a 7", "Elegir herramienta (master)"], ["G", "Mostrar u ocultar la cuadrícula"], ["Rueda", "Zoom"], ["Botón central", "Desplazar el mapa"],
				["Clic derecho + arrastrar", "Girar (vista 3D) o desplazar (cenital)"], ["Alt + clic izquierdo", "Girar la cámara"], ["Mayús + arrastrar", "Rectángulo de selección"],
				["Ctrl + clic", "Añadir o quitar de la selección"], ["Tab", "Plegar el menú de abajo"], ["Esc", "Cancelar y volver a Seleccionar"]]},
			{"id": "personaje", "t": "Personaje", "sec": "controles", "info": [
				["W A S D / flechas", "Andar (tercera y primera persona)"], ["Mayús", "Correr"], ["Q / E", "Girar la cámara"], ["Alt", "Capturar el ratón (mirar)"],
				["Clic derecho mantenido", "Mirar con el ratón"]]},
			{"id": "master", "t": "Master", "sec": "controles", "info": [
				["Mayús + N", "Niebla"], ["Mayús + C", "Borrar marcas"], ["Mayús + T", "Tirada secreta"], ["Mayús + F", "Forzar cámara"],
				["Mayús + M", "Movimiento libre"], ["Mayús + P", "Pausa"], ["B", "Construir"], ["G / R / E", "Gizmo: mover, rotar, escalar (con algo elegido)"],
				["Ctrl (con el gizmo)", "Encajar a la cuadrícula (si no, movimiento libre)"]]},
		]},
		{"id": "cursor", "t": "Cursor", "sub": [
			{"id": "cursor", "t": "Cursor", "sec": "cursor", "filas": [
				{"k": "esquema", "t": "Esquema", "tipo": "opciones", "def": "laton", "op": ESQUEMAS},
				{"k": "especial", "t": "Cursor especial", "tipo": "opciones", "def": "", "op": "especiales"},
				{"k": "tamano", "t": "Tamaño", "tipo": "opciones", "def": 32, "op": [[32, "Normal (32)"], [40, "Grande (40)"], [48, "Muy grande (48)"]]},
			]},
		]},
		{"id": "accesibilidad", "t": "Accesibilidad", "sub": [
			{"id": "vista", "t": "Vista", "sec": "accesibilidad", "filas": [
				{"k": "alto_contraste", "t": "Alto contraste (cuadrícula y contornos más marcados)", "tipo": "bool", "def": false},
				{"k": "reducir_animaciones", "t": "Reducir animaciones", "tipo": "bool", "def": false},
				{"k": "daltonismo", "t": "Colores para daltonismo en anillos y barras", "tipo": "opciones", "def": "ninguno", "op": [["ninguno", "Ninguno"], ["protanopia", "Protanopia"], ["deuteranopia", "Deuteranopia"], ["tritanopia", "Tritanopia"]]},
			]},
		]},
		{"id": "red", "t": "Red", "sub": [
			{"id": "conexion", "t": "Conexión", "sec": "red", "filas": [
				{"k": "ver_latencia", "t": "Mostrar la latencia", "tipo": "bool", "def": false},
				{"k": "avisos_conexion", "t": "Avisos de conexión", "tipo": "bool", "def": true},
			]},
		]},
	]
	d.append({"id": "tecnica", "t": "Información técnica", "sub": [{"id": "tecnica", "t": "Rendimiento y red", "sec": "tecnica", "nodo": true}]})
	if es_master:
		d.append({"id": "master", "t": "Master", "sub": [
			{"id": "vista", "t": "Vista", "sec": "master", "filas": [
				{"k": "modo_sencillo", "t": "Modo sencillo: de los personajes, solo la ficha y su nombre", "tipo": "bool", "def": true,
					"ayuda": "Apágalo para ver puntos de golpe, armadura, estados y daño en cada ficha."},
			]},
			{"id": "permisos", "t": "Permisos de jugadores", "sec": "master", "filas": [
				{"k": "mover_libre", "t": "Los jugadores se mueven libremente", "tipo": "bool", "def": true},
				{"k": "ver_pg_aliados", "t": "Ven los PG de los aliados", "tipo": "bool", "def": true},
				{"k": "permitir_pings", "t": "Pueden usar pings", "tipo": "bool", "def": true},
				{"k": "permitir_dibujar", "t": "Pueden dibujar", "tipo": "bool", "def": false},
			]},
			{"id": "reglas", "t": "Reglas", "sec": "master", "filas": [
				{"k": "reglas_defecto", "t": "Reglas por defecto de la mesa", "tipo": "opciones", "def": "sugerir", "op": [["automatico", "Automático"], ["sugerir", "Sugerir"], ["apagado", "Apagado"]]},
				{"k": "iniciativa_auto", "t": "Tirar la iniciativa al añadir criaturas", "tipo": "bool", "def": false},
			]},
			{"id": "revelar", "t": "Revelar", "sec": "master", "filas": [
				{"k": "revelar_nombre", "t": "Revelar el nombre de nuevas criaturas", "tipo": "bool", "def": true},
				{"k": "revelar_pg", "t": "Revelar sus PG", "tipo": "bool", "def": false},
				{"k": "revelar_ca", "t": "Revelar su CA", "tipo": "bool", "def": false},
			]},
			{"id": "niebla", "t": "Niebla", "sec": "master", "filas": [
				{"k": "niebla_inicial", "t": "Niebla de guerra activa en escenas nuevas", "tipo": "bool", "def": false},
				{"k": "niebla_revela_fichas", "t": "Las fichas de jugadores revelan alrededor", "tipo": "bool", "def": true},
			]},
		]})
	return d


var es_master := false
var nodo_tecnico: Control = null     ## panel_tecnica.gd (lo crea main para que la superposición exista aunque esta ventana esté cerrada)
var _arriba: HFlowContainer
var _cuerpo: VBoxContainer
var _grupo := ButtonGroup.new()
var _actual := ""
var _tabs: Dictionary = {}     # id de pestaña -> TabContainer
var _construido := false


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	custom_minimum_size = Vector2(560, 300)
	_arriba = HFlowContainer.new()
	_arriba.add_theme_constant_override("h_separation", 4)
	_arriba.add_theme_constant_override("v_separation", 4)
	add_child(_arriba)
	add_child(HSeparator.new())
	_cuerpo = VBoxContainer.new()
	_cuerpo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_cuerpo)
	_construir()


func _construir() -> void:
	for c in _arriba.get_children():
		c.queue_free()
	for c in _cuerpo.get_children():
		c.queue_free()
	_tabs.clear()
	var primero := ""
	for p: Dictionary in definicion(es_master):
		var b := Button.new()
		b.text = str(p["t"])
		b.toggle_mode = true
		b.button_group = _grupo
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(_mostrar.bind(str(p["id"])))
		_arriba.add_child(b)
		var tc := TabContainer.new()
		tc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tc.visible = false
		for sp: Dictionary in p["sub"]:
			tc.add_child(_pagina(sp))
			tc.set_tab_title(tc.get_child_count() - 1, str(sp["t"]))
		_cuerpo.add_child(tc)
		_tabs[str(p["id"])] = tc
		if primero == "":
			primero = str(p["id"])
			b.set_pressed_no_signal(true)
	_mostrar(_actual if _tabs.has(_actual) else primero)
	_construido = true


func _mostrar(id: String) -> void:
	_actual = id
	for k in _tabs:
		(_tabs[k] as TabContainer).visible = k == id
	var i := 0
	for p: Dictionary in definicion(es_master):
		if str(p["id"]) == id and i < _arriba.get_child_count():
			(_arriba.get_child(i) as Button).set_pressed_no_signal(true)
		i += 1


## Abre una pestaña (y subpestaña) por su id, para las pruebas y los accesos directos.
func ir_a(id: String, sub := "") -> void:
	_mostrar(id)
	var tc: TabContainer = _tabs.get(id)
	if tc != null and sub != "":
		for i in tc.get_child_count():
			if tc.get_child(i).name == sub:
				tc.current_tab = i


func _pagina(sp: Dictionary) -> Control:
	if bool(sp.get("nodo", false)):
		var sct := ScrollContainer.new()
		sct.name = str(sp["id"])
		sct.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sct.custom_minimum_size = Vector2(0, 220)
		if nodo_tecnico != null:
			if nodo_tecnico.get_parent() != null:
				nodo_tecnico.get_parent().remove_child(nodo_tecnico)
			nodo_tecnico.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sct.add_child(nodo_tecnico)
		return sct
	var sc := ScrollContainer.new()
	sc.name = str(sp["id"])
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(0, 220)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	sc.add_child(col)
	var sec := str(sp.get("sec", ""))
	for f: Dictionary in sp.get("filas", []):
		col.add_child(_fila(sec, f))
	for it: Array in sp.get("info", []):
		var h := HBoxContainer.new()
		var a := Label.new()
		a.text = str(it[0])
		a.custom_minimum_size.x = 190
		a.add_theme_font_override("font", Estilo.fuente_ui_negrita)
		a.add_theme_color_override("font_color", Estilo.VINO)
		h.add_child(a)
		var b := Label.new()
		b.text = str(it[1])
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)
		col.add_child(h)
	return sc


func _fila(sec: String, f: Dictionary) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var k := str(f["k"])
	var def: Variant = f.get("def")
	var actual: Variant = Ajustes.valor(sec, k, def)
	var div := float(f.get("div", 1))
	var tipo := str(f["tipo"])
	var etq := Label.new()
	etq.text = str(f["t"])
	etq.custom_minimum_size.x = 250
	etq.size_flags_horizontal = Control.SIZE_EXPAND_FILL if tipo == "bool" else Control.SIZE_FILL
	etq.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if str(f.get("ayuda", "")) != "":
		etq.tooltip_text = str(f["ayuda"])
	match tipo:
		"bool":
			var c := CheckBox.new()
			c.text = str(f["t"])
			c.button_pressed = bool(actual)
			c.focus_mode = Control.FOCUS_NONE
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			c.toggled.connect(func(v: bool) -> void: Ajustes.poner(sec, k, v))
			h.add_child(c)
			return h
		"rango":
			h.add_child(etq)
			var s := HSlider.new()
			s.min_value = float(f["min"])
			s.max_value = float(f["max"])
			s.step = float(f.get("paso", 1))
			var guardado: bool = typeof(Ajustes.propios.get(sec)) == TYPE_DICTIONARY and (Ajustes.propios[sec] as Dictionary).has(k)
			s.value = float(actual) * div if (div != 1.0 and guardado) else float(actual)
			s.custom_minimum_size = Vector2(180, 24)
			s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			s.focus_mode = Control.FOCUS_NONE
			var v := Label.new()
			v.custom_minimum_size.x = 56
			v.text = _texto_valor(s.value, f)
			s.value_changed.connect(func(x: float) -> void:
				v.text = _texto_valor(x, f)
				Ajustes.poner(sec, k, x / div if div != 1.0 else (int(x) if float(f.get("paso", 1)) >= 1.0 else x)))
			h.add_child(s)
			h.add_child(v)
		"opciones":
			h.add_child(etq)
			var o := OptionButton.new()
			o.focus_mode = Control.FOCUS_NONE
			var ops: Array = _opciones(f)
			var sel := 0
			for i in ops.size():
				o.add_item(str(ops[i][1]))
				o.set_item_metadata(i, ops[i][0])
				if str(ops[i][0]) == str(actual):
					sel = i
			o.select(sel)
			o.item_selected.connect(func(i: int) -> void: Ajustes.poner(sec, k, o.get_item_metadata(i)))
			h.add_child(o)
		"color":
			h.add_child(etq)
			var cp := ColorPickerButton.new()
			cp.custom_minimum_size = Vector2(70, 28)
			cp.color = Color.from_string(str(actual), Color.WHITE)
			cp.edit_alpha = false
			cp.color_changed.connect(func(c: Color) -> void: Ajustes.poner(sec, k, "#" + c.to_html(false), false))
			cp.popup_closed.connect(func() -> void: Ajustes.guardar())
			h.add_child(cp)
	return h


func _texto_valor(x: float, f: Dictionary) -> String:
	var suf := str(f.get("suf", ""))
	if float(f.get("paso", 1)) < 1.0 or float(f.get("div", 1)) != 1.0:
		return "%.1f%s" % [x / float(f.get("div", 1)), suf]
	return "%d%s" % [int(x), suf]


func _opciones(f: Dictionary) -> Array:
	var op: Variant = f["op"]
	if typeof(op) == TYPE_ARRAY:
		return op
	if str(op) == "especiales":
		var r: Array = [["", "Ninguno (el del esquema)"]]
		for id in Cursor.ids_especiales():
			r.append([id, str(id).replace("_", " ").capitalize()])
		return r
	return []
