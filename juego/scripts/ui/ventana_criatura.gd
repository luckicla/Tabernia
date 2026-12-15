class_name VentanaCriatura
extends VBoxContainer
## Ficha de criatura o enemigo al estilo WoW con bloque de estadísticas de D&D 2024.
## Es el CONTENIDO de una Ventana: usa VentanaCriatura.abrir(datos, es_master) para abrirla
## (una ventana por criatura; si ya está abierta, solo sube al frente).
##
## datos: un Dictionary del Bestiario (Bestiario.criatura(id)) más, opcionalmente:
##   "ficha_id" (id de la ficha en la mesa, distingue dos goblins iguales), "pg_actual", "estados" (claves de
##   iconos: "envenenado"...), "notas" (notas del master), "imagen" (res:// o user://).
## Señales:
##   tirada(texto_formula, etiqueta)  p. ej. ("1d20+5", "Trasgo: Sigilo"); main.gd la tira y la apunta en la crónica.
##   cambiado(datos)                  el master editó nombre, CA, PG, estados o notas.
##   anadir(id)                       botón "Añadir a la mesa" (solo si se abrió con con_anadir = true).

signal tirada(texto_formula: String, etiqueta: String)
signal cambiado(datos: Dictionary)
signal anadir(id: String)

const ESTADOS := [
	["agarrado", "Agarrado"], ["apresado", "Apresado"], ["asustado", "Asustado"], ["aturdido", "Aturdido"],
	["cegado", "Cegado"], ["derribado", "Derribado"], ["encantado", "Encantado"], ["ensordecido", "Ensordecido"],
	["envenenado", "Envenenado"], ["incapacitado", "Incapacitado"], ["inconsciente", "Inconsciente"],
	["invisible", "Invisible"], ["paralizado", "Paralizado"], ["petrificado", "Petrificado"],
	["agotamiento", "Agotamiento"], ["malherido", "Malherido"],
]
const CARS := [
	["fue", "FUE", "Fuerza"], ["des", "DES", "Destreza"], ["con", "CON", "Constitución"],
	["int", "INT", "Inteligencia"], ["sab", "SAB", "Sabiduría"], ["car", "CAR", "Carisma"],
]
const ICONO_TIPO := {
	"undead": "calavera_necrotica", "dragon": "llamarada", "fiend": "bola_de_fuego_explotando",
	"beast": "huella_de_garras", "humanoid": "enemigo", "construct": "circulo_de_runas_brillante",
	"ooze": "salpicadura_de_acido", "elemental": "espiral_de_energia_arcana", "fey": "chispas",
	"celestial": "luz_sagrada", "plant": "anillo_de_raices", "aberration": "humo_negro",
	"giant": "tajo_de_espada", "monstrosity": "huella_de_garras",
	"swarm of tiny beasts": "huella_de_garras", "swarm of tiny undead": "calavera_necrotica",
}
const SECCIONES := [
	["acciones", "Acciones"], ["acciones_adicionales", "Acciones adicionales"],
	["reacciones", "Reacciones"], ["acciones_legendarias", "Acciones legendarias"],
]

var datos: Dictionary = {}
var editable := false
var con_anadir := false

var _estados: Array = []
var _construido := false
var _barra_pg: ProgressBar
var _etq_pg: Label
var _spin_pg: SpinBox
var _spin_pg_max: SpinBox
var _spin_ca: SpinBox
var _etq_ca: Label
var _nombre_edit: LineEdit
var _fila_estados: HFlowContainer
var _botones_estado: Dictionary = {}
var _notas: TextEdit
var _cargando := false
var _tabs: TabContainer


## Abre (o trae al frente) la ventana de esta criatura y devuelve la Ventana.
## Los Callable se conectan solo al crearla: al_tirar(formula, etiqueta), al_cambiar(datos), al_anadir(id).
static func abrir(datos_: Dictionary, es_master: bool = false, anadir_: bool = false,
		al_tirar: Callable = Callable(), al_cambiar: Callable = Callable(), al_anadir: Callable = Callable()) -> Ventana:
	var clave := str(datos_.get("ficha_id", datos_.get("id", datos_.get("nombre", "x"))))
	var existente := Ventana.buscar("criatura:" + clave)
	if existente != null:
		existente.abrir()
		return existente
	var c := VentanaCriatura.new()
	c.configurar(datos_, es_master, anadir_)
	if al_tirar.is_valid():
		c.tirada.connect(al_tirar)
	if al_cambiar.is_valid():
		c.cambiado.connect(al_cambiar)
	if al_anadir.is_valid():
		c.anadir.connect(al_anadir)
	var v := Ventana.crear("criatura:" + clave, str(datos_.get("nombre", "Criatura")), c, "enemigo")
	v.tam_defecto = Vector2(470, 690)
	v.tam_min = Vector2(400, 470)
	v.liberar_al_cerrar = true
	v.recordar = false
	v.abrir()
	return v


static func icono_tipo(tipo_clave: String) -> String:
	return str(ICONO_TIPO.get(tipo_clave, "enemigo"))


func configurar(datos_: Dictionary, es_master: bool = false, anadir_: bool = false) -> void:
	datos = datos_.duplicate(true)
	editable = es_master
	con_anadir = anadir_
	if not datos.has("pg_actual"):
		datos["pg_actual"] = int(datos.get("pg", 1))
	_estados = (datos.get("estados", []) as Array).duplicate()
	if _construido:
		_construir()


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not _construido:
		_construir()


# ------------------------------------------------------------------ construcción
func _construir() -> void:
	_construido = true
	_cargando = true
	for c in get_children():
		c.queue_free()
		remove_child(c)
	_botones_estado.clear()
	add_theme_constant_override("separation", 8)
	add_child(_cabecera())
	add_child(_fila_basicas())
	add_child(_fila_pg())
	add_child(_fila_caracteristicas())
	var tabs := TabContainer.new()
	_tabs = tabs
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.custom_minimum_size.y = 150
	add_child(tabs)
	tabs.add_child(_pestana("Resumen", _contenido_resumen()))
	tabs.add_child(_pestana("Acciones", _contenido_acciones()))
	tabs.add_child(_pestana("Rasgos", _contenido_rasgos()))
	if editable:
		tabs.add_child(_pestana("Notas", _contenido_notas()))
	if con_anadir:
		var b := Button.new()
		b.text = "Añadir a la mesa"
		b.icon = Catalogo.icono("invitar")
		b.add_theme_constant_override("icon_max_width", 24)
		b.pressed.connect(func() -> void: anadir.emit(str(datos.get("id", ""))))
		add_child(b)
	_cargando = false
	_pintar_pg()


func _pestana(titulo: String, contenido: Control) -> Control:
	var sc := ScrollContainer.new()
	sc.name = titulo
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	contenido.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(contenido)
	return sc


func _etiqueta(t: String, tam: int = 16, fuente: Font = null, color: Color = Estilo.TINTA) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", color)
	if fuente != null:
		l.add_theme_font_override("font", fuente)
	return l


func _cabecera() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	# Retrato
	var marco := PanelContainer.new()
	var sb := Estilo.caja(Estilo.MADERA, Estilo.LATON_OSCURO, 3, 5)
	sb.set_content_margin_all(4)
	marco.add_theme_stylebox_override("panel", sb)
	var tex := TextureRect.new()
	tex.custom_minimum_size = Vector2(92, 92)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tex.texture = _textura_retrato()
	marco.add_child(tex)
	h.add_child(marco)
	# Nombre y tipo
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	h.add_child(v)
	if editable:
		_nombre_edit = LineEdit.new()
		_nombre_edit.text = str(datos.get("nombre", ""))
		_nombre_edit.add_theme_font_override("font", Estilo.fuente_titulo)
		_nombre_edit.add_theme_font_size_override("font_size", 28)
		_nombre_edit.text_submitted.connect(func(_t: String) -> void: _emitir())
		_nombre_edit.focus_exited.connect(_emitir)
		v.add_child(_nombre_edit)
	else:
		var n := Estilo.titulo(str(datos.get("nombre", "")), 30)
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(n)
	var sub := "%s %s, %s" % [datos.get("tamano", ""), str(datos.get("tipo", "")).to_lower(), str(datos.get("alineamiento", "")).to_lower()]
	var l_sub := _etiqueta(sub.strip_edges(), 17, Estilo.fuente_cursiva)
	l_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l_sub)
	var vd := "VD %s (PX %s)" % [datos.get("vd", "0"), _miles(int(datos.get("px", 0)))]
	if datos.has("px_guarida"):
		vd = "VD %s (PX %s, %s en guarida)" % [datos.get("vd", "0"), _miles(int(datos.get("px", 0))), _miles(int(datos["px_guarida"]))]
	v.add_child(_etiqueta(vd, 16, Estilo.fuente_ui_negrita, Estilo.VINO))
	if not bool(datos.get("es", true)) and datos.has("id"):
		var aviso := _etiqueta("Descripciones en inglés (traducción pendiente)", 14, Estilo.fuente_cursiva)
		v.add_child(aviso)
	return h


func _textura_retrato() -> Texture2D:
	var ruta := str(datos.get("imagen", ""))
	if ruta != "" and (ruta.begins_with("res://") or ruta.begins_with("user://")) and ResourceLoader.exists(ruta):
		return load(ruta)
	if datos.get("retrato") is Texture2D:
		return datos["retrato"]
	return Catalogo.icono(icono_tipo(str(datos.get("tipo_clave", ""))))


func _miles(n: int) -> String:
	var s := str(n)
	var r := ""
	while s.length() > 3:
		r = "." + s.substr(s.length() - 3) + r
		s = s.substr(0, s.length() - 3)
	return s + r


func _tarjeta(titulo: String, valor: Control) -> Control:
	var p := PanelContainer.new()
	var sb := Estilo.caja(Color(Estilo.PERGAMINO_OSCURO, 0.55), Estilo.LATON_OSCURO, 1, 4)
	sb.set_content_margin_all(6)
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	v.add_child(_etiqueta(titulo, 14, Estilo.fuente_versalitas, Estilo.VINO))
	v.add_child(valor)
	return p


func _fila_basicas() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	# CA
	if editable:
		_spin_ca = SpinBox.new()
		_spin_ca.min_value = 0
		_spin_ca.max_value = 40
		_spin_ca.value = int(datos.get("ca", 10))
		_spin_ca.custom_minimum_size.x = 76
		_spin_ca.value_changed.connect(func(_v: float) -> void: _emitir())
		h.add_child(_tarjeta("Clase de armadura", _spin_ca))
	else:
		_etq_ca = _etiqueta(str(int(datos.get("ca", 10))), 24, Estilo.fuente_titulo)
		h.add_child(_tarjeta("CA", _etq_ca))
	# Iniciativa
	var dex := int(datos.get("car", {}).get("des", 10))
	var mod_ini := Bestiario.mod(dex)
	var b_ini := _boton_dado("%s (%d)" % [Bestiario.texto_mod(mod_ini), 10 + mod_ini], "Tirar iniciativa: 1d20%s (según Destreza)" % Bestiario.texto_mod(mod_ini),
		"1d20" + Bestiario.texto_mod(mod_ini), "Iniciativa")
	b_ini.icon = Catalogo.icono("dado")
	h.add_child(_tarjeta("Iniciativa", b_ini))
	# Velocidad
	var vel := _etiqueta(str(datos.get("velocidad", "")), 16)
	vel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vel.custom_minimum_size.x = 120
	var t := _tarjeta("Velocidad", vel)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	return h


func _fila_pg() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.add_child(_etiqueta("PG", 18, Estilo.fuente_ui_negrita, Estilo.VINO))
	var caja := Control.new()
	caja.custom_minimum_size = Vector2(80, 26)
	caja.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_barra_pg = ProgressBar.new()
	_barra_pg.show_percentage = false
	_barra_pg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	caja.add_child(_barra_pg)
	_etq_pg = Label.new()
	_etq_pg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_etq_pg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_etq_pg.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_etq_pg.add_theme_font_override("font", Estilo.fuente_ui_negrita)
	_etq_pg.add_theme_font_size_override("font_size", 16)
	_etq_pg.add_theme_color_override("font_color", Estilo.PERGAMINO_CLARO)
	_etq_pg.add_theme_color_override("font_outline_color", Estilo.MADERA)
	_etq_pg.add_theme_constant_override("outline_size", 4)
	caja.add_child(_etq_pg)
	h.add_child(caja)
	if editable:
		_spin_pg = SpinBox.new()
		_spin_pg.min_value = -999
		_spin_pg.max_value = 9999
		_spin_pg.value = int(datos.get("pg_actual", 1))
		_spin_pg.custom_minimum_size.x = 82
		_spin_pg.tooltip_text = "PG actuales"
		_spin_pg.value_changed.connect(func(_v: float) -> void: _emitir())
		h.add_child(_spin_pg)
		h.add_child(_etiqueta("/", 18))
		_spin_pg_max = SpinBox.new()
		_spin_pg_max.min_value = 1
		_spin_pg_max.max_value = 9999
		_spin_pg_max.value = int(datos.get("pg", 1))
		_spin_pg_max.custom_minimum_size.x = 82
		_spin_pg_max.tooltip_text = "PG máximos"
		_spin_pg_max.value_changed.connect(func(_v: float) -> void: _emitir())
		h.add_child(_spin_pg_max)
	var dados := str(datos.get("dados_pg", ""))
	if dados != "":
		var b := _boton_dado("(%s)" % dados, "Tirar los dados de golpe: %s" % dados, dados.replace(" ", ""), "Puntos de golpe")
		h.add_child(b)
	return h


func _pintar_pg() -> void:
	if _barra_pg == null:
		return
	var mx := maxi(1, int(datos.get("pg", 1)))
	var act := int(datos.get("pg_actual", mx))
	_barra_pg.max_value = mx
	_barra_pg.value = clampi(act, 0, mx)
	var r := float(act) / float(mx)
	var color := Estilo.VERDE if r > 0.5 else (Estilo.AMBAR if r > 0.25 else Estilo.VINO)
	_barra_pg.add_theme_stylebox_override("fill", Estilo.caja(color, color.darkened(0.4), 1, 2))
	_etq_pg.text = "%d / %d" % [act, mx]


func _fila_caracteristicas() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	var car: Dictionary = datos.get("car", {})
	var salv: Dictionary = datos.get("salvaciones", {})
	for c in CARS:
		var punt := int(car.get(c[0], 10))
		var m := Bestiario.mod(punt)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 2)
		var l := _etiqueta(c[1], 15, Estilo.fuente_versalitas, Estilo.VINO)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		var b := _boton_dado("%d (%s)" % [punt, Bestiario.texto_mod(m)],
			"Prueba de %s: 1d20%s" % [c[2], Bestiario.texto_mod(m)], "1d20" + Bestiario.texto_mod(m), c[2])
		b.add_theme_font_size_override("font_size", 17)
		v.add_child(b)
		var ms := int(salv.get(c[0], m))
		var comp := salv.has(c[0])
		var bs := _boton_dado("Salv. " + Bestiario.texto_mod(ms),
			"Salvación de %s: 1d20%s%s" % [c[2], Bestiario.texto_mod(ms), " (competente)" if comp else ""],
			"1d20" + Bestiario.texto_mod(ms), "Salvación de " + c[2])
		bs.add_theme_font_size_override("font_size", 14)
		if comp:
			bs.add_theme_font_override("font", Estilo.fuente_ui_negrita)
			bs.add_theme_color_override("font_color", Estilo.VINO)
		else:
			bs.add_theme_font_override("font", Estilo.fuente_ui)
		v.add_child(bs)
		h.add_child(v)
	return h


## Botón que tira una fórmula y emite la señal tirada.
func _boton_dado(texto: String, tip: String, formula: String, etiqueta: String) -> Button:
	var b := Button.new()
	b.text = texto
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_constant_override("icon_max_width", 20)
	for est in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var sb := Estilo.tema.get_stylebox(est, "Button").duplicate() as StyleBoxFlat
		sb.content_margin_left = 6
		sb.content_margin_right = 6
		sb.content_margin_top = 3
		sb.content_margin_bottom = 3
		b.add_theme_stylebox_override(est, sb)
	b.pressed.connect(func() -> void: _tirar(formula, etiqueta))
	return b


func _tirar(formula: String, etiqueta: String) -> void:
	var s := get_node_or_null("/root/Sonido")
	if s != null and s.has_method("tocar"):
		s.call("tocar", "dado")
	tirada.emit(formula, "%s: %s" % [datos.get("nombre", "Criatura"), etiqueta])


# ------------------------------------------------------------------ pestañas
func _contenido_resumen() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	# Habilidades como botones que tiran
	var hab: Dictionary = datos.get("habilidades", {})
	if not hab.is_empty():
		v.add_child(_etiqueta("Habilidades", 15, Estilo.fuente_versalitas, Estilo.VINO))
		var f := HFlowContainer.new()
		f.add_theme_constant_override("h_separation", 5)
		f.add_theme_constant_override("v_separation", 5)
		for k in hab:
			var m := int(hab[k])
			f.add_child(_boton_dado("%s %s" % [k, Bestiario.texto_mod(m)], "%s: 1d20%s" % [k, Bestiario.texto_mod(m)], "1d20" + Bestiario.texto_mod(m), str(k)))
		v.add_child(f)
	var lineas := [
		["Vulnerabilidades", ", ".join(datos.get("vulnerabilidades", []))],
		["Resistencias", ", ".join(datos.get("resistencias", []))],
		["Inmunidades", ", ".join(datos.get("inmunidades", []))],
		["Inmunidades a estados", ", ".join(datos.get("inmunidades_estado", []))],
		["Sentidos", str(datos.get("sentidos", ""))],
		["Idiomas", str(datos.get("idiomas", ""))],
		["Bonificador de competencia", "+%d" % int(datos.get("bon_comp", 2))],
		["Equipo", str(datos.get("equipo", ""))],
	]
	for l in lineas:
		if str(l[1]).strip_edges() == "":
			continue
		var r := RichTextLabel.new()
		r.bbcode_enabled = true
		r.fit_content = true
		r.scroll_active = false
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		r.text = "[color=#7a1f22][b]%s[/b][/color]  %s" % [l[0], _esc(str(l[1]))]
		v.add_child(r)
	# Estados
	v.add_child(HSeparator.new())
	v.add_child(_etiqueta("Estados actuales", 15, Estilo.fuente_versalitas, Estilo.VINO))
	_fila_estados = HFlowContainer.new()
	_fila_estados.add_theme_constant_override("h_separation", 5)
	_fila_estados.add_theme_constant_override("v_separation", 5)
	v.add_child(_fila_estados)
	_pintar_estados()
	if editable:
		var g := HFlowContainer.new()
		g.add_theme_constant_override("h_separation", 4)
		g.add_theme_constant_override("v_separation", 4)
		for e in ESTADOS:
			var b := Estilo.boton_icono(e[0], e[1], 36)
			b.toggle_mode = true
			b.set_pressed_no_signal(_estados.has(e[0]))
			b.toggled.connect(func(p: bool) -> void: _al_estado(e[0], p))
			g.add_child(b)
			_botones_estado[e[0]] = b
		v.add_child(g)
	return v


func _pintar_estados() -> void:
	if _fila_estados == null:
		return
	for c in _fila_estados.get_children():
		c.queue_free()
		_fila_estados.remove_child(c)
	if _estados.is_empty():
		_fila_estados.add_child(_etiqueta("Ninguno.", 16, Estilo.fuente_cursiva))
		return
	for k in _estados:
		var t := TextureRect.new()
		t.texture = Catalogo.icono(str(k))
		t.custom_minimum_size = Vector2(34, 34)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.mouse_filter = Control.MOUSE_FILTER_PASS
		t.tooltip_text = str(k).capitalize()
		for e in ESTADOS:
			if e[0] == k:
				t.tooltip_text = e[1]
		_fila_estados.add_child(t)


func _al_estado(clave: String, activo: bool) -> void:
	if _cargando:
		return
	if activo and not _estados.has(clave):
		_estados.append(clave)
	elif not activo:
		_estados.erase(clave)
	_pintar_estados()
	_emitir()


func _contenido_acciones() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var hay := false
	for s in SECCIONES:
		var lista: Array = datos.get(s[0], [])
		if lista.is_empty():
			continue
		hay = true
		v.add_child(_etiqueta(s[1], 17, Estilo.fuente_versalitas, Estilo.VINO))
		if s[0] == "acciones_legendarias":
			var intro := _etiqueta("Usos de acción legendaria: %d. Justo después del turno de otra criatura, puede gastar un uso para realizar una de estas acciones. Recupera los usos gastados al comenzar su turno." % int(datos.get("usos_legendarias", 3)), 15, Estilo.fuente_cursiva)
			intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(intro)
		for e in lista:
			v.add_child(_fila(e, s[0]))
	if not hay:
		v.add_child(_etiqueta("Sin acciones.", 16, Estilo.fuente_cursiva))
	return v


func _contenido_rasgos() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var lista: Array = datos.get("rasgos", [])
	if lista.is_empty():
		v.add_child(_etiqueta("Sin rasgos especiales.", 16, Estilo.fuente_cursiva))
	for e in lista:
		v.add_child(_fila(e, "rasgos"))
	return v


func _fila(e: Dictionary, seccion: String) -> Control:
	var f := FilaAccion.new()
	f.configurar(e, seccion, str(datos.get("nombre", "")))
	f.tirada.connect(func(formula: String, etq: String) -> void: _tirar(formula, etq))
	return f


func _contenido_notas() -> Control:
	var v := VBoxContainer.new()
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_etiqueta("Notas del master (solo tú las ves)", 15, Estilo.fuente_versalitas, Estilo.VINO))
	_notas = TextEdit.new()
	_notas.text = str(datos.get("notas", ""))
	_notas.placeholder_text = "Tácticas, tesoro, secretos..."
	_notas.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_notas.custom_minimum_size.y = 160
	_notas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_notas.focus_exited.connect(_emitir)
	v.add_child(_notas)
	return v


# ------------------------------------------------------------------ edición
func _emitir() -> void:
	if _cargando or not editable:
		return
	if _nombre_edit != null:
		datos["nombre"] = _nombre_edit.text
	if _spin_ca != null:
		datos["ca"] = int(_spin_ca.value)
	if _spin_pg_max != null:
		datos["pg"] = int(_spin_pg_max.value)
	if _spin_pg != null:
		datos["pg_actual"] = int(_spin_pg.value)
	if _notas != null:
		datos["notas"] = _notas.text
	datos["estados"] = _estados.duplicate()
	_pintar_pg()
	cambiado.emit(datos.duplicate(true))


## Cambia de pestaña: 0 Resumen, 1 Acciones, 2 Rasgos, 3 Notas (solo master).
func elegir_pestana(i: int) -> void:
	if _tabs != null:
		_tabs.current_tab = clampi(i, 0, _tabs.get_tab_count() - 1)


## Actualiza PG y estados desde fuera (por ejemplo, tras recibir daño en la mesa).
func actualizar(nuevos: Dictionary) -> void:
	for k in nuevos:
		datos[k] = nuevos[k]
	_estados = (datos.get("estados", []) as Array).duplicate()
	_cargando = true
	if _spin_pg != null:
		_spin_pg.value = int(datos.get("pg_actual", 1))
	if _spin_pg_max != null:
		_spin_pg_max.value = int(datos.get("pg", 1))
	if _spin_ca != null:
		_spin_ca.value = int(datos.get("ca", 10))
	for k in _botones_estado:
		(_botones_estado[k] as Button).set_pressed_no_signal(_estados.has(k))
	_cargando = false
	_pintar_estados()
	_pintar_pg()


static func _esc(t: String) -> String:
	return t.replace("[", "[lb]")


# ------------------------------------------------------------------ análisis de fórmulas
## Saca de un texto de acción: {"ataque": int o null, "danos": [{"formula", "tipo"}], "salvacion": {"car", "cd"}}.
static func extraer_tiradas(desc: String) -> Dictionary:
	var res := {"ataque": null, "danos": [], "salvacion": {}}
	var ra := RegEx.create_from_string("(?:[Aa]taque[^:\\n]*:|Attack Roll:)\\s*([+-]\\d+)")
	var m := ra.search(desc)
	if m == null:
		ra = RegEx.create_from_string("([+-]\\d+)\\s*(?:al ataque|para impactar|to hit)")
		m = ra.search(desc)
	if m != null:
		res["ataque"] = int(m.get_string(1))
	var rd := RegEx.create_from_string("\\((\\d+d\\d+(?:\\s*[+-]\\s*\\d+)?)\\)\\s*(?:de\\s+)?da[ñn]o(?:\\s+de)?(?:\\s+([A-Za-zÁÉÍÓÚáéíóúñ]+))?")
	var encontrados := rd.search_all(desc)
	for x in encontrados:
		res["danos"].append({"formula": x.get_string(1).replace(" ", ""), "tipo": Bestiario.normalizar(x.get_string(2))})
	if res["danos"].is_empty():
		var rl := RegEx.create_from_string("(\\d+d\\d+(?:\\s*[+-]\\s*\\d+)?)")
		for x in rl.search_all(desc):
			res["danos"].append({"formula": x.get_string(1).replace(" ", ""), "tipo": ""})
	var rs := RegEx.create_from_string("[Ss]alvaci[oó]n de ([A-Za-zÁÉÍÓÚáéíóúñ]+):\\s*CD\\s*(\\d+)")
	var ms := rs.search(desc)
	if ms != null:
		res["salvacion"] = {"car": ms.get_string(1), "cd": int(ms.get_string(2))}
	return res


# ------------------------------------------------------------------ fila de acción
class FilaAccion extends PanelContainer:
	signal tirada(formula: String, etiqueta: String)

	var _nombre := ""
	var _desc := ""
	var _criatura := ""
	var _seccion := ""

	func configurar(e: Dictionary, seccion: String, criatura: String) -> void:
		_nombre = str(e.get("nombre", ""))
		_desc = str(e.get("desc", ""))
		_criatura = criatura
		_seccion = seccion
		tooltip_text = _desc if _desc != "" else _nombre
		var sb := Estilo.caja(Color(Estilo.PERGAMINO_OSCURO, 0.5), Estilo.LATON_OSCURO, 1, 4)
		sb.set_content_margin_all(6)
		add_theme_stylebox_override("panel", sb)
		var tir := VentanaCriatura.extraer_tiradas(_desc)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		add_child(h)
		# Icono
		var marco := PanelContainer.new()
		var sbi := Estilo.caja(Estilo.MADERA, Estilo.LATON_OSCURO, 2, 4)
		sbi.set_content_margin_all(2)
		marco.add_theme_stylebox_override("panel", sbi)
		marco.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var ico := TextureRect.new()
		ico.texture = Catalogo.icono(_icono(tir))
		ico.custom_minimum_size = Vector2(42, 42)
		ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		marco.add_child(ico)
		h.add_child(marco)
		# Texto y botones
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 3)
		h.add_child(v)
		var n := Label.new()
		n.text = _nombre
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		n.add_theme_font_override("font", Estilo.fuente_ui_negrita)
		n.add_theme_font_size_override("font_size", 18)
		v.add_child(n)
		if _desc != "":
			var d := RichTextLabel.new()
			d.bbcode_enabled = true
			d.fit_content = true
			d.scroll_active = false
			d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			d.add_theme_font_size_override("normal_font_size", 16)
			d.text = VentanaCriatura._esc(_desc)
			d.mouse_filter = Control.MOUSE_FILTER_PASS
			v.add_child(d)
		var botones := HFlowContainer.new()
		botones.add_theme_constant_override("h_separation", 5)
		botones.add_theme_constant_override("v_separation", 4)
		if tir["ataque"] != null:
			var a: int = tir["ataque"]
			botones.add_child(_boton("Ataque " + Bestiario.texto_mod(a), "atacar",
				"Tirar ataque: 1d20%s" % Bestiario.texto_mod(a), "1d20" + Bestiario.texto_mod(a), _nombre + " (ataque)"))
		for dmg in tir["danos"]:
			var tipo: String = dmg["tipo"]
			var clave := tipo if Catalogo.existe(tipo) else "dado"
			botones.add_child(_boton("Daño " + dmg["formula"], clave,
				"Tirar daño: %s %s" % [dmg["formula"], tipo], dmg["formula"], _nombre + " (daño)"))
		if not (tir["salvacion"] as Dictionary).is_empty():
			var sv: Dictionary = tir["salvacion"]
			var l := Label.new()
			l.text = "Salvación %s CD %d" % [sv["car"], sv["cd"]]
			l.add_theme_font_override("font", Estilo.fuente_ui_negrita)
			l.add_theme_color_override("font_color", Estilo.VINO)
			l.add_theme_font_size_override("font_size", 16)
			botones.add_child(l)
		if botones.get_child_count() > 0:
			v.add_child(botones)

	func _icono(tir: Dictionary) -> String:
		for dmg in tir["danos"]:
			if Catalogo.existe(dmg["tipo"]) and Catalogo.claves("dano").has(dmg["tipo"]):
				return dmg["tipo"]
		var bajo := Bestiario.normalizar(_nombre + " " + _desc)
		if bajo.contains("conjuro") or bajo.contains("lanzamiento"):
			return "magia"
		match _seccion:
			"reacciones":
				return "reaccion"
			"acciones_adicionales":
				return "accion_adicional"
			"acciones_legendarias":
				return "inspiracion"
			"rasgos":
				if bajo.contains("resistencia"):
					return "concentracion"
				if bajo.contains("telepat") or bajo.contains("sentido") or bajo.contains("vista"):
					return "buscar"
				if bajo.contains("vuela") or bajo.contains("velocidad") or bajo.contains("salto"):
					return "movimiento"
				return "estudiar"
		if tir["ataque"] != null or bajo.contains("ataque"):
			return "atacar"
		return "usar_objeto"

	func _boton(texto: String, icono: String, tip: String, formula: String, etiqueta: String) -> Button:
		var b := Button.new()
		b.text = texto
		b.tooltip_text = tip
		b.icon = Catalogo.icono(icono)
		b.expand_icon = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_constant_override("icon_max_width", 20)
		b.add_theme_font_size_override("font_size", 15)
		for est in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			var sb := Estilo.tema.get_stylebox(est, "Button").duplicate() as StyleBoxFlat
			sb.content_margin_left = 6
			sb.content_margin_right = 6
			sb.content_margin_top = 2
			sb.content_margin_bottom = 2
			b.add_theme_stylebox_override(est, sb)
		b.pressed.connect(func() -> void: tirada.emit(formula, etiqueta))
		return b

	func _make_custom_tooltip(_for_text: String) -> Object:
		var p := PanelContainer.new()
		var sb := Estilo.caja(Estilo.MADERA, Estilo.LATON, 2, 4)
		sb.set_content_margin_all(10)
		p.add_theme_stylebox_override("panel", sb)
		var r := RichTextLabel.new()
		r.bbcode_enabled = true
		r.fit_content = true
		r.scroll_active = false
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		r.custom_minimum_size.x = 380
		r.add_theme_color_override("default_color", Estilo.PERGAMINO)
		r.add_theme_font_override("normal_font", Estilo.fuente_ui)
		r.add_theme_font_size_override("normal_font_size", 16)
		r.text = "[color=#e0c48a][b]%s[/b][/color]\n%s" % [VentanaCriatura._esc(_nombre), VentanaCriatura._esc(_desc)]
		p.add_child(r)
		return p
