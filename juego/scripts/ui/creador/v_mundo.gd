extends "res://scripts/ui/creador/base.gd"
## Ambiente, cielo y clima; fondo 2D con luz; luces libres. Parámetro `modo`: "ambiente" | "fondo2d" | "luces".
var modo: String = "ambiente"
var _ctl: Dictionary = {}
var _dlg: FileDialog


func _construir() -> void:
	match modo:
		"ambiente": _amb()
		"fondo2d": _fondo()
		"luces": _luces()
		"plantillas": _plantillas()
		"generador": _generador()


func _amb() -> void:
	add_child(seccion("Hora y ambiente"))
	var a: Dictionary = editor.datos["ambiente"]
	_ctl["hora"] = slider(0, 24, 0.25, float(a.get("hora", 18)), func(v: float) -> void: editor.set_prop("hora", v))
	add_child(fila("Hora", _ctl["hora"]))
	_ctl["niebla"] = slider(0, 1, 0.05, float(a.get("niebla", 0)), func(v: float) -> void: editor.set_prop("niebla", v))
	add_child(fila("Niebla", _ctl["niebla"]))
	add_child(check("Interior (oscuro, sin sol)", bool(a.get("interior", false)), func(v: bool) -> void: editor.set_prop("interior", v)))
	var pre: Array = [["", "Según la hora"]]
	for e: Variant in AmbienteScript.lista_preajustes():
		pre.append([str((e as Array)[0]) if e is Array else str((e as Dictionary).get("id", "")), str((e as Array)[1]) if e is Array else str((e as Dictionary).get("nombre", ""))])
	add_child(fila("Preajuste", opcion(pre, "", func(v: Variant) -> void:
		if str(v) != "": editor.aplicar_preajuste(str(v)))))
	add_child(boton("Quitar colores personalizados", func() -> void: editor.restablecer_cielo()))
	add_child(seccion("Cielo"))
	var cielos: Array = [["", "Automático"]]
	for c: Variant in Recursos.cielos():
		cielos.append([str((c as Dictionary).get("id", "")), str((c as Dictionary).get("nombre", ""))])
	_ctl["cielo"] = opcion(cielos, str(a.get("cielo", "")), func(v: Variant) -> void: editor.set_prop("cielo", str(v)))
	add_child(fila("Cielo", _ctl["cielo"]))
	add_child(boton("Subir imagen o HDRI...", func() -> void: _abrir_dlg(PackedStringArray(["*.hdr,*.exr,*.png,*.jpg,*.webp ; Imagen de cielo"]), func(r: String) -> void: editor.set_cielo_imagen(r))))
	add_child(boton("Quitar cielo propio", func() -> void: editor.set_cielo_imagen("")))
	add_child(seccion("Clima"))
	var cl: Array = [["despejado", "Despejado"], ["lluvia", "Lluvia"], ["nieve", "Nieve"], ["niebla", "Niebla"], ["tormenta", "Tormenta"]]
	_ctl["clima"] = opcion(cl, str(a.get("clima", "despejado")), func(v: Variant) -> void:
		if str(v) == "tormenta":
			editor.set_prop("clima", "lluvia")
			editor.set_prop("relampagos", true)
		else:
			editor.set_prop("clima", str(v))
			editor.set_prop("relampagos", false))
	add_child(fila("Clima", _ctl["clima"]))
	_musica_mapa(a)


## Música del mapa: datos["ambiente"]["musica"] (pista o "silencio"), ["volumen_musica"] (0 a 1) y ["fundido_musica"] (segundos).
func _musica_mapa(a: Dictionary) -> void:
	add_child(seccion("Música del mapa"))
	var pistas: Array = [["", "Predeterminada (hoguera)"], ["silencio", "Silencio"]]
	for p: String in Sonido.PISTAS:
		pistas.append([p, p.replace("_", " ").capitalize()])
	var o := opcion(pistas, str(a.get("musica", "")), func(v: Variant) -> void:
		if str(v) == "":
			editor.set_prop("musica", "")                                   # guarda el estado para deshacer
			(editor.datos["ambiente"] as Dictionary).erase("musica")     # sin clave = la predeterminada de la partida
			editor._emitir()
		else:
			editor.set_prop("musica", str(v))
		_oir(a))
	add_child(fila("Pista", o))
	var vol := slider(0, 1, 0.05, float(a.get("volumen_musica", 1.0)), func(v: float) -> void:
		editor.set_prop("volumen_musica", v)
		Sonido.musica(Sonido.pista_actual(), v, float(a.get("fundido_musica", 2.0))))
	add_child(fila("Volumen del mapa", vol, 120))
	var fun := slider(0, 6, 0.5, float(a.get("fundido_musica", 2.0)), func(v: float) -> void: editor.set_prop("fundido_musica", v))
	add_child(fila("Fundido (s)", fun, 120))
	var bs := HBoxContainer.new()
	bs.add_theme_constant_override("separation", 6)
	bs.add_child(boton("Escuchar", func() -> void: _oir(a, true)))
	bs.add_child(boton("Parar", func() -> void: Sonido.musica("silencio")))
	add_child(bs)


func _oir(a: Dictionary, forzar: bool = false) -> void:
	var m: Dictionary = editor.datos["ambiente"]
	var pista := str(m.get("musica", "hoguera"))
	if forzar or bool(AjustesCreador.v("snd_musica_editar")):
		AjustesCreador.aplicar_sonido()
		Sonido.musica(pista, float(m.get("volumen_musica", 1.0)), float(m.get("fundido_musica", 2.0)))


func _fondo() -> void:
	add_child(seccion("Fondo de la vista 2D"))
	var f: Dictionary = editor.fondo2d()
	_ctl["tipo"] = opcion([["ninguno", "Ninguno"], ["catalogo", "Catálogo"], ["subido", "Imagen subida"]], str(f.get("tipo", "ninguno")), func(v: Variant) -> void:
		if not _sync: editor.set_fondo2d(str(v), str(editor.fondo2d().get("ref", ""))))
	add_child(fila("Tipo", _ctl["tipo"]))
	editor.estado_cambiado.connect(refrescar)
	var ids: Array = []
	var d := DirAccess.open("res://arte")
	if d != null:
		for fn in d.get_files():
			if fn.get_extension() in ["webp", "png", "jpg"]:
				ids.append(["res://arte/" + fn, fn.get_basename()])
	add_child(fila("Fondo", opcion(ids, str(f.get("ref", "")), func(v: Variant) -> void: editor.set_fondo2d("catalogo", str(v)))))
	add_child(boton("Subir imagen...", func() -> void: _abrir_dlg(PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp ; Imagen"]), func(r: String) -> void: editor.set_fondo2d("subido", r))))
	add_child(check("Iluminado (las luces y la hora lo afectan)", bool(f.get("luz", true)), func(v: bool) -> void: editor.set_fondo2d_opcion("luz", v)))
	add_child(check("Mostrar también en 3D", bool(f.get("en_3d", false)), func(v: bool) -> void: editor.set_fondo2d_opcion("en_3d", v)))


func _luces() -> void:
	add_child(seccion("Luces libres"))
	add_child(boton("Puntual", func() -> void: editor.crear_luz("puntual")))
	add_child(boton("Foco", func() -> void: editor.crear_luz("foco")))
	add_child(boton("Ambiental", func() -> void: editor.crear_luz("ambiental")))
	add_child(etq("Color, intensidad, radio y parpadeo se editan en Propiedades. Las sombras solo se dibujan en calidad alta.", 14, true))
	add_child(fila("Nueva: color", color(Color.html(editor.p_luz_color), func(h: String) -> void: editor.p_luz_color = h)))
	add_child(fila("Nueva: intensidad", spin(0.05, 16, 0.05, editor.p_luz_energia, func(v: float) -> void: editor.p_luz_energia = v)))
	add_child(fila("Nueva: radio", spin(0.5, 80, 0.5, editor.p_luz_radio, func(v: float) -> void: editor.p_luz_radio = v)))
	add_child(check("Parpadeo", editor.p_luz_parpadeo, func(v: bool) -> void: editor.p_luz_parpadeo = v))


const AmbienteScript := preload("res://scripts/mundo/ambiente.gd")


func _abrir_dlg(filtros: PackedStringArray, cb: Callable) -> void:
	if _dlg == null:
		_dlg = FileDialog.new()
		_dlg.access = FileDialog.ACCESS_FILESYSTEM
		_dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_dlg.use_native_dialog = true
		add_child(_dlg)
	_dlg.filters = filtros
	for c in _dlg.file_selected.get_connections():
		_dlg.file_selected.disconnect(c["callable"])
	_dlg.file_selected.connect(cb)
	_dlg.popup_centered(Vector2i(700, 480))


func _plantillas() -> void:
	add_child(seccion("Plantillas rápidas"))
	var pl := [["taberna", "Taberna"], ["mazmorra", "Mazmorra pequeña"], ["casa", "Casa"], ["cueva", "Cueva"], ["torre", "Torre"], ["calle_aldea", "Calle de aldea"], ["plaza", "Plaza"]]
	var o := opcion(pl, "taberna", func(_v: Variant) -> void: pass)
	add_child(o)
	add_child(boton("Aplicar plantilla", func() -> void: editor.aplicar_plantilla(str(pl[o.selected][0]))))
	add_child(seccion("Edición"))
	add_child(fila("Encaje", opcion([[0.0, "Libre"], [0.25, "Un cuarto"], [0.5, "Media casilla"], [1.0, "Casilla entera"]], 0.5, func(v: Variant) -> void: editor.ajuste = float(v))))
	add_child(check("Luz del editor en 3D", true, func(v: bool) -> void:
		editor.luz_editor = v
		editor._poner_vista(editor.vista)))
	add_child(etq("Tab: 2D / 3D. Rueda: zoom. Botón central o derecho: mover la vista (en 3D el derecho gira). WASD mueve. Ctrl+Z / Ctrl+Y deshacer y rehacer, Ctrl+D duplicar, Supr borra.", 14, true))


# ------------------------------------------------------------------ generador
const TIPOS_GEN := [["continente", "Continente"], ["isla", "Isla"], ["archipielago", "Archipiélago"], ["valle", "Valle"], ["montanoso", "Montañoso"]]
var _g_semilla: SpinBox
var _g_tipo: OptionButton
var _g_tam: OptionButton
var _g_img: TextureRect
var _g_barra: ProgressBar
var _g_txt: Label
const GEN := preload("res://scripts/mundo/generador.gd")
var _g_gen: RefCounted = null


func _opciones_gen() -> Dictionary:
	var t := int(_g_tam.get_item_metadata(_g_tam.selected))
	return {"ancho": t, "alto": t, "tipo": str(_g_tipo.get_item_metadata(_g_tipo.selected))}


func _generador() -> void:
	add_child(seccion("Generador de mundos"))
	_g_semilla = spin(0, 999999999, 1, randi() % 100000, func(_v: float) -> void: _g_previa())
	var dado := boton("Dado", func() -> void:
		_g_semilla.value = randi() % 1000000
		_g_previa())
	var fs := HBoxContainer.new()
	_g_semilla.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fs.add_child(_g_semilla)
	fs.add_child(dado)
	add_child(fila("Semilla", fs))
	_g_tipo = opcion(TIPOS_GEN, "continente", func(_v: Variant) -> void: _g_previa())
	add_child(fila("Tipo", _g_tipo))
	_g_tam = opcion([[128, "128 x 128"], [256, "256 x 256"], [512, "512 x 512"]], 128, func(_v: Variant) -> void: _g_previa())
	add_child(fila("Tamaño", _g_tam))
	_g_img = TextureRect.new()
	_g_img.custom_minimum_size = Vector2(256, 256)
	_g_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_g_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(_g_img)
	_g_barra = ProgressBar.new()
	_g_barra.visible = false
	add_child(_g_barra)
	_g_txt = etq("", 14, true)
	add_child(_g_txt)
	add_child(boton("Generar y aplicar al mapa", _g_generar))
	_g_previa()


func _g_previa() -> void:
	if _g_img == null:
		return
	var op := _opciones_gen()
	op["ancho"] = mini(int(op["ancho"]), 256)  ## la previa siempre es barata
	var im: Image = GEN.vista_previa(int(_g_semilla.value), op, 256)
	if im != null:
		_g_img.texture = ImageTexture.create_from_image(im)


func _g_generar() -> void:
	if _g_gen != null:
		return
	var op := _opciones_gen()
	op["semilla"] = int(_g_semilla.value)
	_g_barra.visible = true
	_g_barra.value = 0
	_g_gen = GEN.new()
	_g_gen.progreso.connect(func(fr: float, t: String) -> void:
		_g_barra.value = fr * 100.0
		_g_txt.text = t)
	_g_gen.terminado.connect(func(res: Dictionary) -> void:
		_g_gen = null
		_g_barra.visible = false
		if res.is_empty() or not res.has("terreno"):
			_g_txt.text = "No se ha podido generar el mundo."
			return
		editor.cambiar_tamano(int(op["ancho"]), int(op["alto"]))
		editor.aplicar_generado(res)
		_g_txt.text = "Mundo «%s» aplicado." % str(res.get("nombre", "")))
	_g_gen.generar_async(int(op["semilla"]), op)


func refrescar() -> void:
	if modo == "fondo2d" and _ctl.has("tipo") and editor != null:
		_sync = true
		poner_opcion(_ctl["tipo"], str(editor.fondo2d().get("tipo", "ninguno")))
		_sync = false
