extends Node
## La mesa: carga la escena, une la mesa 3D con la interfaz y sincroniza todo por tiempo real.
## El master es la autoridad: guarda la escena entera y manda el estado a quien entra.

const TiempoReal := preload("res://scripts/tiempo_real.gd")
const Mesa := preload("res://scripts/mesa/mesa.gd")
const BarraMaster := preload("res://scripts/ui/barra_master.gd")
const BarraCamara := preload("res://scripts/ui/barra_camara.gd")
const Cronica := preload("res://scripts/ui/cronica.gd")
const Iniciativa := preload("res://scripts/ui/iniciativa.gd")
const PanelFicha := preload("res://scripts/ui/panel_ficha.gd")
const FONDO_TABERNA := "res://arte/fondo_taberna.webp"
const Mundo := preload("res://scripts/mundo/mundo.gd")
const Editor := preload("res://scripts/mundo/editor.gd")
const EditorPanel := preload("res://scripts/ui/editor_panel.gd")
const Prep := preload("res://scripts/preparacion.gd")
const PanelPrep := preload("res://scripts/ui/panel_preparacion.gd")
const Visor := preload("res://scripts/ui/visor_imagen.gd")
const Lanzador := preload("res://scripts/dados/lanzador.gd")
const BarraVentanas := preload("res://scripts/ui/barra_ventanas.gd")
const TarjetaStats := preload("res://scripts/ui/tarjeta_stats.gd")
const PanelEnlaces := preload("res://scripts/ui/panel_enlaces.gd")
const MAPA_LOCAL := "user://mapas/mapa.json"
## Eventos que dependen de la escena que se está viendo: mientras el master prepara otra escena no se envían ni se aplican en su mesa.
const EVENTOS_ESCENA := ["mover", "ficha", "quitar", "niebla", "marca", "borrar_marcas", "iniciativa", "mundo"]
const TAM_CRIATURA := {"Diminuto": 1, "Pequeño": 1, "Mediano": 1, "Grande": 2, "Enorme": 3, "Gargantuesco": 4}

const COLORES := ["9cc79a", "e0a95a", "8fb6e0", "c06ad8", "e07a6a", "d8c59c", "6ad8c4", "e9c477"]

var mesa
var mundo
var editor
var _editor_capa: CanvasLayer
var _raiz_ui: Control
var creador := false
var _mundo_envio := 0.0
var tr
var escena_id := ""
var datos := {}
var perfiles := {}
var yo := ""

var _barra_master
var _barra_camara
var _cronica
var _iniciativa
var _panel
var _estado: Label
var _info: PanelContainer
var _info_texto: Label
var _pausa: Label
var _sucio := false
var _guardado := 0.0
var _secreta := false
var _dados_re := RegEx.new()

var lanzador
var _vs := {}                      # ventanas de la interfaz
var _prep
var _visor
var _barra_vent
var _tarjeta
var _enlaces
var _capa_alta: CanvasLayer
var _alta: Control
var _pestanas: PanelContainer
var _pestanas_caja: HBoxContainer
var _avisos: VBoxContainer
var _boton_llevar: Button
var _escenas: Array = []           # [{id, nombre, activa, preparada, orden}]
var escena_activa_id := ""         # la que ven los jugadores
var _datos_activa: Dictionary = {} # datos de la escena activa (misma referencia que `datos` cuando no se previsualiza)
var _previa := false               # el master ve una escena preparada que los jugadores no ven
var _activa_sucia := false
var _miembros: Array = []
var _fantasmas_puestos: Array = []
var _texturas := {}                # id de ficha -> Texture2D (para las tarjetas)
var _en_enlace := {}               # id de ficha -> id del enlace que pisa
var _avisos_enlace := {}           # id de enlace -> aviso en pantalla
var _secretas_pendientes := 0
var _cambiando_escena := false


func _ready() -> void:
	_dados_re.compile("^(?:/r)?(\\d*)d(\\d+)([+-]\\d+)?$")
	RenderingServer.set_default_clear_color(Color("1a110a"))
	DisplayServer.window_set_title("Tabernia")
	creador = OS.get_cmdline_user_args().has("--creador")
	if not Sesion.valida and not creador:
		_mensaje_sin_sesion()
		return
	get_tree().set_auto_accept_quit(false)
	yo = str(Sesion.usuario.get("id", ""))
	mesa = Mesa.new()
	add_child(mesa)
	mesa.es_master = Sesion.es_master()
	mesa.mi_ficha = yo
	mesa.puede_mover = func(id: String) -> bool: return Sesion.es_master() or id == yo
	mesa.ficha_movida.connect(_al_mover)
	mesa.ficha_andando.connect(func(id: String, pos: Vector3) -> void: _enviar("andar", {"id": id, "x": pos.x, "y": pos.y, "z": pos.z}))
	mesa.ficha_encima.connect(_al_pasar)
	mesa.ficha_pulsada.connect(_al_pulsar_ficha)
	mesa.casilla_pulsada.connect(_al_pulsar_casilla)
	mesa.marca_creada.connect(_al_crear_marca)
	mesa.ping_creado.connect(_al_crear_ping)
	mesa.niebla_cambiada.connect(_al_cambiar_niebla)
	mundo = Mundo.new()
	mundo.gestiona_ambiente = false
	mundo.calidad_alta = str(_ajuste("calidad", Ajustes.calidad)) == "alta"   # Ajustes.calidad se aplica en diferido: se lee del ajuste directo
	mesa.add_child(mundo)
	mundo.objeto_pulsado.connect(_al_pulsar_objeto)
	var estilo := str(_ajuste("estilo_ficha", ""))
	if ["standee", "incrustado", "ambos"].has(estilo):
		mesa.estilo_ficha = estilo
	if creador:
		_abrir_creador()
		return
	mesa.herramienta_cambiada.connect(func(h: String) -> void: if _barra_master: _barra_master.elegir(h))
	_crear_lanzador()
	_crear_interfaz()
	tr = TiempoReal.new()
	add_child(tr)
	tr.recibido.connect(_al_recibir)
	tr.estado_cambiado.connect(_al_estado)
	tr.conectar("mesa-" + str(Sesion.campana.get("id", "")))
	_apuntar("[i]Te sientas a la mesa de %s.[/i]" % _esc(Sesion.campana.get("nombre", "")))
	await _cargar()
	Sonido.musica("hoguera")
	_enviar("hola", {"quien": Sesion.usuario.get("nombre", "")})
	if OS.get_cmdline_user_args().has("--captura"):
		await _captura()


func _mensaje_sin_sesion() -> void:
	var capa := CanvasLayer.new()
	add_child(capa)
	var l := Label.new()
	l.text = "Abre Tabernia desde el launcher para jugar."
	l.add_theme_font_size_override("font_size", 26)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	capa.add_child(l)


# ------------------------------------------------------------------ carga y migración
func _migrar(d: Dictionary) -> Dictionary:
	if int(d.get("v", 1)) < 2:
		var viejas: Dictionary = d.get("fichas", {}) if typeof(d.get("fichas")) == TYPE_DICTIONARY else {}
		var nuevas := {}
		for id in viejas:
			nuevas[id] = {"x": int(viejas[id].get("x", 0)), "y": int(viejas[id].get("y", 0)), "tipo": "pj"}
		d["fichas"] = nuevas
		d["v"] = 2
	for k in ["ancho", "alto"]:
		d[k] = int(d.get(k, 24 if k == "ancho" else 16))
	if not d.has("fondo"):
		d["fondo"] = FONDO_TABERNA
	if typeof(d.get("fichas")) != TYPE_DICTIONARY:
		d["fichas"] = {}
	if typeof(d.get("niebla")) != TYPE_DICTIONARY:
		d["niebla"] = {"activa": false, "reveladas": ""}
	if typeof(d.get("dibujos")) != TYPE_ARRAY:
		d["dibujos"] = []
	if typeof(d.get("iniciativa")) != TYPE_DICTIONARY:
		d["iniciativa"] = {"orden": [], "turno": 0, "ronda": 1}
	return d


## Ajuste del launcher (secciones "juego", "graficos" o "dados", o en la raíz).
func _ajuste(clave: String, defecto: Variant = null) -> Variant:
	var d: Dictionary = Ajustes.datos
	for sec in ["juego", "graficos", "dados"]:
		var s = d.get(sec)
		if typeof(s) == TYPE_DICTIONARY and (s as Dictionary).has(clave):
			return s[clave]
	return d.get(clave, defecto)


func _material_dados() -> int:
	var m: Variant = _ajuste("material_dados", _ajuste("material", 0))
	if typeof(m) == TYPE_STRING:
		return {"hueso": 0, "resina": 1, "laton": 2, "latón": 2, "madera": 3}.get(str(m).to_lower(), 0)
	return clampi(int(m), 0, 3)


## Pide la escena activa: el master la lee entera; un jugador usa tab_escena_activa (sin encuentros ni preparación).
func _leer_escena_activa() -> Dictionary:
	var cid := str(Sesion.campana.get("id", ""))
	var esc: Variant
	if Sesion.es_master():
		esc = await Sesion.leer("tab_escenas?campana=eq.%s&activa=eq.true&select=id,nombre,datos&limit=1" % cid)
	else:
		esc = await Sesion.rpc_sb("tab_escena_activa", {"p_campana": cid})
	if typeof(esc) == TYPE_ARRAY and (esc as Array).size() > 0 and typeof(esc[0]) == TYPE_DICTIONARY:
		return esc[0]
	return {}


func _cargar() -> void:
	var cid := str(Sesion.campana.get("id", ""))
	var d := {}
	var esc := await _leer_escena_activa()
	if not esc.is_empty():
		escena_id = str(esc.get("id", ""))
		if typeof(esc.get("datos")) == TYPE_DICTIONARY:
			d = esc["datos"]
	escena_activa_id = escena_id
	datos = _migrar(d)
	_datos_activa = datos
	var miembros = await Sesion.leer("tab_miembros?campana=eq.%s&select=usuario,rol" % cid)
	if typeof(miembros) != TYPE_ARRAY:
		_apuntar("[color=#e07a6a]No he podido cargar la mesa. Comprueba la conexión.[/color]")
		return
	_miembros = miembros
	var ids := PackedStringArray()
	for m in miembros:
		ids.append(str(m["usuario"]))
	var ps = await Sesion.leer("tab_perfiles?id=in.(%s)&select=id,nombre,avatar_url" % ",".join(ids))
	if typeof(ps) == TYPE_ARRAY:
		for p in ps:
			perfiles[str(p["id"])] = p
	var jugadores := _asegurar_pjs()
	_aplicar_todo()
	_vincular_escena()
	if lanzador:
		lanzador.color = _color_propio()
	if Sesion.es_master():
		await _refrescar_escenas()
	if jugadores == 0:
		_apuntar("[i]Aún no hay jugadores en esta campaña. Invítalos desde el launcher.[/i]")


## Cada jugador tiene su ficha en la escena; se crea si no estaba. Devuelve cuántos jugadores hay.
func _asegurar_pjs() -> int:
	var i := 0
	var jugadores := 0
	for m in _miembros:
		if str(m.get("rol", "")) == "master":
			continue
		jugadores += 1
		var uid := str(m["usuario"])
		var p: Dictionary = perfiles.get(uid, {})
		var f: Dictionary = datos["fichas"].get(uid, {})
		f["tipo"] = "pj"
		f["nombre"] = str(f.get("nombre", p.get("nombre", "Jugador")))
		f["imagen"] = str(p.get("avatar_url", f.get("imagen", "")))
		if not f.has("x"):
			f["x"] = 2 + i * 2
			f["y"] = 2
		if not f.has("color"):
			f["color"] = "#" + COLORES[i % COLORES.size()]
		datos["fichas"][uid] = f
		i += 1
	return jugadores


## Quita de la mesa todas las fichas (al cambiar de escena).
func _limpiar_mesa() -> void:
	for id in mesa.fichas.keys():
		mesa.quitar_ficha(str(id))
	_fantasmas_puestos.clear()
	_texturas.clear()
	mesa.seleccionar("")
	if _panel:
		_panel.ocultar()


## Tras cargar o cambiar de escena: enlaza el panel de preparación y el de enlaces con sus datos.
func _vincular_escena() -> void:
	_en_enlace.clear()
	if not Sesion.es_master():
		return
	Prep.asegurar(datos)
	_prep.vincular(datos, _previa)
	_enlaces.vincular(datos, _escenas, escena_id)


func _poner_movimiento_libre(v: bool) -> void:
	mesa.movimiento_libre = v
	if typeof(datos.get("opciones")) != TYPE_DICTIONARY:
		datos["opciones"] = {}
	datos["opciones"]["movimiento_libre"] = v
	if _barra_master and _barra_master.has_method("marcar_accion"):
		_barra_master.marcar_accion("movimiento_libre", v)


func _aplicar_todo() -> void:
	mesa.movimiento_libre = bool(datos.get("opciones", {}).get("movimiento_libre", true)) if typeof(datos.get("opciones")) == TYPE_DICTIONARY else true
	var fondo: Texture2D = load(str(datos["fondo"])) if str(datos["fondo"]).begins_with("res://") else load(FONDO_TABERNA)
	var m: Dictionary = datos.get("mundo", {}) if typeof(datos.get("mundo")) == TYPE_DICTIONARY else {}
	if not m.get("suelos", {}).is_empty() or bool(m.get("terreno", {}).get("activo", false)):
		fondo = null
	mesa.configurar(datos["ancho"], datos["alto"], fondo)
	_aplicar_mundo()
	for id in datos["fichas"]:
		_poner_ficha(id)
	mesa.borrar_marcas()
	for dib in datos["dibujos"]:
		mesa.poner_marca(dib)
	_aplicar_niebla()
	_aplicar_iniciativa()


func _poner_ficha(id: String) -> void:
	var f: Dictionary = datos["fichas"][id]
	_poner_ficha_datos(id, f)


func _poner_ficha_datos(id: String, f: Dictionary) -> void:
	mesa.poner_ficha(id, f)
	var img := str(f.get("imagen", ""))
	var tex: Texture2D = null
	if img.begins_with("http"):
		_cargar_imagen(id, img)
		tex = load("res://arte/ui/ui_emblema.webp")
	elif img.begins_with("res://") and ResourceLoader.exists(img):
		tex = load(img)
	else:
		tex = load("res://arte/ui/ui_emblema.webp")
	if tex:
		_texturas[id] = tex
		mesa.textura_ficha(id, tex)
	var fig := str(f.get("figura", ""))
	if fig.begins_with("res://") and ResourceLoader.exists(fig):
		mesa.textura_figura(id, load(fig))
	elif fig.begins_with("http"):
		_cargar_figura(id, fig)


func _cargar_figura(id: String, url: String) -> void:
	var t := await Sesion.imagen(url)
	if t and mesa.fichas.has(id):
		mesa.textura_figura(id, t)


func _cargar_imagen(id: String, url: String) -> void:
	var t := await Sesion.imagen(url)
	if t and (datos["fichas"].has(id) or _fantasmas_puestos.has(id)):
		_texturas[id] = t
		mesa.textura_ficha(id, t)


func _aplicar_niebla() -> void:
	var n: Dictionary = datos["niebla"]
	var b := PackedByteArray()
	if str(n.get("reveladas", "")) != "":
		b = Marshalls.base64_to_raw(str(n["reveladas"]))
	mesa.poner_niebla(bool(n.get("activa", false)), b)


func _aplicar_iniciativa() -> void:
	var ini: Dictionary = datos["iniciativa"]
	var nombres := {}
	for id in datos["fichas"]:
		var f: Dictionary = datos["fichas"][id]
		if Sesion.es_master() or not bool(f.get("oculto", false)):
			nombres[id] = str(f.get("nombre", "?"))
	var visibles: Array = ini["orden"].filter(func(e): return nombres.has(str(e.get("id", ""))))
	_iniciativa.poner(visibles, int(ini.get("turno", 0)), int(ini.get("ronda", 1)), nombres)
	_iniciativa.visible = not ini["orden"].is_empty() or Sesion.es_master()


# ------------------------------------------------------------------ mundo construido y editor
func _aplicar_mundo() -> void:
	var m: Dictionary = datos.get("mundo", {}) if typeof(datos.get("mundo")) == TYPE_DICTIONARY else {}
	var usa_ambiente: bool = m.has("ambiente") or not m.get("muros", []).is_empty()
	if usa_ambiente and not mundo.gestiona_ambiente:
		# El mundo trae su propio cielo, sol y hora del día: se quitan la luz y el entorno de la mesa.
		for n in mesa.get_children():
			if n is WorldEnvironment or n is DirectionalLight3D:
				n.queue_free()
		mundo.gestiona_ambiente = true
	mundo.construir(m, int(datos["ancho"]), int(datos["alto"]))


func _abrir_editor() -> void:
	if editor or not (Sesion.es_master() or creador):
		return
	if typeof(datos.get("mundo")) != TYPE_DICTIONARY:
		datos["mundo"] = {}
	editor = Editor.new()
	add_child(editor)
	_editor_capa = CanvasLayer.new()
	_editor_capa.layer = 5
	add_child(_editor_capa)
	var panel = EditorPanel.new()
	_editor_capa.add_child(panel)
	editor.abrir(datos["mundo"], mundo, int(datos["ancho"]), int(datos["alto"]))
	panel.vincular(editor)
	editor.cambiado.connect(_al_cambiar_mundo)
	editor.salir_pedido.connect(_cerrar_editor)
	panel.cerrar_pedido.connect(_cerrar_editor)
	editor.subir_imagen.connect(func(_r: String, _u: String) -> void: _apuntar("[i]Las imágenes propias se ven por ahora solo en tu PC; pronto se subirán a la nube.[/i]"))
	mesa.set_process_unhandled_input(false)
	if _raiz_ui:
		_raiz_ui.visible = false
	if _capa_alta:
		_capa_alta.visible = false
	Sonido.tocar("pergamino")


func _cerrar_editor() -> void:
	if not editor:
		return
	if creador:
		_guardar_local()
		get_tree().quit()
		return
	editor.cerrar()
	editor.queue_free()
	editor = null
	_editor_capa.queue_free()
	mesa.set_process_unhandled_input(true)
	if _raiz_ui:
		_raiz_ui.visible = true
	if _capa_alta:
		_capa_alta.visible = true
	_aplicar_todo()
	_enviar("mundo", {"mundo": datos["mundo"]})


func _al_cambiar_mundo(m: Dictionary) -> void:
	datos["mundo"] = m
	if creador:
		_guardar_local()
		return
	_cambiado()
	# A los jugadores se les manda como mucho cada 2 s.
	var ahora := Time.get_ticks_msec() / 1000.0
	if ahora - _mundo_envio > 2.0:
		_mundo_envio = ahora
		_enviar("mundo", {"mundo": m})


func _abrir_creador() -> void:
	# Creador de mapas abierto desde el launcher: sin partida, guarda en el PC.
	DisplayServer.window_set_title("Tabernia - Creador de mapas")
	datos = _migrar({"ancho": 32, "alto": 24})
	if FileAccess.file_exists(MAPA_LOCAL):
		var j = JSON.parse_string(FileAccess.get_file_as_string(MAPA_LOCAL))
		if typeof(j) == TYPE_DICTIONARY:
			datos = _migrar(j)
	mesa.configurar(datos["ancho"], datos["alto"], null)
	_aplicar_mundo()
	_abrir_editor()
	Sonido.musica("tienda")
	if OS.get_cmdline_user_args().has("--captura"):
		for i in 60:
			await get_tree().process_frame
		editor.aplicar_plantilla("taberna")
		if OS.get_cmdline_user_args().has("--3d"):
			editor.alternar_vista()
		for i in 60:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("/tmp/creador.png")
		get_tree().quit()


func _guardar_local() -> void:
	DirAccess.make_dir_recursive_absolute("user://mapas")
	var f := FileAccess.open(MAPA_LOCAL, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(datos))


func _unhandled_key_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or not ev.pressed or ev.echo or editor or not _barra_vent:
		return
	match ev.keycode:
		KEY_B:
			if Sesion.es_master():
				_abrir_editor()
		KEY_TAB:
			_barra_vent.alternar()
			get_viewport().set_input_as_handled()
		KEY_P:
			if Sesion.es_master() and not ev.shift_pressed:
				if _prep.esta_abierto():
					_prep.cerrar_panel()
				else:
					_abrir_prep()
		KEY_L:
			if Sesion.es_master():
				_abrir_bestiario()


# ------------------------------------------------------------------ guardado (solo master)
func _cambiado() -> void:
	_sucio = true


## Manda un evento por el canal. Mientras el master prepara otra escena, lo que depende de la escena no sale.
func _enviar(evento: String, d: Dictionary) -> void:
	if _previa and EVENTOS_ESCENA.has(evento):
		return
	if tr:
		tr.enviar(evento, d)


func _process(delta: float) -> void:
	_sonido_trazo(delta)
	if _info and _info.visible:
		_info.position = get_viewport().get_mouse_position() + Vector2(18, 18)
	_guardado += delta
	if _sucio and _guardado > 2.0:
		_guardar()


# Roce continuo mientras se arrastra dibujando, pintando niebla o midiendo.
var _trazo_t := 0.0
var _trazo_pos := Vector2.ZERO
func _sonido_trazo(delta: float) -> void:
	if not mesa or editor or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_trazo_pos = Vector2.ZERO
		return
	if not mesa.herramienta in ["dibujar", "niebla_revelar", "niebla_tapar", "medir", "circulo", "cono", "linea", "cubo"]:
		return
	var p := get_viewport().get_mouse_position()
	var movido := p.distance_to(_trazo_pos) if _trazo_pos != Vector2.ZERO else 0.0
	_trazo_pos = p
	_trazo_t -= delta
	if movido > 2.0 and _trazo_t <= 0.0:
		_trazo_t = 0.11
		Sonido.tocar("dibujo", clampf(0.25 + movido / 60.0, 0.25, 0.6))


func _guardar() -> void:
	_sucio = false
	_guardado = 0.0
	if not Sesion.es_master():
		return
	if escena_id != "":
		await Sesion.rpc_sb("tab_guardar_escena", {"p_escena": escena_id, "p_datos": datos})
	if _previa and _activa_sucia and escena_activa_id != "":
		_activa_sucia = false
		await Sesion.rpc_sb("tab_guardar_escena", {"p_escena": escena_activa_id, "p_datos": _datos_activa})


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _sucio:
			await _guardar()
		get_tree().quit()


# ------------------------------------------------------------------ eventos de la mesa
func _al_mover(id: String, c: Vector2i) -> void:
	if not datos["fichas"].has(id):
		return
	datos["fichas"][id]["x"] = c.x
	datos["fichas"][id]["y"] = c.y
	Sonido.tocar("soltar")
	_enviar("mover", {"id": id, "x": c.x, "y": c.y})
	if Sesion.es_master():
		_cambiado()
		_comprobar_enlace(id, c)
	elif escena_id != "":
		Sesion.rpc_sb("tab_mover_ficha", {"p_escena": escena_id, "p_ficha": id, "p_x": c.x, "p_y": c.y})


## Pulsar una ficha: el master edita su ficha; un jugador ve la suya, o lo que el master haya mostrado de las demás.
func _al_pulsar_ficha(id: String) -> void:
	if not datos["fichas"].has(id):
		return
	var f: Dictionary = datos["fichas"][id]
	if not Sesion.es_master() and bool(f.get("oculto", false)):
		return
	mesa.seleccionar(id)
	Sonido.tocar("pergamino", 0.6)
	if Sesion.es_master():
		_panel.mostrar(id, f, true)
	elif id == yo:
		_panel.mostrar(id, f, false)
	else:
		_tarjeta.mostrar_ficha(id, f, _texturas.get(id))


## Pulsar un objeto del mapa: los jugadores ven lo que el master haya mostrado; el master decide qué mostrar.
func _al_pulsar_objeto(uid: String) -> void:
	if editor or creador or mesa.herramienta != "seleccionar":
		return
	var m: Dictionary = datos.get("mundo", {}) if typeof(datos.get("mundo")) == TYPE_DICTIONARY else {}
	for o in m.get("objetos", []):
		if str(o.get("uid", "")) == uid:
			Sonido.tocar("pergamino", 0.6)
			_tarjeta.mostrar_objeto(o, Sesion.es_master())
			return


func _al_pulsar_casilla(c: Vector2i, _boton: int) -> void:
	if Sesion.es_master():
		if _prep.colocando() and _prep.casilla_pulsada(c):
			return
		if _enlaces.marcando() and _enlaces.casilla_pulsada(c):
			return
	if mesa.herramienta == "enemigo" and Sesion.es_master():
		var n := 1
		for id in datos["fichas"]:
			if str(datos["fichas"][id].get("tipo", "")) == "enemigo":
				n += 1
		var id := "e_%d_%d" % [Time.get_ticks_msec(), randi() % 1000]
		datos["fichas"][id] = {"x": c.x, "y": c.y, "tipo": "enemigo", "nombre": "Enemigo %d" % n, "color": "#7a1f22",
			"pg": 10, "pg_max": 10, "ca": 12, "estados": [], "oculto": false, "mult_dano": 1.0, "tam": 1}
		_poner_ficha(id)
		_enviar_ficha(id)
		_al_pulsar_ficha(id)
	else:
		mesa.seleccionar("")
		_panel.ocultar()
		_tarjeta.visible = false


func _al_crear_marca(d: Dictionary) -> void:
	d["autor"] = yo
	datos["dibujos"].append(d)
	_enviar("marca", {"dibujo": d})
	_cambiado()


func _al_crear_ping(c: Vector2) -> void:
	var color := "#c9a56a"
	if datos["fichas"].has(yo):
		color = str(datos["fichas"][yo].get("color", color))
	mesa.mostrar_ping(c, Color(color))
	Sonido.tocar("ping")
	_enviar("ping", {"x": c.x, "y": c.y, "color": color, "quien": Sesion.usuario.get("nombre", "")})


func _al_cambiar_niebla(reveladas: PackedByteArray) -> void:
	datos["niebla"]["reveladas"] = Marshalls.raw_to_base64(reveladas)
	_enviar("niebla", datos["niebla"])
	_cambiado()


func _al_pasar(id: String) -> void:
	if id == "" or not datos["fichas"].has(id):
		_info.visible = false
		return
	var f: Dictionary = datos["fichas"][id]
	var t := str(f.get("nombre", "?"))
	if Sesion.es_master() or id == yo:
		if int(f.get("pg_max", 0)) > 0:
			t += "\nPG %d / %d   CA %d" % [int(f.get("pg", 0)), int(f.get("pg_max", 0)), int(f.get("ca", 10))]
	else:
		var partes: Array = []
		if TarjetaStats.revelado(f, "pg"):
			partes.append("PG %d / %d" % [int(f.get("pg", 0)), int(f.get("pg_max", 0))])
		elif TarjetaStats.salud_aproximada(f) != "":
			partes.append(TarjetaStats.salud_aproximada(f).capitalize())
		if TarjetaStats.revelado(f, "ca"):
			partes.append("CA %d" % int(f.get("ca", 10)))
		if not partes.is_empty():
			t += "\n" + "   ".join(PackedStringArray(partes))
	if not f.get("estados", []).is_empty():
		t += "\n" + ", ".join(PackedStringArray(f.get("estados", [])))
	_info_texto.text = t
	_info.visible = true


# ------------------------------------------------------------------ panel de ficha
func _enviar_ficha(id: String) -> void:
	_enviar("ficha", {"id": id, "datos": datos["fichas"][id]})
	_cambiado()
	if not Sesion.es_master() and escena_id != "":
		# Un jugador solo cambia su ficha; se guarda su posición y el master guarda el resto al recibirla.
		pass


func _al_cambiar_panel(id: String, d: Dictionary) -> void:
	if not datos["fichas"].has(id):
		return
	datos["fichas"][id].merge(d, true)
	mesa.actualizar_ficha(id, datos["fichas"][id])
	_enviar_ficha(id)
	_aplicar_iniciativa()
	_refrescar_criatura(id)


func _al_danar(id: String, cantidad: int, tipo: String) -> void:
	if not datos["fichas"].has(id):
		return
	var f: Dictionary = datos["fichas"][id]
	var real := int(round(cantidad * float(f.get("mult_dano", 1.0))))
	Sonido.tocar("golpe")
	f["pg"] = maxi(0, int(f.get("pg", 0)) - real)
	_registrar("[b]%s[/b] recibe %d de daño%s." % [_esc(f.get("nombre", "?")), real, (" " + tipo) if tipo != "" else ""], f)
	_al_cambiar_panel(id, f)
	_panel.mostrar(id, f, true)


func _al_curar(id: String, cantidad: int) -> void:
	if not datos["fichas"].has(id):
		return
	var f: Dictionary = datos["fichas"][id]
	Sonido.tocar("cura")
	f["pg"] = mini(int(f.get("pg_max", 0)), int(f.get("pg", 0)) + cantidad)
	_registrar("[b]%s[/b] recupera %d PG." % [_esc(f.get("nombre", "?")), cantidad], f)
	_al_cambiar_panel(id, f)
	_panel.mostrar(id, f, true)


func _registrar(texto: String, f: Dictionary) -> void:
	# Lo de enemigos ocultos solo lo ve el master.
	_apuntar(texto)
	if not bool(f.get("oculto", false)):
		_enviar("tirada", {"texto": texto})


func _al_borrar(id: String) -> void:
	if not Sesion.es_master() or str(datos["fichas"].get(id, {}).get("tipo", "")) == "pj":
		return
	datos["fichas"].erase(id)
	mesa.quitar_ficha(id)
	_panel.ocultar()
	datos["iniciativa"]["orden"] = datos["iniciativa"]["orden"].filter(func(e): return str(e.get("id", "")) != id)
	_enviar("quitar", {"id": id})
	_enviar_iniciativa()


# ------------------------------------------------------------------ iniciativa
func _enviar_iniciativa() -> void:
	_aplicar_iniciativa()
	Sonido.musica("batalla" if not datos["iniciativa"]["orden"].is_empty() else "hoguera")
	_enviar("iniciativa", datos["iniciativa"])
	_cambiado()


func _tirar_iniciativa() -> void:
	var orden: Array = []
	for id in datos["fichas"]:
		orden.append({"id": id, "valor": randi_range(1, 20)})
	orden.sort_custom(func(a, b): return a["valor"] > b["valor"])
	datos["iniciativa"] = {"orden": orden, "turno": 0, "ronda": 1}
	_registrar("[i]Se tira la iniciativa. Empieza el combate.[/i]", {})
	Sonido.tocar("rugido", 0.7)
	_enviar_iniciativa()
	_mirar_turno()


func _siguiente_turno() -> void:
	var ini: Dictionary = datos["iniciativa"]
	if ini["orden"].is_empty():
		return
	ini["turno"] = int(ini["turno"]) + 1
	if ini["turno"] >= ini["orden"].size():
		ini["turno"] = 0
		ini["ronda"] = int(ini["ronda"]) + 1
	_enviar_iniciativa()
	_mirar_turno()


func _mirar_turno() -> void:
	var ini: Dictionary = datos["iniciativa"]
	if ini["orden"].is_empty():
		return
	var id := str(ini["orden"][int(ini["turno"]) % ini["orden"].size()].get("id", ""))
	if datos["fichas"].has(id):
		mesa.seleccionar(id)
		Sonido.tocar("turno", 0.5)
		var f: Dictionary = datos["fichas"][id]
		if Sesion.es_master() or not bool(f.get("oculto", false)):
			_apuntar("[color=#c9a56a]Turno de [b]%s[/b].[/color]" % _esc(f.get("nombre", "?")))


func _quitar_de_iniciativa(id: String) -> void:
	datos["iniciativa"]["orden"] = datos["iniciativa"]["orden"].filter(func(e): return str(e.get("id", "")) != id)
	_enviar_iniciativa()


func _ordenar_iniciativa(orden: Array) -> void:
	datos["iniciativa"]["orden"] = orden
	_enviar_iniciativa()


# ------------------------------------------------------------------ acciones del master
func _al_elegir_herramienta(h: String) -> void:
	mesa.herramienta = h
	# Elegir revelar o tapar activa la niebla si estaba apagada (empieza todo tapado).
	if h.begins_with("niebla_") and not bool(datos["niebla"].get("activa", false)):
		_al_accion("niebla_activar")
		if _barra_master.has_method("marcar_accion"):
			_barra_master.marcar_accion("niebla_activar", true)
		_apuntar("[i]Niebla de guerra activada: todo está tapado. Arrastra para revelar.[/i]")

func _al_accion(nombre: String) -> void:
	match nombre:
		"niebla_activar":
			datos["niebla"]["activa"] = not bool(datos["niebla"].get("activa", false))
			_aplicar_niebla()
			_enviar("niebla", datos["niebla"])
			_cambiado()
		"borrar_marcas":
			datos["dibujos"] = []
			mesa.borrar_marcas()
			_enviar("borrar_marcas", {})
			_cambiado()
		"tirada_secreta":
			_secreta = not _secreta
			_apuntar("[i]Tiradas secretas %s.[/i]" % ("activadas: solo las ves tú" if _secreta else "desactivadas"))
		"forzar_camara":
			var c: Vector2 = mesa.centro_vista() if mesa.has_method("centro_vista") else Vector2(datos["ancho"] / 2.0, datos["alto"] / 2.0)
			_enviar("camara", {"modo": mesa.modo, "x": c.x, "y": c.y})
			_apuntar("[i]Los jugadores miran donde tú.[/i]")
		"movimiento_libre":
			_poner_movimiento_libre(not mesa.movimiento_libre)
			_enviar("movimiento_libre", {"activo": mesa.movimiento_libre})
			_cambiado()
			_apuntar("[i]Movimiento libre %s.[/i]" % ("permitido" if mesa.movimiento_libre else "bloqueado: solo anda el master"))
		"pausa":
			_pausa.visible = not _pausa.visible
			_enviar("pausa", {"activa": _pausa.visible})


# ------------------------------------------------------------------ tiempo real
## Evento que llega del canal. Si el master está viendo otra escena, lo de la escena en juego se guarda aparte.
func _al_recibir(evento: String, d: Dictionary) -> void:
	if _previa and EVENTOS_ESCENA.has(evento):
		_segundo_plano(evento, d)
		return
	_aplicar_evento(evento, d)


## Cambios de la escena en juego que llegan mientras el master prepara otra: se aplican a sus datos sin tocar la mesa.
func _segundo_plano(evento: String, d: Dictionary) -> void:
	var f: Dictionary = _datos_activa.get("fichas", {})
	match evento:
		"mover":
			var id := str(d.get("id", ""))
			if f.has(id):
				f[id]["x"] = int(d.get("x", 0))
				f[id]["y"] = int(d.get("y", 0))
		"ficha":
			if typeof(d.get("datos")) == TYPE_DICTIONARY:
				f[str(d.get("id", ""))] = d["datos"]
		"quitar":
			f.erase(str(d.get("id", "")))
		"niebla":
			_datos_activa["niebla"] = d
		"marca":
			(_datos_activa["dibujos"] as Array).append(d.get("dibujo", {}))
		"borrar_marcas":
			_datos_activa["dibujos"] = []
		"iniciativa":
			_datos_activa["iniciativa"] = d
		"mundo":
			if typeof(d.get("mundo")) == TYPE_DICTIONARY:
				_datos_activa["mundo"] = d["mundo"]
	_activa_sucia = true
	_sucio = true


## Aplica un evento a la escena que se está viendo (llega del canal o lo ha generado la preparación en local).
func _aplicar_evento(evento: String, d: Dictionary) -> void:
	match evento:
		"mover":
			var id := str(d.get("id", ""))
			if datos["fichas"].has(id):
				datos["fichas"][id]["x"] = int(d.get("x", 0))
				datos["fichas"][id]["y"] = int(d.get("y", 0))
				mesa.mover_ficha(id, Vector2i(int(d.get("x", 0)), int(d.get("y", 0))))
				Sonido.tocar("ficha", 0.6)
				if Sesion.es_master():
					_cambiado()
					_comprobar_enlace(id, Vector2i(int(d.get("x", 0)), int(d.get("y", 0))))
		"ficha":
			var id := str(d.get("id", ""))
			var f = d.get("datos", {})
			if typeof(f) != TYPE_DICTIONARY:
				return
			var nueva: bool = not datos["fichas"].has(id) or not mesa.fichas.has(id)   # la preparación ya la mete en datos
			datos["fichas"][id] = f
			if nueva:
				_poner_ficha(id)
			else:
				mesa.actualizar_ficha(id, f)
			_aplicar_iniciativa()
			_refrescar_criatura(id)
			if Sesion.es_master():
				_cambiado()
		"quitar":
			datos["fichas"].erase(str(d.get("id", "")))
			mesa.quitar_ficha(str(d.get("id", "")))
		"niebla":
			datos["niebla"] = d
			_aplicar_niebla()
		"marca":
			var dib = d.get("dibujo", {})
			datos["dibujos"].append(dib)
			mesa.poner_marca(dib)
			if Sesion.es_master():
				_cambiado()
		"borrar_marcas":
			datos["dibujos"] = []
			mesa.borrar_marcas()
		"andar":
			mesa.mover_ficha_suave(str(d.get("id", "")), Vector3(float(d.get("x", 0)), float(d.get("y", 0)), float(d.get("z", 0))))
		"movimiento_libre":
			_poner_movimiento_libre(bool(d.get("activo", true)))
		"ping":
			Sonido.tocar("ping", 0.7)
			mesa.mostrar_ping(Vector2(float(d.get("x", 0)), float(d.get("y", 0))), Color(str(d.get("color", "#c9a56a"))))
		"iniciativa":
			datos["iniciativa"] = d
			_aplicar_iniciativa()
			Sonido.musica("batalla" if not d.get("orden", []).is_empty() else "hoguera")
		"camara":
			mesa.modo_camara(str(d.get("modo", "cenital")))
			mesa.mirar(Vector2i(int(d.get("x", 0)), int(d.get("y", 0))))
		"pausa":
			_pausa.visible = bool(d.get("activa", false))
		"mundo":
			if typeof(d.get("mundo")) == TYPE_DICTIONARY and not editor:
				datos["mundo"] = d["mundo"]
				_aplicar_todo()
				if Sesion.es_master():
					_cambiado()
		"estado":
			# El master manda la escena completa a quien acaba de entrar.
			if not Sesion.es_master() and typeof(d.get("datos")) == TYPE_DICTIONARY:
				datos = _migrar(d["datos"])
				_datos_activa = datos
				_aplicar_todo()
		"escena":
			# El master ha llevado al grupo a otra escena: se vuelve a cargar la activa.
			if not Sesion.es_master():
				_recargar_jugador()
		"tirada":
			if typeof(d.get("trayectoria")) == TYPE_DICTIONARY and lanzador:
				lanzador.reproducir(d)   # la línea de la crónica sale sola por lanzador.resultado
			else:
				Sonido.tocar("dado")
				_apuntar(str(d.get("texto", "")))
		"mostrar_imagen":
			Sonido.tocar("pergamino")
			_visor.mostrar(str(d.get("url", "")), str(d.get("titulo", "")))
		"cronica":
			Sonido.tocar("pergamino", 0.6)
			_apuntar(str(d.get("texto", "")))
		"sonido":
			Sonido.tocar(str(d.get("grupo", "")))
		"musica":
			Sonido.musica(str(d.get("nombre", "")))
		"chat":
			_apuntar("[b]%s:[/b] %s" % [_esc(d.get("quien", "")), _esc(d.get("texto", ""))])
		"hola":
			_apuntar("[i]%s se ha sentado a la mesa.[/i]" % _esc(d.get("quien", "")))
			if Sesion.es_master() and not _datos_activa.is_empty():
				_enviar("estado", {"datos": Prep.datos_para_jugadores(_datos_activa)})


func _al_estado(conectado: bool) -> void:
	_estado.text = "Conectado" if conectado else "Reconectando..."
	_estado.add_theme_color_override("font_color", Color("9cc79a") if conectado else Color("e0a95a"))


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
			Sonido.tocar("critico", 0.8)
		elif tiradas[0] == 1:
			color = "#e07a6a"
			Sonido.tocar("pifia", 0.8)
	Sonido.tocar("dado")
	var secreta := _secreta and Sesion.es_master()
	var texto := "%s[b]%s[/b] tira %s: [color=%s][b]%d[/b][/color]%s" % ["[i](secreta)[/i] " if secreta else "", _esc(Sesion.usuario.get("nombre", "")), expr, color, total, detalle]
	_apuntar(texto)
	if not secreta:
		_enviar("tirada", {"texto": texto})


func _al_escribir(t: String) -> void:
	t = t.strip_edges()
	if t == "":
		return
	if _lanzar(t, str(Sesion.usuario.get("nombre", ""))):
		return
	_apuntar("[b]%s:[/b] %s" % [_esc(Sesion.usuario.get("nombre", "")), _esc(t)])
	_enviar("chat", {"quien": Sesion.usuario.get("nombre", ""), "texto": t})


## Tira una fórmula ("2d6+3", "/r d20") con los dados 3D y, si no se puede, con la tirada de texto de siempre.
## Devuelve false si el texto no es una tirada (entonces es chat).
func _lanzar(texto: String, quien: String) -> bool:
	var f := texto.to_lower().replace(" ", "")
	if f.begins_with("/r"):
		f = f.substr(2)
	var secreta := _secreta and Sesion.es_master()
	if lanzador:
		if secreta:
			_secretas_pendientes += 1
		if lanzador.tirar_formula(f, quien, _color_propio()):
			return true
		if secreta:
			_secretas_pendientes -= 1
	var m := _dados_re.search(f)
	if m:
		var n := int(m.get_string(1)) if m.get_string(1) != "" else 1
		var s := int(m.get_string(3)) if m.get_string(3) != "" else 0
		_tirar(n, int(m.get_string(2)), s)
		return true
	return false


func _color_propio() -> Color:
	if datos.get("fichas", {}).has(yo):
		return Color(str(datos["fichas"][yo].get("color", "#e9c477")))
	return Color("e9c477")


func _crear_lanzador() -> void:
	lanzador = Lanzador.new()
	lanzador.quien = str(Sesion.usuario.get("nombre", ""))
	lanzador.material_actual = _material_dados()
	mesa.add_child(lanzador)
	lanzador.tirada_hecha.connect(_al_tirada_hecha)
	lanzador.resultado.connect(_al_resultado)


func _al_tirada_hecha(d: Dictionary) -> void:
	if _secretas_pendientes > 0:
		_secretas_pendientes -= 1   # tirada secreta del master: solo se ve en su pantalla
		return
	_enviar("tirada", d)


## Línea de la crónica de una tirada 3D (propia o reproducida). Es la única vía: no se duplica.
func _al_resultado(texto: String) -> void:
	if _secretas_pendientes > 0:
		texto = "[i](secreta)[/i] " + texto
	_apuntar(texto)


func _apuntar(t: String) -> void:
	if _cronica:
		_cronica.apuntar(t)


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
	_raiz_ui = raiz
	var master := Sesion.es_master()

	# Todo lo que no es una ventana (barra de ventanas, avisos, tooltip) va en una capa por encima de las ventanas.
	_capa_alta = CanvasLayer.new()
	_capa_alta.layer = 8
	add_child(_capa_alta)
	_alta = Control.new()
	_alta.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_alta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capa_alta.add_child(_alta)

	if master:
		_barra_master = BarraMaster.new()
		_barra_master.herramienta_elegida.connect(_al_elegir_herramienta)
		_barra_master.accion.connect(_al_accion)
	_barra_camara = BarraCamara.new()
	_barra_camara.modo_elegido.connect(func(m: String) -> void: mesa.modo_camara(m))

	_iniciativa = Iniciativa.new()
	_iniciativa.es_master = master
	_iniciativa.siguiente.connect(func() -> void: if Sesion.es_master(): _siguiente_turno())
	_iniciativa.tirar_todos.connect(func() -> void: if Sesion.es_master(): _tirar_iniciativa())
	_iniciativa.quitar.connect(func(id: String) -> void: if Sesion.es_master(): _quitar_de_iniciativa(id))
	_iniciativa.ordenar.connect(func(o: Array) -> void: if Sesion.es_master(): _ordenar_iniciativa(o))

	_cronica = Cronica.new()
	_cronica.escrito.connect(_al_escribir)

	_panel = PanelFicha.new()
	_panel.cambiado.connect(_al_cambiar_panel)
	_panel.dano.connect(_al_danar)
	_panel.curar.connect(_al_curar)
	_panel.borrar.connect(_al_borrar)
	_panel.abrir_ficha.connect(func(id: String) -> void: _abrir_ficha_criatura(id, true))

	# Ventanas: los nodos van sin padre y sin anclajes; montar_paneles los mete dentro de sus ventanas.
	_vs = Ventana.montar_paneles(raiz, _iniciativa, _cronica, _panel, master, _barra_master, _barra_camara)
	_panel.ocultar()
	if master:
		_barra_master.marcar_accion("movimiento_libre", mesa.movimiento_libre)

	# Estadísticas de fichas y objetos que ven los jugadores (el master la usa para objetos).
	_tarjeta = TarjetaStats.new()
	_tarjeta.ver_ficha.connect(func(_b: String, f: Dictionary) -> void: _abrir_ficha_criatura(_id_de_ficha(f), false))
	_tarjeta.objeto_cambiado.connect(_al_cambiar_objeto)
	var vt := Ventana.crear("stats", "Detalles", _tarjeta, "enemigo")
	vt.tam_defecto = Vector2(330, 370)
	vt.tam_min = Vector2(270, 220)
	vt.pos_defecto = Vector2(raiz.get_viewport_rect().size.x - 372, 70)
	vt.hacer_desplazable()
	_vs["stats"] = vt

	if lanzador and lanzador.bandeja:
		# La bandeja de dados es una ventana más: se minimiza, se cierra y se reabre desde la barra.
		var vd := Ventana.crear("dados", "Dados", lanzador.bandeja, "dado")
		vd.tam_defecto = Vector2(270, 290)
		vd.tam_min = Vector2(240, 200)
		vd.pos_defecto = Vector2(12, raiz.get_viewport_rect().size.y - 350)
		vd.abrir()
		_vs["dados"] = vd
	if master:
		_crear_master_ui(raiz)

	_visor = Visor.new()
	var capa_visor := CanvasLayer.new()
	capa_visor.layer = 10
	add_child(capa_visor)
	capa_visor.add_child(_visor)

	_barra_vent = BarraVentanas.new()
	_alta.add_child(_barra_vent)
	if master:
		_barra_vent.registrar("preparacion", "Preparación", "mapa", Callable(self, "_abrir_prep"), Callable(_prep, "esta_abierto"), Callable(_prep, "cerrar_panel"))
		_barra_vent.registrar("bestiario", "Bestiario", "reglas", Callable(self, "_abrir_bestiario"), func() -> bool: return false, Callable(), "bestiario")
		_barra_vent.registrar("editor", "Construir", "mapa", Callable(self, "_abrir_editor"), func() -> bool: return editor != null, Callable(self, "_cerrar_editor"))
	_estado = Label.new()
	_estado.text = "Conectando..."
	_alta.add_child(_estado)
	_estado.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_estado.position = Vector2(16, 50)
	Estilo.sombrear(_estado, true)

	_info = PanelContainer.new()
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info.visible = false
	_info_texto = Label.new()
	_info.add_child(_info_texto)
	_alta.add_child(_info)

	_pausa = Label.new()
	_pausa.text = "El master ha pausado la partida"
	_pausa.add_theme_font_size_override("font_size", 34)
	_pausa.add_theme_font_override("font", Estilo.fuente_titulo)
	_pausa.add_theme_color_override("font_color", Estilo.PERGAMINO)
	_pausa.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.03, 1))
	_pausa.add_theme_constant_override("outline_size", 10)
	_pausa.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pausa.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_pausa.position.y = 110
	_pausa.visible = false
	_pausa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_alta.add_child(_pausa)

	# Avisos del master (entrada en enlaces)
	_avisos = VBoxContainer.new()
	_avisos.add_theme_constant_override("separation", 6)
	_avisos.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_alta.add_child(_avisos)
	_avisos.anchor_left = 0.5
	_avisos.anchor_right = 0.5
	_avisos.anchor_top = 1.0
	_avisos.anchor_bottom = 1.0
	_avisos.offset_left = -210.0
	_avisos.offset_right = 210.0
	_avisos.offset_top = -70.0
	_avisos.offset_bottom = -70.0
	_avisos.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_avisos.grow_horizontal = Control.GROW_DIRECTION_BOTH


## Piezas que solo ve el master: construir, preparación, enlaces y pestañas de escenas.
func _crear_master_ui(raiz: Control) -> void:
	var bc := Button.new()
	bc.text = "Construir (B)"
	bc.icon = Catalogo.icono("mapa")
	bc.add_theme_constant_override("icon_max_width", 24)
	bc.tooltip_text = "Modo construcción: suelos, muros, objetos, luces y terreno"
	raiz.add_child(bc)
	bc.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	bc.position = Vector2(12, 12)
	bc.pressed.connect(_abrir_editor)

	_prep = PanelPrep.new()
	_prep.nombre_master = str(Sesion.usuario.get("nombre", ""))
	_prep.custom_minimum_size = Vector2(640, 0)
	raiz.add_child(_prep)
	_prep.position = Vector2(84, 70)
	_prep.eventos.connect(_al_eventos_prep)
	_prep.cambiado.connect(_cambiado)
	_prep.fantasmas_cambiados.connect(_al_fantasmas)
	_prep.escena_nueva.connect(_al_escena_nueva)
	_prep.escena_duplicada.connect(_al_escena_duplicada)
	_prep.escena_renombrada.connect(_al_escena_renombrada)
	_prep.escena_borrada.connect(_al_escena_borrada)
	_prep.escenas_ordenadas.connect(_al_escenas_ordenadas)
	_prep.escena_previsualizar.connect(_al_previsualizar)
	_prep.escena_activar.connect(_al_activar_escena)

	_enlaces = PanelEnlaces.new()
	_enlaces.cambiado.connect(_cambiado)
	_enlaces.ver_casillas.connect(func(cs: Array) -> void:
		for p in cs:
			mesa.mostrar_ping(Vector2(float(p[0]) + 0.5, float(p[1]) + 0.5), Color("c9a56a")))
	var ve := Ventana.crear("enlaces", "Enlaces entre escenas", _enlaces, "mapa")
	ve.tam_defecto = Vector2(420, 400)
	ve.tam_min = Vector2(340, 200)
	ve.hacer_desplazable()
	_vs["enlaces"] = ve

	# Pestañas de escenas, bajo la barra del master.
	_pestanas = PanelContainer.new()
	_pestanas.add_theme_stylebox_override("panel", Estilo.caja_madera())
	_pestanas_caja = HBoxContainer.new()
	_pestanas_caja.add_theme_constant_override("separation", 4)
	_pestanas.add_child(_pestanas_caja)
	_alta.add_child(_pestanas)
	_pestanas.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_pestanas.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pestanas.position.y = 80




# ------------------------------------------------------------------ preparación (encuentros, momentos, imágenes)
## Eventos de la preparación: se aplican en local y, salvo los marcados como locales, se mandan por el canal.
func _al_eventos_prep(lista: Array) -> void:
	for ev in lista:
		var nombre := str(ev.get("evento", ""))
		var d: Dictionary = ev.get("datos", {})
		_aplicar_evento(nombre, d)
		if not bool(ev.get("local", false)):
			_enviar(nombre, d)
	_cambiado()


## Fichas translúcidas del encuentro que se está montando: no se guardan ni entran en datos["fichas"].
func _al_fantasmas(f: Dictionary) -> void:
	for id in _fantasmas_puestos:
		mesa.quitar_ficha(str(id))
	_fantasmas_puestos.clear()
	for id in f:
		_poner_ficha_datos(str(id), f[id])
		_fantasmas_puestos.append(str(id))


# ------------------------------------------------------------------ escenas (master)
func _refrescar_escenas() -> void:
	var cid := str(Sesion.campana.get("id", ""))
	var l = await Sesion.leer("tab_escenas?campana=eq.%s&select=id,nombre,activa,preparada,orden&order=orden.asc" % cid)
	if typeof(l) == TYPE_ARRAY:
		_escenas = l
	_pintar_pestanas()
	if _prep:
		_prep.poner_escenas(_escenas, escena_id)
	if _enlaces:
		_enlaces.poner_escenas(_escenas, escena_id)


func _pintar_pestanas() -> void:
	if not _pestanas_caja:
		return
	for c in _pestanas_caja.get_children():
		_pestanas_caja.remove_child(c)
		c.queue_free()
	var grupo := ButtonGroup.new()
	for e in _escenas:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grupo
		b.focus_mode = Control.FOCUS_NONE
		b.text = str(e.get("nombre", "?"))
		b.add_theme_font_size_override("font_size", 16)
		b.add_theme_constant_override("icon_max_width", 20)
		var en_juego := bool(e.get("activa", false))
		if en_juego:
			b.icon = Catalogo.icono("grupo")
			b.tooltip_text = "Escena en juego: la que ven los jugadores"
		else:
			b.tooltip_text = "Escena preparada: solo la ves tú. Pulsa para verla y editarla."
		b.set_pressed_no_signal(str(e["id"]) == escena_id)
		var id := str(e["id"])
		b.pressed.connect(func() -> void: _al_previsualizar("" if id == escena_activa_id else id))
		_pestanas_caja.add_child(b)
	_boton_llevar = Button.new()
	_boton_llevar.text = "Llevar al grupo aquí"
	_boton_llevar.focus_mode = Control.FOCUS_NONE
	_boton_llevar.tooltip_text = "Los jugadores pasan a esta escena"
	_boton_llevar.visible = _previa
	_boton_llevar.pressed.connect(func() -> void: _al_activar_escena(escena_id))
	_pestanas_caja.add_child(_boton_llevar)
	_pestanas.visible = _escenas.size() > 1 or _previa


func _al_escena_nueva(nombre: String) -> void:
	var cid := str(Sesion.campana.get("id", ""))
	await Sesion.rpc_sb("tab_crear_escena", {"p_campana": cid, "p_nombre": nombre, "p_datos": Prep.escena_vacia(24, 16)})
	await _refrescar_escenas()


func _al_escena_duplicada(id: String) -> void:
	var cid := str(Sesion.campana.get("id", ""))
	var origen: Dictionary
	if id == escena_id:
		origen = datos
	else:
		var r = await Sesion.leer("tab_escenas?id=eq.%s&select=id,nombre,datos" % id)
		if typeof(r) != TYPE_ARRAY or (r as Array).is_empty():
			return
		origen = r[0].get("datos", {})
	var nombres: Array = _escenas.map(func(e): return str(e.get("nombre", "")))
	var nombre := "Escena"
	for e in _escenas:
		if str(e["id"]) == id:
			nombre = Prep.nombre_copia(str(e.get("nombre", "Escena")), nombres)
	await Sesion.rpc_sb("tab_crear_escena", {"p_campana": cid, "p_nombre": nombre, "p_datos": Prep.duplicar_datos(origen)})
	await _refrescar_escenas()


func _al_escena_renombrada(id: String, nombre: String) -> void:
	await Sesion.api(HTTPClient.METHOD_PATCH, "/rest/v1/tab_escenas?id=eq.%s" % id, {"nombre": nombre})
	await _refrescar_escenas()


func _al_escena_borrada(id: String) -> void:
	if id == escena_activa_id:
		_apuntar("[color=#e07a6a]No se puede borrar la escena en juego.[/color]")
		return
	if id == escena_id:
		await _al_previsualizar("")
	await Sesion.rpc_sb("tab_borrar_escena", {"p_escena": id})
	await _refrescar_escenas()


func _al_escenas_ordenadas(ids: Array) -> void:
	await Sesion.rpc_sb("tab_ordenar_escenas", {"p_campana": str(Sesion.campana.get("id", "")), "p_ids": ids})
	await _refrescar_escenas()


## El master mira otra escena sin que los jugadores se enteren ("" = volver a la que está en juego).
func _al_previsualizar(id: String) -> void:
	if not Sesion.es_master() or _cambiando_escena:
		return
	if id == "":
		id = escena_activa_id
	if id == "" or id == escena_id:
		_pintar_pestanas()
		return
	_cambiando_escena = true
	await _guardar()
	if id == escena_activa_id:
		datos = _datos_activa
		_previa = false
	else:
		var r = await Sesion.leer("tab_escenas?id=eq.%s&select=id,nombre,datos" % id)
		if typeof(r) != TYPE_ARRAY or (r as Array).is_empty():
			_cambiando_escena = false
			return
		if not _previa:
			_datos_activa = datos
		datos = _migrar(r[0].get("datos", {}) if typeof(r[0].get("datos")) == TYPE_DICTIONARY else {})
		_previa = true
		_asegurar_pjs()
	escena_id = id
	_limpiar_mesa()
	_aplicar_todo()
	_vincular_escena()
	Sonido.tocar("pergamino", 0.7)
	_pintar_pestanas()
	_prep.poner_escenas(_escenas, escena_id)
	_enlaces.poner_escenas(_escenas, escena_id)
	if _previa:
		_apuntar("[i]Estás viendo «%s»: los jugadores no la ven hasta que los lleves allí.[/i]" % _esc(_nombre_escena(id)))
	_cambiando_escena = false


func _nombre_escena(id: String) -> String:
	for e in _escenas:
		if str(e["id"]) == id:
			return str(e.get("nombre", "?"))
	return "?"


## Lleva a todos a la escena `id`: la guarda, la marca como activa y avisa a los jugadores.
func _al_activar_escena(id: String) -> void:
	if not Sesion.es_master() or id == "" or _cambiando_escena:
		return
	if id == escena_activa_id and not _previa:
		return
	_cambiando_escena = true
	await _guardar()
	var origen: Dictionary = _datos_activa
	if id != escena_id:
		var r = await Sesion.leer("tab_escenas?id=eq.%s&select=id,nombre,datos" % id)
		if typeof(r) != TYPE_ARRAY or (r as Array).is_empty():
			_cambiando_escena = false
			return
		datos = _migrar(r[0].get("datos", {}) if typeof(r[0].get("datos")) == TYPE_DICTIONARY else {})
	_previa = false
	escena_id = id
	escena_activa_id = id
	_asegurar_pjs()
	# Los personajes llegan con su estado (PG, estados...) de la escena anterior.
	for pid in origen.get("fichas", {}):
		var pf: Dictionary = origen["fichas"][pid]
		if str(pf.get("tipo", "")) == "pj" and datos["fichas"].has(pid) and not is_same(origen, datos):
			for k in ["pg", "pg_max", "ca", "estados", "agotamiento", "nombre", "imagen", "color"]:
				if pf.has(k):
					datos["fichas"][pid][k] = pf[k]
	_datos_activa = datos
	await Sesion.rpc_sb("tab_guardar_escena", {"p_escena": id, "p_datos": datos})
	await Sesion.rpc_sb("tab_activar_escena", {"p_escena": id})
	_enviar("escena", {"id": id})
	_limpiar_mesa()
	_aplicar_todo()
	_vincular_escena()
	Sonido.musica("batalla" if not datos["iniciativa"]["orden"].is_empty() else "hoguera")
	Sonido.tocar("pergamino")
	_apuntar("[color=#c9a56a]El grupo pasa a [b]%s[/b].[/color]" % _esc(_nombre_escena(id)))
	await _refrescar_escenas()
	_cambiando_escena = false


## Jugador: carga la escena activa (el master ha cambiado de escena).
func _recargar_jugador() -> void:
	var esc := await _leer_escena_activa()
	if esc.is_empty():
		return
	escena_id = str(esc.get("id", ""))
	escena_activa_id = escena_id
	datos = _migrar(esc["datos"] if typeof(esc.get("datos")) == TYPE_DICTIONARY else {})
	_datos_activa = datos
	_asegurar_pjs()
	_limpiar_mesa()
	_aplicar_todo()
	_tarjeta.visible = false
	Sonido.tocar("pergamino")
	_apuntar("[color=#c9a56a]El master os lleva a [b]%s[/b].[/color]" % _esc(str(esc.get("nombre", "otra escena"))))


# ------------------------------------------------------------------ enlaces entre escenas
## Cuando una ficha de jugador pisa un enlace, el master recibe un aviso para llevar al grupo o ignorarlo.
func _comprobar_enlace(id: String, c: Vector2i) -> void:
	if not Sesion.es_master() or _previa or not datos["fichas"].has(id):
		return
	if str(datos["fichas"][id].get("tipo", "")) != "pj":
		return
	var e := PanelEnlaces.enlace_en(datos, c)
	if e.is_empty():
		_en_enlace.erase(id)
		return
	if str(_en_enlace.get(id, "")) == str(e["id"]):
		return
	_en_enlace[id] = str(e["id"])
	_avisar_enlace(str(datos["fichas"][id].get("nombre", "Un jugador")), e)


func _avisar_enlace(quien: String, e: Dictionary) -> void:
	var eid := str(e["id"])
	if _avisos_enlace.has(eid) and is_instance_valid(_avisos_enlace[eid]):
		return
	var caja := PanelContainer.new()
	var sb := Estilo.caja_pergamino()
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	caja.add_theme_stylebox_override("panel", sb)
	caja.mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	caja.add_child(v)
	var destino := _nombre_escena(str(e.get("escena_destino", "")))
	var t := Label.new()
	t.text = "%s ha llegado a «%s»." % [quien, str(e.get("nombre", "un enlace"))]
	t.add_theme_font_override("font", Estilo.fuente_ui_negrita)
	t.add_theme_font_size_override("font_size", 19)
	t.add_theme_color_override("font_color", Estilo.TINTA)
	v.add_child(t)
	if str(e.get("aviso", "")) != "":
		var a := Label.new()
		a.text = str(e["aviso"])
		a.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		a.custom_minimum_size.x = 360
		a.add_theme_color_override("font_color", Estilo.TINTA_SUAVE)
		v.add_child(a)
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 8)
	v.add_child(fila)
	var llevar := Button.new()
	llevar.text = "Llevar al grupo a %s" % destino
	llevar.pressed.connect(func() -> void:
		caja.queue_free()
		_llevar_grupo(e))
	fila.add_child(llevar)
	var ignorar := Button.new()
	ignorar.text = "Ignorar"
	ignorar.pressed.connect(func() -> void: caja.queue_free())
	fila.add_child(ignorar)
	_avisos.add_child(caja)
	_avisos_enlace[eid] = caja
	Sonido.tocar("turno", 0.7)


## Pasa al grupo por un enlace: ejecuta el momento de salida, cambia de escena y ejecuta el de entrada si lo hay.
func _llevar_grupo(e: Dictionary) -> void:
	var dest := str(e.get("escena_destino", ""))
	if dest == "":
		return
	if str(e.get("momento_salir", "")) != "":
		_al_eventos_prep(Prep.ejecutar_momento(datos, str(e["momento_salir"])))
	await _al_activar_escena(dest)
	if str(e.get("momento_entrar", "")) != "":
		_al_eventos_prep(Prep.ejecutar_momento(datos, str(e["momento_entrar"])))


func _abrir_prep() -> void:
	_raiz_ui.move_child(_prep, -1)   # por encima de las ventanas
	_prep.abrir()


# ------------------------------------------------------------------ bestiario y fichas de criatura
func _abrir_bestiario() -> void:
	if not Sesion.es_master():
		return
	VentanaBestiario.abrir(true, _al_anadir_bestiario, _al_tirar_criatura)


## Tirada desde una ventana de criatura o del bestiario: dados 3D con el nombre de la criatura.
func _al_tirar_criatura(formula: String, etiqueta: String) -> void:
	if not _lanzar(formula, etiqueta):
		_apuntar("[i]%s: no puedo tirar «%s».[/i]" % [_esc(etiqueta), _esc(formula)])


## "Añadir a la mesa": una ficha de enemigo con los datos del bestiario, en la casilla central visible o la libre más cercana.
func _al_anadir_bestiario(bid: String) -> void:
	if not Sesion.es_master():
		return
	var c := Bestiario.criatura(bid)
	if c.is_empty():
		return
	var cv: Vector2 = mesa.centro_vista()
	var cel := _casilla_libre_cerca(Vector2i(int(floor(cv.x)), int(floor(cv.y))))
	var n := 0
	for f in datos["fichas"].values():
		if str(f.get("bestiario", "")) == bid:
			n += 1
	var nombre := str(c.get("nombre", "Criatura"))
	if n > 0:
		nombre += " %d" % (n + 1)
	var id := "e_%d_%d" % [Time.get_ticks_msec(), randi() % 1000]
	var ficha := {"x": cel.x, "y": cel.y, "tipo": "enemigo", "nombre": nombre, "color": "#7a1f22",
		"pg": int(c.get("pg", 10)), "pg_max": int(c.get("pg", 10)), "ca": int(c.get("ca", 12)), "estados": [], "oculto": false,
		"mult_dano": 1.0, "tam": int(TAM_CRIATURA.get(str(c.get("tamano", "Mediano")), 1)), "bestiario": bid}
	if str(c.get("imagen", "")) != "":
		ficha["imagen"] = str(c["imagen"])
	datos["fichas"][id] = ficha
	_poner_ficha(id)
	_enviar_ficha(id)
	mesa.seleccionar(id)
	Sonido.tocar("soltar")
	_apuntar("[i]%s entra en la mesa. Arrástrala a su sitio.[/i]" % _esc(nombre))


func _casilla_libre_cerca(c: Vector2i) -> Vector2i:
	c = Vector2i(clampi(c.x, 0, int(datos["ancho"]) - 1), clampi(c.y, 0, int(datos["alto"]) - 1))
	var ocupadas := {}
	for f in datos["fichas"].values():
		ocupadas[Vector2i(int(f.get("x", 0)), int(f.get("y", 0)))] = true
	for r in range(0, 8):
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := Vector2i(c.x + dx, c.y + dy)
				if p.x < 0 or p.y < 0 or p.x >= int(datos["ancho"]) or p.y >= int(datos["alto"]):
					continue
				if not ocupadas.has(p):
					return p
	return c


func _id_de_ficha(f: Dictionary) -> String:
	for id in datos["fichas"]:
		if is_same(datos["fichas"][id], f) or datos["fichas"][id] == f:
			return str(id)
	return ""


## Abre la ficha completa de una criatura de la mesa (bloque del bestiario con sus PG y estados actuales).
func _abrir_ficha_criatura(id: String, master: bool) -> void:
	if not datos["fichas"].has(id):
		return
	var f: Dictionary = datos["fichas"][id]
	var c := Bestiario.criatura(str(f.get("bestiario", "")))
	if c.is_empty():
		return
	c["ficha_id"] = id
	c["nombre"] = str(f.get("nombre", c.get("nombre", "")))
	_mezclar_ficha_en_criatura(c, f)
	if str(f.get("imagen", "")).begins_with("res://"):
		c["imagen"] = f["imagen"]
	elif _texturas.has(id):
		c["retrato"] = _texturas[id]
	var v := VentanaCriatura.abrir(c, master, false, _al_tirar_criatura,
		func(d: Dictionary) -> void: _al_cambiar_criatura(id, d))
	if v.contenido is VentanaCriatura:
		(v.contenido as VentanaCriatura).actualizar({"pg_actual": int(f.get("pg", 0)), "pg": int(f.get("pg_max", 1)), "ca": int(f.get("ca", 10)),
			"estados": (f.get("estados", []) as Array).duplicate()})


func _mezclar_ficha_en_criatura(c: Dictionary, f: Dictionary) -> void:
	c["ca"] = int(f.get("ca", c.get("ca", 10)))
	c["pg"] = int(f.get("pg_max", c.get("pg", 1)))
	c["pg_actual"] = int(f.get("pg", c.get("pg", 1)))
	c["estados"] = (f.get("estados", []) as Array).duplicate()
	c["notas"] = str(f.get("notas", ""))


## Cambios hechos en la ventana de la criatura (PG, CA, estados, notas): pasan a la ficha de la mesa.
func _al_cambiar_criatura(id: String, d: Dictionary) -> void:
	if not Sesion.es_master() or not datos["fichas"].has(id):
		return
	var f: Dictionary = datos["fichas"][id]
	f["nombre"] = str(d.get("nombre", f.get("nombre", "")))
	f["ca"] = int(d.get("ca", f.get("ca", 10)))
	f["pg_max"] = int(d.get("pg", f.get("pg_max", 1)))
	f["pg"] = int(d.get("pg_actual", f.get("pg", 1)))
	f["estados"] = (d.get("estados", []) as Array).duplicate()
	f["notas"] = str(d.get("notas", ""))
	mesa.actualizar_ficha(id, f)
	_enviar_ficha(id)
	_aplicar_iniciativa()
	if _panel.visible and _panel._id == id:
		_panel.mostrar(id, f, true)


## Si la ficha tiene su ventana de criatura abierta, la pone al día (daño desde el panel, etc.).
func _refrescar_criatura(id: String) -> void:
	var v := Ventana.buscar("criatura:" + id)
	if v == null or not (v.contenido is VentanaCriatura) or not datos["fichas"].has(id):
		return
	var f: Dictionary = datos["fichas"][id]
	(v.contenido as VentanaCriatura).actualizar({"pg_actual": int(f.get("pg", 0)), "pg": int(f.get("pg_max", 1)), "ca": int(f.get("ca", 10)),
		"estados": (f.get("estados", []) as Array).duplicate()})


## El master cambia lo que los jugadores ven de un objeto del mapa.
func _al_cambiar_objeto(_o: Dictionary) -> void:
	_cambiado()
	_enviar("mundo", {"mundo": datos["mundo"]})


# ------------------------------------------------------------------ capturas (godot ... -- --demo --captura [--jugador])
func _esperar(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _foto(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/cap_%s.png" % nombre)


func _captura() -> void:
	await _esperar(90)
	await _foto("1_inicio")
	get_viewport().get_texture().get_image().save_png("/tmp/partida.png")
	if not Sesion.es_master():
		_al_pulsar_ficha("e1")
		await _esperar(30)
		await _foto("2_jugador_trasgo")
		_tarjeta.ver_ficha.emit("goblin-warrior", datos["fichas"]["e1"])
		await _esperar(30)
		_al_pulsar_ficha("e2")
		await _esperar(30)
		await _foto("3_jugador_ogro")
		Ventana.buscar("criatura:e1").cerrar()
		datos["mundo"] = {"objetos": [{"uid": "o1", "modelo": "cofre_madera", "nombre": "Cofre viejo", "desc": "Cerrado con un candado oxidado.",
			"stats": {"cerradura": "CD 15", "estado": "Cerrado"}, "revelado": []}]}
		_al_pulsar_objeto("o1")
		await _esperar(20)
		await _foto("3b_jugador_objeto")
		# El master lleva al grupo a otra escena: el jugador recarga la escena activa.
		await Sesion.rpc_sb("tab_activar_escena", {"p_escena": "esc2"})
		_al_recibir("escena", {"id": "esc2"})
		await get_tree().create_timer(1.0).timeout
		await _foto("3c_jugador_escena2")
		_al_escribir("1d20")
		await get_tree().create_timer(1.2).timeout
		await _foto("4_jugador_dado")
		await get_tree().create_timer(5.0).timeout
		await _foto("5_jugador_resultado")
		get_tree().quit()
		return
	# Master: ventanas, bestiario, criatura, ficha, dados 3D, encuentro, escenas y enlaces.
	_barra_camara.elegir("tercera")
	mesa.mi_ficha = "j1"
	mesa.modo_camara("tercera")
	await _esperar(60)
	await _foto("0_tercera")
	mesa.mi_ficha = yo
	mesa.modo_camara("cenital")
	await _esperar(20)
	_abrir_bestiario()
	_al_anadir_bestiario("goblin-warrior")
	_abrir_ficha_criatura("e2", true)
	_al_pulsar_ficha("e1")
	await _esperar(40)
	await _foto("2_ventanas")
	_al_tirar_criatura("1d20+4", "Ogro: Gran garrote")
	_secreta = true
	_al_escribir("1d6")
	_secreta = false
	datos["mundo"] = {"objetos": [{"uid": "o1", "modelo": "cofre_madera", "nombre": "Cofre viejo", "desc": "Cerrado con un candado oxidado.", "stats": {"cerradura": "CD 15"}, "revelado": []}]}
	_al_pulsar_objeto("o1")
	await _esperar(20)
	await _foto("2c_master_objeto")
	(Ventana.buscar("bestiario") as Ventana).alternar_maximizada()
	await _esperar(20)
	await _foto("2b_bestiario_maximizado")
	Ventana.cerrar_todas()
	await _esperar(30)
	_vs["cronica"].abrir()
	_vs["iniciativa"].abrir()
	_al_escribir("1d20+3")
	await get_tree().create_timer(0.8).timeout
	await _foto("3_dado_cae")
	await get_tree().create_timer(5.5).timeout
	await _foto("4_dado_resultado")
	_prep.abrir()
	await _esperar(30)
	var enc := str(datos["encuentros"][0]["id"])
	_al_eventos_prep(Prep.activar_encuentro(datos, enc, true, true))
	await _esperar(40)
	await _foto("5_encuentro")
	_prep.cerrar_panel()
	Ventana.cerrar_todas()
	await _esperar(30)
	_vs["cronica"].abrir()
	_barra_vent.alternar()
	await _esperar(20)
	await _foto("6_barra_plegada")
	_barra_vent.alternar()
	await _al_previsualizar("esc2")
	_vs["enlaces"].abrir()
	await _esperar(40)
	await _foto("7_escena_previa")
	await _al_previsualizar("")
	await _esperar(30)
	_vs["enlaces"].abrir()
	_al_recibir("mover", {"id": "j1", "x": 22, "y": 8})
	await _esperar(40)
	await _foto("8_enlace_aviso")
	await _llevar_grupo(datos["enlaces"][0])
	await _esperar(40)
	await _foto("9_escena_2")
	get_tree().quit()
