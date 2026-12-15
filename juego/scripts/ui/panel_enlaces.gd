extends PanelContainer
## Enlaces entre escenas (solo master): zonas de casillas que llevan a otra escena.
## datos["enlaces"] = [{id, nombre, casillas:[[x,y],...], escena_destino:id, aviso:"texto", momento_salir:id, momento_entrar:id}]
## Cuando una ficha de jugador pisa una casilla del enlace, main.gd avisa al master con "Llevar al grupo" / "Ignorar".
## Para marcar las casillas se pulsa "Marcar casillas" y luego las casillas de la mesa (pulsar de nuevo una casilla la quita).
## Sin red: solo señales.

signal cambiado()
signal ver_casillas(casillas: Array)
signal marcando_cambiado(activo: bool)

var en_ventana := false
var datos: Dictionary = {}

var _escenas: Array = []
var _viendo := ""
var _lista: VBoxContainer
var _marcando := ""
var _pintando := false


func para_ventana() -> void:
	en_ventana = true


func _ready() -> void:
	if en_ventana:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	add_child(col)
	var ayuda := Label.new()
	ayuda.text = "Un enlace lleva al grupo a otra escena cuando un jugador pisa sus casillas. Tú decides si lo llevas o lo ignoras."
	ayuda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ayuda.add_theme_font_override("font", Estilo.fuente_cursiva)
	ayuda.add_theme_color_override("font_color", Estilo.TINTA_SUAVE)
	col.add_child(ayuda)
	_lista = VBoxContainer.new()
	_lista.add_theme_constant_override("separation", 10)
	col.add_child(_lista)
	var nuevo := Button.new()
	nuevo.text = "Nuevo enlace"
	nuevo.pressed.connect(_nuevo)
	col.add_child(nuevo)
	_repintar()


func vincular(d: Dictionary, escenas: Array, viendo: String) -> void:
	datos = d
	if typeof(datos.get("enlaces")) != TYPE_ARRAY:
		datos["enlaces"] = []
	_escenas = escenas
	_viendo = viendo
	_marcando = ""
	if _lista != null:
		_repintar()


func poner_escenas(escenas: Array, viendo: String) -> void:
	_escenas = escenas
	_viendo = viendo
	if _lista != null and not _pintando:
		_repintar()


func marcando() -> bool:
	return _marcando != ""


## main.gd la llama al pulsar una casilla de la mesa si marcando() es true.
func casilla_pulsada(c: Vector2i) -> bool:
	if _marcando == "":
		return false
	for e in datos.get("enlaces", []):
		if str(e["id"]) == _marcando:
			var cs: Array = e["casillas"]
			var i := -1
			for k in cs.size():
				if int(cs[k][0]) == c.x and int(cs[k][1]) == c.y:
					i = k
			if i >= 0:
				cs.remove_at(i)
			else:
				cs.append([c.x, c.y])
			cambiado.emit()
			ver_casillas.emit([[c.x, c.y]])
			_repintar()
			return true
	return false


## Enlace que contiene la casilla, o {}.
static func enlace_en(d: Dictionary, c: Vector2i) -> Dictionary:
	var lista = d.get("enlaces", [])
	if typeof(lista) != TYPE_ARRAY:
		return {}
	for e in lista:
		if typeof(e) != TYPE_DICTIONARY or str(e.get("escena_destino", "")) == "":
			continue
		for p in e.get("casillas", []):
			if int(p[0]) == c.x and int(p[1]) == c.y:
				return e
	return {}


func _nuevo() -> void:
	var id := "en_%d_%d" % [Time.get_ticks_msec(), randi() % 1000]
	var destino := ""
	for e in _escenas:
		if str(e["id"]) != _viendo:
			destino = str(e["id"])
			break
	datos["enlaces"].append({"id": id, "nombre": "Enlace %d" % (datos["enlaces"].size() + 1), "casillas": [], "escena_destino": destino, "aviso": ""})
	_marcando = id
	marcando_cambiado.emit(true)
	cambiado.emit()
	_repintar()


func _repintar() -> void:
	_pintando = true
	for c in _lista.get_children():
		_lista.remove_child(c)
		c.queue_free()
	if datos.is_empty() or datos.get("enlaces", []).is_empty():
		var l := Label.new()
		l.text = "Esta escena no tiene enlaces."
		_lista.add_child(l)
	for e in datos.get("enlaces", []):
		_lista.add_child(_fila(e))
	_pintando = false


func _fila(e: Dictionary) -> Control:
	var caja := PanelContainer.new()
	var sb := Estilo.caja(Estilo.PERGAMINO_OSCURO.lerp(Estilo.PERGAMINO, 0.5), Estilo.LATON_OSCURO, 1, 4)
	sb.set_content_margin_all(8)
	caja.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	caja.add_child(v)
	var f1 := HBoxContainer.new()
	f1.add_theme_constant_override("separation", 6)
	v.add_child(f1)
	var nombre := LineEdit.new()
	nombre.text = str(e.get("nombre", ""))
	nombre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nombre.placeholder_text = "Nombre del enlace"
	nombre.text_changed.connect(func(t: String) -> void:
		e["nombre"] = t
		cambiado.emit())
	f1.add_child(nombre)
	var borrar := Button.new()
	borrar.text = "Borrar"
	borrar.pressed.connect(func() -> void:
		datos["enlaces"].erase(e)
		if _marcando == str(e["id"]):
			_marcando = ""
			marcando_cambiado.emit(false)
		cambiado.emit()
		_repintar())
	f1.add_child(borrar)
	var f2 := HBoxContainer.new()
	f2.add_theme_constant_override("separation", 6)
	v.add_child(f2)
	var et := Label.new()
	et.text = "Lleva a"
	f2.add_child(et)
	var destino := OptionButton.new()
	destino.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	destino.add_item("(ninguna)")
	destino.set_item_metadata(0, "")
	var sel := 0
	for esc in _escenas:
		if str(esc["id"]) == _viendo:
			continue
		destino.add_item(str(esc.get("nombre", "?")))
		destino.set_item_metadata(destino.item_count - 1, str(esc["id"]))
		if str(esc["id"]) == str(e.get("escena_destino", "")):
			sel = destino.item_count - 1
	destino.select(sel)
	destino.item_selected.connect(func(i: int) -> void:
		e["escena_destino"] = str(destino.get_item_metadata(i))
		cambiado.emit())
	f2.add_child(destino)
	var f3 := HBoxContainer.new()
	f3.add_theme_constant_override("separation", 6)
	v.add_child(f3)
	var marcar := Button.new()
	marcar.toggle_mode = true
	marcar.text = "Marcar casillas (%d)" % (e.get("casillas", []) as Array).size()
	marcar.button_pressed = _marcando == str(e["id"])
	marcar.tooltip_text = "Pulsa las casillas del mapa que forman el enlace; pulsar otra vez una casilla la quita."
	marcar.toggled.connect(func(p: bool) -> void:
		_marcando = str(e["id"]) if p else ""
		marcando_cambiado.emit(p)
		_repintar())
	f3.add_child(marcar)
	var ver := Button.new()
	ver.text = "Ver"
	ver.tooltip_text = "Señala las casillas del enlace en el mapa"
	ver.pressed.connect(func() -> void: ver_casillas.emit(e.get("casillas", [])))
	f3.add_child(ver)
	var aviso := LineEdit.new()
	aviso.text = str(e.get("aviso", ""))
	aviso.placeholder_text = "Aviso para ti (opcional)"
	aviso.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aviso.text_changed.connect(func(t: String) -> void:
		e["aviso"] = t
		cambiado.emit())
	f3.add_child(aviso)
	var momentos: Array = datos.get("preparado", {}).get("momentos", []) if typeof(datos.get("preparado")) == TYPE_DICTIONARY else []
	if not momentos.is_empty():
		var f4 := HBoxContainer.new()
		f4.add_theme_constant_override("separation", 6)
		v.add_child(f4)
		var e4 := Label.new()
		e4.text = "Al llevar al grupo, ejecutar"
		f4.add_child(e4)
		var mo := OptionButton.new()
		mo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mo.add_item("(ningún momento)")
		mo.set_item_metadata(0, "")
		var ms := 0
		for m in momentos:
			mo.add_item(str(m.get("nombre", "?")))
			mo.set_item_metadata(mo.item_count - 1, str(m["id"]))
			if str(m["id"]) == str(e.get("momento_salir", "")):
				ms = mo.item_count - 1
		mo.select(ms)
		mo.item_selected.connect(func(i: int) -> void:
			e["momento_salir"] = str(mo.get_item_metadata(i))
			cambiado.emit())
		f4.add_child(mo)
	return caja
