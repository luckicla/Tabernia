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
const BarraInferior := preload("res://scripts/ui/barra_inferior.gd")
const VentanaAjustes := preload("res://scripts/ui/ventana_ajustes.gd")
const PanelTecnica := preload("res://scripts/ui/panel_tecnica.gd")
const Ambiente := preload("res://scripts/mundo/ambiente.gd")
const VentanaCielo := preload("res://scripts/ui/ventana_cielo.gd")
const MAPA_LOCAL := "user://mapas/mapa.json"
const CARPETA_MINIATURAS := "user://miniaturas"
## Eventos que dependen de la escena que se está viendo: mientras el master prepara otra escena no se envían ni se aplican en su mesa.
const EVENTOS_ESCENA := ["puerta", "mover", "ficha", "quitar", "niebla", "marca", "quitar_marca", "borrar_marcas", "iniciativa", "mundo", "fondo", "musica", "ambiente", "animar"]
const TAM_CRIATURA := {"Diminuto": 1, "Pequeño": 1, "Mediano": 1, "Grande": 2, "Enorme": 3, "Gargantuesco": 4}

const COLORES := ["9cc79a", "e0a95a", "8fb6e0", "c06ad8", "e07a6a", "d8c59c", "6ad8c4", "e9c477"]

var mesa
var mundo
var editor
var _editor_capa: CanvasLayer
var _raiz_ui: Control
var creador := false
var _mundo_envio := 0.0
var _mundo_pend := false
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
var _pest: PanelContainer          # tira de escenas del master (Ventana estándar "Escenas")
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
var _barra_inf
var _cielo_ui = null                  # contenido de la ventana "Cielo y clima"
var _modo_aparicion := false          # el master está eligiendo el punto de aparición
var _dlg_importar: FileDialog
var _tecnica
var _dialogo_fondo: FileDialog
var _fondos_indice: Array = []
var _mundo_viejo := ""               # firma del mundo para detectar cambios hechos con el gizmo
var _v_libreta: Ventana
var _libreta: Libreta
var _prehechos: Array = []           # enemigos prehechos del juego (datos/enemigos_prehechos.json)
var _criaturas_nube: Array = []      # filas de tab_criaturas ya registradas en el bestiario
var _t_objetivo := 0.0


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
	mesa.ficha_derecho.connect(func(id: String, c: Vector2i) -> void:
		if Sesion.es_master() and (_prep.colocando() or _enlaces.marcando()):
			_al_pulsar_casilla(c, MOUSE_BUTTON_RIGHT)
		else:
			_al_pulsar_ficha(id))
	Ventana.al_cerrar_alguna.append(_volver_a_seleccionar)
	mesa.mundo_cambiado.connect(_ubicar_auto)
	mesa.casilla_pulsada.connect(_al_pulsar_casilla)
	mesa.gizmo_terminado.connect(_al_gizmo_terminado)
	mesa.planta_elegida.connect(_al_elegir_planta)
	mesa.gizmo_borrar.connect(_al_borrar_objeto)
	mesa.ficha_escalada.connect(_al_ficha_escalada)
	mesa.marca_creada.connect(_al_crear_marca)
	mesa.marca_quitar_pedida.connect(_al_quitar_marca)
	mesa.ping_creado.connect(_al_crear_ping)
	mesa.niebla_cambiada.connect(_al_cambiar_niebla)
	mundo = Mundo.new()
	mundo.hueco_alternado.connect(func(i: int, abierta: bool) -> void:
		if Sesion.es_master() and editor == null:
			_guardar_puerta(datos, i, abierta)
			_enviar("puerta", {"i": i, "abierta": abierta})
			_cambiado())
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
	if _tecnica != null:
		_tecnica.tiempo_real = tr
		_tecnica.call("_enlazar_overlay")
	tr.conectar("mesa-" + str(Sesion.campana.get("id", "")))
	_apuntar("[i]Te sientas a la mesa de %s.[/i]" % _esc(Sesion.campana.get("nombre", "")))
	await _cargar()
	_iniciar_libreta()
	_enviar("hola", {"quien": Sesion.usuario.get("nombre", "")})
	_cargar_criaturas_nube()
	if OS.get_cmdline_user_args().has("--captura"):
		await _captura()
	elif OS.get_cmdline_user_args().has("--prueba05"):
		await load("res://scripts/prueba_05.gd").new().ejecutar(self)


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
	if d.has("opt"):
		d = OptimizarMapa.expandir(d)   # guardado compacto (P14): se devuelve a su forma de siempre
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
	var ps = await Sesion.leer("tab_perfiles?id=in.(%s)&select=id,nombre,avatar_url,retrato" % ",".join(ids))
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


## Criaturas propias (tab_criaturas, migración 006): las del usuario y las de la campaña pasan al bestiario de la partida.
## Si la tabla no existe todavía o no hay red, no pasa nada.
func _cargar_criaturas_nube() -> void:
	var r = await Sesion.leer("tab_criaturas?select=id,nombre,datos,modelo,imagen,campana,autor&order=nombre.asc")
	if typeof(r) != TYPE_ARRAY:
		return
	for fila in r:
		if typeof(fila) != TYPE_DICTIONARY or typeof(fila.get("datos")) != TYPE_DICTIONARY:
			continue
		var c: Dictionary = (fila["datos"] as Dictionary).duplicate(true)
		c["id"] = "tab:" + str(fila.get("id", ""))
		c["nombre"] = str(fila.get("nombre", c.get("nombre", "Criatura")))
		c["origen"] = "propia"
		for k in ["nombre_en", "tipo", "tipo_clave", "tamano", "alineamiento", "vd"]:
			if not c.has(k):
				c[k] = c["nombre"] if k == "nombre_en" else ("Mediano" if k == "tamano" else ("propia" if k == "tipo_clave" else ""))
		for k in ["ca", "pg", "vd_num", "px", "bon_comp"]:
			if not c.has(k):
				c[k] = 10 if k != "vd_num" and k != "px" else 0
		# datos.modelo = {"tipo": "paquete", "id": "trasgo_v1"}: criatura del paquete (se usa Criatura3D); si no, la columna modelo es un GLB subido.
		c.erase("modelo")
		var dm: Variant = (fila["datos"] as Dictionary).get("modelo")
		if typeof(dm) == TYPE_DICTIONARY and str((dm as Dictionary).get("tipo", "")) == "paquete" and str((dm as Dictionary).get("id", "")) != "":
			c["modelo_paquete"] = str((dm as Dictionary)["id"])
		elif str(fila.get("modelo", "")) != "":
			c["modelo"] = str(fila["modelo"])
		if str(fila.get("imagen", "")) != "":
			c["imagen"] = str(fila["imagen"])
		Bestiario.registrar(c)
		_criaturas_nube.append(c["id"])
	if not _criaturas_nube.is_empty():
		_apuntar("[i]%d criaturas tuyas y de la campaña están en el bestiario.[/i]" % _criaturas_nube.size())


## Los 30 enemigos prehechos (datos/enemigos_prehechos.json): son criaturas del bestiario; se añaden con "Añadir a la mesa" y usan su modelo 3D si hay.
func _leer_prehechos() -> Array:
	if not _prehechos.is_empty():
		return _prehechos
	var f := FileAccess.open("res://datos/enemigos_prehechos.json", FileAccess.READ)
	if f:
		var j = JSON.parse_string(f.get_as_text())
		if typeof(j) == TYPE_DICTIONARY and typeof(j.get("enemigos")) == TYPE_ARRAY:
			_prehechos = j["enemigos"]
	return _prehechos


# ------------------------------------------------------------------ foto propia
## La foto que ha elegido el usuario (perfil "retrato", para siempre y en todas las campañas) o, si no ha puesto ninguna, la de Discord.
func _foto_de(p: Dictionary, si_no: String = "") -> String:
	if str(p.get("retrato", "")) != "":
		return str(p["retrato"])
	return str(p.get("avatar_url", si_no))


func _pedir_foto() -> void:
	_encuadrar("Elige tu foto", _cambiar_foto)


## Selector de archivo y ventana de encuadre. al_poner(imagen cuadrada) devuelve "" si va bien o el motivo del fallo.
func _encuadrar(titulo: String, al_poner: Callable) -> void:
	var pedir := func(cb: Callable) -> void: _elegir_archivo_imagen(titulo, cb)
	pedir.call(func(ruta: String) -> void:
		if EncuadreImagen.abrir(titulo, ruta, al_poner, pedir) == null:
			_avisar("No se puede leer esa imagen. Prueba con un PNG, JPG o WebP."))


## Recorta la imagen al cuadrado del centro, la sube a la carpeta del usuario, la guarda en su perfil y avisa a la mesa.
func _cambiar_foto(im: Image) -> String:
	var ref := ""
	if Nube.hay_nube():
		ref = await Nube.subir_bytes(Nube.imagen_a_webp(im), Nube.carpeta_perfil(), "retrato")
	else:
		var local := "user://mi_foto_%d.webp" % Time.get_ticks_msec()
		if im.save_webp(local) == OK:
			ref = "file://" + ProjectSettings.globalize_path(local)
	if ref == "":
		return _motivo_subida()
	return "" if await _guardar_foto(ref) else "La foto no se ha podido guardar en tu perfil. Inténtalo otra vez."


func _motivo_subida() -> String:
	return "No se ha podido subir la imagen%s. Inténtalo otra vez." % (" (%s)" % Nube.ultimo_error if Nube.ultimo_error != "" else "")


## ref "" = volver a la foto de Discord.
func _guardar_foto(ref: String) -> bool:
	var uid := str(Sesion.usuario.get("id", ""))
	if Nube.hay_nube():
		var r: Variant = await Sesion.api(HTTPClient.METHOD_PATCH, "/rest/v1/tab_perfiles?id=eq.%s" % uid, {"retrato": ref})
		if r == null:
			_avisar("La foto no se ha podido guardar en tu perfil. Inténtalo otra vez.")
			return false
	_aplicar_foto(uid, ref)
	_enviar("foto", {"usuario": uid, "ref": ref})
	_avisar("Tu foto está guardada: sale en todas tus partidas." if ref != "" else "Vuelves a usar tu foto de Discord.")
	return true


func _aplicar_foto(uid: String, ref: String) -> void:
	if not perfiles.has(uid):
		perfiles[uid] = {"id": uid, "avatar_url": str(Sesion.usuario.get("avatar_url", "")) if uid == str(Sesion.usuario.get("id", "")) else ""}
	perfiles[uid]["retrato"] = ref
	for d: Dictionary in [datos, _datos_activa]:
		if typeof(d.get("fichas")) == TYPE_DICTIONARY and (d["fichas"] as Dictionary).has(uid):
			d["fichas"][uid]["imagen"] = _foto_de(perfiles[uid])
	if datos["fichas"].has(uid):
		_poner_ficha_datos(uid, datos["fichas"][uid])
	if Sesion.es_master():
		_cambiado()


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
		f["imagen"] = _foto_de(p, str(f.get("imagen", "")))
		if not f.has("x"):
			f["x"] = 2 + i * 2
			f["y"] = 2
			f["auto_pos"] = true   # se recoloca en el punto de aparición (tierra) cuando el mundo ya está construido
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
	var ref := _ref_fondo()
	var fondo: Texture2D = null
	var por_nube := ref.begins_with("sb://") or ref.begins_with("file://")
	if por_nube:
		fondo = Nube.en_memoria(ref)
	else:
		fondo = _fondo_local(ref)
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
	mesa.poner_aparicion(_casilla_de_datos_aparicion())
	_ubicar_auto()


func _casilla_de_datos_aparicion() -> Variant:
	var ap: Variant = datos.get("aparicion")
	if typeof(ap) == TYPE_ARRAY and (ap as Array).size() >= 2:
		return Vector2i(int(ap[0]), int(ap[1]))
	return null


## Fondo de la escena: el 2D elegido en el creador (datos["mundo"]["fondo2d"]) si lo hay; si no, el de siempre.
func _ref_fondo() -> String:
	var m: Variant = datos.get("mundo")
	if typeof(m) == TYPE_DICTIONARY and typeof((m as Dictionary).get("fondo2d")) == TYPE_DICTIONARY:
		var f: Dictionary = m["fondo2d"]
		var r := str(f.get("ref", ""))
		if str(f.get("tipo", "ninguno")) != "ninguno" and r != "":
			if not (r.begins_with("res://") or r.begins_with("rec:") or r.begins_with("sb://") or r.begins_with("file://")) and FileAccess.file_exists(r):
				return "file://" + r   # imagen del PC elegida en el creador
			return r
	return str(datos.get("fondo", FONDO_TABERNA))


## Fondo de la escena guardado en la nube (sb://) o en el PC (file://): se descarga y se pone cuando llega.
func _fondo_nube(ref: String, d: Dictionary) -> void:
	var t: Texture2D = await Nube.textura(ref)
	if t == null or not is_same(d, datos) or str(datos.get("fondo", "")) != ref or mesa == null:
		return
	var m: Dictionary = datos.get("mundo", {}) if typeof(datos.get("mundo")) == TYPE_DICTIONARY else {}
	if not m.get("suelos", {}).is_empty() or bool(m.get("terreno", {}).get("activo", false)):
		return
	mesa.poner_fondo(t)


## Fondo que se carga del propio juego: "ninguno", una ruta res://, el nombre de un fondo del catálogo o la taberna por defecto.
func _fondo_local(ref: String) -> Texture2D:
	if ref == "ninguno":
		return null
	if ref.begins_with("rec:"):
		var t: Texture2D = Recursos.fondo(ref.substr(4))
		return t if t != null else load(FONDO_TABERNA)
	if ref.begins_with("res://") and ResourceLoader.exists(ref):
		return load(ref)
	if ref.ends_with(".webp") and ResourceLoader.exists("res://arte/fondos/" + ref):
		return load("res://arte/fondos/" + ref)
	return load(FONDO_TABERNA)


func _poner_ficha(id: String) -> void:
	var f: Dictionary = datos["fichas"][id]
	_poner_ficha_datos(id, f)


## Toda criatura (enemigo, bestiario, prehecha, propia) va encima de una ficha con algo encima: modelo 3D, imagen, miniatura del modelo o
## el icono de su tipo. Esto completa los datos viejos: criatura del bestiario sin modelo guardado, tamaño ausente...
func _completar_criatura(f: Dictionary) -> void:
	var es_criatura := str(f.get("tipo", "")) == "enemigo" or str(f.get("tipo", "")) == "pnj" or str(f.get("bestiario", "")) != ""
	if not es_criatura:
		return
	if int(f.get("tam", 0)) < 1:
		f["tam"] = 1
	if typeof(f.get("criatura3d")) != TYPE_DICTIONARY and str(f.get("bestiario", "")) != "":
		var c := Bestiario.criatura(str(f["bestiario"]))
		var m3: Dictionary = Recursos.criatura_de_bestiario(str(f["bestiario"]))
		if str(c.get("modelo", "")) != "":
			f["criatura3d"] = {"modelo": str(c["modelo"]), "tam": str(c.get("tamano", "Mediano")), "escala": float(c.get("escala", 1.0))}
		elif not m3.is_empty():
			f["criatura3d"] = {"id": str(m3.get("modelo", "")), "v": int(m3.get("variante", 1))}
		if str(f.get("imagen", "")) == "" and str(c.get("imagen", "")) != "":
			f["imagen"] = str(c["imagen"])


func _poner_ficha_datos(id: String, f: Dictionary) -> void:
	_completar_criatura(f)
	mesa.poner_ficha(id, f)
	var img := str(f.get("imagen", ""))
	var tex: Texture2D = null
	var real := true
	var remota := img.begins_with("http") or img.begins_with("sb://") or img.begins_with("file://")
	if remota:
		real = false
		tex = _relleno_ficha(f)
	elif img.begins_with("res://") and ResourceLoader.exists(img):
		tex = load(img)
	else:
		real = false
		tex = _relleno_ficha(f)
	if tex:
		_texturas[id] = tex
		mesa.textura_ficha(id, tex, real)
	if remota:       # después del relleno: si ya está en la caché llega al momento y el relleno la taparía
		_cargar_imagen(id, img)
	var fig := str(f.get("figura", ""))
	if fig.begins_with("res://") and ResourceLoader.exists(fig):
		mesa.textura_figura(id, load(fig))
	elif fig.begins_with("http"):
		_cargar_figura(id, fig)
	elif fig == "":
		mesa.textura_figura(id, null)


## Imagen de relleno de una ficha sin imagen: los enemigos y criaturas llevan el icono de enemigo; el resto, el emblema.
func _relleno_ficha(f: Dictionary) -> Texture2D:
	if str(f.get("tipo", "")) == "enemigo" or str(f.get("bestiario", "")) != "":
		var ic: Texture2D = Catalogo.icono("enemigo")
		if ic != null:
			return ic
	return load("res://arte/ui/ui_emblema.webp")


func _cargar_figura(id: String, url: String) -> void:
	var t := await Sesion.imagen(url)
	if t and mesa.fichas.has(id):
		mesa.textura_figura(id, t)


func _cargar_imagen(id: String, url: String) -> void:
	var t: Texture2D = await Nube.textura(url) if not url.begins_with("http") else await Sesion.imagen(url)
	if t and datos["fichas"].has(id) and str(datos["fichas"][id].get("imagen", "")) != url:
		return           # mientras bajaba, la ficha ha cambiado de imagen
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
	var amb_propio: bool = m.has("ambiente") and typeof(m["ambiente"]) == TYPE_DICTIONARY and not (m["ambiente"] as Dictionary).keys().all(func(k): return k == "musica")
	var usa_ambiente: bool = amb_propio or not m.get("muros", []).is_empty()
	if usa_ambiente and not mundo.gestiona_ambiente:
		# El mundo trae su propio cielo, sol y hora del día: se quitan la luz y el entorno de la mesa.
		for n in mesa.get_children():
			if n is WorldEnvironment or n is DirectionalLight3D:
				n.queue_free()
		mundo.gestiona_ambiente = true
	mundo.construir(m, int(datos["ancho"]), int(datos["alto"]))
	_aplicar_musica()
	if mesa and mesa.has_method("refrescar_mundo"):
		mesa.refrescar_mundo()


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
	editor.escena = datos
	editor.abrir(datos["mundo"], mundo, int(datos["ancho"]), int(datos["alto"]))
	panel.vincular(editor)
	editor.tamano_cambiado.connect(_al_tamano_cambiado)
	editor.subir_archivo.connect(_al_subir_archivo)
	editor.mensaje.connect(_avisar)
	panel.abrir_mapa.connect(_abrir_mapa_biblioteca)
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
		_pest_ed.set("con_grupo", not creador)
		panel.agregar_ventana("ed_escenas", "Escenas", "mapa", _pest_ed, Vector2(560, 190))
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
	_enviar("mundo", {"mundo": datos.get("mundo", {})})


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
	elif not _mundo_pend:   # el último cambio de una racha también tiene que llegar
		_mundo_pend = true
		await get_tree().create_timer(2.1 - (ahora - _mundo_envio)).timeout
		_mundo_pend = false
		_mundo_envio = Time.get_ticks_msec() / 1000.0
		_enviar("mundo", {"mundo": datos.get("mundo", {})})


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


## El editor ha cambiado el tamaño del mapa: la escena lo recoge (la mesa se reconfigura al cerrar el editor).
func _al_tamano_cambiado(a: int, h: int) -> void:
	datos["ancho"] = a
	datos["alto"] = h
	_cambiado()


## Cielo o fondo 2D elegido desde el disco: se sube a la nube y la referencia sustituye a la ruta local.
func _al_subir_archivo(ruta: String, que: String) -> void:
	var ref: String = str(_subidas.get(ruta, ""))
	if ref == "":
		ref = await Nube.subir_imagen(ruta, Nube.carpeta_campana())
		if ref == "":
			_avisar("No he podido subir la imagen. Se queda en este PC.")
			return
		_subidas[ruta] = ref
		await Nube.textura(ref)   # a la caché: el editor la ve enseguida
	var m: Dictionary = datos.get("mundo", {})
	if que == "cielo":
		if typeof(m.get("ambiente")) == TYPE_DICTIONARY and str(m["ambiente"].get("cielo_imagen", "")) == ruta:
			m["ambiente"]["cielo_imagen"] = ref
			mundo.actualizar_parte("ambiente")
	elif que == "fondo2d":
		if typeof(m.get("fondo2d")) == TYPE_DICTIONARY and str(m["fondo2d"].get("ref", "")) == ruta:
			m["fondo2d"]["ref"] = ref
			if editor:
				editor.call("_aplicar_fondo2d")
	_al_cambiar_mundo(m)


# ------------------------------------------------------------------ biblioteca de mapas (P15)
## Un mapa de la biblioteca puede ser una escena v2 completa o, si es antiguo, solo el diccionario "mundo".
func _a_escena(d: Dictionary) -> Dictionary:
	if typeof(d.get("mundo")) == TYPE_DICTIONARY:
		return d
	var e: Dictionary = Prep.escena_vacia(int(d.get("ancho", 24)), int(d.get("alto", 16)))
	e["mundo"] = d
	return e


## Desde la ventana Mapas del editor: "Abrir" un mapa de la biblioteca. En el creador sustituye el mapa de trabajo; en una campaña
## solo cambia el mundo, el tamaño y el fondo de la escena que se edita (fichas y preparación se quedan).
func _abrir_mapa_biblioteca(d: Dictionary, _id: String) -> void:
	if not editor:
		return
	var nuevo := _migrar(_a_escena(d.duplicate(true)))
	Prep.asegurar(nuevo)
	if creador:
		datos = nuevo
	else:
		datos["mundo"] = nuevo["mundo"]
		datos["ancho"] = nuevo["ancho"]
		datos["alto"] = nuevo["alto"]
		if nuevo.has("fondo"):
			datos["fondo"] = nuevo["fondo"]
	_desmontar_editor()
	_aplicar_todo()
	if Camp.necesita_generar(datos):
		await mundo_generado
	_abrir_editor()
	_cambiado()
	_avisar("Mapa de la biblioteca abierto.")


## El master importa un mapa de su biblioteca como escena nueva de la campaña (se abre en la tira de escenas, sin que los jugadores lo vean).
func _importar_de_biblioteca(id: String) -> void:
	if not Sesion.es_master() or creador:
		return
	var d := BibliotecaMapas.leer(id)
	if d.is_empty():
		_avisar("No encuentro ese mapa en la biblioteca.")
		return
	var e := _migrar(_a_escena(d))
	Prep.asegurar(e)
	e["fichas"] = {}
	e.erase("horneado")
	if Camp.en_nube():
		await Camp.subir_locales(e)   # las imágenes del PC pasan a la nube para que las vean todos
	var nombre := id
	for m: Variant in BibliotecaMapas.listar():
		if str((m as Dictionary).get("id", "")) == id:
			nombre = str((m as Dictionary).get("nombre", id))
	var fila = await Sesion.rpc_sb("tab_crear_escena", {"p_campana": str(Sesion.campana.get("id", "")), "p_nombre": nombre, "p_datos": OptimizarMapa.compactar(e)})
	await _refrescar_escenas()
	if typeof(fila) == TYPE_DICTIONARY and str((fila as Dictionary).get("id", "")) != "":
		_avisar("Mapa «%s» importado como escena nueva." % nombre)
		await _abrir_mapa(str(fila["id"]))
	else:
		_avisar("No he podido crear la escena.")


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
		f.store_string(JSON.stringify(OptimizarMapa.compactar(datos)))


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
		KEY_N:
			# N sola abre la libreta (Mayús+N es la niebla de la barra del master).
			if not ev.shift_pressed and not ev.ctrl_pressed and not ev.alt_pressed:
				_alternar_ventana("libreta")


# ------------------------------------------------------------------ guardado (solo master)
func _cambiado() -> void:
	_sucio = true


## Manda un evento por el canal. Mientras el master prepara otra escena, lo que depende de la escena no sale.
func _enviar(evento: String, d: Dictionary) -> void:
	if _previa and EVENTOS_ESCENA.has(evento):
		return
	if tr:
		tr.enviar(evento, d)


## Terreno de mundos grandes: carga y colisiones siguen a mi ficha cuando ando (tercera, primera, seguir) y, si no, a la cámara.
func _actualizar_objetivo_terreno() -> void:
	var t: Variant = mundo.get("_terreno") if mundo != null else null
	if t == null or not is_instance_valid(t):
		return
	var f: Node3D = mesa.fichas.get(yo) if mesa != null else null
	var anda: bool = f != null and mesa.modo in ["tercera", "primera", "seguir"]
	var obj: Node3D = f if anda else null   # null = la cámara activa
	if t.objetivo != obj:
		t.objetivo = obj


func _process(delta: float) -> void:
	_t_objetivo += delta
	if _t_objetivo > 0.3:
		_t_objetivo = 0.0
		_actualizar_objetivo_terreno()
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
		await Sesion.rpc_sb("tab_guardar_escena", {"p_escena": escena_id, "p_datos": OptimizarMapa.compactar(datos)})
		_programar_miniatura(15.0, true)
	if _previa and _activa_sucia and escena_activa_id != "":
		_activa_sucia = false
		await Sesion.rpc_sb("tab_guardar_escena", {"p_escena": escena_activa_id, "p_datos": OptimizarMapa.compactar(_datos_activa)})


func _exit_tree() -> void:
	Ventana.al_cerrar_alguna.erase(Callable(self, "_volver_a_seleccionar"))
	# Cachés estáticas con texturas: se sueltan antes de que el motor cierre el renderizador.
	if _gen != null:
		_gen.cancelar()
	Dado.liberar_cache()
	Ventana.liberar_piezas()
	Nube._memoria.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN or what == NOTIFICATION_DRAG_END:
		_aviso_arrastre(what)
		return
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
	var ev := {"id": id, "x": c.x, "y": c.y}
	var fm = mesa.fichas.get(id)
	if fm != null and fm.datos.has("h"):
		datos["fichas"][id]["h"] = fm.datos["h"]
		ev["h"] = fm.datos["h"]
	else:
		datos["fichas"][id].erase("h")
	Sonido.tocar("soltar")
	_enviar("mover", ev)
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


func _al_pulsar_casilla(c: Vector2i, boton: int) -> void:
	if _modo_aparicion and Sesion.es_master() and boton == MOUSE_BUTTON_LEFT:
		_modo_aparicion = false
		datos["aparicion"] = [c.x, c.y]
		mesa.poner_aparicion(c)
		_avisar("Punto de aparición colocado. Úsalo con «Traer al grupo al punto de aparición».")
		_cambiado()
		return
	if boton == MOUSE_BUTTON_RIGHT and Sesion.es_master() and not mesa.multi.is_empty() and mesa.herramienta == "seleccionar":
		mesa.llevar_seleccion(c)
		return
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


## Borra una plantilla o un dibujo para todos. El master, cualquiera; un jugador, los suyos.
func _al_quitar_marca(d: Dictionary) -> void:
	var k: String = mesa.marcas.clave(d)
	for x: Variant in datos.get("dibujos", []):      # el autor va en los datos de la escena, no en la copia que pinta la mesa
		if typeof(x) == TYPE_DICTIONARY and mesa.marcas.clave(x) == k:
			d = x
	if not Sesion.es_master() and str(d.get("autor", "")) != yo:
		return
	d = d.duplicate(true)
	_olvidar_marca(datos, d)
	mesa.marcas.quitar(d)
	_enviar("quitar_marca", {"dibujo": d})
	_cambiado()


func _olvidar_marca(de: Dictionary, d: Dictionary) -> void:
	var k: String = mesa.marcas.clave(d)
	de["dibujos"] = (de.get("dibujos", []) as Array).filter(func(x: Variant) -> bool: return typeof(x) != TYPE_DICTIONARY or mesa.marcas.clave(x) != k)


func _al_crear_ping(c: Vector2) -> void:
	var color := "#c9a56a"
	if datos["fichas"].has(yo):
		color = str(datos["fichas"][yo].get("color", color))
	if bool(Ajustes.valor("mesa", "ping_color_propio", false)):
		color = str(Ajustes.valor("mesa", "ping_color", color))
	mesa.mostrar_ping(c, Color(color))
	if bool(Ajustes.valor("mesa", "ping_sonido", true)):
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
	# El panel guarda una copia de la ficha de cuando se abrió: su posición no cuenta (si no, la ficha vuelve a donde estaba).
	var cambios := d.duplicate()
	for k in ["x", "y", "h"]:
		cambios.erase(k)
	datos["fichas"][id].merge(cambios, true)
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
		if bool(Ajustes.valor("camara", "seguir_turno", false)):
			mesa.mirar(Vector2i(int(f.get("x", 0)), int(f.get("y", 0))))
		if Sesion.es_master() or not bool(f.get("oculto", false)):
			_apuntar("[color=#c9a56a]Turno de [b]%s[/b].[/color]" % _esc(f.get("nombre", "?")))


func _quitar_de_iniciativa(id: String) -> void:
	datos["iniciativa"]["orden"] = datos["iniciativa"]["orden"].filter(func(e): return str(e.get("id", "")) != id)
	_enviar_iniciativa()


func _ordenar_iniciativa(orden: Array) -> void:
	datos["iniciativa"]["orden"] = orden
	_enviar_iniciativa()


# ------------------------------------------------------------------ acciones del master
## Al cerrar cualquier ventana, la herramienta vuelve a Seleccionar (el ratón normal), también el cursor.
func _volver_a_seleccionar(_v: Ventana = null) -> void:
	if mesa == null or not is_inside_tree() or mesa.herramienta == "seleccionar":
		return
	_al_elegir_herramienta("seleccionar")
	if _barra_master:
		_barra_master.elegir("seleccionar")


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
		"gz_mover", "gz_rotar", "gz_escalar": _barra_accion(nombre)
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
	if evento == "foto":
		# solo vale una imagen de la carpeta de ese mismo usuario
		var u := str(d.get("usuario", ""))
		var ref := str(d.get("ref", ""))
		if perfiles.has(u) and (ref == "" or ref.begins_with("sb://tab_imagenes/perfiles/%s/" % u)):
			_aplicar_foto(u, ref)
		return
	if _previa and EVENTOS_ESCENA.has(evento):
		_segundo_plano(evento, d)
		return
	_aplicar_evento(evento, d)


## Cambios de la escena en juego que llegan mientras el master prepara otra: se aplican a sus datos sin tocar la mesa.
func _segundo_plano(evento: String, d: Dictionary) -> void:
	var f: Dictionary = _datos_activa.get("fichas", {})
	match evento:
		"animar":
			return
		"mover":
			var id := str(d.get("id", ""))
			if f.has(id):
				f[id]["x"] = int(d.get("x", 0))
				f[id]["y"] = int(d.get("y", 0))
				if d.has("h"):
					f[id]["h"] = float(d["h"])
				else:
					f[id].erase("h")
		"ficha":
			if typeof(d.get("datos")) == TYPE_DICTIONARY:
				f[str(d.get("id", ""))] = d["datos"]
		"quitar":
			f.erase(str(d.get("id", "")))
		"niebla":
			_datos_activa["niebla"] = d
		"marca":
			(_datos_activa["dibujos"] as Array).append(d.get("dibujo", {}))
		"quitar_marca":
			if typeof(d.get("dibujo")) == TYPE_DICTIONARY:
				_olvidar_marca(_datos_activa, d["dibujo"])
		"borrar_marcas":
			_datos_activa["dibujos"] = []
		"iniciativa":
			_datos_activa["iniciativa"] = d
		"puerta": _guardar_puerta(_datos_activa, int(d.get("i", -1)), bool(d.get("abierta", false)))
		"mundo":
			if typeof(d.get("mundo")) == TYPE_DICTIONARY:
				_datos_activa["mundo"] = d["mundo"]
		"ambiente":
			if typeof(_datos_activa.get("mundo")) != TYPE_DICTIONARY:
				_datos_activa["mundo"] = {}
			_datos_activa["mundo"]["ambiente"] = d.get("ambiente", {})
		"fondo":
			_datos_activa["fondo"] = str(d.get("ref", ""))
		"musica":
			if typeof(_datos_activa.get("mundo")) != TYPE_DICTIONARY:
				_datos_activa["mundo"] = {}
			if typeof(_datos_activa["mundo"].get("ambiente")) != TYPE_DICTIONARY:
				_datos_activa["mundo"]["ambiente"] = {}
			_datos_activa["mundo"]["ambiente"]["musica"] = str(d.get("nombre", ""))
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
				var hh := NAN
				if d.has("h"):
					datos["fichas"][id]["h"] = float(d["h"])
					hh = float(d["h"])
				else:
					datos["fichas"][id].erase("h")
				mesa.mover_ficha(id, Vector2i(int(d.get("x", 0)), int(d.get("y", 0))), hh)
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
			var de_antes: Dictionary = datos["fichas"].get(id, {})
			var otra_cara: bool = str(de_antes.get("imagen", "")) != str(f.get("imagen", "")) or str(de_antes.get("figura", "")) != str(f.get("figura", ""))
			datos["fichas"][id] = f
			if nueva:
				_poner_ficha(id)
			elif otra_cara:
				_poner_ficha_datos(id, f)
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
		"quitar_marca":
			if typeof(d.get("dibujo")) == TYPE_DICTIONARY:
				_olvidar_marca(datos, d["dibujo"])
				mesa.marcas.quitar(d["dibujo"])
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
		"camara":
			mesa.modo_camara(str(d.get("modo", "cenital")))
			mesa.mirar(Vector2i(int(d.get("x", 0)), int(d.get("y", 0))))
		"pausa":
			_pausa.visible = bool(d.get("activa", false))
		"puerta":
			if not Sesion.es_master():
				mundo.poner_puerta(int(d.get("i", -1)), bool(d.get("abierta", false)))
				_guardar_puerta(datos, int(d.get("i", -1)), bool(d.get("abierta", false)))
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
			_poner_musica_datos(str(d.get("nombre", "")))
		"ambiente":
			if typeof(d.get("ambiente")) == TYPE_DICTIONARY:
				var nuevo: Dictionary = d["ambiente"]
				_cambiar_ambiente(func(a: Dictionary) -> void:
					a.clear()
					a.merge(nuevo, true), false)
		"fondo":
			datos["fondo"] = str(d.get("ref", ""))
			_aplicar_fondo()
			if Sesion.es_master():
				_cambiado()
		"animar":
			var fa = mesa.fichas.get(str(d.get("id", "")))
			if fa != null:
				if str(d.get("nombre", "")) == "atacar":
					fa.atacar()
				else:
					fa.animar_criatura(str(d.get("nombre", "")))
		"chat":
			_apuntar("[b]%s:[/b] %s" % [_esc(d.get("quien", "")), _esc(d.get("texto", ""))])
		"hola":
			_apuntar("[i]%s se ha sentado a la mesa.[/i]" % _esc(d.get("quien", "")))
			if Sesion.es_master() and not _datos_activa.is_empty():
				_enviar("estado", {"datos": Prep.datos_para_jugadores(_datos_activa)})


func _al_estado(conectado: bool) -> void:
	_estado.text = _texto_estado(conectado)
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

	_barra_master = BarraMaster.new()
	_barra_master.es_master = master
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
	_panel.cambiar_imagen.connect(_cambiar_imagen_ficha)
	_panel.cambiar_modelo.connect(_elegir_modelo_ficha)
	_panel.modo_sencillo_pedido.connect(func(v: bool) -> void: Ajustes.poner("master", "modo_sencillo", v))
	_panel.abrir_ficha.connect(func(id: String) -> void: _abrir_ficha_criatura(id, true))

	# Ventanas: los nodos van sin padre y sin anclajes; montar_paneles los mete dentro de sus ventanas.
	_vs = Ventana.montar_paneles(raiz, _iniciativa, _cronica, _panel, master)
	if _barra_master != null:
		var vh := Ventana.crear_herramientas("herramientas", _barra_master, 300.0, 606.0 if master else 0.0, 376.0)
		_vs["herramientas"] = vh
		vh.abrir()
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
	vt.pos_defecto = Vector2(raiz.get_viewport_rect().size.x - 372, 8)
	vt.hacer_desplazable()
	_vs["stats"] = vt
	if master:
		_crear_ventana_cielo(raiz)

	if lanzador and lanzador.bandeja:
		# La bandeja de dados es una ventana más: se minimiza, se cierra y se reabre desde la barra.
		var vd := Ventana.crear("dados", "Dados", lanzador.bandeja, "dado")
		vd.tam_defecto = Vector2(424, 384)
		vd.tam_min = Vector2(240, 200)
		vd.hacer_desplazable()
		vd.pos_defecto = Vector2(346 if master else 12, raiz.get_viewport_rect().size.y)
		vd.abrir()
		_vs["dados"] = vd
	# Libreta personal (y la del master): una ventana más, con su botón en la barra inferior y la tecla N.
	_v_libreta = Libreta.en_ventana(raiz)
	_libreta = _v_libreta.contenido as Libreta
	_libreta.nota_recibida.connect(_al_nota_recibida)
	_vs["libreta"] = _v_libreta
	if master:
		_crear_master_ui(raiz)

	_visor = Visor.new()
	var capa_visor := CanvasLayer.new()
	capa_visor.layer = 10
	add_child(capa_visor)
	capa_visor.add_child(_visor)

	_barra_vent = BarraVentanas.new()
	_barra_vent.raiz_ventanas = raiz
	_crear_ajustes_y_barras(raiz, master)
	_estado.text = "Conectando..."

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
	_prep = PanelPrep.new()
	_prep.nombre_master = str(Sesion.usuario.get("nombre", ""))
	_vs["preparacion"] = _prep.en_ventana()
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

	# Tira de escenas: Ventana estándar "Escenas" (barra de título, marco y botones como las demás), bajo la barra del master.
	_pest = _crear_tira()
	var vp := Ventana.crear("escenas", "Escenas", _pest, "mapa")
	vp.tam_defecto = Vector2(560, 190)
	vp.tam_min = Vector2(300, 150)
	vp.pos_defecto = Vector2(12, 8)
	vp.en_barra = true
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
	_boton_llevar.position.y = 150.0


# ------------------------------------------------------------------ libreta
func _iniciar_libreta() -> void:
	if _libreta == null:
		return
	var ms: Array = []
	for m in _miembros:
		var uid := str(m.get("usuario", ""))
		ms.append({"id": uid, "nombre": str(perfiles.get(uid, {}).get("nombre", "Jugador")), "rol": str(m.get("rol", ""))})
	_libreta.miembros = ms
	_libreta.iniciar()


func _al_nota_recibida(titulo: String, de: String) -> void:
	Sonido.tocar("pergamino")
	_apuntar("[color=#c9a56a]%s te ha pasado una nota: [b]%s[/b]. Abre la libreta (N).[/color]" % [_esc(de), _esc(titulo)])
	_avisar("Nota nueva de %s: %s" % [de, titulo])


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
		"biblioteca":
			await _importar_de_biblioteca(str(op.get("id", "")))
			return
		"importar":
			_pedir_importar_mapa()
			return
		"imagen":
			_pedir_escena_imagen()
			return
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


## Elige una imagen y abre la ventana donde se decide el tamaño de la casilla.
func _pedir_escena_imagen() -> void:
	_elegir_archivo_imagen("Imagen de la escena", func(ruta: String) -> void:
		if EscenaImagen.abrir(ruta, _crear_escena_imagen) == null:
			_avisar("No se puede leer esa imagen. Prueba con un PNG, JPG o WebP."))


func _crear_escena_imagen(nombre: String, im: Image, ancho: int, alto: int) -> void:
	var ref := await _guardar_imagen(im, EscenaImagen.MAX_LADO)
	if ref == "":
		_avisar("No se ha podido subir la imagen. Comprueba la conexión e inténtalo otra vez.")
		return
	var d := Prep.escena_vacia(ancho, alto, ref)
	var fila = await Sesion.rpc_sb("tab_crear_escena", {"p_campana": str(Sesion.campana.get("id", "")), "p_nombre": nombre if nombre != "" else "Escena nueva", "p_datos": d})
	await _refrescar_escenas()
	if typeof(fila) == TYPE_DICTIONARY and str((fila as Dictionary).get("id", "")) != "":
		await _abrir_mapa(str(fila["id"]))


## Sube una imagen ya cargada a la campaña (o la guarda en local sin conexión) y devuelve su referencia; "" si falla.
func _guardar_imagen(im: Image, max_lado: int = 2048) -> String:
	if Nube.hay_nube():
		var b := Nube.imagen_a_webp(im, max_lado)
		return await Nube.subir_bytes(b, Nube.carpeta_campana())
	var local := "user://img_%d.webp" % Time.get_ticks_usec()
	return "file://" + ProjectSettings.globalize_path(local) if im.save_webp(local, true, 0.9) == OK else ""


func _elegir_archivo_imagen(titulo: String, cb: Callable) -> void:
	var dlg := FileDialog.new()
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.use_native_dialog = true
	dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dlg.title = titulo
	dlg.filters = PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp ; Imágenes"])
	add_child(dlg)
	dlg.file_selected.connect(func(r: String) -> void:
		dlg.queue_free()
		cb.call(r))
	dlg.canceled.connect(dlg.queue_free)
	dlg.popup_centered(Vector2i(760, 520))


# ------------------------------------------------------------------ aspecto de una ficha (imagen o modelo 3D), en partida
func _cambiar_imagen_ficha(id: String) -> void:
	_encuadrar("Imagen de " + str(datos["fichas"].get(id, {}).get("nombre", "la ficha")), func(im: Image) -> String: return await _poner_imagen_ficha(id, im))


func _poner_imagen_ficha(id: String, im: Image) -> String:
	var ref := await _guardar_imagen(im, 1024)
	if ref == "":
		return _motivo_subida()
	if not datos["fichas"].has(id):
		return "Esa ficha ya no está en la mesa."
	# con imagen propia no hay modelo: {} (vacío, no ausente) evita que vuelva solo el del bestiario
	_aplicar_aspecto(id, {"imagen": ref, "criatura3d": {}, "figura": ""})
	return ""


## Navegador con las criaturas 3D del paquete, por categorías y con vista girable.
func _elegir_modelo_ficha(id: String) -> void:
	if not Recursos.disponible():
		_avisar("Faltan los recursos 3D: descárgalos desde el launcher.")
		return
	var previa := Ventana.buscar("modelo_ficha")
	if previa != null:
		Ventana._todas.erase(previa)
		previa.queue_free()
	var nav := Navegador.new()
	nav.construir_3d = func(m: String) -> Node3D: return mundo.crear_modelo(m)
	var items: Array = preload("res://scripts/ui/creador/v_objetos.gd").lista_items(mundo, [], func(_c: Color) -> Texture2D: return Catalogo.icono("enemigo"), "Criaturas")
	for it: Dictionary in items:
		it["categoria"] = it["sub"]
		it["sub"] = ""
	nav.poner_items(items)
	nav.poner_botones([["usar", "Usar este modelo"]])
	var v := Ventana.crear("modelo_ficha", "Modelo 3D de " + str(datos["fichas"].get(id, {}).get("nombre", "la ficha")), nav, "enemigo")
	v.liberar_al_cerrar = true
	v.recordar = false
	v.tam_min = Vector2(560, 360)
	v.tam_defecto = Vector2(860, 560)
	var usar := func(m: String) -> void:
		var dm: Dictionary = Recursos.datos_modelo(m)
		if dm.has("criatura"):
			_aplicar_aspecto(id, {"criatura3d": {"id": str(dm["criatura"]), "v": int(dm.get("variante", 1))}})
			v.cerrar()
	nav.accion.connect(func(_n: String, m: String) -> void: usar.call(m))
	nav.activado.connect(usar)
	v.abrir()
	v.centrar()


func _aplicar_aspecto(id: String, cambios: Dictionary) -> void:
	if not datos["fichas"].has(id):
		return
	(datos["fichas"][id] as Dictionary).merge(cambios, true)
	_texturas.erase(id)
	_poner_ficha_datos(id, datos["fichas"][id])
	_enviar_ficha(id)
	_panel.mostrar(id, datos["fichas"][id], true)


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
		var img := Nube.leer_imagen(ruta)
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
static func _guardar_puerta(d: Dictionary, i: int, abierta: bool) -> void:
	var m: Variant = d.get("mundo")
	if typeof(m) == TYPE_DICTIONARY and i >= 0 and i < ((m as Dictionary).get("huecos", []) as Array).size():
		m["huecos"][i]["abierta"] = abierta


## Arrastrar una criatura del Bestiario y soltarla en la mesa: entra en esa casilla (nunca en el agua, salvo con Alt).
var _arrastre_bestia := ""
var _raton_arrastre := Vector2.ZERO


func _input(ev: InputEvent) -> void:
	if _arrastre_bestia != "" and ev is InputEventMouse:
		_raton_arrastre = (ev as InputEventMouse).position


func _aviso_arrastre(que: int) -> void:
	if que == NOTIFICATION_DRAG_BEGIN:
		var d: Variant = get_viewport().gui_get_drag_data()
		_arrastre_bestia = str((d as Dictionary).get("id", "")) if typeof(d) == TYPE_DICTIONARY and str((d as Dictionary).get("tipo", "")) == "criatura_bestiario" else ""
	elif que == NOTIFICATION_DRAG_END and _arrastre_bestia != "":
		var bid := _arrastre_bestia
		_arrastre_bestia = ""
		var h := get_viewport().gui_get_hovered_control()
		if h == null or h.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			_soltar_bestia(bid, _raton_arrastre)


func _soltar_bestia(bid: String, pos: Vector2) -> void:
	var p: Variant = mesa.punto_mundo(pos)
	if p == null:
		return
	var q := p as Vector3
	if q.x < 0.0 or q.z < 0.0 or q.x >= float(datos["ancho"]) or q.z >= float(datos["alto"]):
		return        # fuera del mapa no se pone nada
	var t := float(TAM_CRIATURA.get(str(Bestiario.criatura(bid).get("tamano", "Mediano")), 1))
	_al_anadir_bestiario(bid, mesa._encajar_en_tierra(mesa._limitar(Vector2i(floori(q.x), floori(q.z)), t), t))


func _al_anadir_bestiario(bid: String, donde := Vector2i(-1, -1)) -> void:
	if not Sesion.es_master():
		return
	var c := Bestiario.criatura(bid)
	if c.is_empty():
		return
	var cv: Vector2 = mesa.centro_vista()
	var cel := _casilla_libre_cerca(donde if donde.x >= 0 else Vector2i(int(floor(cv.x)), int(floor(cv.y))))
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
	var m3: Dictionary = Recursos.criatura_de_bestiario(bid)
	if str(c.get("modelo_paquete", "")) != "":
		var rx := RegEx.new()
		rx.compile("^(.*)_v(\\d+)$")
		var mp := rx.search(str(c["modelo_paquete"]))
		ficha["criatura3d"] = {"id": mp.get_string(1), "v": int(mp.get_string(2))} if mp != null else {"id": str(c["modelo_paquete"]), "v": 1}   # criatura elegida del paquete en el creador
	elif str(c.get("modelo", "")) != "":
		ficha["criatura3d"] = {"modelo": str(c["modelo"]), "tam": str(c.get("tamano", "Mediano")), "escala": float(c.get("escala", 1.0))}   # criatura propia (tab_criaturas)
	elif not m3.is_empty():
		ficha["criatura3d"] = {"id": str(m3.get("modelo", "")), "v": int(m3.get("variante", 1))}   # modelo animado del paquete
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
	var v := VentanaCriatura.abrir(c, master, false,
		func(formula: String, etiqueta: String) -> void:
			_al_tirar_criatura(formula, etiqueta)
			if master and etiqueta.ends_with("(ataque)"):
				_criatura_ataca(id),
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


## El master pulsa "atacar" en la ventana de una criatura: su modelo 3D ataca (y lo ven todos).
func _criatura_ataca(id: String) -> void:
	var f = mesa.fichas.get(id)
	if f != null and f.atacar():
		_enviar("animar", {"id": id, "nombre": "atacar"})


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
	_enviar("mundo", {"mundo": datos.get("mundo", {})})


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
	for k in ["pestanas"]:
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


# ------------------------------------------------------------------ ajustes, barra inferior y menús
func _crear_ajustes_y_barras(_raiz: Control, master: bool) -> void:
	_tecnica = PanelTecnica.new()
	_alta.add_child(_tecnica.overlay)
	_tecnica.mundo = mundo
	_tecnica.call("_enlazar_overlay")
	var va := VentanaAjustes.new()
	va.es_master = master
	va.nodo_tecnico = _tecnica
	var vv := Ventana.crear("ajustes", "Ajustes", va, "reglas")
	vv.tam_defecto = Vector2(700, 520)
	vv.tam_min = Vector2(560, 360)
	_vs["ajustes"] = vv
	_barra_inf = BarraInferior.new()
	_barra_inf.es_master = master
	# Un solo menú, abajo y de una sola fila; todo lo demás, en sus submenús. Armen lo quiere así: no moverlo arriba ni partirlo en dos.
	_barra_vent.cabecera = _barra_inf
	_alta.add_child(_barra_vent)
	_estado = _barra_vent._estado
	_barra_inf.elegido.connect(_barra_accion)
	_barra_inf.grupo_abierto.connect(_preparar_menu)
	Ajustes.cambiado.connect(_al_ajuste)
	if bool(Ajustes.valor("interfaz", "barra_ventanas_plegada", false)):
		_barra_vent.alternar()
	_aplicar_ajustes()


func _al_ajuste(seccion: String, clave: String) -> void:
	_aplicar_ajustes()
	if seccion == "master" and Sesion.es_master():
		match clave:
			"mover_libre":
				var v := bool(Ajustes.valor("master", "mover_libre", true))
				if v != mesa.movimiento_libre:
					_poner_movimiento_libre(v)
					_enviar("movimiento_libre", {"activo": v})
					_cambiado()
			"niebla_inicial":
				pass
	elif seccion == "sonido" and clave == "musica":
		Sonido.aplicar_volumen_musica()


## Lee los ajustes del jugador y los pone en la mesa, la cámara, los dados, la crónica y el resto de la interfaz.
func _aplicar_ajustes() -> void:
	if mesa == null:
		return
	var A := func(sec: String, k: String, d: Variant) -> Variant: return Ajustes.valor(sec, k, d)
	var contraste: bool = bool(A.call("accesibilidad", "alto_contraste", false))
	var reducir: bool = bool(A.call("accesibilidad", "reducir_animaciones", false))
	# cuadrícula
	var col := Color.from_string(str(A.call("mesa", "grid_color", "#f5e6bd")), Color(0.96, 0.9, 0.74))
	var op: float = float(A.call("mesa", "grid_opacidad", 62)) / 100.0
	if contraste:
		col = Color.WHITE
		op = 1.0
	col.a = op
	mesa.cuadricula.color = col
	mesa.cuadricula.invalidar()
	mesa.opacidad_suelo = clampf(op * 0.6, 0.1, 0.9)
	mesa.grid_2d = bool(A.call("mesa", "grid_2d", true))
	mesa.grid_3d = bool(A.call("mesa", "grid_3d", true))
	mesa.actualizar_cuadricula()
	mesa.marcas.unidad = str(A.call("mesa", "medida", "casillas"))
	mesa.marcas.ping_duracion = float(A.call("mesa", "ping_duracion", 3))
	# modo sencillo del master: en los personajes, solo la ficha y su nombre
	var sencillo := Sesion.es_master() and bool(A.call("master", "modo_sencillo", true))
	if _panel:
		_panel.poner_sencillo(sencillo)
	# fichas
	var af := {
		"escala_etiquetas": float(A.call("mesa", "tam_etiquetas", 100)) / 100.0,
		"ver_nombre": bool(A.call("mesa", "ver_nombres", true)),
		"ver_barra": bool(A.call("mesa", "ver_barras", true)) and not sencillo,
		"ver_estados": bool(A.call("mesa", "ver_estados", true)) and not sencillo,
		"animar_movimiento": bool(A.call("mesa", "animar_movimiento", true)) and not reducir,
		"contorno_hover": bool(A.call("mesa", "contorno_hover", true)),
		"daltonismo": str(A.call("accesibilidad", "daltonismo", "ninguno")),
		"alto_contraste": contraste,
	}
	mesa.aplicar_ajustes_fichas(af)
	var estilo := str(A.call("mesa", "estilo_ficha", _ajuste("estilo_ficha", "ambos")))
	if ["standee", "incrustado", "ambos"].has(estilo) and estilo != mesa.estilo_ficha:
		mesa.estilo_ficha = estilo
	mesa.criaturas_3d = Ajustes.criaturas_3d()
	# cámara
	var cm = mesa.camara
	cm.vel_factor = float(A.call("camara", "velocidad", 100)) / 100.0
	cm.sens_factor = float(A.call("camara", "sensibilidad", 100)) / 100.0
	cm.invertir_y = bool(A.call("camara", "invertir_y", false))
	cm.suavizado = float(A.call("camara", "suavizado", 100)) / 100.0 * (3.0 if reducir else 1.0)
	cm.fov_tercera = float(A.call("camara", "fov", 62))
	cm.zoom_min = float(A.call("camara", "zoom_min", 3))
	cm.zoom_max_fijo = float(A.call("camara", "zoom_max", 0))
	# dados
	if lanzador:
		lanzador.aplicar_ajustes()
	# crónica
	if _cronica:
		_cronica.aplicar_ajustes({
			"tam": int(A.call("cronica", "tam", 17)), "marcas_tiempo": bool(A.call("cronica", "marcas_tiempo", false)),
			"ver_tiradas": bool(A.call("cronica", "ver_tiradas", true)), "ver_chat": bool(A.call("cronica", "ver_chat", true)),
			"ver_sistema": bool(A.call("cronica", "ver_sistema", true)), "sonido": bool(A.call("cronica", "sonido", true))})
	# información técnica: la superposición común (comun/info_tecnica.gd) según el ajuste tecnica.overlay
	if _tecnica != null:
		_tecnica.overlay.visible = bool(A.call("tecnica", "overlay", false))
	# red
	if _estado:
		_estado.visible = bool(A.call("red", "avisos_conexion", true)) or bool(A.call("red", "ver_latencia", false))
	if tr:
		tr.medir_cada = 5.0 if bool(A.call("red", "ver_latencia", false)) or bool(A.call("tecnica", "overlay", false)) else 0.0
	# gráficos
	var vis := float(A.call("graficos", "distancia_vista", 150))
	if mundo and mundo.get("_terreno") != null and is_instance_valid(mundo.get("_terreno")) and mundo.get("_terreno").has_method("poner_radio_vista") and Ajustes.propios.has("graficos") and Ajustes.propios["graficos"].has("distancia_vista"):
		mundo.get("_terreno").call("poner_radio_vista", vis)
	if mesa.cuadricula != null:
		mesa.cuadricula.max_radio = 16 if Ajustes.muy_baja else (24 if Ajustes.calidad == "baja" else 34)


## Texto de la hora o del clima en la barra de estado de la conexión (latencia opcional).
func _texto_estado(conectado: bool) -> String:
	var t := "Conectado" if conectado else "Reconectando..."
	if tr and bool(Ajustes.valor("red", "ver_latencia", false)) and float(tr.latencia_ms) >= 0.0:
		t += "  %.0f ms" % float(tr.latencia_ms)
	return t


# ---- música por escena
func _con_mundo_datos() -> bool:
	var m: Variant = datos.get("mundo")
	if typeof(m) != TYPE_DICTIONARY:
		return false
	var t: Variant = (m as Dictionary).get("terreno", {})
	return (typeof(t) == TYPE_DICTIONARY and bool((t as Dictionary).get("activo", false))) or not (m.get("suelos", {}) as Dictionary).is_empty() or not (m.get("muros", []) as Array).is_empty()


## Pista de la escena: la que eligió el master en datos["mundo"]["ambiente"]["musica"]; sin elegir, hoguera en los mapas y silencio en el resto.
func _musica_de_escena() -> String:
	var m: Variant = datos.get("mundo")
	if typeof(m) == TYPE_DICTIONARY and typeof((m as Dictionary).get("ambiente")) == TYPE_DICTIONARY and (m["ambiente"] as Dictionary).has("musica"):
		return str(m["ambiente"]["musica"])
	return "hoguera" if _con_mundo_datos() else "silencio"


func _aplicar_musica() -> void:
	var vol := 1.0
	var fundido := 2.0
	var m: Variant = datos.get("mundo")
	if typeof(m) == TYPE_DICTIONARY and typeof((m as Dictionary).get("ambiente")) == TYPE_DICTIONARY:
		var amb: Dictionary = m["ambiente"]
		vol = float(amb.get("volumen_musica", 1.0))
		fundido = float(amb.get("fundido_musica", 2.0))
	Sonido.musica(_musica_de_escena(), vol, fundido)


func _poner_musica_datos(nombre: String) -> void:
	if typeof(datos.get("mundo")) != TYPE_DICTIONARY:
		datos["mundo"] = {}
	if typeof(datos["mundo"].get("ambiente")) != TYPE_DICTIONARY:
		datos["mundo"]["ambiente"] = {}
	datos["mundo"]["ambiente"]["musica"] = nombre if nombre != "" else "silencio"
	_aplicar_musica()
	if Sesion.es_master():
		_cambiado()


# ---- fondo
func _aplicar_fondo() -> void:
	var ref := _ref_fondo()
	if _con_mundo_datos():
		return
	if ref.begins_with("sb://") or ref.begins_with("file://"):
		var t: Texture2D = Nube.en_memoria(ref)
		if t != null:
			mesa.poner_fondo(t)
		else:
			_fondo_nube(ref, datos)
		return
	mesa.poner_fondo(_fondo_local(ref))


func _elegir_fondo(ref: String) -> void:
	datos["fondo"] = ref
	_aplicar_fondo()
	_enviar("fondo", {"ref": ref})
	_cambiado()
	_avisar("Fondo de la escena cambiado.")


func _pedir_fondo_imagen() -> void:
	if _dialogo_fondo == null:
		_dialogo_fondo = FileDialog.new()
		_dialogo_fondo.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_dialogo_fondo.access = FileDialog.ACCESS_FILESYSTEM
		_dialogo_fondo.use_native_dialog = true
		_dialogo_fondo.title = "Imagen de fondo de la escena"
		_dialogo_fondo.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Imágenes"])
		_dialogo_fondo.file_selected.connect(_subir_fondo)
		add_child(_dialogo_fondo)
	_dialogo_fondo.popup_centered(Vector2i(760, 520))


func _subir_fondo(ruta: String) -> void:
	var ref := await Nube.subir_imagen(ruta, Nube.carpeta_campana())
	if ref == "":
		_avisar("No he podido subir la imagen.")
		return
	_elegir_fondo(ref)


func _leer_fondos() -> Array:
	if not _fondos_indice.is_empty():
		return _fondos_indice
	var f := FileAccess.open("res://datos/fondos.json", FileAccess.READ)
	if f:
		var j = JSON.parse_string(f.get_as_text())
		if typeof(j) == TYPE_ARRAY:
			_fondos_indice = j
	return _fondos_indice


# ---- ambiente (hora, clima, cielo)
func _cambiar_ambiente(cambio: Callable, enviar := true) -> void:
	if typeof(datos.get("mundo")) != TYPE_DICTIONARY:
		datos["mundo"] = {}
	if typeof(datos["mundo"].get("ambiente")) != TYPE_DICTIONARY:
		datos["mundo"]["ambiente"] = {}
	var amb: Dictionary = datos["mundo"]["ambiente"]
	cambio.call(amb)
	if not mundo.gestiona_ambiente:
		_aplicar_mundo()
	else:
		mundo.actualizar_parte("ambiente")
	if _cielo_ui != null and is_instance_valid(_cielo_ui):
		_cielo_ui.refrescar()
	if enviar:
		_enviar("ambiente", {"ambiente": amb})
		_cambiado()


# ---- ventana "Cielo y clima", escenas desde la barra, importar mapas y punto de aparición
func _crear_ventana_cielo(raiz: Control) -> void:
	_cielo_ui = VentanaCielo.new()
	_cielo_ui.configurar(
		func() -> Dictionary:
			var m: Variant = datos.get("mundo")
			if typeof(m) == TYPE_DICTIONARY and typeof((m as Dictionary).get("ambiente")) == TYPE_DICTIONARY:
				return (m as Dictionary)["ambiente"]
			return {},
		func(cambios: Dictionary, quitar: Array) -> void:
			_cambiar_ambiente(func(a: Dictionary) -> void:
				for k: Variant in quitar:
					a.erase(k)
				a.merge(cambios, true)))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(400, 420)
	_cielo_ui.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_cielo_ui)
	var v := Ventana.crear("cielo", "Cielo y clima", sc, "clima")
	v.tam_defecto = Vector2(430, 560)
	v.tam_min = Vector2(360, 260)
	v.pos_defecto = Vector2(raiz.get_viewport_rect().size.x - 450, 70)
	v.abierta.connect(func() -> void: _cielo_ui.refrescar())
	_vs["cielo"] = v


## Importar un .tabmap (o un .tabmapa de antes) como escena nueva de la campaña.
func _pedir_importar_mapa() -> void:
	if _dlg_importar == null:
		_dlg_importar = FileDialog.new()
		_dlg_importar.access = FileDialog.ACCESS_FILESYSTEM
		_dlg_importar.use_native_dialog = true
		_dlg_importar.theme = Estilo.tema
		_dlg_importar.title = "Importar mapa"
		_dlg_importar.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_dlg_importar.filters = PackedStringArray(["*.tabmap,*.tabmapa ; Mapa de Tabernia"])
		add_child(_dlg_importar)
		_dlg_importar.file_selected.connect(func(r: String) -> void:
			var id := BibliotecaMapas.importar(r)
			if id == "":
				_avisar("Ese archivo no es un mapa de Tabernia.")
			else:
				_importar_de_biblioteca(id))
	_dlg_importar.popup_centered(Vector2i(760, 520))


## Casilla de aparición: la que puso el master o, si no, la tierra más cercana al centro del mapa.
func _casilla_aparicion() -> Vector2i:
	var ap: Variant = datos.get("aparicion")
	if typeof(ap) == TYPE_ARRAY and (ap as Array).size() >= 2:
		return Vector2i(int(ap[0]), int(ap[1]))
	var con_terreno: bool = typeof(datos.get("mundo")) == TYPE_DICTIONARY and bool((datos["mundo"].get("terreno", {}) as Dictionary).get("activo", false))
	var base := Vector2i(int(datos["ancho"]) / 2, int(datos["alto"]) / 2) if con_terreno else Vector2i(2, 2)
	return mesa.tierra_cercana(base, 1.0, 200)


## Casillas libres alrededor de `centro` (en espiral, solo tierra, sin fichas encima) para `n` fichas.
func _casillas_alrededor(centro: Vector2i, n: int, excepto: Array) -> Array:
	var res: Array = []
	var ocupadas := {}
	for id in datos["fichas"]:
		if excepto.has(id):
			continue
		ocupadas[Vector2i(int(datos["fichas"][id].get("x", -1)), int(datos["fichas"][id].get("y", -1)))] = true
	var r := 0
	while res.size() < n and r < 40:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r or res.size() >= n:
					continue
				var c := Vector2i(centro.x + dx, centro.y + dy)
				if c.x < 0 or c.y < 0 or c.x >= int(datos["ancho"]) or c.y >= int(datos["alto"]):
					continue
				if ocupadas.has(c) or mesa.casilla_en_agua(c):
					continue
				res.append(c)
				ocupadas[c] = true
		r += 1
	return res


## "Traer aquí": la selección (o, sin selección, todos los jugadores) va al punto de aparición, sin caer en el agua.
func _traer_al_punto() -> void:
	if not Sesion.es_master():
		return
	var ids: Array = _ids_seleccion()
	if ids.is_empty():
		for id in datos["fichas"]:
			if str(datos["fichas"][id].get("tipo", "")) == "pj":
				ids.append(id)
	if ids.is_empty():
		_avisar("No hay fichas que traer.")
		return
	var cs := _casillas_alrededor(_casilla_aparicion(), ids.size(), ids)
	for i in mini(ids.size(), cs.size()):
		var id := str(ids[i])
		datos["fichas"][id]["x"] = (cs[i] as Vector2i).x
		datos["fichas"][id]["y"] = (cs[i] as Vector2i).y
		datos["fichas"][id].erase("h")
		datos["fichas"][id].erase("auto_pos")
		mesa.mover_ficha(id, cs[i])
		_enviar_ficha(id)
	_avisar("Fichas traídas al punto de aparición.")


## Fichas recién creadas sin posición (jugadores nuevos): se colocan en el punto de aparición cuando ya existe el terreno.
func _ubicar_auto() -> void:
	if not (Sesion.es_master() or creador):
		return
	var pendientes: Array = []
	for id in datos["fichas"]:
		if bool(datos["fichas"][id].get("auto_pos", false)):
			pendientes.append(id)
	if pendientes.is_empty() or not mesa.terreno_listo():
		return
	var cs := _casillas_alrededor(_casilla_aparicion(), pendientes.size(), pendientes)
	for i in mini(pendientes.size(), cs.size()):
		var id := str(pendientes[i])
		datos["fichas"][id]["x"] = (cs[i] as Vector2i).x
		datos["fichas"][id]["y"] = (cs[i] as Vector2i).y
		datos["fichas"][id].erase("auto_pos")
		if mesa.fichas.has(id):
			mesa.mover_ficha(id, cs[i])
			if Sesion.es_master():
				_enviar_ficha(id)


# ---- menús de la barra inferior
func _preparar_menu(grupo: String) -> void:
	var din := {}
	if grupo == "escena":
		var fondos: Array = [["fondo:ninguno", "Ninguno (solo el color de la mesa)"], ["fondo:taberna", "Taberna del juego"], ["fondo:subir", "Subir una imagen..."]]
		var por_grupo := {}
		for e in _leer_fondos():
			var g := str(e.get("grupo", "Otros"))
			if not por_grupo.has(g):
				por_grupo[g] = []
			por_grupo[g].append(["fondo:cat:" + str(e.get("archivo", "")), str(e.get("nombre", e.get("archivo", "")))])
		var cat: Array = []
		for g in por_grupo:
			cat.append(["fondo_g_" + str(g), str(g), "sub", por_grupo[g]])
		if not cat.is_empty():
			fondos.append(["fondo_cat", "Catálogo de fondos", "sub", cat])
		var del_paquete: Array = []
		for e in Recursos.fondos():
			del_paquete.append(["fondo:rec:" + str(e.get("id", "")), str(e.get("nombre", e.get("id", "")))])
		if not del_paquete.is_empty():
			fondos.append(["fondo_rec", "Fondos del paquete (cenitales)", "sub", del_paquete])
		din["fondo"] = fondos
		var bib: Array = []
		for m in BibliotecaMapas.listar():
			bib.append(["bib:" + str((m as Dictionary).get("id", "")), "%s (%s x %s)" % [(m as Dictionary).get("nombre", "?"), (m as Dictionary).get("ancho", "?"), (m as Dictionary).get("alto", "?")]])
		din["biblioteca"] = bib if not bib.is_empty() else [["bib_vacia", "(Vacía: guarda mapas desde el creador)"]]
		var pistas: Array = [["mus:silencio", "Silencio", "marcado" if _musica_de_escena() == "silencio" else ""]]
		for p in Sonido.PISTAS:
			pistas.append(["mus:" + p, str(p).replace("_", " ").capitalize(), "marcado" if _musica_de_escena() == p else ""])
		din["musica"] = pistas
	elif grupo == "luz":
		var l: Array = []
		for e in Ambiente.lista_preajustes():
			l.append(["cielo:" + str(e[0]), str(e[1])])
		din["cielo"] = l
		var cs: Array = []
		for e in Recursos.cielos():
			cs.append(["cielo_rec:" + str(e.get("id", "")), str(e.get("nombre", e.get("id", "")))])
		din["cielo_rec"] = cs
	elif grupo == "criaturas":
		var pre: Array = []
		for e in _leer_prehechos():
			pre.append(["pre:" + str(e.get("id", "")), "%s (VD %s)" % [e.get("nombre", "?"), e.get("vd", "?")]])
		din["prehechos"] = pre
	_barra_inf.dinamicos = din
	# casillas marcadas
	_barra_inf.marcar("cuadricula", mesa.ver_cuadricula)
	_barra_inf.marcar("modo_sencillo", bool(Ajustes.valor("master", "modo_sencillo", true)))
	_barra_inf.marcar("niebla", bool(datos["niebla"].get("activa", false)))
	_barra_inf.marcar("pausa", _pausa.visible)
	_barra_inf.marcar("mov_libre", mesa.movimiento_libre)
	var amb: Dictionary = (datos.get("mundo", {}) as Dictionary).get("ambiente", {}) if typeof(datos.get("mundo")) == TYPE_DICTIONARY else {}
	_barra_inf.marcar("relampagos", bool(amb.get("relampagos", false)))
	_barra_inf.marcar("interior", bool(amb.get("interior", false)))


func _alternar_ventana(id: String) -> void:
	if _vs.has(id):
		(_vs[id] as Ventana).alternar()


func _barra_accion(id: String) -> void:
	if id.begins_with("d:"):
		_al_escribir(id.substr(2))
		return
	if id.begins_with("cam:"):
		mesa.modo_camara(id.substr(4))
		_barra_camara.elegir(id.substr(4))
		return
	if id.begins_with("h_"):
		_al_elegir_herramienta(id.substr(2))
		if _barra_master:
			_barra_master.elegir(id.substr(2))
		return
	if id.begins_with("fondo:"):
		var r := id.substr(6)
		match r:
			"ninguno": _elegir_fondo("ninguno")
			"taberna": _elegir_fondo(FONDO_TABERNA)
			"subir": _pedir_fondo_imagen()
			_:
				if r.begins_with("cat:"):
					_elegir_fondo("res://arte/fondos/" + r.substr(4))
				elif r.begins_with("rec:"):
					_elegir_fondo(r)
		return
	if id.begins_with("bib:"):
		_importar_de_biblioteca(id.substr(4))
		return
	if id.begins_with("pre:"):
		_al_anadir_bestiario(id.substr(4))
		return
	if id.begins_with("cielo_rec:"):
		var cid := id.substr(10)
		var hora_c := -1.0
		for e in Recursos.cielos():
			if str(e.get("id", "")) == cid:
				hora_c = float(e.get("hora", -1.0))
		_cambiar_ambiente(func(a: Dictionary) -> void:
			Ambiente.quitar_personalizado(a)   # con colores propios el cielo sale del shader, no del panorama
			a["cielo"] = cid
			a["preajuste"] = ""
			if hora_c >= 0.0:
				a["hora"] = hora_c)
		return
	if id.begins_with("mus:"):
		var pista := id.substr(4)
		_poner_musica_datos(pista)
		_enviar("musica", {"nombre": pista})
		return
	if id.begins_with("hora:"):
		var h := float(id.substr(5))
		_cambiar_ambiente(func(a: Dictionary) -> void: a["hora"] = h)
		return
	if id.begins_with("clima:"):
		var c := id.substr(6)
		_cambiar_ambiente(func(a: Dictionary) -> void:
			if str(a.get("clima", "")) == "arena" and c != "arena":
				a.erase("color_niebla")
			a.merge(Ambiente.valores_clima(c), true))
		return
	if id.begins_with("nueva:"):
		var pn := id.split(":")
		match pn[1]:
			"blanco": _pest_nueva({"tipo": "blanco", "nombre": "Mapa nuevo"})
			"plantilla": _pest_nueva({"tipo": "plantilla", "plantilla": pn[2], "nombre": pn[2].replace("_", " ").capitalize()})
			"generado": _pest_nueva({"tipo": "generado", "generado": pn[2], "semilla": randi() % 1000000, "nombre": "Mundo " + pn[2].replace("_", " ")})
			"importar": _pedir_importar_mapa()
			"imagen": _pedir_escena_imagen()
		return
	if id.begins_with("cielo:"):
		var pre := id.substr(6)
		_cambiar_ambiente(func(a: Dictionary) -> void: Ambiente.volcar_preajuste(a, pre))
		return
	if id.begins_with("snd:"):
		Sonido.tocar(id.substr(4))
		_enviar("sonido", {"grupo": id.substr(4)})
		return
	if id.begins_with("vent:"):
		_alternar_ventana(id.substr(5))
		return
	match id:
		"cielo_win": _alternar_ventana("cielo")
		"aparicion_poner":
			_modo_aparicion = true
			_avisar("Pulsa la casilla donde deben aparecer los jugadores.")
		"aparicion_traer": _traer_al_punto()
		"tira": _alternar_ventana("pestanas")
		"prep": _abrir_prep()
		"enlaces": _alternar_ventana("enlaces")
		"construir": _abrir_editor()
		"llevar":
			if _previa:
				_al_activar_escena(escena_id)
			else:
				_avisar("Ya estás en la escena de los jugadores.")
		"guardar":
			_guardar()
			_avisar("Escena guardada. " + str(OptimizarMapa.informe(datos).get("texto", "")))
		"bestiario": _abrir_bestiario()
		"enemigo":
			_al_elegir_herramienta("enemigo")
		"ini_tirar": _tirar_iniciativa()
		"ini_sig": _siguiente_turno()
		"ini_fin":
			datos["iniciativa"] = {"orden": [], "turno": 0, "ronda": 1}
			_enviar_iniciativa()
		"sel_todos":
			mesa.seleccionar_varios(mesa.fichas.keys())
		"sel_ninguna":
			mesa.seleccionar_varios([])
			mesa.seleccionar("")
		"sel_ocultar":
			for fid in _ids_seleccion():
				if datos["fichas"].has(fid):
					datos["fichas"][fid]["oculto"] = not bool(datos["fichas"][fid].get("oculto", false))
					mesa.actualizar_ficha(fid, datos["fichas"][fid])
					_enviar_ficha(fid)
			_aplicar_iniciativa()
		"sel_quitar":
			for fid in _ids_seleccion():
				_al_borrar(fid)
		"gizmo":
			_al_elegir_herramienta("gizmo")
			if not mesa.gizmo_disponible():
				_avisar("El gizmo no está disponible en esta versión.")
		"gz_mover", "gz_rotar", "gz_escalar":
			if mesa.herramienta != "gizmo":
				_al_elegir_herramienta("gizmo")
			mesa.gizmo_modo({"gz_mover": "mover", "gz_rotar": "rotar", "gz_escalar": "escalar"}[id])
		"cuadricula":
			mesa.ver_cuadricula = not mesa.ver_cuadricula
		"niebla":
			_al_accion("niebla_activar")
			if _barra_master:
				_barra_master.marcar_accion("niebla_activar", bool(datos["niebla"].get("activa", false)))
		"borrar_marcas": _al_accion("borrar_marcas")
		"pausa": _al_accion("pausa")
		"mov_libre":
			_al_accion("movimiento_libre")
		"forzar_camara": _al_accion("forzar_camara")
		"relampagos":
			_cambiar_ambiente(func(a: Dictionary) -> void: a["relampagos"] = not bool(a.get("relampagos", false)))
		"interior":
			_cambiar_ambiente(func(a: Dictionary) -> void: a["interior"] = not bool(a.get("interior", false)))
		"secreta": _al_accion("tirada_secreta")
		"ajustes_sonido":
			_abrir_ajustes("sonido")
		"mi_ficha": _al_pulsar_ficha(yo)
		"mirar_mi":
			if mesa.fichas.has(yo):
				mesa.mirar((mesa.fichas[yo] as Node).casilla)
		"modo_sencillo": Ajustes.poner("master", "modo_sencillo", not bool(Ajustes.valor("master", "modo_sencillo", true)))
		"mi_foto": _pedir_foto()
		"mi_foto_quitar": _guardar_foto("")
		"vent_cerrar": Ventana.cerrar_todas()
		"vent_barra": _barra_vent.alternar()


func _abrir_ajustes(pestana := "") -> void:
	var v: Ventana = _vs.get("ajustes")
	if v == null:
		return
	v.abrir()
	if pestana != "" and v.contenido != null and v.contenido.has_method("ir_a"):
		v.contenido.call("ir_a", pestana)


## Fichas elegidas: la selección múltiple o, si no hay, la que tiene el panel.
func _ids_seleccion() -> Array:
	if not mesa.multi.is_empty():
		return mesa.multi.duplicate()
	if mesa._sel != "":
		return [mesa._sel]
	return []


## El gizmo del master ha terminado de mover/girar/escalar un objeto, luz, imagen o muro: se guarda en los datos del mundo y se sincroniza.
func _al_gizmo_terminado(info: Dictionary) -> void:
	if not Sesion.es_master() or typeof(datos.get("mundo")) != TYPE_DICTIONARY:
		return
	var nodo: Node3D = info.get("nodo")
	if nodo == null or not is_instance_valid(nodo):
		return
	var tipo := str(info.get("tipo", ""))
	var lista: Array = datos["mundo"].get(tipo, [])
	var idx := -1
	if tipo == "muros":
		idx = int(info.get("indice", -1))
	else:
		for i in lista.size():
			if str(lista[i].get("uid", "")) == str(info.get("uid", "")):
				idx = i
				break
	if idx < 0 or idx >= lista.size():
		return
	var d: Dictionary = lista[idx]
	var p := nodo.position
	if tipo == "muros":
		var antes: Transform3D = info.get("antes", Transform3D.IDENTITY)
		var delta := p - antes.origin
		for k in ["a", "b"]:
			var q: Array = d.get(k, [0, 0])
			d[k] = [snappedf(float(q[0]) + delta.x, 0.01), snappedf(float(q[1]) + delta.z, 0.01)]
		mundo.actualizar_parte("muros")
	else:
		d["pos"] = [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]
		if tipo != "luces":
			d["rot"] = snappedf(fposmod(nodo.rotation_degrees.y, 360.0), 0.1)
		if tipo == "objetos":
			var re := nodo.rotation_degrees
			if absf(re.x) > 0.01 or absf(re.z) > 0.01 or d.has("rotx") or d.has("rotz"):
				d["rotx"] = snappedf(re.x, 0.01)
				d["rotz"] = snappedf(re.z, 0.01)
			var base := maxf(absf(nodo.scale.y), 0.01)
			d["esc"] = snappedf(base, 0.01)
			var ex := snappedf(nodo.scale.x / base, 0.001)
			var ez := snappedf(nodo.scale.z / base, 0.001)
			if absf(ex - 1.0) < 0.002 and absf(ez - 1.0) < 0.002:
				d.erase("esc3")
			else:
				d["esc3"] = [ex, 1.0, ez]
			_mover_luces_unidas(d)
		mundo.refrescar_item(tipo, idx)
	_al_cambiar_mundo(datos["mundo"])


## Un árbol o roca del bosque generado pasa a ser un objeto del mapa, ya elegido para moverlo.
func _al_elegir_planta(h: Dictionary) -> void:
	if not Sesion.es_master() or typeof(datos.get("mundo")) != TYPE_DICTIONARY:
		return
	var uid: String = mundo.nuevo_uid("o")
	var i: int = mundo.planta_a_objeto(h, uid)
	mesa.gizmo_elegir({"tipo": "objetos", "uid": uid, "indice": i})
	_al_cambiar_mundo(datos["mundo"])


func _al_borrar_objeto(uid: String) -> void:
	if not Sesion.es_master() or typeof(datos.get("mundo")) != TYPE_DICTIONARY:
		return
	if mundo.quitar_objeto(uid):
		_al_cambiar_mundo(datos["mundo"])


## Las luces unidas a un objeto (lámparas, velas: "padre" y "off") lo siguen cuando el gizmo lo mueve.
func _mover_luces_unidas(obj: Dictionary) -> void:
	var uid := str(obj.get("uid", ""))
	var luces: Array = datos["mundo"].get("luces", [])
	var po: Array = obj.get("pos", [0, 0, 0])
	var rot := Basis(Vector3.UP, deg_to_rad(float(obj.get("rot", 0.0))))
	for i in luces.size():
		var l: Dictionary = luces[i]
		if str(l.get("padre", "")) != uid:
			continue
		var of: Array = l.get("off", [0, 1.0, 0])
		var q := Vector3(float(po[0]), float(po[1]), float(po[2])) + rot * (Vector3(float(of[0]), float(of[1]), float(of[2])) * float(obj.get("esc", 1.0)))
		l["pos"] = [snappedf(q.x, 0.01), snappedf(q.y, 0.01), snappedf(q.z, 0.01)]
		mundo.refrescar_item("luces", i)


func _al_ficha_escalada(id: String, tam: float) -> void:
	if not datos["fichas"].has(id):
		return
	datos["fichas"][id]["tam"] = tam
	_enviar_ficha(id)
	_cambiado()
