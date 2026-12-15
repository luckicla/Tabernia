extends "res://scripts/ui/creador/base.gd"
## Propiedades de lo seleccionado (una o varias cosas). Los cambios se aplican a toda la selección del mismo tipo.

var _caja: VBoxContainer
var _ctl: Dictionary = {}
var _clave: String = ""
var _resumen: Label


func _construir() -> void:
	_resumen = etq("", 15, true)
	add_child(_resumen)
	_caja = VBoxContainer.new()
	_caja.add_theme_constant_override("separation", 6)
	add_child(_caja)
	editor.estado_cambiado.connect(refrescar)


func refrescar() -> void:
	if editor == null or _caja == null:
		return
	var n: int = editor.num_seleccion()
	var clave: String = "%s:%d:%d" % [editor.sel_tipo, editor.sel_i, n]
	if editor.sel_dict().is_empty():
		clave = ""
	_sync = true
	if clave != _clave:
		_clave = clave
		for h in _caja.get_children():
			_caja.remove_child(h)
			h.queue_free()
		_ctl.clear()
		if clave == "":
			_caja.add_child(etq("Nada seleccionado. Haz clic en un objeto, luz o muro; Ctrl o Mayús + clic suma; arrastrar en vacío hace un rectángulo.", 15, true))
		else:
			_construir_props(str(editor.sel_tipo))
	_resumen.text = "" if n <= 1 else "%d elementos seleccionados." % n
	for k: String in _ctl:
		var c: Control = _ctl[k]
		var v: Variant = editor.get_prop(k)
		if v == null:
			continue
		if c is SpinBox:
			(c as SpinBox).set_value_no_signal(float(v))
		elif c is CheckBox:
			(c as CheckBox).set_pressed_no_signal(bool(v))
		elif c is ColorPickerButton:
			(c as ColorPickerButton).color = Color.html(str(v))
		elif c is OptionButton:
			poner_opcion(c as OptionButton, v)
	_sync = false


func _num(k: String, t: String, mn: float, mx: float, st: float) -> void:
	var s := spin(mn, mx, st, 0.0, func(v: float) -> void: editor.set_prop(k, v))
	_ctl[k] = s
	_caja.add_child(fila(t, s))


func _chk(k: String, t: String) -> void:
	var c := check(t, false, func(v: bool) -> void: editor.set_prop(k, v))
	_ctl[k] = c
	_caja.add_child(c)


func _opc(k: String, t: String, items: Array) -> void:
	var o := opcion(items, "", func(v: Variant) -> void: editor.set_prop(k, v))
	_ctl[k] = o
	_caja.add_child(fila(t, o))


func _col(k: String, t: String) -> void:
	var c := color(Color.WHITE, func(h: String) -> void: editor.set_prop(k, h))
	_ctl[k] = c
	_caja.add_child(fila(t, c))


func _construir_props(tipo: String) -> void:
	match tipo:
		"objetos":
			_caja.add_child(seccion("Objeto: " + str(editor.get_prop("modelo"))))
			_num("px", "Posición X", -4096, 4096, 0.05)
			_num("y", "Altura", -50, 400, 0.05)
			_num("pz", "Posición Z", -4096, 4096, 0.05)
			_num("rot", "Giro (Y)", 0, 360, 5)
			_num("rotx", "Giro X", -180, 180, 5)
			_num("rotz", "Giro Z", -180, 180, 5)
			_num("esc", "Escala", 0.05, 20, 0.05)
			_num("esc3x", "Ancho (x)", 0.05, 20, 0.05)
			_num("esc3z", "Fondo (z)", 0.05, 20, 0.05)
			_chk("oculto", "Oculto a los jugadores")
		"imagenes":
			_caja.add_child(seccion("Imagen"))
			_opc("modo", "Como", [["suelo", "Suelo"], ["cartel", "Cartel"], ["standee", "Standee"]])
			_num("ancho", "Ancho", 0.2, 60, 0.1)
			_num("alto", "Alto (0 = auto)", 0, 60, 0.1)
			_num("rot", "Giro", 0, 360, 5)
			_num("y", "Altura", -50, 400, 0.1)
		"luces":
			_caja.add_child(seccion("Luz"))
			_opc("tipo", "Tipo", [["puntual", "Puntual"], ["foco", "Foco"], ["ambiental", "Ambiental"]])
			_col("color", "Color")
			_num("energia", "Intensidad", 0.05, 16, 0.05)
			_num("radio", "Radio", 0.5, 80, 0.5)
			_num("y", "Altura", -50, 400, 0.1)
			_num("incl", "Inclinación del foco", -180, 0, 5)
			_num("angulo", "Apertura del foco", 10, 80, 5)
			_chk("sombras", "Sombras (solo calidad alta)")
			_chk("parpadeo", "Parpadeo de antorcha")
		"muros":
			_caja.add_child(seccion("Muro"))
			var mats: Array = []
			for e: Variant in editor.mundo.catalogo_materiales("muro"):
				mats.append([str((e as Dictionary).get("id", "")), str((e as Dictionary).get("nombre", ""))])
			_opc("mat", "Material", mats)
			_num("alto", "Alto (m)", 0.5, 20, 0.25)
			_num("grosor", "Grosor (m)", 0.1, 3, 0.05)
		"huecos":
			_caja.add_child(seccion("Hueco"))
			_opc("tipo", "Tipo", preload("res://scripts/mundo/mundo.gd").tipos_hueco())
			_num("ancho", "Ancho (m)", 0.3, 8, 0.1)
			_num("alto", "Alto (m)", 0.3, 8, 0.1)
			_num("zocalo", "Altura del borde inferior (m)", 0, 6, 0.1)
			_chk("abierta", "Abierta (clic del master)")
		"lagos":
			_caja.add_child(seccion("Lago"))
			_num("r", "Radio", 0.5, 400, 0.5)
			_num("y", "Nivel del agua", -50, 400, 0.05)
			_col("color", "Color")
		"zonas_niebla":
			_caja.add_child(seccion("Zona de niebla"))
			_num("r", "Radio", 0.5, 400, 0.5)
			_num("alto", "Alto", 0.3, 100, 0.25)
			_num("densidad", "Densidad", 0.05, 1, 0.05)
			_col("color", "Color")
