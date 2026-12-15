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
const Camp := preload("res://scripts/creador_campana.gd")
const Nube := preload("res://scripts/nube.gd")
const Pestanas := preload("res://scripts/ui/pestanas_mapas.gd")
const Generador := preload("res://scripts/mundo/generador.gd")
const Dado := preload("res://scripts/dados/dado.gd")
const MAPA_LOCAL := "user://mapas/mapa.json"
const CARPETA_MINIATURAS := "user://miniaturas"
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
var _pest: PanelContainer          # tira de mapas del master (ventana compacta movible)
var _pest_ed: PanelContainer       # la misma tira dentro del editor (el editor oculta el resto de la interfaz)
var _boton_llevar: Button
var _avisos: VBoxContainer
var _miniaturas := {}              # id de escena -> Texture2D
var _mini_ms := {}                 # id de escena -> última captura (ms)
var _subidas := {}                 # ruta local -> referencia sb:// (no subir dos veces lo mismo)
var _capa_creador: CanvasLayer     # progreso, avisos y pestañas cuando no hay interfaz de mesa (--creador)
var _gen: RefCounted
var _generando := false
var _barra_gen: PanelContainer
var _barra_gen_p: ProgressBar
var _barra_gen_t: Label
signal mundo_generado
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
		await _abrir_creador()
		return
	mesa.herramienta_cambiada.connect(func(h: String) -> void:
		if _barra_master:
			_barra_master.elegir(h)
		_cursor_mesa(h))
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
		_programar_miniatura(2.0)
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
	if Camp.necesita_generar(datos):
		if _puede_generar():
			_generar_mundo()
		else:
			_apuntar("[i]El master está preparando el mundo de esta escena.[/i]")
	mesa.movimiento_libre = bool(datos.get("opciones", {}).get("movimiento_libre", true)) if typeof(datos.get("opciones")) == TYPE_DICTIONARY else true
	var ref := str(datos.get("fondo", FONDO_TABERNA))
	var fondo: Texture2D = null
	var por_nube := ref.begins_with("sb://") or ref.begins_with("file://")
	if por_nube:
		fondo = Nube.en_memoria(ref)
	elif ref.begins_with("res://") and ResourceLoader.exists(ref):
		fondo = load(ref)
	else:
		fondo = load(FONDO_TABERNA)
	if creador and not por_nube:
		fondo = null
	var m: Dictionary = datos.get("mundo", {}) if typeof(datos.get("mundo")) == TYPE_DICTIONARY else {}
	var con_mundo: bool = not m.get("suelos", {}).is_empty() or bool(m.get("terreno", {}).get("activo", false))
	if con_mundo:
		fondo = null
	mesa.configurar(datos["ancho"], datos["alto"], fondo)
	if por_nube and fondo == null and not con_mundo:
		_fondo_nube(ref, datos)
	_aplicar_mundo()
	for id in datos["fichas"]:
		_poner_ficha(id)
	mesa.borrar_marcas()
	for dib in datos["dibujos"]:
		mesa.poner_marca(dib)
	_aplicar_niebla()
	_aplicar_iniciativa()


## Fondo de la escena guardado en la nube (sb://) o en el PC (file://): se descarga y se pone cuando llega.
func _fondo_nube(ref: String, d: Dictionary) -> void:
	var t: Texture2D = await Nube.textura(ref)
	if t == null or not is_same(d, datos) or str(datos.get("fondo", "")) != ref or mesa == null:
		return
	var m: Dictionary = datos.get("mundo", {}) if typeof(datos.get("mundo")) == TYPE_DICTIONARY else {}
	if not m.get("suelos", {}).is_empty() or bool(m.get("terreno", {}).get("activo", false)):
		return
	mesa.configurar(datos["ancho"], datos["alto"], t)


func _poner_ficha(id: String) -> void:
	var f: Dictionary = datos["fichas"][id]
	_poner_ficha_datos(id, f)


func _poner_ficha_datos(id: String, f: Dictionary) -> void:
	mesa.poner_ficha(id, f)
	var img := str(f.get("imagen", ""))
	var tex: Texture2D = null
	if img.begins_with("http") or img.begins_with("sb://") or img.begins_with("file://"):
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
	var t: Texture2D = await Nube.textura(url) if not url.begins_with("http") else await Sesion.imagen(url)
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
	if _iniciativa == null:
		return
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
	editor.subir_imagen.connect(_al_subir_imagen)
	editor.crear_interior.connect(_al_crear_interior)
	editor.herramienta_cambiada.connect(_cursor_editor)
	mesa.set_process_unhandled_input(false)
	if _raiz_ui:
		_raiz_ui.visible = false
	if _capa_alta:
		_capa_alta.visible = false
	# El editor oculta la interfaz de la mesa: la tira de mapas tiene su copia dentro del editor.
	if not _escenas.is_empty() and (Sesion.es_master() or creador) and _hay_escenas():
		_pest_ed = _crear_tira()
		_pest_ed.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		_pest_ed.offset_left = 372.0
		_pest_ed.offset_right = -12.0
		_pest_ed.offset_top = 6.0
		_editor_capa.add_child(_pest_ed)
		_poner_pestanas()
	Sonido.tocar("pergamino")


## Quita el editor sin tocar el resto (para cambiar de mapa o para cerrarlo).
func _desmontar_editor() -> void:
	if not editor:
		return
	editor.cerrar()
	editor.queue_free()
	editor = null
	if _editor_capa:
		_editor_capa.queue_free()
		_editor_capa = null
	_pest_ed = null
	Cursor.herramienta("")


func _cerrar_editor() -> void:
	if not editor:
		return
	if creador:
		await _guardar()
		get_tree().quit()
		return
	_desmontar_editor()
	mesa.set_process_unhandled_input(true)
	if _raiz_ui:
		_raiz_ui.visible = true
	if _capa_alta:
		_capa_alta.visible = true
	_aplicar_todo()
	_enviar("mundo", {"mundo": datos["mundo"]})


func _al_cambiar_mundo(m: Dictionary) -> void:
	datos["mundo"] = m
	if creador and not _creador_nube():
		_guardar_local()
		return
	_cambiado()
	if creador:
		return
	# A los jugadores se les manda como mucho cada 2 s.
	var ahora := Time.get_ticks_msec() / 1000.0
	if ahora - _mundo_envio > 2.0:
		_mundo_envio = ahora
		_enviar("mundo", {"mundo": m})


## Imagen elegida en el editor: se sube a la nube (o queda como file:// sin sesión) y la referencia pasa al elemento.
func _al_subir_imagen(ruta: String, uid: String) -> void:
	var ref: String = str(_subidas.get(ruta, ""))
	if ref == "":
		ref = await Nube.subir_imagen(ruta, Nube.carpeta_campana())
		if ref == "":
			_avisar("No he podido subir la imagen. Se queda en este PC.")
			return
		_subidas[ruta] = ref
	var lista: Array = datos.get("mundo", {}).get("imagenes", [])
	for i in lista.size():
		if str(lista[i].get("uid", "")) == uid:
			lista[i]["url"] = ref
			mundo.actualizar_parte("imagenes", i)
			_al_cambiar_mundo(datos["mundo"])
			return


# ------------------------------------------------------------------ creador de mapas
## --creador con sesión de master (o con --demo): trabaja con las escenas de la campaña. Sin sesión, mapa local.
func _creador_nube() -> bool:
	return creador and Sesion.valida and Sesion.es_master()


func _hay_escenas() -> bool:
	return _creador_nube() or not creador


func _abrir_creador() -> void:
	DisplayServer.window_set_title("Tabernia - Creador de mapas")
	_capa_creador = CanvasLayer.new()
	_capa_creador.layer = 9
	add_child(_capa_creador)
	if _creador_nube():
		await _abrir_creador_nube()
	else:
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
		await _foto_creador("creador")
		get_tree().quit()


func _foto_creador(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/%s.png" % nombre)


## Lista las escenas de la campaña; si no hay ninguna crea "Mapa 1". Abre la activa (o la primera).
func _abrir_creador_nube() -> void:
	await _refrescar_escenas()
	if _escenas.is_empty():
		await Sesion.rpc_sb("tab_crear_escena", {"p_campana": str(Sesion.campana.get("id", "")), "p_nombre": "Mapa 1", "p_datos": Prep.escena_vacia(32, 24)})
		await _refrescar_escenas()
	var id := ""
	for e in _escenas:
		if bool(e.get("activa", false)):
			id = str(e["id"])
	if id == "" and not _escenas.is_empty():
		id = str(_escenas[0]["id"])
	if id == "":
		datos = _migrar({"ancho": 32, "alto": 24})
		_abrir_editor()
		return
	await _ir_escena_creador(id, true)


## Pone la escena `id` como mapa de trabajo del creador: guarda la actual, carga la nueva, la genera si hace falta y reabre el editor.
func _ir_escena_creador(id: String, primera := false) -> void:
	if _cambiando_escena:
		return
	_cambiando_escena = true
	if not primera:
		await _guardar()
		_desmontar_editor()
	var f := await _leer_escena(id)
	if f.is_empty():
		_cambiando_escena = false
		_abrir_editor()
		return
	datos = _migrar(f["datos"] if typeof(f.get("datos")) == TYPE_DICTIONARY else {})
	Prep.asegurar(datos)
	escena_id = id
	if mesa:
		_limpiar_mesa()
	_aplicar_todo()
	if Camp.necesita_generar(datos):
		await mundo_generado
	_abrir_editor()
	_poner_pestanas()
	_programar_miniatura(2.0)
	Sonido.tocar("pergamino", 0.7)
	_cambiando_escena = false


func _leer_escena(id: String) -> Dictionary:
	var r = await Sesion.leer("tab_escenas?id=eq.%s&select=id,nombre,datos" % id)
	if typeof(r) == TYPE_ARRAY and (r as Array).size() > 0 and typeof(r[0]) == TYPE_DICTIONARY:
		return r[0]
	return {}


func _guardar_local() -> void:
	DirAccess.make_dir_recursive_absolute("user://mapas")
	var f := FileAccess.open(MAPA_LOCAL, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(datos))


# ------------------------------------------------------------------ generación de mundos
func _puede_generar() -> bool:
	return Sesion.es_master() or creador


## Genera el mundo pedido en datos["generar"] en un hilo, con una barra de progreso, y lo mete en datos["mundo"].
func _generar_mundo() -> void:
	if _generando:
		return
	var d := datos
	var op := Camp.opciones_generar(d)
	_generando = true
	_mostrar_progreso(0.0, "Preparando el mundo...")
	var g := Generador.new()
	_gen = g
	g.progreso.connect(func(fr: float, texto: String) -> void: _mostrar_progreso(fr, texto))
	g.terminado.connect(func(res: Dictionary) -> void: _mundo_listo(d, op, res))
	g.generar_async(int(op["semilla"]), op)


func _mundo_listo(d: Dictionary, op: Dictionary, res: Dictionary) -> void:
	_gen = null
	_generando = false
	_mostrar_progreso(-1.0, "")
	if res.is_empty() or not res.has("terreno"):
		_avisar("No se ha podido generar el mundo.")
		d.erase("generar")
		mundo_generado.emit()
		return
	var m: Dictionary = d["mundo"] if typeof(d.get("mundo")) == TYPE_DICTIONARY else {}
	m["terreno"] = res["terreno"]
	m["caminos"] = res.get("caminos", [])
	m["bosque"] = res.get("bosque", {})
	m["lugares"] = res.get("lugares", [])
	if not m.has("ambiente"):
		m["ambiente"] = {"hora": 15.0, "cielo": "", "niebla": 0.0, "interior": false}
	d["mundo"] = m
	d["ancho"] = int(op["ancho"])
	d["alto"] = int(op["alto"])
	Camp.quitar_generar(d)
	if is_same(d, datos):
		_aplicar_todo()
		_cambiado()
	elif is_same(d, _datos_activa):
		_activa_sucia = true
		_sucio = true
	_avisar("Mundo «%s» generado." % str(res.get("nombre", "")))
	mundo_generado.emit()


## fraccion < 0 oculta la barra.
func _mostrar_progreso(fraccion: float, texto: String) -> void:
	if _barra_gen == null:
		var capa := _capa_creador
		if capa == null:
			capa = CanvasLayer.new()
			capa.layer = 9
			add_child(capa)
			_capa_creador = capa
		_barra_gen = PanelContainer.new()
		_barra_gen.theme = Estilo.tema
		_barra_gen.add_theme_stylebox_override("panel", Estilo.caja_pergamino())
		_barra_gen.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		_barra_gen.add_child(v)
		_barra_gen_t = Label.new()
		_barra_gen_t.add_theme_color_override("font_color", Estilo.TINTA)
		_barra_gen_t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(_barra_gen_t)
		_barra_gen_p = ProgressBar.new()
		_barra_gen_p.custom_minimum_size = Vector2(380, 22)
		_barra_gen_p.min_value = 0.0
		_barra_gen_p.max_value = 100.0
		v.add_child(_barra_gen_p)
		capa.add_child(_barra_gen)
		_barra_gen.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		_barra_gen.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_barra_gen.grow_vertical = Control.GROW_DIRECTION_BOTH
	_barra_gen.visible = fraccion >= 0.0
	if fraccion >= 0.0:
		_barra_gen_p.value = fraccion * 100.0
		_barra_gen_t.text = "Generando el mundo: %s" % texto


## Aviso corto: en la crónica si hay mesa; en el creador, un rótulo que se apaga solo.
func _avisar(t: String) -> void:
	if _cronica:
		_apuntar("[i]%s[/i]" % _esc(t))
		return
	if _capa_creador == null:
		return
	var l := Label.new()
	l.text = t
	l.theme = Estilo.tema
	l.add_theme_font_size_override("font_size", 20)
	_capa_creador.add_child(l)
	Estilo.sombrear(l, true)
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	l.position.y -= 60.0
	var tw := create_tween()
	tw.tween_interval(3.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.8)
	tw.tween_callback(l.queue_free)


# ------------------------------------------------------------------ cursores
func _cursor_mesa(h: String) -> void:
	var c := h
	if h in ["circulo", "cono", "linea", "cubo"]:
		c = "plantilla"
	elif h.begins_with("niebla"):
		c = "niebla"
	elif h == "seleccionar":
		c = ""
	Cursor.herramienta(c)


func _cursor_editor(h: String) -> void:
	var c := ""
	match h:
		"suelo", "muro", "habitacion", "hueco", "calle":
			c = "muros"
		"objeto", "imagen":
			c = "objetos"
		"luz":
			c = "luz"
		"interior":
			c = "enlace"
	Cursor.herramienta(c)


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
	if creador and not _creador_nube():
		_guardar_local()
		return
	if not Sesion.es_master():
		return
	if Camp.en_nube():
		await Camp.subir_locales(datos)   # imágenes del PC que aún no están en la nube
	if escena_id != "":
		await Sesion.rpc_sb("tab_guardar_escena", {"p_escena": escena_id, "p_datos": datos})
		_programar_miniatura(15.0, true)
	if _previa and _activa_sucia and escena_activa_id != "":
		_activa_sucia = false
		await Sesion.rpc_sb("tab_guardar_escena", {"p_escena": escena_activa_id, "p_datos": _datos_activa})


func _exit_tree() -> void:
	# Cachés estáticas con texturas: se sueltan antes de que el motor cierre el renderizador.
	if _gen != null:
		_gen.cancelar()
	Dado.liberar_cache()
	Ventana.liberar_piezas()
	Nube._memoria.clear()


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
	_cursor_mesa(h)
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
	# Ajustes del launcher (sección Juego): dado de 100 de una pieza y d6 de puntos.
	var d100: Variant = _ajuste("d100_una_pieza", null)
	if d100 != null:
		lanzador.d100_una_pieza = bool(d100) if typeof(d100) == TYPE_BOOL else (str(d100).to_lower() in ["una", "1", "true"])
	var d6p: Variant = _ajuste("d6_puntos", null)
	if d6p != null:
		lanzador.d6_puntos = bool(d6p)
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

	# Tira de mapas con miniaturas: ventana compacta movible bajo la barra del master (no tapa las barras de arriba).
	_pest = _crear_tira()
	var vp := Ventana.crear_barra("pestanas_mapas", _pest, Vector2(-2, 84))
	_vs["pestanas"] = vp
	vp.abrir()

	_boton_llevar = Button.new()
	_boton_llevar.text = "Llevar al grupo aquí"
	_boton_llevar.focus_mode = Control.FOCUS_NONE
	_boton_llevar.tooltip_text = "Los jugadores pasan a la escena que estás viendo"
	_boton_llevar.visible = false
	_boton_llevar.theme = Estilo.tema
	_boton_llevar.pressed.connect(func() -> void: _al_activar_escena(escena_id))
	_alta.add_child(_boton_llevar)
	_boton_llevar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_boton_llevar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_boton_llevar.position.y = 196.0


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
	_poner_pestanas()
	if _prep:
		_prep.poner_escenas(_escenas, escena_id)
	if _enlaces:
		_enlaces.poner_escenas(_escenas, escena_id)


# ------------------------------------------------------------------ tira de mapas (pestañas con miniatura)
func _crear_tira() -> PanelContainer:
	var t: PanelContainer = Pestanas.new()
	t.custom_minimum_size = Vector2(520, 0)
	t.abrir.connect(_abrir_mapa)
	t.reordenar.connect(func(ids: Array) -> void: _al_escenas_ordenadas(ids))
	t.accion.connect(_pest_accion)
	t.renombrada.connect(func(id: String, nombre: String) -> void: _al_escena_renombrada(id, nombre))
	t.nueva.connect(_pest_nueva)
	return t


func _poner_pestanas() -> void:
	var lista: Array = []
	for e in _escenas:
		var id := str(e.get("id", ""))
		lista.append({"id": id, "nombre": str(e.get("nombre", "Mapa")), "activa": bool(e.get("activa", false)),
			"preparada": bool(e.get("preparada", false)), "miniatura": _miniatura_de(id)})
	for p in [_pest, _pest_ed]:
		if p != null and is_instance_valid(p):
			p.poner(lista)
			p.elegir(escena_id)
	if _boton_llevar:
		_boton_llevar.visible = _previa


## Doble clic en una pestaña: ese mapa pasa a ser el mapa de trabajo (para el master, sin que los jugadores lo vean).
func _abrir_mapa(id: String) -> void:
	if id == "" or id == escena_id or not (Sesion.es_master() or creador) or _cambiando_escena:
		return
	if creador:
		await _ir_escena_creador(id)
		return
	var con_editor := editor != null
	if con_editor:
		_desmontar_editor()
	await _al_previsualizar(id)
	if con_editor:
		_abrir_editor()


func _pest_accion(id: String, nombre: String) -> void:
	match nombre:
		"duplicar":
			await _al_escena_duplicada(id)
		"activar":
			if creador:
				await Sesion.rpc_sb("tab_activar_escena", {"p_escena": id})
				await _refrescar_escenas()
				_avisar("«%s» es ahora la escena de los jugadores." % _nombre_escena(id))
			else:
				await _al_activar_escena(id)
		"borrar":
			await _al_escena_borrada(id)
		_:
			if nombre.begins_with("crear_interior:"):
				await _crear_interior(id, nombre.substr(15), [])


## Botón "+": mapa en blanco, desde plantilla o un mundo por generar. Se crea por RPC y se abre.
func _pest_nueva(op: Dictionary) -> void:
	var nombre := str(op.get("nombre", "")).strip_edges()
	if nombre == "":
		nombre = "Mapa %d" % (_escenas.size() + 1)
	var d: Dictionary
	match str(op.get("tipo", "blanco")):
		"plantilla":
			d = _escena_de_plantilla(str(op.get("plantilla", "taberna")))
		"generado":
			var tam := clampi(int(op.get("tam", 256)), 32, 2048)
			d = Prep.escena_vacia(tam, tam)
			d["generar"] = {"semilla": int(op.get("semilla", randi() % 100000)), "tipo": str(op.get("generado", "continente")), "tam": tam}
		_:
			d = Prep.escena_vacia(24, 16)
	var fila = await Sesion.rpc_sb("tab_crear_escena", {"p_campana": str(Sesion.campana.get("id", "")), "p_nombre": nombre, "p_datos": d})
	await _refrescar_escenas()
	if typeof(fila) == TYPE_DICTIONARY and str((fila as Dictionary).get("id", "")) != "":
		await _abrir_mapa(str(fila["id"]))


# ------------------------------------------------------------------ plantillas e interiores
## Datos "mundo" de una plantilla del editor (taberna, mazmorra, casa, cueva, torre...), sin abrir el editor.
func _mundo_de_plantilla(nombre: String) -> Dictionary:
	var ed := Editor.new()
	ed.mundo = mundo
	var m: Dictionary = ed._crear_plantilla(nombre)
	ed.free()
	return m


## Escena completa con la plantilla dentro; el tamaño se ajusta a lo que ocupa.
func _escena_de_plantilla(nombre: String) -> Dictionary:
	var m := _mundo_de_plantilla(nombre)
	var mx := 0.0
	var my := 0.0
	for w in m.get("muros", []):
		for k in ["a", "b"]:
			mx = maxf(mx, float(w[k][0]))
			my = maxf(my, float(w[k][1]))
	for k in m.get("suelos", {}):
		var p := str(k).split(",")
		if p.size() == 2:
			mx = maxf(mx, float(p[0]) + 1.0)
			my = maxf(my, float(p[1]) + 1.0)
	var d := Prep.escena_vacia(maxi(24, int(ceil(mx)) + 3), maxi(16, int(ceil(my)) + 3))
	d["mundo"] = m
	return d


## Casilla justo dentro de la primera puerta de la plantilla (donde nace el enlace de vuelta); si no hay, el centro.
func _celda_puerta(d: Dictionary) -> Array:
	var m: Dictionary = d.get("mundo", {})
	var cx := float(d["ancho"]) * 0.5
	var cy := float(d["alto"]) * 0.5
	for h in m.get("huecos", []):
		if str(h.get("tipo", "")) != "puerta":
			continue
		var w: Dictionary = (m["muros"] as Array)[int(h["muro"])]
		var t := float(h.get("t", 0.5))
		var px := lerpf(float(w["a"][0]), float(w["b"][0]), t)
		var py := lerpf(float(w["a"][1]), float(w["b"][1]), t)
		var dir := Vector2(cx - px, cy - py).normalized() * 0.7
		return [int(floor(px + dir.x)), int(floor(py + dir.y))]
	return [int(cx), int(cy)]


## "Crear interior aquí": una escena nueva con la plantilla, un enlace de ida en `origen_id` (en `casillas`, o en el centro)
## y otro de vuelta en la puerta del interior.
func _al_crear_interior(casillas: Array, plantilla: String) -> void:
	await _crear_interior(escena_id, plantilla, casillas)


func _crear_interior(origen_id: String, plantilla: String, casillas: Array) -> void:
	if not (Sesion.es_master() or creador) or origen_id == "":
		return
	if not _hay_escenas() or not Sesion.valida:
		_avisar("Los interiores enlazados necesitan una campaña: abre el creador desde «Preparar mapas» de la campaña.")
		return
	var nom_plantilla := plantilla.capitalize()
	for p in Pestanas.INTERIORES:
		if str(p[0]) == plantilla:
			nom_plantilla = str(p[1])
	var d := _escena_de_plantilla(plantilla)
	if (d.get("mundo", {}) as Dictionary).is_empty():
		_avisar("No he podido crear el interior «%s»." % nom_plantilla)
		return
	var nom_origen := _nombre_escena(origen_id)
	var nombre := "%s de %s" % [nom_plantilla, nom_origen]
	d["enlaces"] = [{"id": Prep.nuevo_id("en"), "nombre": "Salir a %s" % nom_origen, "casillas": [_celda_puerta(d)], "escena_destino": origen_id, "aviso": ""}]
	var fila = await Sesion.rpc_sb("tab_crear_escena", {"p_campana": str(Sesion.campana.get("id", "")), "p_nombre": nombre, "p_datos": d})
	if typeof(fila) != TYPE_DICTIONARY or str((fila as Dictionary).get("id", "")) == "":
		_avisar("No he podido crear el interior.")
		return
	var nuevo := str(fila["id"])
	var origen: Dictionary = datos
	if origen_id != escena_id:
		var f := await _leer_escena(origen_id)
		origen = f.get("datos", {}) if typeof(f.get("datos")) == TYPE_DICTIONARY else {}
	var cas: Array = casillas
	if cas.is_empty():
		cas = [[int(origen.get("ancho", 24)) / 2, int(origen.get("alto", 16)) / 2]]
	if typeof(origen.get("enlaces")) != TYPE_ARRAY:
		origen["enlaces"] = []
	(origen["enlaces"] as Array).append({"id": Prep.nuevo_id("en"), "nombre": "Entrar: %s" % nombre, "casillas": cas, "escena_destino": nuevo, "aviso": ""})
	if origen_id == escena_id:
		_cambiado()
	else:
		await Sesion.rpc_sb("tab_guardar_escena", {"p_escena": origen_id, "p_datos": origen})
	await _refrescar_escenas()
	if _enlaces:
		_enlaces.vincular(datos, _escenas, escena_id)
	_avisar("Interior «%s» creado y enlazado." % nombre)


# ------------------------------------------------------------------ miniaturas de los mapas
func _ruta_miniatura(id: String) -> String:
	return "%s/%s_%s.png" % [CARPETA_MINIATURAS, str(Sesion.campana.get("id", "x")), id]


func _miniatura_de(id: String) -> Texture2D:
	if _miniaturas.has(id):
		return _miniaturas[id]
	var ruta := _ruta_miniatura(id)
	if FileAccess.file_exists(ruta):
		var img := Image.load_from_file(ruta)
		if img != null and not img.is_empty():
			_miniaturas[id] = ImageTexture.create_from_image(img)
			return _miniaturas[id]
	return null


## Captura la mesa (sin la interfaz) dentro de `seg` segundos. Con `si_toca`, solo si hace más de 15 s de la última.
func _programar_miniatura(seg: float, si_toca := false) -> void:
	var id := escena_id
	if id == "" or DisplayServer.get_name() == "headless":
		return
	if si_toca and Time.get_ticks_msec() - int(_mini_ms.get(id, -100000)) < 15000:
		return
	_mini_ms[id] = Time.get_ticks_msec()
	await get_tree().create_timer(seg).timeout
	if id != escena_id or _generando:
		return
	var ocultos: Array = []
	for n in [_raiz_ui, _capa_alta, _editor_capa, _capa_creador]:
		if n != null and is_instance_valid(n) and n.visible:
			n.visible = false
			ocultos.append(n)
	await RenderingServer.frame_post_draw
	var tex := Pestanas.capturar_miniatura(get_viewport())
	for n in ocultos:
		if is_instance_valid(n):
			n.visible = true
	if tex == null:
		return
	_miniaturas[id] = tex
	DirAccess.make_dir_recursive_absolute(CARPETA_MINIATURAS)
	tex.get_image().save_png(_ruta_miniatura(id))
	for p in [_pest, _pest_ed]:
		if p != null and is_instance_valid(p):
			p.poner_miniatura(id, tex)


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


func _id_activa() -> String:
	if escena_activa_id != "":
		return escena_activa_id
	for e in _escenas:
		if bool(e.get("activa", false)):
			return str(e["id"])
	return ""


func _al_escena_borrada(id: String) -> void:
	if id == _id_activa():
		_avisar("No se puede borrar la escena en juego.")
		return
	if id == escena_id:
		if creador:
			await _ir_escena_creador(_id_activa())
		else:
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
		_poner_pestanas()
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
	_poner_pestanas()
	_prep.poner_escenas(_escenas, escena_id)
	_enlaces.poner_escenas(_escenas, escena_id)
	_programar_miniatura(1.5)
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
	await _captura_mapas()
	get_tree().quit()


func _ok(texto: String, cond: bool) -> void:
	print("%s %s" % ["OK   " if cond else "FALLO", texto])


## Pestañas de mapas, plantillas, interior, mundo generado y cielo nevado (demo, sin servidor).
func _captura_mapas() -> void:
	_barra_vent.alternar()
	Ventana.cerrar_todas()
	for k in ["pestanas", "barra_master", "barra_camara"]:
		if _vs.has(k):
			_vs[k].abrir()
	var n0 := _escenas.size()
	await _pest_nueva({"tipo": "plantilla", "plantilla": "taberna", "nombre": "Taberna nueva"})
	_ok("plantilla: se crea y se abre", _escenas.size() == n0 + 1 and _nombre_escena(escena_id) == "Taberna nueva" and not (datos.get("mundo", {}).get("muros", []) as Array).is_empty())
	var tab_id := escena_id
	# antorchas en las paredes de la taberna
	var objs: Array = datos["mundo"].get("objetos", [])
	var pos := [[3.3, 6.0, 90.0], [3.3, 11.0, 90.0], [20.7, 5.0, -90.0], [20.7, 11.0, -90.0], [8.0, 3.3, 0.0], [15.0, 3.3, 0.0]]
	for i in pos.size():
		objs.append({"uid": "ant%d" % i, "modelo": "antorcha_pared", "pos": [pos[i][0], 1.7, pos[i][1]], "rot": pos[i][2], "esc": 1.0, "oculto": false})
	datos["mundo"]["objetos"] = objs
	mundo.actualizar_parte("objetos")
	_raiz_ui.visible = false
	_capa_alta.visible = false
	mesa.modo_camara("libre")
	mesa.mirar(Vector2i(12, 8))
	await _esperar(90)
	await _foto("10_taberna_antorchas")
	_raiz_ui.visible = true
	_capa_alta.visible = true
	mesa.modo_camara("cenital")
	# mundo generado pequeño con barra de progreso
	await _pest_nueva({"tipo": "generado", "generado": "isla", "semilla": 7, "nombre": "Isla pequena", "tam": 128})
	_ok("generado: escena creada", _nombre_escena(escena_id) == "Isla pequena")
	await _esperar(6)
	await _foto("11_progreso")
	if _generando or Camp.necesita_generar(datos):
		await mundo_generado
	_ok("generado: terreno en los datos y sin 'generar'", bool(datos["mundo"].get("terreno", {}).get("activo", false)) and not datos.has("generar"))
	_raiz_ui.visible = false
	_capa_alta.visible = false
	mesa.modo_camara("libre")
	mesa.mirar(Vector2i(64, 64))
	await _esperar(150)
	await _foto("12_mundo_generado")
	mesa.mirar(Vector2i(58, 70))
	mesa.camara.zoom = 7.0
	await _esperar(150)
	await _foto("12b_bosque")
	mesa.camara.zoom = 18.0
	# cielo nevado sobre ese mundo
	const Amb := preload("res://scripts/mundo/ambiente.gd")
	Amb.volcar_preajuste(datos["mundo"]["ambiente"], "nevado")
	mundo.actualizar_parte("ambiente")
	mesa.modo_camara("cenital")
	await _esperar(150)
	await _foto("13_nevado")
	_raiz_ui.visible = true
	_capa_alta.visible = true
	mesa.modo_camara("cenital")
	await _esperar(10)
	await _foto("14_pestanas")
	# acciones del menú de la pestaña
	var isla_id := escena_id
	var n1 := _escenas.size()
	await _pest_accion(tab_id, "duplicar")
	_ok("duplicar: una escena más", _escenas.size() == n1 + 1)
	await _al_escena_renombrada(tab_id, "Taberna renombrada")
	_ok("renombrar", _nombre_escena(tab_id) == "Taberna renombrada")
	var n2 := _escenas.size()
	await _pest_accion(tab_id, "crear_interior:cueva")
	_ok("interior: escena nueva", _escenas.size() == n2 + 1)
	var enl: Array = (await _leer_escena(tab_id)).get("datos", {}).get("enlaces", [])
	var nueva_id := str(_escenas[_escenas.size() - 1]["id"])
	var ida := false
	for e in (datos.get("enlaces", []) if tab_id == escena_id else enl):
		if str(e.get("escena_destino", "")) == nueva_id:
			ida = true
	var f2 := await _leer_escena(nueva_id)
	var vuelta := false
	for e in f2.get("datos", {}).get("enlaces", []):
		if str(e.get("escena_destino", "")) == tab_id:
			vuelta = true
	_ok("interior: enlace de ida", ida)
	_ok("interior: enlace de vuelta", vuelta)
	await _pest_accion(tab_id, "activar")
	_ok("activar para el grupo", _id_activa() == tab_id or escena_activa_id == tab_id)
	var n3 := _escenas.size()
	await _pest_accion(isla_id, "borrar")
	_ok("borrar", _escenas.size() == n3 - 1)
	await _al_escenas_ordenadas(_escenas.map(func(e): return e["id"]))
	await _refrescar_escenas()
	await _foto("15_tras_acciones")
	# el editor con las pestañas dentro
	_abrir_editor()
	await _esperar(40)
	_ok("editor: copia de la tira de mapas", _pest_ed != null)
	await _foto("16_editor_pestanas")
	await _abrir_mapa(str(_escenas[0]["id"]))
	await _esperar(20)
	_ok("editor: doble clic cambia de mapa y mantiene el editor", editor != null and escena_id == str(_escenas[0]["id"]))
	_desmontar_editor()
	# barra de progreso: un archipiélago de 384 casillas en el hilo mientras la interfaz sigue viva
	var d2 := Prep.escena_vacia(384, 384)
	d2["generar"] = {"semilla": 3, "tipo": "archipielago", "tam": 384}
	datos = _migrar(d2)
	_aplicar_todo()
	await _esperar(5)
	_ok("generar: barra de progreso mientras corre el hilo", _generando and _barra_gen != null and _barra_gen.visible)
	await _foto("11b_progreso")
	if _generando:
		await mundo_generado
	_ok("generar: archipielago 384 listo", bool(datos["mundo"].get("terreno", {}).get("activo", false)))
