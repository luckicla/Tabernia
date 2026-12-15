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

const COLORES := ["9cc79a", "e0a95a", "8fb6e0", "c06ad8", "e07a6a", "d8c59c", "6ad8c4", "e9c477"]

var mesa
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


func _ready() -> void:
	_dados_re.compile("^(?:/r)?(\\d*)d(\\d+)([+-]\\d+)?$")
	RenderingServer.set_default_clear_color(Color("1a110a"))
	DisplayServer.window_set_title("Tabernia")
	if not Sesion.valida:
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
	mesa.ficha_encima.connect(_al_pasar)
	mesa.ficha_pulsada.connect(_al_pulsar_ficha)
	mesa.casilla_pulsada.connect(_al_pulsar_casilla)
	mesa.marca_creada.connect(_al_crear_marca)
	mesa.ping_creado.connect(_al_crear_ping)
	mesa.niebla_cambiada.connect(_al_cambiar_niebla)
	mesa.herramienta_cambiada.connect(func(h: String) -> void: if _barra_master: _barra_master.elegir(h))
	_crear_interfaz()
	tr = TiempoReal.new()
	add_child(tr)
	tr.recibido.connect(_al_recibir)
	tr.estado_cambiado.connect(_al_estado)
	tr.conectar("mesa-" + str(Sesion.campana.get("id", "")))
	_apuntar("[i]Te sientas a la mesa de %s.[/i]" % _esc(Sesion.campana.get("nombre", "")))
	await _cargar()
	tr.enviar("hola", {"quien": Sesion.usuario.get("nombre", "")})
	if OS.get_cmdline_user_args().has("--captura"):
		for i in 90:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("/tmp/partida.png")
		get_tree().quit()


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


func _cargar() -> void:
	var cid := str(Sesion.campana.get("id", ""))
	var d := {}
	var esc = await Sesion.leer("tab_escenas?campana=eq.%s&select=id,nombre,datos&order=actualizado.asc&limit=1" % cid)
	if typeof(esc) == TYPE_ARRAY and esc.size() > 0:
		escena_id = str(esc[0].get("id", ""))
		if typeof(esc[0].get("datos")) == TYPE_DICTIONARY:
			d = esc[0]["datos"]
	datos = _migrar(d)
	var miembros = await Sesion.leer("tab_miembros?campana=eq.%s&select=usuario,rol" % cid)
	if typeof(miembros) != TYPE_ARRAY:
		_apuntar("[color=#e07a6a]No he podido cargar la mesa. Comprueba la conexión.[/color]")
		return
	var ids := PackedStringArray()
	for m in miembros:
		ids.append(str(m["usuario"]))
	var ps = await Sesion.leer("tab_perfiles?id=in.(%s)&select=id,nombre,avatar_url" % ",".join(ids))
	if typeof(ps) == TYPE_ARRAY:
		for p in ps:
			perfiles[str(p["id"])] = p
	# Cada jugador tiene su ficha; se crea si no estaba.
	var i := 0
	var jugadores := 0
	for m in miembros:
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
	_aplicar_todo()
	if jugadores == 0:
		_apuntar("[i]Aún no hay jugadores en esta campaña. Invítalos desde el launcher.[/i]")


func _aplicar_todo() -> void:
	var fondo: Texture2D = load(str(datos["fondo"])) if str(datos["fondo"]).begins_with("res://") else load(FONDO_TABERNA)
	mesa.configurar(datos["ancho"], datos["alto"], fondo)
	for id in datos["fichas"]:
		_poner_ficha(id)
	mesa.borrar_marcas()
	for dib in datos["dibujos"]:
		mesa.poner_marca(dib)
	_aplicar_niebla()
	_aplicar_iniciativa()


func _poner_ficha(id: String) -> void:
	var f: Dictionary = datos["fichas"][id]
	mesa.poner_ficha(id, f)
	var img := str(f.get("imagen", ""))
	if img.begins_with("http"):
		_cargar_imagen(id, img)
	elif img.begins_with("res://"):
		mesa.textura_ficha(id, load(img))
	else:
		mesa.textura_ficha(id, load("res://arte/ui/ui_emblema.webp"))


func _cargar_imagen(id: String, url: String) -> void:
	var t := await Sesion.imagen(url)
	if t and datos["fichas"].has(id):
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


# ------------------------------------------------------------------ guardado (solo master)
func _cambiado() -> void:
	_sucio = true


func _process(delta: float) -> void:
	if _info and _info.visible:
		_info.position = get_viewport().get_mouse_position() + Vector2(18, 18)
	_guardado += delta
	if _sucio and _guardado > 2.0:
		_guardar()


func _guardar() -> void:
	_sucio = false
	_guardado = 0.0
	if Sesion.es_master() and escena_id != "":
		await Sesion.rpc_sb("tab_guardar_escena", {"p_escena": escena_id, "p_datos": datos})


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
	tr.enviar("mover", {"id": id, "x": c.x, "y": c.y})
	if Sesion.es_master():
		_cambiado()
	elif escena_id != "":
		Sesion.rpc_sb("tab_mover_ficha", {"p_escena": escena_id, "p_ficha": id, "p_x": c.x, "p_y": c.y})


func _al_pulsar_ficha(id: String) -> void:
	if not datos["fichas"].has(id):
		return
	mesa.seleccionar(id)
	Sonido.tocar("pergamino", 0.6)
	_panel.mostrar(id, datos["fichas"][id], Sesion.es_master())


func _al_pulsar_casilla(c: Vector2i, _boton: int) -> void:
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


func _al_crear_marca(d: Dictionary) -> void:
	d["autor"] = yo
	Sonido.tocar("dibujo", 0.6)
	datos["dibujos"].append(d)
	tr.enviar("marca", {"dibujo": d})
	_cambiado()


func _al_crear_ping(c: Vector2) -> void:
	var color := "#c9a56a"
	if datos["fichas"].has(yo):
		color = str(datos["fichas"][yo].get("color", color))
	mesa.mostrar_ping(c, Color(color))
	Sonido.tocar("ping")
	tr.enviar("ping", {"x": c.x, "y": c.y, "color": color, "quien": Sesion.usuario.get("nombre", "")})


func _al_cambiar_niebla(reveladas: PackedByteArray) -> void:
	datos["niebla"]["reveladas"] = Marshalls.raw_to_base64(reveladas)
	tr.enviar("niebla", datos["niebla"])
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
	if not f.get("estados", []).is_empty():
		t += "\n" + ", ".join(PackedStringArray(f.get("estados", [])))
	_info_texto.text = t
	_info.visible = true


# ------------------------------------------------------------------ panel de ficha
func _enviar_ficha(id: String) -> void:
	tr.enviar("ficha", {"id": id, "datos": datos["fichas"][id]})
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
		tr.enviar("tirada", {"texto": texto})


func _al_borrar(id: String) -> void:
	if not Sesion.es_master() or str(datos["fichas"].get(id, {}).get("tipo", "")) == "pj":
		return
	datos["fichas"].erase(id)
	mesa.quitar_ficha(id)
	_panel.ocultar()
	datos["iniciativa"]["orden"] = datos["iniciativa"]["orden"].filter(func(e): return str(e.get("id", "")) != id)
	tr.enviar("quitar", {"id": id})
	_enviar_iniciativa()


# ------------------------------------------------------------------ iniciativa
func _enviar_iniciativa() -> void:
	_aplicar_iniciativa()
	tr.enviar("iniciativa", datos["iniciativa"])
	_cambiado()


func _tirar_iniciativa() -> void:
	var orden: Array = []
	for id in datos["fichas"]:
		orden.append({"id": id, "valor": randi_range(1, 20)})
	orden.sort_custom(func(a, b): return a["valor"] > b["valor"])
	datos["iniciativa"] = {"orden": orden, "turno": 0, "ronda": 1}
	_registrar("[i]Se tira la iniciativa. Empieza el combate.[/i]", {})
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
			tr.enviar("niebla", datos["niebla"])
			_cambiado()
		"borrar_marcas":
			datos["dibujos"] = []
			mesa.borrar_marcas()
			tr.enviar("borrar_marcas", {})
			_cambiado()
		"tirada_secreta":
			_secreta = not _secreta
			_apuntar("[i]Tiradas secretas %s.[/i]" % ("activadas: solo las ves tú" if _secreta else "desactivadas"))
		"forzar_camara":
			var c: Vector2 = mesa.centro_vista() if mesa.has_method("centro_vista") else Vector2(datos["ancho"] / 2.0, datos["alto"] / 2.0)
			tr.enviar("camara", {"modo": mesa.modo, "x": c.x, "y": c.y})
			_apuntar("[i]Los jugadores miran donde tú.[/i]")
		"pausa":
			_pausa.visible = not _pausa.visible
			tr.enviar("pausa", {"activa": _pausa.visible})


# ------------------------------------------------------------------ tiempo real
func _al_recibir(evento: String, d: Dictionary) -> void:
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
		"ficha":
			var id := str(d.get("id", ""))
			var f = d.get("datos", {})
			if typeof(f) != TYPE_DICTIONARY:
				return
			var nueva: bool = not datos["fichas"].has(id)
			datos["fichas"][id] = f
			if nueva:
				_poner_ficha(id)
			else:
				mesa.actualizar_ficha(id, f)
			_aplicar_iniciativa()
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
		"estado":
			# El master manda la escena completa a quien acaba de entrar.
			if not Sesion.es_master() and typeof(d.get("datos")) == TYPE_DICTIONARY:
				datos = _migrar(d["datos"])
				_aplicar_todo()
		"tirada":
			Sonido.tocar("dado")
			_apuntar(str(d.get("texto", "")))
		"chat":
			_apuntar("[b]%s:[/b] %s" % [_esc(d.get("quien", "")), _esc(d.get("texto", ""))])
		"hola":
			_apuntar("[i]%s se ha sentado a la mesa.[/i]" % _esc(d.get("quien", "")))
			if Sesion.es_master() and not datos.is_empty():
				tr.enviar("estado", {"datos": datos})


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
		elif tiradas[0] == 1:
			color = "#e07a6a"
	Sonido.tocar("dado")
	var secreta := _secreta and Sesion.es_master()
	var texto := "%s[b]%s[/b] tira %s: [color=%s][b]%d[/b][/color]%s" % ["[i](secreta)[/i] " if secreta else "", _esc(Sesion.usuario.get("nombre", "")), expr, color, total, detalle]
	_apuntar(texto)
	if not secreta:
		tr.enviar("tirada", {"texto": texto})


func _al_escribir(t: String) -> void:
	t = t.strip_edges()
	if t == "":
		return
	var m := _dados_re.search(t.to_lower().replace(" ", ""))
	if m:
		var n := int(m.get_string(1)) if m.get_string(1) != "" else 1
		var s := int(m.get_string(3)) if m.get_string(3) != "" else 0
		_tirar(n, int(m.get_string(2)), s)
		return
	_apuntar("[b]%s:[/b] %s" % [_esc(Sesion.usuario.get("nombre", "")), _esc(t)])
	tr.enviar("chat", {"quien": Sesion.usuario.get("nombre", ""), "texto": t})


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

	if Sesion.es_master():
		_barra_master = BarraMaster.new()
		raiz.add_child(_barra_master)
		_barra_master.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		_barra_master.position = Vector2(12, 12)
		_barra_master.herramienta_elegida.connect(_al_elegir_herramienta)
		_barra_master.accion.connect(_al_accion)

	_barra_camara = BarraCamara.new()
	raiz.add_child(_barra_camara)
	_barra_camara.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_barra_camara.position.x -= 12
	_barra_camara.position.y = 12
	_barra_camara.modo_elegido.connect(func(m: String) -> void: mesa.modo_camara(m))

	_iniciativa = Iniciativa.new()
	_iniciativa.es_master = Sesion.es_master()
	raiz.add_child(_iniciativa)
	_iniciativa.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_iniciativa.position.x = 84 if Sesion.es_master() else 12
	_iniciativa.siguiente.connect(func() -> void: if Sesion.es_master(): _siguiente_turno())
	_iniciativa.tirar_todos.connect(func() -> void: if Sesion.es_master(): _tirar_iniciativa())
	_iniciativa.quitar.connect(func(id: String) -> void: if Sesion.es_master(): _quitar_de_iniciativa(id))
	_iniciativa.ordenar.connect(func(o: Array) -> void: if Sesion.es_master(): _ordenar_iniciativa(o))

	_cronica = Cronica.new()
	raiz.add_child(_cronica)
	_cronica.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_cronica.position -= Vector2(12, 12)
	_cronica.escrito.connect(_al_escribir)

	_panel = PanelFicha.new()
	raiz.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_panel.position.x -= 12
	_panel.cambiado.connect(_al_cambiar_panel)
	_panel.dano.connect(_al_danar)
	_panel.curar.connect(_al_curar)
	_panel.borrar.connect(_al_borrar)
	_panel.ocultar()

	_estado = Label.new()
	_estado.text = "Conectando..."
	raiz.add_child(_estado)
	_estado.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_estado.position += Vector2(12, -30)

	_info = PanelContainer.new()
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info.visible = false
	_info_texto = Label.new()
	_info.add_child(_info_texto)
	raiz.add_child(_info)

	_pausa = Label.new()
	_pausa.text = "El master ha pausado la partida"
	_pausa.add_theme_font_size_override("font_size", 34)
	_pausa.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pausa.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_pausa.position.y = 70
	_pausa.visible = false
	raiz.add_child(_pausa)
