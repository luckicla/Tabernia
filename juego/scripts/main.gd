extends Node
## La mesa: carga la escena de la campaña, pone las fichas de los jugadores y conecta el tiempo real.

const TiempoReal := preload("res://scripts/tiempo_real.gd")
const Tablero := preload("res://scripts/tablero.gd")
const FONDO_TABERNA := preload("res://arte/fondo_taberna.webp")

const COLORES := [Color("9cc79a"), Color("e0a95a"), Color("8fb6e0"), Color("c06ad8"), Color("e07a6a"), Color("d8c59c"), Color("6ad8c4"), Color("e9c477")]
const TINTA := Color("eadcbc")
const LATON := Color("c9a56a")

var tablero
var tr
var escena_id := ""
var perfiles := {}

var _cronica: RichTextLabel
var _entrada: LineEdit
var _estado: Label
var _info: PanelContainer
var _info_texto: Label
var _dados_re := RegEx.new()


func _ready() -> void:
	_dados_re.compile("^(?:/r\\s*)?(\\d*)d(\\d+)\\s*([+-]\\s*\\d+)?$")
	RenderingServer.set_default_clear_color(Color("1a110a"))
	DisplayServer.window_set_title("Tabernia")
	if not Sesion.valida:
		_mensaje_sin_sesion()
		return
	tablero = Tablero.new()
	tablero.fondo = FONDO_TABERNA
	add_child(tablero)
	tablero.puede_mover = func(id: String) -> bool: return Sesion.es_master() or id == str(Sesion.usuario.get("id", ""))
	tablero.ficha_movida.connect(_al_mover)
	tablero.ficha_encima.connect(_al_pasar)
	_crear_interfaz()
	tr = TiempoReal.new()
	add_child(tr)
	tr.recibido.connect(_al_recibir)
	tr.estado_cambiado.connect(_al_estado)
	tr.conectar("mesa-" + str(Sesion.campana.get("id", "")))
	tr.enviar("hola", {"quien": Sesion.usuario.get("nombre", "")})
	_apuntar("[i]Te sientas a la mesa de %s.[/i]" % _esc(Sesion.campana.get("nombre", "")))
	await _cargar()


func _mensaje_sin_sesion() -> void:
	var capa := CanvasLayer.new()
	add_child(capa)
	var l := Label.new()
	l.text = "Abre Tabernia desde el launcher para jugar."
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_color", TINTA)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	capa.add_child(l)


# ------------------------------------------------------------------ datos
func _cargar() -> void:
	var cid := str(Sesion.campana.get("id", ""))
	var datos := {}
	var esc = await Sesion.leer("tab_escenas?campana=eq.%s&select=id,nombre,datos&order=actualizado.asc&limit=1" % cid)
	if typeof(esc) == TYPE_ARRAY and esc.size() > 0:
		escena_id = str(esc[0].get("id", ""))
		datos = esc[0].get("datos", {})
		if typeof(datos) != TYPE_DICTIONARY:
			datos = {}
	tablero.configurar(int(datos.get("ancho", 24)), int(datos.get("alto", 16)))
	var miembros = await Sesion.leer("tab_miembros?campana=eq.%s&select=usuario,rol" % cid)
	if typeof(miembros) != TYPE_ARRAY:
		_apuntar("[color=#e07a6a]No he podido cargar la mesa. Comprueba la conexión.[/color]")
		return
	var ids: Array = []
	for m in miembros:
		ids.append(str(m["usuario"]))
	var ps = await Sesion.leer("tab_perfiles?id=in.(%s)&select=id,nombre,avatar_url" % ",".join(PackedStringArray(ids)))
	if typeof(ps) == TYPE_ARRAY:
		for p in ps:
			perfiles[str(p["id"])] = p
	var guardadas: Dictionary = datos.get("fichas", {}) if typeof(datos.get("fichas", {})) == TYPE_DICTIONARY else {}
	var i := 0
	for m in miembros:
		if str(m.get("rol", "")) == "master":
			continue
		var uid := str(m["usuario"])
		var p: Dictionary = perfiles.get(uid, {})
		var c := Vector2i(2 + i * 2, 2)
		if guardadas.has(uid):
			c = Vector2i(int(guardadas[uid].get("x", c.x)), int(guardadas[uid].get("y", c.y)))
		var f = tablero.poner_ficha(uid, str(p.get("nombre", "Jugador")), COLORES[i % COLORES.size()], c)
		_cargar_avatar(f, str(p.get("avatar_url", "")))
		i += 1
	if i == 0:
		_apuntar("[i]Aún no hay jugadores en esta campaña. Invítalos desde el launcher.[/i]")


func _cargar_avatar(f, direccion: String) -> void:
	var t := await Sesion.imagen(direccion)
	if t and is_instance_valid(f):
		f.poner_textura(t)
		f.queue_redraw()


# ------------------------------------------------------------------ eventos
func _al_mover(id: String, x: int, y: int) -> void:
	tr.enviar("mover", {"id": id, "x": x, "y": y})
	if escena_id != "":
		Sesion.rpc_sb("tab_mover_ficha", {"p_escena": escena_id, "p_ficha": id, "p_x": x, "p_y": y})


func _al_recibir(evento: String, d: Dictionary) -> void:
	match evento:
		"mover":
			tablero.mover_ficha(str(d.get("id", "")), Vector2i(int(d.get("x", 0)), int(d.get("y", 0))))
		"tirada":
			_apuntar(str(d.get("texto", "")))
		"chat":
			_apuntar("[b]%s:[/b] %s" % [_esc(d.get("quien", "")), _esc(d.get("texto", ""))])
		"hola":
			_apuntar("[i]%s se ha sentado a la mesa.[/i]" % _esc(d.get("quien", "")))


func _al_estado(conectado: bool) -> void:
	_estado.text = "Conectado" if conectado else "Reconectando..."
	_estado.add_theme_color_override("font_color", Color("9cc79a") if conectado else Color("e0a95a"))


func _al_pasar(id: String) -> void:
	if id == "":
		_info.visible = false
		return
	var p: Dictionary = perfiles.get(id, {})
	_info_texto.text = str(p.get("nombre", "Jugador"))
	_info.visible = true


func _process(_d: float) -> void:
	if _info and _info.visible:
		_info.position = get_viewport().get_mouse_position() + Vector2(18, 18)


# ------------------------------------------------------------------ dados y chat
func _tirar(cantidad: int, caras: int, suma: int) -> void:
	cantidad = clampi(cantidad, 1, 50)
	caras = clampi(caras, 2, 1000)
	var tiradas: Array = []
	var total := suma
	for i in cantidad:
		var r := randi_range(1, caras)
		tiradas.append(r)
		total += r
	var expr := "%dd%d" % [cantidad, caras]
	if suma != 0:
		expr += ("+%d" % suma) if suma > 0 else ("%d" % suma)
	var detalle := ""
	if cantidad > 1 or suma != 0:
		detalle = " [color=#a8916c](%s)[/color]" % ", ".join(PackedStringArray(tiradas.map(func(n): return str(n))))
	var color := "#e9c477"
	if caras == 20 and cantidad == 1:
		if tiradas[0] == 20:
			color = "#9cc79a"
		elif tiradas[0] == 1:
			color = "#e07a6a"
	var texto := "[b]%s[/b] tira %s: [color=%s][b]%d[/b][/color]%s" % [_esc(Sesion.usuario.get("nombre", "")), expr, color, total, detalle]
	_apuntar(texto)
	tr.enviar("tirada", {"texto": texto})


func _al_escribir(t: String) -> void:
	t = t.strip_edges()
	_entrada.clear()
	if t == "":
		return
	var m := _dados_re.search(t.to_lower().replace(" ", ""))
	if m:
		var n := int(m.get_string(1)) if m.get_string(1) != "" else 1
		var s := int(m.get_string(3).replace(" ", "")) if m.get_string(3) != "" else 0
		_tirar(n, int(m.get_string(2)), s)
		return
	_apuntar("[b]%s:[/b] %s" % [_esc(Sesion.usuario.get("nombre", "")), _esc(t)])
	tr.enviar("chat", {"quien": Sesion.usuario.get("nombre", ""), "texto": t})


func _apuntar(t: String) -> void:
	if _cronica:
		_cronica.append_text(t + "\n")


func _esc(v) -> String:
	return str(v).replace("[", "[lb]")


# ------------------------------------------------------------------ interfaz
func _crear_interfaz() -> void:
	var capa := CanvasLayer.new()
	add_child(capa)
	var raiz := Control.new()
	raiz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capa.add_child(raiz)

	var barra := PanelContainer.new()
	barra.add_theme_stylebox_override("panel", _caja(Color("120b06"), LATON.darkened(0.4)))
	barra.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	barra.custom_minimum_size.y = 46
	raiz.add_child(barra)
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 16)
	barra.add_child(fila)
	fila.add_child(_texto(str(Sesion.campana.get("nombre", "")), 22, LATON))
	fila.add_child(_texto("Master" if Sesion.es_master() else "Jugador", 14, Color("a8916c")))
	var hueco := Control.new()
	hueco.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(hueco)
	_estado = _texto("Conectando...", 14, Color("e0a95a"))
	fila.add_child(_estado)
	var salir := Button.new()
	salir.text = "Volver a la taberna"
	salir.pressed.connect(func(): get_tree().quit())
	fila.add_child(salir)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _caja(Color("22160d"), Color("4a321c")))
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -310
	panel.offset_top = 56
	panel.offset_right = -10
	panel.offset_bottom = -10
	raiz.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	col.add_child(_texto("Crónica de la mesa", 18, LATON))
	_cronica = RichTextLabel.new()
	_cronica.bbcode_enabled = true
	_cronica.scroll_following = true
	_cronica.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cronica.add_theme_color_override("default_color", TINTA)
	_cronica.add_theme_font_size_override("normal_font_size", 15)
	_cronica.add_theme_font_size_override("bold_font_size", 15)
	col.add_child(_cronica)
	var dados := GridContainer.new()
	dados.columns = 4
	col.add_child(dados)
	for caras in [4, 6, 8, 10, 12, 20, 100]:
		var b := Button.new()
		b.text = "d%d" % caras
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_tirar.bind(1, caras, 0))
		dados.add_child(b)
	_entrada = LineEdit.new()
	_entrada.placeholder_text = "Escribe o tira, por ejemplo 2d6+3"
	_entrada.text_submitted.connect(_al_escribir)
	col.add_child(_entrada)

	_info = PanelContainer.new()
	_info.add_theme_stylebox_override("panel", _caja(Color("eadcbc"), Color("5b3a1e")))
	_info.visible = false
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(_info)
	_info_texto = _texto("", 16, Color("2b1b0e"))
	_info.add_child(_info_texto)


func _texto(t: String, tam: int, color: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _caja(fondo: Color, borde: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fondo
	s.border_color = borde
	s.set_border_width_all(1)
	s.set_content_margin_all(10)
	return s
