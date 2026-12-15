extends PanelContainer
## Panel de preparación del master: pestañas Escenas, Encuentros, Momentos y Notas. Sin red: solo señales.
## Se enlaza con los datos de la escena que se ve (vincular) y con la lista de escenas (poner_escenas).
## Ver PLAN.md, sección "API de preparación".

const Prep := preload("res://scripts/preparacion.gd")

## Escenas
signal escena_nueva(nombre: String)
signal escena_duplicada(id: String)
signal escena_renombrada(id: String, nombre: String)
signal escena_borrada(id: String)
signal escenas_ordenadas(ids: Array)
signal escena_previsualizar(id: String)   ## "" = volver a la escena activa
signal escena_activar(id: String)         ## "Llevar al grupo aquí"
## Datos y mesa
signal cambiado()                         ## se ha modificado `datos` (main: marcar para guardar)
signal eventos(lista: Array)              ## eventos que main debe aplicar en local y mandar por el canal
signal fantasmas_cambiados(fantasmas: Dictionary)   ## {id: ficha} fichas translúcidas que la mesa debe mostrar ({} = ninguna)
signal modo_colocar(encuentro_id: String, ficha_id: String)   ## main: la próxima casilla pulsada va a casilla_pulsada(c)
signal cerrado()

const ESTADOS_COND := [
	["agarrado", "Agarrado"], ["apresado", "Apresado"], ["asustado", "Asustado"], ["aturdido", "Aturdido"],
	["cegado", "Cegado"], ["derribado", "Derribado"], ["encantado", "Encantado"], ["envenenado", "Envenenado"],
	["ensordecido", "Ensordecido"], ["incapacitado", "Incapacitado"], ["inconsciente", "Inconsciente"],
	["invisible", "Invisible"], ["paralizado", "Paralizado"], ["petrificado", "Petrificado"],
]
const PESTANAS := [["Escenas", "mapa"], ["Encuentros", "encuentro"], ["Momentos", "efecto"], ["Notas", "libreta"]]
const SONIDOS := ["rugido", "critico", "pifia", "hechizo", "muerte", "moneda", "abrir", "escudo", "metal"]
const MARGEN := 12

var datos: Dictionary = {}
var nombre_master := "El master"
var previsualizando := false

var _escenas: Array = []
var _sel_escena := ""
var _viendo := ""
var _pestana := 0
var _sel_enc := ""
var _sel_ficha := ""
var _col_enc := ""
var _col_ficha := ""
var _abierto := false
var _cargando := false

var _botones_pestana: Array[Button] = []
var _contenido: Array[VBoxContainer] = []
var _aviso: Label
var _tween: Tween


var ventana: Ventana = null      ## la ventana estándar que lo contiene (en_ventana)


## Lo mete en su Ventana (título, candado, minimizar, maximizar y cerrar como todas) y la devuelve.
func en_ventana() -> Ventana:
	ventana = Ventana.crear("preparacion", "Preparación", self, "preparar")
	ventana.tam_defecto = Vector2(700, 620)
	ventana.tam_min = Vector2(480, 260)
	ventana.custom_minimum_size = ventana.tam_min
	ventana.abierta.connect(func() -> void:
		_abierto = true
		_emitir_fantasmas())
	ventana.cerrada.connect(_al_cerrar_ventana)
	return ventana


func para_ventana() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())


func _al_cerrar_ventana() -> void:
	_abierto = false
	_cancelar_colocar()
	fantasmas_cambiados.emit({})
	cerrado.emit()


func _ready() -> void:
	theme = Estilo.tema   # bajo un CanvasLayer no se hereda el tema de la ventana
	var suelto := not (get_parent() is Control and get_parent().get_parent() != null and has_theme_stylebox_override("panel"))
	if suelto:
		custom_minimum_size = Vector2(maxf(640.0, custom_minimum_size.x), maxf(560.0, custom_minimum_size.y))
		add_theme_stylebox_override("panel", Estilo.caja_pergamino())
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	add_child(col)

	var cab := HBoxContainer.new()
	col.add_child(cab)
	var t := Estilo.titulo("Preparación", 30)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cab.add_child(t)
	var cerrar := Button.new()
	cerrar.text = "Cerrar"
	cerrar.icon = Catalogo.icono("salir")
	cerrar.add_theme_constant_override("icon_max_width", 22)
	cerrar.focus_mode = Control.FOCUS_NONE
	cerrar.pressed.connect(cerrar_panel)
	cab.add_child(cerrar)
	cab.visible = suelto

	_aviso = Label.new()
	_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aviso.add_theme_color_override("font_color", Estilo.VINO)
	_aviso.add_theme_font_override("font", Estilo.fuente_ui_negrita)
	_aviso.visible = false
	col.add_child(_aviso)

	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 6)
	col.add_child(fila)
	var grupo := ButtonGroup.new()
	for i in PESTANAS.size():
		var b := Button.new()
		b.text = PESTANAS[i][0]
		b.icon = Catalogo.icono(PESTANAS[i][1])
		b.add_theme_constant_override("icon_max_width", 24)
		b.toggle_mode = true
		b.button_group = grupo
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_elegir_pestana.bind(i))
		fila.add_child(b)
		_botones_pestana.append(b)
	col.add_child(HSeparator.new())

	var zona := Control.new()
	zona.size_flags_vertical = Control.SIZE_EXPAND_FILL
	zona.custom_minimum_size.y = 420 if suelto else 120
	col.add_child(zona)
	for i in PESTANAS.size():
		var sc := ScrollContainer.new()
		sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		zona.add_child(sc)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 8)
		sc.add_child(v)
		_contenido.append(v)
	_botones_pestana[0].button_pressed = true
	if suelto:
		visible = false
	_reconstruir()


# ------------------------------------------------------------------ API pública
## Enlaza el panel con los datos de la escena (se modifican en su sitio). previa = el master la está viendo
## sin que los jugadores la vean: se puede preparar pero no ejecutar nada.
func vincular(d: Dictionary, previa: bool = false) -> void:
	datos = d
	Prep.asegurar(datos)
	previsualizando = previa
	if Prep.buscar_encuentro(datos, _sel_enc).is_empty():
		_sel_enc = datos["encuentros"][0]["id"] if not datos["encuentros"].is_empty() else ""
		_sel_ficha = ""
	_cancelar_colocar()
	_reconstruir()
	_emitir_fantasmas()


## lista: [{id, nombre, activa: bool, preparada: bool, orden: int}]; viendo: id de la escena que muestra la mesa.
func poner_escenas(lista: Array, viendo: String) -> void:
	_escenas = lista.duplicate(true)
	_escenas.sort_custom(func(a, b): return int(a.get("orden", 0)) < int(b.get("orden", 0)))
	_viendo = viendo
	if _sel_escena == "" or not _escenas.any(func(e): return str(e["id"]) == _sel_escena):
		_sel_escena = viendo if viendo != "" else (str(_escenas[0]["id"]) if not _escenas.is_empty() else "")
	if _pestana == 0:
		_reconstruir()
	_actualizar_aviso()


func abrir() -> void:
	if ventana != null:
		ventana.abrir()
		return
	if _abierto:
		return
	_abierto = true
	visible = true
	if _tween:
		_tween.kill()
	pivot_offset = size / 2.0
	modulate.a = 0.0
	scale = Vector2(0.96, 0.96)
	position.y += 14
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, 0.2)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "position:y", position.y - 14, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	Sonido.tocar("pergamino", 0.7)
	_emitir_fantasmas()


func cerrar_panel() -> void:
	if ventana != null:
		ventana.cerrar()
		return
	if not _abierto:
		return
	_abierto = false
	_cancelar_colocar()
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 0.0, 0.15)
	_tween.tween_property(self, "scale", Vector2(0.97, 0.97), 0.15)
	await _tween.finished
	visible = false
	fantasmas_cambiados.emit({})
	cerrado.emit()


func alternar() -> void:
	if _abierto:
		cerrar_panel()
	else:
		abrir()


func esta_abierto() -> bool:
	return ventana.esta_abierta() if ventana != null else _abierto


## True si el panel está esperando una casilla (modo "colocar encuentro").
func colocando() -> bool:
	return _col_enc != "" and _col_ficha != ""


## main.gd llama aquí cuando se pulsa una casilla de la mesa y colocando() es true. Devuelve true si la ha usado.
func casilla_pulsada(c: Vector2i) -> bool:
	if not colocando():
		return false
	Prep.poner_en_casilla(datos, _col_enc, _col_ficha, c.x, c.y)
	Sonido.tocar("soltar")
	cambiado.emit()
	# Pasa a la siguiente ficha del encuentro para colocar de corrido.
	var e := Prep.buscar_encuentro(datos, _col_enc)
	var ids: Array = e.get("fichas", {}).keys()
	var i := ids.find(_col_ficha)
	if i >= 0 and i + 1 < ids.size():
		_col_ficha = ids[i + 1]
		_sel_ficha = _col_ficha
		modo_colocar.emit(_col_enc, _col_ficha)
	else:
		_cancelar_colocar()
	_emitir_fantasmas()
	if _pestana == 1:
		_reconstruir()
	return true


func _unhandled_key_input(ev: InputEvent) -> void:
	if _abierto and colocando() and ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		_cancelar_colocar()
		_reconstruir()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ pestañas
func _elegir_pestana(i: int) -> void:
	_pestana = i
	if i != 1:
		_cancelar_colocar()
	_reconstruir()
	_emitir_fantasmas()


func _reconstruir() -> void:
	if _contenido.is_empty() or _cargando:
		return
	_cargando = true
	for i in _contenido.size():
		_contenido[i].get_parent().visible = (i == _pestana)
	_limpiar(_contenido[_pestana])
	match _pestana:
		0: _pintar_escenas(_contenido[0])
		1: _pintar_encuentros(_contenido[1])
		2: _pintar_momentos(_contenido[2])
		3: _pintar_notas(_contenido[3])
	_actualizar_aviso()
	_cargando = false


func _actualizar_aviso() -> void:
	if _aviso == null:
		return
	_aviso.visible = previsualizando
	if previsualizando:
		var n := ""
		for e in _escenas:
			if str(e["id"]) == _viendo:
				n = str(e.get("nombre", ""))
		_aviso.text = "Estás viendo \"%s\" en preparación: nadie más la ve. Puedes montarla, pero no ejecutar nada hasta llevar al grupo." % n


func _emitir_fantasmas() -> void:
	var f := {}
	if _abierto and _pestana == 1 and not datos.is_empty():
		var e := Prep.buscar_encuentro(datos, _sel_enc)
		if not e.is_empty() and str(e.get("estado", "")) != "activo":
			f = Prep.fantasmas(datos, _sel_enc)
	fantasmas_cambiados.emit(f)


func _cancelar_colocar() -> void:
	if _col_enc != "" or _col_ficha != "":
		_col_enc = ""
		_col_ficha = ""
		modo_colocar.emit("", "")


func _emitir(lista: Array) -> void:
	if lista.is_empty():
		return
	eventos.emit(lista)
	cambiado.emit()


# ------------------------------------------------------------------ pestaña Escenas
func _pintar_escenas(c: VBoxContainer) -> void:
	c.add_child(_cabecera("Escenas de la campaña"))
	c.add_child(_nota("La escena activa la ven todos. Las demás están en preparación: solo las ves tú."))
	if _escenas.is_empty():
		c.add_child(_nota("Aún no hay escenas cargadas."))
	for e in _escenas:
		c.add_child(_fila_escena(e))
	c.add_child(HSeparator.new())

	var sel := _escena(_sel_escena)
	if not sel.is_empty():
		var cab := HBoxContainer.new()
		cab.add_theme_constant_override("separation", 6)
		c.add_child(cab)
		var nom := _campo(str(sel.get("nombre", "")), func(_t): pass, "Nombre de la escena")
		nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cab.add_child(nom)
		var ren := _boton("Renombrar", "libreta", "Cambiar el nombre de la escena elegida")
		ren.pressed.connect(func(): if nom.text.strip_edges() != "": escena_renombrada.emit(_sel_escena, nom.text.strip_edges()))
		cab.add_child(ren)
		nom.text_submitted.connect(func(t): if t.strip_edges() != "": escena_renombrada.emit(_sel_escena, t.strip_edges()))

		var acc := HBoxContainer.new()
		acc.add_theme_constant_override("separation", 6)
		c.add_child(acc)
		var ver := _boton("Previsualizar", "luz", "Verla tú solo, sin que los jugadores la vean")
		ver.disabled = bool(sel.get("activa", false)) and _viendo == _sel_escena
		ver.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ver.pressed.connect(func(): escena_previsualizar.emit(_sel_escena))
		acc.add_child(ver)
		var llevar := _boton("Llevar al grupo aquí", "grupo", "Hace que esta escena sea la activa para todos")
		llevar.disabled = bool(sel.get("activa", false))
		llevar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		llevar.pressed.connect(func(): escena_activar.emit(_sel_escena))
		acc.add_child(llevar)

	if previsualizando:
		var vol := _boton("Volver a la escena activa", "salir", "Dejar la previsualización")
		vol.pressed.connect(func(): escena_previsualizar.emit(""))
		c.add_child(vol)

	var gest := HBoxContainer.new()
	gest.add_theme_constant_override("separation", 6)
	c.add_child(gest)
	var nueva := _boton("Nueva", "mapa", "Crear una escena en blanco, en preparación")
	nueva.pressed.connect(func(): escena_nueva.emit("Escena %d" % (_escenas.size() + 1)))
	gest.add_child(nueva)
	var dup := _boton("Duplicar", "objeto", "Copiar la escena elegida con todo lo preparado")
	dup.disabled = sel.is_empty()
	dup.pressed.connect(func(): escena_duplicada.emit(_sel_escena))
	gest.add_child(dup)
	var sube := _boton("Subir", "", "Subir en la lista")
	sube.disabled = sel.is_empty()
	sube.pressed.connect(func(): _mover_escena(-1))
	gest.add_child(sube)
	var baja := _boton("Bajar", "", "Bajar en la lista")
	baja.disabled = sel.is_empty()
	baja.pressed.connect(func(): _mover_escena(1))
	gest.add_child(baja)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gest.add_child(sp)
	var borrar := _boton("Borrar", "", "Borrar la escena elegida (la activa no se puede borrar)")
	borrar.disabled = sel.is_empty() or bool(sel.get("activa", false))
	borrar.pressed.connect(_confirmar_borrar_escena)
	gest.add_child(borrar)


func _fila_escena(e: Dictionary) -> Control:
	var id := str(e["id"])
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 8)
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = (id == _sel_escena)
	b.text = str(e.get("nombre", "Escena"))
	b.icon = Catalogo.icono("mapa")
	b.add_theme_constant_override("icon_max_width", 26)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func():
		_sel_escena = id
		_reconstruir())
	b.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.double_click and ev.button_index == MOUSE_BUTTON_LEFT:
			escena_previsualizar.emit(id))
	fila.add_child(b)
	var estado := Label.new()
	estado.custom_minimum_size.x = 118
	estado.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	estado.add_theme_font_override("font", Estilo.fuente_versalitas)
	estado.add_theme_font_size_override("font_size", 17)
	if bool(e.get("activa", false)):
		estado.text = "Activa"
		estado.add_theme_color_override("font_color", Estilo.VERDE)
	else:
		estado.text = "Preparada"
		estado.add_theme_color_override("font_color", Estilo.AMBAR.darkened(0.2))
	if id == _viendo and previsualizando:
		estado.text = "Viendo"
		estado.add_theme_color_override("font_color", Estilo.VINO)
	fila.add_child(estado)
	return fila


func _escena(id: String) -> Dictionary:
	for e in _escenas:
		if str(e["id"]) == id:
			return e
	return {}


func _mover_escena(d: int) -> void:
	var ids: Array = _escenas.map(func(e): return str(e["id"]))
	var i := ids.find(_sel_escena)
	var j := i + d
	if i < 0 or j < 0 or j >= ids.size():
		return
	ids.remove_at(i)
	ids.insert(j, _sel_escena)
	escenas_ordenadas.emit(ids)


func _confirmar_borrar_escena() -> void:
	var sel := _escena(_sel_escena)
	if sel.is_empty():
		return
	Ventana.confirmar("Borrar escena", "Se borrará \"%s\" con todo lo que tiene preparado. No se puede deshacer." % str(sel.get("nombre", "")),
		func() -> void: escena_borrada.emit(_sel_escena), "Borrar")


# ------------------------------------------------------------------ pestaña Encuentros
func _pintar_encuentros(c: VBoxContainer) -> void:
	c.add_child(_cabecera("Encuentros preparados"))
	c.add_child(_nota("Monta enemigos y PNJ antes de la sesión. Coloca cada ficha en su casilla y actívalo con un botón."))
	var lista: Array = datos.get("encuentros", [])
	for e in lista:
		c.add_child(_fila_encuentro(e))
	var barra := HBoxContainer.new()
	barra.add_theme_constant_override("separation", 6)
	c.add_child(barra)
	var nuevo := _boton("Nuevo encuentro", "encuentro")
	nuevo.pressed.connect(func():
		_sel_enc = Prep.crear_encuentro(datos, "Encuentro %d" % (datos["encuentros"].size() + 1))
		_sel_ficha = ""
		cambiado.emit()
		_reconstruir()
		_emitir_fantasmas())
	barra.add_child(nuevo)
	var dup := _boton("Duplicar", "objeto")
	dup.disabled = _sel_enc == ""
	dup.pressed.connect(func():
		var n := Prep.duplicar_encuentro(datos, _sel_enc)
		if n != "":
			_sel_enc = n
			_sel_ficha = ""
			cambiado.emit()
			_reconstruir()
			_emitir_fantasmas())
	barra.add_child(dup)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	barra.add_child(sp)
	var borrar := _boton("Borrar", "")
	borrar.disabled = _sel_enc == ""
	borrar.pressed.connect(func():
		var ev := Prep.borrar_encuentro(datos, _sel_enc)
		_sel_enc = ""
		_sel_ficha = ""
		_cancelar_colocar()
		_emitir(ev)
		cambiado.emit()
		vincular(datos, previsualizando))
	barra.add_child(borrar)

	var e := Prep.buscar_encuentro(datos, _sel_enc)
	if e.is_empty():
		return
	c.add_child(HSeparator.new())
	c.add_child(_detalle_encuentro(e))


func _fila_encuentro(e: Dictionary) -> Control:
	var id := str(e["id"])
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = (id == _sel_enc)
	var estado := str(e.get("estado", "preparado"))
	var n: int = e.get("fichas", {}).size()
	b.text = "%s   (%d ficha%s, %s)" % [str(e.get("nombre", "")), n, "" if n == 1 else "s", estado]
	b.icon = Catalogo.icono("encuentro")
	b.add_theme_constant_override("icon_max_width", 26)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		_cancelar_colocar()
		_sel_enc = id
		_sel_ficha = ""
		_reconstruir()
		_emitir_fantasmas())
	return b


func _detalle_encuentro(e: Dictionary) -> Control:
	var id := str(e["id"])
	var estado := str(e.get("estado", "preparado"))
	var activo := estado == "activo"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)

	var cab := HBoxContainer.new()
	cab.add_theme_constant_override("separation", 6)
	v.add_child(cab)
	var nom := _campo(str(e.get("nombre", "")), func(t): e["nombre"] = t; cambiado.emit(), "Nombre del encuentro")
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nom.text_submitted.connect(func(_t): _reconstruir())
	nom.focus_exited.connect(func(): if _pestana == 1: _reconstruir())
	cab.add_child(nom)
	var et := Estilo.etiqueta_versalitas(estado.capitalize(), 18, Estilo.VERDE if activo else (Estilo.VINO if estado == "terminado" else Estilo.AMBAR.darkened(0.2)))
	cab.add_child(et)

	v.add_child(_texto_multi(str(e.get("notas", "")), 64, func(t): e["notas"] = t; cambiado.emit(), "Notas del encuentro: tácticas, botín, qué dicen..."))

	# Fichas
	v.add_child(_cabecera("Fichas del encuentro"))
	if activo:
		v.add_child(_nota("Encuentro en marcha: las fichas están en la mesa y se editan allí (pulsa una)."))
	var fichas: Dictionary = e["fichas"]
	if fichas.is_empty():
		v.add_child(_nota("Sin fichas todavía. Añade un enemigo o un PNJ."))
	for fid in fichas:
		v.add_child(_fila_ficha(e, fid, activo))

	if not activo:
		var anad := HBoxContainer.new()
		anad.add_theme_constant_override("separation", 6)
		v.add_child(anad)
		var en := _boton("Añadir enemigo", "enemigo")
		en.pressed.connect(func(): _anadir_ficha(e, "enemigo"))
		anad.add_child(en)
		var pn := _boton("Añadir PNJ", "amigos")
		pn.pressed.connect(func(): _anadir_ficha(e, "pnj"))
		anad.add_child(pn)
		if _sel_ficha != "" and fichas.has(_sel_ficha):
			v.add_child(_editor_ficha(e, _sel_ficha))

	# Opciones y botones
	v.add_child(HSeparator.new())
	var o1 := CheckBox.new()
	o1.text = "Mostrar las fichas a los jugadores al activar"
	o1.button_pressed = bool(e.get("visibles", true))
	o1.disabled = activo
	o1.toggled.connect(func(p): e["visibles"] = p; cambiado.emit())
	v.add_child(o1)
	var o2 := CheckBox.new()
	o2.text = "Tirar la iniciativa al activar"
	o2.button_pressed = bool(e.get("tirar_iniciativa", true))
	o2.disabled = activo
	o2.toggled.connect(func(p): e["tirar_iniciativa"] = p; cambiado.emit())
	v.add_child(o2)

	var acc := HBoxContainer.new()
	acc.add_theme_constant_override("separation", 6)
	v.add_child(acc)
	if estado == "preparado":
		var col := _boton("Cancelar colocación" if _col_enc == id else "Colocar en la mesa", "seleccionar",
			"Pulsa una casilla de la mesa para cada ficha; verás fantasmas translúcidos")
		col.disabled = fichas.is_empty()
		col.toggle_mode = true
		col.button_pressed = _col_enc == id
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.pressed.connect(func():
			if _col_enc == id:
				_cancelar_colocar()
			else:
				_col_enc = id
				_col_ficha = _sel_ficha if _sel_ficha != "" and fichas.has(_sel_ficha) else str(fichas.keys()[0])
				_sel_ficha = _col_ficha
				modo_colocar.emit(_col_enc, _col_ficha)
			_reconstruir())
		acc.add_child(col)
		var act := _boton("Activar", "ataque_de_oportunidad", "Mete las fichas en la mesa, tira la iniciativa si está marcado y suena el rugido")
		act.disabled = fichas.is_empty() or previsualizando
		act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		act.pressed.connect(func():
			_cancelar_colocar()
			_emitir(Prep.activar_encuentro(datos, id, bool(e.get("visibles", true)), bool(e.get("tirar_iniciativa", true))))
			_reconstruir()
			_emitir_fantasmas())
		acc.add_child(act)
	elif activo:
		var hay_ocultas: bool = datos["fichas"].values().any(func(f): return str(f.get("encuentro", "")) == id and bool(f.get("oculto", false)))
		if hay_ocultas:
			var rev := _boton("Revelar", "invisible", "Hace visibles las fichas ocultas del encuentro")
			rev.disabled = previsualizando
			rev.pressed.connect(func(): _emitir(Prep.revelar_encuentro(datos, id)); _reconstruir())
			acc.add_child(rev)
		var ret := _boton("Retirar", "salir", "Quita las fichas de la mesa y deja el encuentro preparado")
		ret.disabled = previsualizando
		ret.pressed.connect(func(): _emitir(Prep.retirar_encuentro(datos, id)); _reconstruir(); _emitir_fantasmas())
		acc.add_child(ret)
		var fin := _boton("Terminar", "guardar", "Lo marca como terminado y lo saca de la iniciativa; las fichas se quedan en la mesa")
		fin.disabled = previsualizando
		fin.pressed.connect(func(): _emitir(Prep.terminar_encuentro(datos, id)); _reconstruir())
		acc.add_child(fin)
	else:
		var reab := _boton("Reabrir", "actualizar", "Vuelve a dejarlo como preparado")
		reab.pressed.connect(func(): Prep.reabrir_encuentro(datos, id); cambiado.emit(); _reconstruir(); _emitir_fantasmas())
		acc.add_child(reab)
	return v


func _anadir_ficha(e: Dictionary, tipo: String) -> void:
	var n: int = e["fichas"].size()
	var ancho := int(datos.get("ancho", 24))
	var alto := int(datos.get("alto", 16))
	var id := Prep.anadir_ficha(datos, str(e["id"]), {"tipo": tipo, "x": clampi(ancho / 2 + n % 6, 0, ancho - 1), "y": clampi(alto / 2 + n / 6, 0, alto - 1)})
	_sel_ficha = id
	cambiado.emit()
	_reconstruir()
	_emitir_fantasmas()


func _fila_ficha(e: Dictionary, fid: String, activo: bool) -> Control:
	var f: Dictionary = e["fichas"][fid]
	if activo and datos["fichas"].has(fid):
		f = datos["fichas"][fid]
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 6)
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = (fid == _sel_ficha)
	b.disabled = false
	var extra := ""
	if not f.get("estados", []).is_empty():
		extra = "  [%s]" % ", ".join(PackedStringArray(f.get("estados", [])))
	b.text = "%s   PG %d/%d  CA %d  (%d,%d)%s" % [str(f.get("nombre", "?")), int(f.get("pg", 0)), int(f.get("pg_max", 0)), int(f.get("ca", 10)),
		int(f.get("x", 0)), int(f.get("y", 0)), extra]
	b.icon = Catalogo.icono("enemigo" if str(f.get("tipo", "")) == "enemigo" else "amigos")
	b.add_theme_constant_override("icon_max_width", 24)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func():
		_sel_ficha = fid if _sel_ficha != fid else ""
		_reconstruir())
	fila.add_child(b)
	if not activo:
		var colocar := _boton("Colocar", "", "Elegir su casilla en la mesa")
		colocar.pressed.connect(func():
			_col_enc = str(e["id"])
			_col_ficha = fid
			_sel_ficha = fid
			modo_colocar.emit(_col_enc, _col_ficha)
			_reconstruir())
		fila.add_child(colocar)
		var quitar := _boton("Quitar", "")
		quitar.pressed.connect(func():
			Prep.quitar_ficha(datos, str(e["id"]), fid)
			if _sel_ficha == fid:
				_sel_ficha = ""
			if _col_ficha == fid:
				_cancelar_colocar()
			cambiado.emit()
			_reconstruir()
			_emitir_fantasmas())
		fila.add_child(quitar)
	return fila


func _editor_ficha(e: Dictionary, fid: String) -> Control:
	var f: Dictionary = e["fichas"][fid]
	var t := _tarjeta()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	t.add_child(v)
	v.add_child(Estilo.etiqueta_versalitas("Ficha elegida", 17))

	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 6)
	v.add_child(r1)
	var nom := _campo(str(f.get("nombre", "")), func(x): f["nombre"] = x; cambiado.emit(), "Nombre")
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nom.focus_exited.connect(func(): if _pestana == 1: _reconstruir(); _emitir_fantasmas())
	r1.add_child(nom)
	var tipo := OptionButton.new()
	tipo.add_item("Enemigo")
	tipo.add_item("PNJ")
	tipo.select(0 if str(f.get("tipo", "enemigo")) == "enemigo" else 1)
	tipo.item_selected.connect(func(i):
		f["tipo"] = "enemigo" if i == 0 else "pnj"
		cambiado.emit()
		_reconstruir()
		_emitir_fantasmas())
	r1.add_child(tipo)

	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 10)
	v.add_child(r2)
	r2.add_child(_numero("PG", float(f.get("pg", 10)), 0, 9999, 1, func(x): f["pg"] = int(x); cambiado.emit()))
	r2.add_child(_numero("PG máx.", float(f.get("pg_max", 10)), 1, 9999, 1, func(x): f["pg_max"] = int(x); f["pg"] = mini(int(f.get("pg", 0)), int(x)); cambiado.emit()))
	r2.add_child(_numero("CA", float(f.get("ca", 12)), 0, 40, 1, func(x): f["ca"] = int(x); cambiado.emit()))
	var r3 := HBoxContainer.new()
	r3.add_theme_constant_override("separation", 10)
	v.add_child(r3)
	r3.add_child(_numero("Tamaño", float(f.get("tam", 1)), 1, 6, 1, func(x): f["tam"] = int(x); cambiado.emit()))
	r3.add_child(_numero("Mult. daño", float(f.get("mult_dano", 1.0)), 0, 10, 0.25, func(x): f["mult_dano"] = x; cambiado.emit()))
	var oc := CheckBox.new()
	oc.text = "Oculto"
	oc.button_pressed = bool(f.get("oculto", false))
	oc.tooltip_text = "Al activar el encuentro, esta ficha entra oculta aunque el resto sea visible"
	oc.toggled.connect(func(p): f["oculto"] = p; cambiado.emit())
	r3.add_child(oc)

	v.add_child(Estilo.etiqueta_versalitas("Estados iniciales", 15))
	var rej := GridContainer.new()
	rej.columns = 3
	rej.add_theme_constant_override("h_separation", 10)
	rej.add_theme_constant_override("v_separation", 0)
	v.add_child(rej)
	var actuales: Array = f.get("estados", [])
	for par in ESTADOS_COND:
		var cb := CheckBox.new()
		cb.text = par[1]
		cb.button_pressed = actuales.has(par[0])
		cb.add_theme_font_size_override("font_size", 15)
		var clave: String = par[0]
		cb.toggled.connect(func(p):
			var lst: Array = f.get("estados", [])
			if p and not lst.has(clave):
				lst.append(clave)
			elif not p:
				lst.erase(clave)
			f["estados"] = lst
			cambiado.emit())
		rej.add_child(cb)
	return t


# ------------------------------------------------------------------ pestaña Momentos
func _pintar_momentos(c: VBoxContainer) -> void:
	c.add_child(_cabecera("Momentos"))
	c.add_child(_nota("Un momento junta varias acciones en un solo clic: activar un encuentro, cambiar la hora, poner música, enseñar una imagen o revelar niebla."))
	var momentos: Array = datos["preparado"]["momentos"]
	if momentos.is_empty():
		c.add_child(_nota("Aún no hay momentos."))
	for m in momentos:
		c.add_child(_tarjeta_momento(m))
	var nuevo := _boton("Nuevo momento", "efecto")
	nuevo.pressed.connect(func():
		Prep.crear_momento(datos, "Momento %d" % (momentos.size() + 1))
		cambiado.emit()
		_reconstruir())
	c.add_child(nuevo)


func _tarjeta_momento(m: Dictionary) -> Control:
	var id := str(m["id"])
	var t := _tarjeta()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	t.add_child(v)

	var cab := HBoxContainer.new()
	cab.add_theme_constant_override("separation", 6)
	v.add_child(cab)
	var nom := _campo(str(m.get("nombre", "")), func(x): m["nombre"] = x; cambiado.emit(), "Nombre del momento")
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cab.add_child(nom)
	var run := _boton("Ejecutar", "efecto", "Hace todas las acciones, en orden")
	run.disabled = previsualizando or m.get("acciones", []).is_empty()
	run.pressed.connect(func():
		_emitir(Prep.ejecutar_momento(datos, id))
		_reconstruir())
	cab.add_child(run)
	var del := _boton("Borrar", "")
	del.pressed.connect(func():
		Prep.quitar_de(datos, "momentos", id)
		cambiado.emit()
		_reconstruir())
	cab.add_child(del)

	var acciones: Array = m["acciones"]
	for i in acciones.size():
		var fila := HBoxContainer.new()
		fila.add_theme_constant_override("separation", 6)
		v.add_child(fila)
		var l := Label.new()
		l.text = "%d.  %s" % [i + 1, Prep.descripcion_accion(datos, acciones[i])]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fila.add_child(l)
		var q := _boton("Quitar", "")
		var idx := i
		q.pressed.connect(func():
			acciones.remove_at(idx)
			cambiado.emit()
			_reconstruir())
		fila.add_child(q)

	# Añadir acción
	var add := HBoxContainer.new()
	add.add_theme_constant_override("separation", 6)
	v.add_child(add)
	var tipo := OptionButton.new()
	var nombres_tipo := {"encuentro": "Activar encuentro", "hora": "Cambiar la hora", "musica": "Poner música", "imagen": "Mostrar imagen",
		"niebla": "Niebla", "texto": "Leer texto", "sonido": "Sonido"}
	for k in Prep.TIPOS_ACCION:
		tipo.add_item(nombres_tipo[k])
		tipo.set_item_metadata(tipo.item_count - 1, k)
	add.add_child(tipo)
	var param := HBoxContainer.new()
	param.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add.add_child(param)
	var lector: Array = [Callable()]   # devuelve la acción a añadir (o {} si falta algo)
	var rellenar := func(k: String):
		_limpiar(param)
		lector[0] = _controles_accion(k, param)
	tipo.item_selected.connect(func(i): rellenar.call(str(tipo.get_item_metadata(i))))
	rellenar.call("encuentro")
	var ok := _boton("Añadir", "")
	ok.pressed.connect(func():
		var a: Dictionary = lector[0].call()
		if a.is_empty():
			return
		acciones.append(a)
		cambiado.emit()
		_reconstruir())
	add.add_child(ok)
	return t


## Crea los controles del parámetro de una acción dentro de `dest`; devuelve un Callable que lee la acción.
func _controles_accion(k: String, dest: Control) -> Callable:
	match k:
		"encuentro":
			var o := _selector(datos["encuentros"].map(func(e): return [str(e["id"]), str(e["nombre"])]), "Sin encuentros")
			dest.add_child(o)
			return func(): return {} if o.disabled else {"tipo": k, "encuentro": str(o.get_selected_metadata())}
		"hora":
			var s := SpinBox.new()
			s.min_value = 0
			s.max_value = 23.75
			s.step = 0.25
			s.value = 21.0
			s.suffix = "h"
			dest.add_child(s)
			return func(): return {"tipo": k, "hora": s.value}
		"musica":
			var lista: Array = [["", "Silencio"]]
			for p in Prep.PISTAS:
				lista.append([p, p.replace("_", " ").capitalize()])
			var o := _selector(lista, "")
			dest.add_child(o)
			return func(): return {"tipo": k, "nombre": str(o.get_selected_metadata())}
		"imagen":
			var o := _selector(datos["preparado"]["imagenes"].map(func(x): return [str(x["id"]), str(x["titulo"])]), "Añade imágenes en Notas")
			dest.add_child(o)
			return func(): return {} if o.disabled else {"tipo": k, "imagen": str(o.get_selected_metadata())}
		"niebla":
			var o := _selector([["revelar", "Revelar todo"], ["tapar", "Tapar todo"], ["activar", "Activar niebla"], ["desactivar", "Quitar niebla"]], "")
			dest.add_child(o)
			return func(): return {"tipo": k, "accion": str(o.get_selected_metadata())}
		"texto":
			var o := _selector(datos["preparado"]["textos"].map(func(x): return [str(x["id"]), str(x["titulo"])]), "Añade textos en Notas")
			dest.add_child(o)
			return func(): return {} if o.disabled else {"tipo": k, "texto": str(o.get_selected_metadata())}
		"sonido":
			var o := _selector(SONIDOS.map(func(s): return [s, s.capitalize()]), "")
			dest.add_child(o)
			return func(): return {"tipo": k, "grupo": str(o.get_selected_metadata())}
	return func(): return {}


func _selector(pares: Array, vacio: String) -> OptionButton:
	var o := OptionButton.new()
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.clip_text = true
	if pares.is_empty() and vacio != "":
		o.add_item(vacio)
		o.disabled = true
		return o
	for p in pares:
		o.add_item(str(p[1]))
		o.set_item_metadata(o.item_count - 1, p[0])
	if o.item_count > 0:
		o.select(0)
	return o


# ------------------------------------------------------------------ pestaña Notas
func _pintar_notas(c: VBoxContainer) -> void:
	var p: Dictionary = datos["preparado"]
	c.add_child(_cabecera("Notas de esta escena"))
	c.add_child(_texto_multi(str(p["notas"]), 120, func(t): p["notas"] = t; cambiado.emit(), "Apuntes para ti: qué pasa aquí, secretos, PNJ, trampas..."))

	c.add_child(_cabecera("Imágenes para enseñar"))
	for im in p["imagenes"]:
		var id := str(im["id"])
		var fila := HBoxContainer.new()
		fila.add_theme_constant_override("separation", 6)
		c.add_child(fila)
		var l := Label.new()
		l.text = "%s\n%s" % [str(im["titulo"]), str(im["url"]).get_file() if str(im["url"]).begins_with("res://") else str(im["url"]).left(48)]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		fila.add_child(l)
		var mostrar := _boton("Mostrar a todos", "imagen", "Abre la imagen grande en la pantalla de todos")
		mostrar.disabled = previsualizando
		mostrar.pressed.connect(func(): _emitir(Prep.mostrar_imagen(str(im["url"]), str(im["titulo"]))))
		fila.add_child(mostrar)
		var q := _boton("Quitar", "")
		q.pressed.connect(func(): Prep.quitar_de(datos, "imagenes", id); cambiado.emit(); _reconstruir())
		fila.add_child(q)
	var fi := HBoxContainer.new()
	fi.add_theme_constant_override("separation", 6)
	c.add_child(fi)
	var it := _campo("", func(_t): pass, "Título")
	it.custom_minimum_size.x = 150
	fi.add_child(it)
	var iu := _campo("", func(_t): pass, "Enlace (https://...) o res://arte/...")
	iu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fi.add_child(iu)
	var ia := _boton("Añadir", "")
	ia.pressed.connect(func():
		if iu.text.strip_edges() == "":
			return
		Prep.anadir_imagen(datos, it.text.strip_edges() if it.text.strip_edges() != "" else "Imagen", iu.text.strip_edges())
		cambiado.emit()
		_reconstruir())
	fi.add_child(ia)

	c.add_child(_cabecera("Textos para leer en voz alta"))
	for tx in p["textos"]:
		var id := str(tx["id"])
		var tarjeta := _tarjeta()
		c.add_child(tarjeta)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		tarjeta.add_child(v)
		var cab := HBoxContainer.new()
		cab.add_theme_constant_override("separation", 6)
		v.add_child(cab)
		var nt := _campo(str(tx["titulo"]), func(x): tx["titulo"] = x; cambiado.emit(), "Título")
		nt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cab.add_child(nt)
		var env := _boton("Enviar a la crónica", "chat", "Todos lo leen en la crónica")
		env.disabled = previsualizando
		env.pressed.connect(func(): _emitir(Prep.texto_a_cronica(str(tx["titulo"]), str(tx["texto"]))))
		cab.add_child(env)
		var q := _boton("Quitar", "")
		q.pressed.connect(func(): Prep.quitar_de(datos, "textos", id); cambiado.emit(); _reconstruir())
		cab.add_child(q)
		v.add_child(_texto_multi(str(tx["texto"]), 70, func(x): tx["texto"] = x; cambiado.emit(), "El texto que leerás..."))
	var nuevo_t := _boton("Nuevo texto", "libreta")
	nuevo_t.pressed.connect(func():
		Prep.anadir_texto(datos, "Texto %d" % (p["textos"].size() + 1), "")
		cambiado.emit()
		_reconstruir())
	c.add_child(nuevo_t)

	c.add_child(_cabecera("Tiradas guardadas"))
	for ti in p["tiradas"]:
		var id := str(ti["id"])
		var fila := HBoxContainer.new()
		fila.add_theme_constant_override("separation", 6)
		c.add_child(fila)
		var l := Label.new()
		l.text = "%s   %s" % [str(ti["etiqueta"]), str(ti["formula"])]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fila.add_child(l)
		var abierta := _boton("Tirar", "dado", "La ven todos en la crónica")
		abierta.disabled = previsualizando
		abierta.pressed.connect(func(): _tirar(ti, false))
		fila.add_child(abierta)
		var secreta := _boton("Secreta", "tirada_secreta", "Solo la ves tú")
		secreta.pressed.connect(func(): _tirar(ti, true))
		fila.add_child(secreta)
		var q := _boton("Quitar", "")
		q.pressed.connect(func(): Prep.quitar_de(datos, "tiradas", id); cambiado.emit(); _reconstruir())
		fila.add_child(q)
	var ft := HBoxContainer.new()
	ft.add_theme_constant_override("separation", 6)
	c.add_child(ft)
	var te := _campo("", func(_t): pass, "Etiqueta (Percepción del guardia)")
	te.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ft.add_child(te)
	var tf := _campo("", func(_t): pass, "1d20+3")
	tf.custom_minimum_size.x = 110
	ft.add_child(tf)
	var ta := _boton("Añadir", "")
	ta.pressed.connect(func():
		if tf.text.strip_edges() == "" or Prep.tirar_guardada(tf.text, "", "").is_empty():
			tf.add_theme_color_override("font_color", Estilo.VINO)
			tf.placeholder_text = "Fórmula no válida"
			return
		Prep.anadir_tirada(datos, te.text.strip_edges(), tf.text.strip_edges())
		cambiado.emit()
		_reconstruir())
	ft.add_child(ta)


func _tirar(ti: Dictionary, secreta: bool) -> void:
	var ev := Prep.tirar_guardada(str(ti["formula"]), str(ti["etiqueta"]), nombre_master)
	if ev.is_empty():
		return
	if secreta:
		ev["datos"]["texto"] = "[i](secreta)[/i] " + str(ev["datos"]["texto"])
		ev["local"] = true
	eventos.emit([ev])


# ------------------------------------------------------------------ piezas de interfaz
func _limpiar(n: Node) -> void:
	for h in n.get_children():
		n.remove_child(h)
		h.queue_free()


func _cabecera(t: String) -> Label:
	var l := Estilo.titulo(t, 22, Estilo.VINO)
	return l


func _nota(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color(Estilo.TINTA, 0.8))
	return l


func _boton(texto: String, icono: String = "", tip: String = "") -> Button:
	var b := Button.new()
	b.text = texto
	if icono != "" and Catalogo.existe(icono):
		b.icon = Catalogo.icono(icono)
		b.add_theme_constant_override("icon_max_width", 22)
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	return b


func _tarjeta() -> PanelContainer:
	var t := PanelContainer.new()
	var sb := Estilo.caja(Color(Estilo.PERGAMINO_OSCURO, 0.55), Estilo.LATON_OSCURO, 1, 4)
	sb.set_content_margin_all(8)
	t.add_theme_stylebox_override("panel", sb)
	return t


func _campo(valor: String, al_cambiar: Callable, pista: String = "") -> LineEdit:
	var l := LineEdit.new()
	l.text = valor
	l.placeholder_text = pista
	l.text_changed.connect(al_cambiar)
	return l


func _texto_multi(valor: String, alto: int, al_cambiar: Callable, pista: String = "") -> TextEdit:
	var t := TextEdit.new()
	t.text = valor
	t.placeholder_text = pista
	t.custom_minimum_size.y = alto
	t.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	t.scroll_fit_content_height = false
	var sb := Estilo.caja(Estilo.PERGAMINO_CLARO, Estilo.LATON_OSCURO, 2, 3)
	sb.set_content_margin_all(6)
	var foco := sb.duplicate()
	foco.border_color = Estilo.VINO
	t.add_theme_stylebox_override("normal", sb)
	t.add_theme_stylebox_override("focus", foco)
	t.add_theme_stylebox_override("read_only", sb)
	t.add_theme_color_override("font_color", Estilo.TINTA)
	t.add_theme_color_override("font_placeholder_color", Color(Estilo.TINTA, 0.5))
	t.add_theme_color_override("caret_color", Estilo.VINO)
	t.add_theme_color_override("selection_color", Color(Estilo.VINO, 0.3))
	t.add_theme_font_override("font", Estilo.fuente_texto)
	t.add_theme_font_size_override("font_size", 17)
	t.text_changed.connect(func(): al_cambiar.call(t.text))
	return t


func _numero(etiqueta: String, valor: float, minimo: float, maximo: float, paso: float, al_cambiar: Callable) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	var l := Label.new()
	l.text = etiqueta
	h.add_child(l)
	var s := SpinBox.new()
	s.min_value = minimo
	s.max_value = maximo
	s.step = paso
	s.value = valor
	s.custom_minimum_size.x = 84
	s.value_changed.connect(al_cambiar)
	h.add_child(s)
	return h
