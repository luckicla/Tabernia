extends "res://scripts/ui/creador/base.gd"
## Contenido de la ventana "Cielo y clima": galería de cielos con miniatura (los preajustes y los panorámicos del paquete),
## hora del día, clima, tipo de espacio y niebla. Se usa igual en la partida y en el creador.
## Uso: var c := VentanaCielo.new(); c.configurar(leer, poner)
##   leer: Callable() -> Dictionary (el ambiente actual).   poner: Callable(cambios: Dictionary, quitar: Array) (aplica al momento y sincroniza).
## Las miniaturas de los preajustes se pintan UNA vez con el propio motor del cielo en un SubViewport pequeño y se guardan en `_cache`.

const AmbienteScript := preload("res://scripts/mundo/ambiente.gd")
const MINI := Vector2i(160, 90)

static var _cache: Dictionary = {}       ## id de preajuste o de espacio -> ImageTexture
static var _generando: bool = false

var leer: Callable = Callable()
var poner: Callable = Callable()
var _botones_cielo: Dictionary = {}      ## clave -> Button
var _botones_clima: Dictionary = {}
var _botones_espacio: Dictionary = {}
var _hora: HSlider = null
var _niebla: HSlider = null
var _etq_hora: Label = null


func configurar(p_leer: Callable, p_poner: Callable) -> void:
	leer = p_leer
	poner = p_poner
	_construir()
	refrescar()
	_pintar_miniaturas.call_deferred()


func vincular(_ed: Node) -> void:
	pass


func _amb() -> Dictionary:
	return leer.call() if leer.is_valid() else {}


func _aplicar(cambios: Dictionary, quitar: Array = []) -> void:
	if poner.is_valid():
		poner.call(cambios, quitar)
	refrescar()


# ------------------------------------------------------------------ construcción
func _construir() -> void:
	add_theme_constant_override("separation", 8)
	add_child(seccion("Cielo"))
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(g)
	g.add_child(_tarjeta_cielo("auto", "Según la hora", null))
	for e: Variant in AmbienteScript.lista_preajustes():
		var id := str((e as Array)[0])
		g.add_child(_tarjeta_cielo("pre:" + id, str((e as Array)[1]), _cache.get(id)))
	var rec: Node = get_node_or_null("/root/Recursos")
	if rec != null and rec.has_method("cielos"):
		for c: Variant in rec.call("cielos"):
			var cid := str((c as Dictionary).get("id", ""))
			var mini: Texture2D = rec.call("miniatura", cid) if rec.has_method("miniatura") else null
			g.add_child(_tarjeta_cielo("rec:" + cid, str((c as Dictionary).get("nombre", cid)), mini))
	add_child(seccion("Hora del día"))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	add_child(h)
	for e: Array in [["Amanecer", 6.0], ["Mediodía", 12.0], ["Atardecer", 18.0], ["Noche", 22.0]]:
		var b := boton(str(e[0]), func() -> void: _aplicar({"hora": float(e[1])}))
		h.add_child(b)
	_hora = slider(0.0, 24.0, 0.25, float(_amb().get("hora", 12.0)), func(v: float) -> void:
		_aplicar({"hora": v}))
	_etq_hora = Label.new()
	_etq_hora.custom_minimum_size.x = 56
	var fh := HBoxContainer.new()
	var lh := Label.new()
	lh.text = "Hora"
	lh.custom_minimum_size.x = 64
	fh.add_child(lh)
	_hora.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fh.add_child(_hora)
	fh.add_child(_etq_hora)
	add_child(fh)
	add_child(seccion("Clima"))
	var gc := GridContainer.new()
	gc.columns = 3
	gc.add_theme_constant_override("h_separation", 6)
	gc.add_theme_constant_override("v_separation", 6)
	add_child(gc)
	for e: Array in AmbienteScript.CLIMAS_UI:
		var cid2 := str(e[0])
		var b2 := boton(str(e[1]), func() -> void: _poner_clima(cid2))
		b2.toggle_mode = true
		b2.custom_minimum_size = Vector2(0, 34)
		gc.add_child(b2)
		_botones_clima[cid2] = b2
	_niebla = slider(0.0, 1.0, 0.05, float(_amb().get("niebla", 0.0)), func(v: float) -> void:
		_aplicar({"niebla": v}))
	add_child(fila("Niebla", _niebla, 64))
	add_child(seccion("Tipo de espacio"))
	var ge := GridContainer.new()
	ge.columns = 3
	ge.add_theme_constant_override("h_separation", 6)
	ge.add_theme_constant_override("v_separation", 6)
	add_child(ge)
	for e: Array in AmbienteScript.ESPACIOS:
		var eid := str(e[0])
		var b3 := boton(str(e[1]), func() -> void: _poner_espacio(eid))
		b3.toggle_mode = true
		b3.custom_minimum_size = Vector2(0, 34)
		ge.add_child(b3)
		_botones_espacio[eid] = b3
	add_child(etq("Los cambios se aplican al momento y los ven todos los jugadores.", 14, true))


func _tarjeta_cielo(clave: String, nombre: String, tex: Texture2D) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.text = nombre
	b.tooltip_text = nombre
	b.icon = tex
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.add_theme_constant_override("icon_max_width", 112)
	b.add_theme_constant_override("h_separation", 0)
	b.add_theme_font_size_override("font_size", 13)
	b.custom_minimum_size = Vector2(118, 84)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.pressed.connect(func() -> void: _elegir_cielo(clave))
	_botones_cielo[clave] = b
	return b


# ------------------------------------------------------------------ acciones
func _elegir_cielo(clave: String) -> void:
	if clave == "auto":
		_aplicar({"cielo": "", "preajuste": ""}, AmbienteScript.CLAVES_NUEVAS + ["cielo_imagen", "cielo_rot", "cielo_energia"])
	elif clave.begins_with("pre:"):
		var v: Dictionary = AmbienteScript.preajuste(clave.substr(4))
		var cambios := v.duplicate()
		cambios["preajuste"] = clave.substr(4)
		cambios["cielo"] = ""
		cambios["interior"] = false
		cambios["espacio"] = "exterior"
		_aplicar(cambios)
	elif clave.begins_with("rec:"):
		var cid := clave.substr(4)
		var hora := -1.0
		var rec: Node = get_node_or_null("/root/Recursos")
		if rec != null:
			for e: Variant in rec.call("cielos"):
				if str((e as Dictionary).get("id", "")) == cid:
					hora = float((e as Dictionary).get("hora", -1.0))
		var cambios2 := {"cielo": cid, "preajuste": "", "interior": false, "espacio": "exterior"}
		if hora >= 0.0:
			cambios2["hora"] = hora
		_aplicar(cambios2, AmbienteScript.CLAVES_NUEVAS)   # con colores propios el cielo sale del shader, no del panorama


func _poner_clima(id: String) -> void:
	var a := _amb()
	var quitar: Array = []
	if str(a.get("clima", "")) == "arena" and id != "arena":
		quitar.append("color_niebla")
	if id == "despejado":
		quitar.append("nieve_suelo")
	_aplicar(AmbienteScript.valores_clima(id), quitar)


func _poner_espacio(id: String) -> void:
	var quitar: Array = []
	var a := _amb()
	if str(a.get("espacio", "exterior")) in ["cueva", "subterraneo"] or id == "exterior":
		quitar = ["color_ambiente", "color_niebla"]
	if id == "exterior" and str(a.get("espacio", "")) in ["astral", "abismo", "feerico"]:
		quitar = AmbienteScript.CLAVES_NUEVAS
	_aplicar(AmbienteScript.valores_espacio(id), quitar)


## Marca lo que está activo y pone los controles al día con el ambiente.
func refrescar() -> void:
	if leer == null or not leer.is_valid() or _hora == null:
		return
	var a := _amb()
	_sync = true
	_hora.value = float(a.get("hora", 12.0))
	_niebla.value = float(a.get("niebla", 0.0))
	var hh := float(a.get("hora", 12.0))
	_etq_hora.text = "%02d:%02d" % [int(hh), int(fposmod(hh, 1.0) * 60.0)]
	var activo_cielo := "auto"
	if str(a.get("cielo", "")) != "":
		activo_cielo = "rec:" + str(a.get("cielo", ""))
	elif str(a.get("preajuste", "")) != "":
		activo_cielo = "pre:" + str(a.get("preajuste", ""))
	elif AmbienteScript.es_personalizado(a):
		activo_cielo = ""
	for k: String in _botones_cielo:
		(_botones_cielo[k] as Button).set_pressed_no_signal(k == activo_cielo)
	var cu := AmbienteScript.clima_ui(a)
	for k: String in _botones_clima:
		(_botones_clima[k] as Button).set_pressed_no_signal(k == cu)
	var esp := str(a.get("espacio", ""))
	if esp == "":
		esp = "interior" if bool(a.get("interior", false)) else "exterior"
	for k: String in _botones_espacio:
		(_botones_espacio[k] as Button).set_pressed_no_signal(k == esp)
	_sync = false


# ------------------------------------------------------------------ miniaturas
## Pinta una vez las miniaturas de los preajustes (y las guarda en la caché estática). En "headless" no hay render: se quedan sin imagen.
func _pintar_miniaturas() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var pendientes: Array = []
	for e: Variant in AmbienteScript.lista_preajustes():
		if not _cache.has(str((e as Array)[0])):
			pendientes.append(str((e as Array)[0]))
	if pendientes.is_empty():
		_poner_caches()
		return
	if _generando:
		return
	_generando = true
	var sv := SubViewport.new()
	sv.size = MINI
	sv.own_world_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var env := Environment.new()
	var we := WorldEnvironment.new()
	we.environment = env
	sv.add_child(we)
	var sol := DirectionalLight3D.new()
	sv.add_child(sol)
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.rotation_degrees = Vector3(14.0, 0.0, 0.0)
	cam.current = true
	sv.add_child(cam)
	var amb: Node3D = AmbienteScript.new()
	sv.add_child(amb)
	amb.call("configurar", sol, env)
	amb.set("calidad_forzada", "media")
	add_child(sv)
	for id: String in pendientes:
		if not is_inside_tree():
			break
		var v: Dictionary = AmbienteScript.preajuste(id).duplicate()
		v["particulas"] = false
		amb.call("aplicar", v, true)
		for _i in 3:
			await RenderingServer.frame_post_draw
		var img: Image = sv.get_texture().get_image()
		if img != null and not img.is_empty():
			_cache[id] = ImageTexture.create_from_image(img)
	sv.queue_free()
	_generando = false
	if is_inside_tree():
		_poner_caches()


func _poner_caches() -> void:
	for k: String in _botones_cielo:
		if k.begins_with("pre:") and _cache.has(k.substr(4)):
			(_botones_cielo[k] as Button).icon = _cache[k.substr(4)]
