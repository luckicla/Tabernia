extends Control
## Prueba del panel de preparación con datos falsos: 3 escenas y 2 encuentros. Hace de "main.gd" en pequeño:
## aplica los eventos en local y los apunta en la crónica. Con --captura activa un encuentro y guarda capturas en /tmp.

const Prep := preload("res://scripts/preparacion.gd")
const PanelPrep := preload("res://scripts/ui/panel_preparacion.gd")
const Visor := preload("res://scripts/ui/visor_imagen.gd")
const Cronica := preload("res://scripts/ui/cronica.gd")

var _panel
var _visor
var _cronica
var _mesa: RichTextLabel
var _escenas: Array = []
var _datos_de := {}
var _activa := "s1"
var _viendo := "s1"
var _fantasmas := {}
var _colocando := ""


func _ready() -> void:
	var fondo := TextureRect.new()
	fondo.texture = load("res://arte/fondo_taberna.webp")
	fondo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fondo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fondo)

	_crear_datos()

	_mesa = RichTextLabel.new()
	_mesa.bbcode_enabled = true
	_mesa.fit_content = true
	_mesa.custom_minimum_size = Vector2(380, 0)
	var caja_mesa := PanelContainer.new()
	caja_mesa.position = Vector2(670, 12)
	caja_mesa.add_child(_mesa)
	add_child(caja_mesa)

	_cronica = Cronica.new()
	_cronica.anchor_left = 1.0
	_cronica.anchor_right = 1.0
	_cronica.anchor_top = 1.0
	_cronica.anchor_bottom = 1.0
	_cronica.offset_left = -340
	_cronica.offset_right = -8
	_cronica.offset_top = -300
	_cronica.offset_bottom = -8
	add_child(_cronica)

	_panel = PanelPrep.new()
	_panel.position = Vector2(10, 10)
	_panel.custom_minimum_size = Vector2(640, 740)
	_panel.nombre_master = "Armen"
	add_child(_panel)
	_panel.eventos.connect(_al_eventos)
	_panel.cambiado.connect(func(): _pintar_mesa())
	_panel.fantasmas_cambiados.connect(func(f): _fantasmas = f; _pintar_mesa())
	_panel.modo_colocar.connect(func(e, f): _colocando = f; _cronica.apuntar("[i]Colocar: %s %s[/i]" % [e, f]); _pintar_mesa())
	_panel.escena_nueva.connect(_nueva)
	_panel.escena_duplicada.connect(_duplicar)
	_panel.escena_renombrada.connect(func(id, n): _escena(id)["nombre"] = n; _refrescar_lista())
	_panel.escena_borrada.connect(func(id): _escenas = _escenas.filter(func(e): return e["id"] != id); _datos_de.erase(id); _refrescar_lista())
	_panel.escenas_ordenadas.connect(func(ids):
		for i in ids.size():
			_escena(ids[i])["orden"] = i + 1
		_refrescar_lista())
	_panel.escena_previsualizar.connect(_previsualizar)
	_panel.escena_activar.connect(_activar)

	_visor = Visor.new()
	var capa := CanvasLayer.new()
	capa.layer = 10
	add_child(capa)
	capa.add_child(_visor)

	_refrescar_lista()
	_previsualizar(_activa)
	_panel.abrir()
	_cronica.apuntar("[i]Mesa de prueba de la preparación.[/i]")

	if OS.get_cmdline_user_args().has("--captura"):
		_captura()


func _crear_datos() -> void:
	_escenas = [
		{"id": "s1", "nombre": "Taberna del Cuervo", "activa": true, "preparada": false, "orden": 1},
		{"id": "s2", "nombre": "Camino del bosque", "activa": false, "preparada": true, "orden": 2},
		{"id": "s3", "nombre": "Cripta bajo la colina", "activa": false, "preparada": true, "orden": 3},
	]
	var d1 := Prep.escena_vacia(24, 16)
	d1["fichas"] = {
		"jug1": {"x": 3, "y": 4, "tipo": "pj", "nombre": "Milo", "pg": 18, "pg_max": 18, "ca": 14, "estados": []},
		"jug2": {"x": 5, "y": 4, "tipo": "pj", "nombre": "Lyra", "pg": 22, "pg_max": 22, "ca": 16, "estados": []},
	}
	d1["preparado"]["notas"] = "El tabernero esconde una llave bajo la barra. Los bandidos entran cuando suene la campana."
	var enc := Prep.crear_encuentro(d1, "Emboscada de bandidos")
	for i in 3:
		var f := Prep.anadir_ficha(d1, enc, {"nombre": "Bandido %d" % (i + 1), "pg": 11, "pg_max": 11, "ca": 12, "x": 14 + i, "y": 6})
	var jefe := Prep.anadir_ficha(d1, enc, {"nombre": "Capitán Roca", "pg": 45, "pg_max": 45, "ca": 16, "tam": 2, "x": 17, "y": 8, "estados": ["asustado"]})
	d1["encuentros"][0]["notas"] = "Atacan por la puerta trasera. El capitán huye si baja de 15 PG."
	var enc2 := Prep.crear_encuentro(d1, "Rata gigante en el sótano")
	Prep.anadir_ficha(d1, enc2, {"nombre": "Rata gigante", "pg": 9, "pg_max": 9, "ca": 12, "x": 4, "y": 12, "oculto": true})
	var img := Prep.anadir_imagen(d1, "Mapa de la región", "res://arte/fondo_taberna.webp")
	Prep.anadir_imagen(d1, "Cartel de se busca", "res://arte/ui/ui_emblema.webp")
	var txt := Prep.anadir_texto(d1, "Entrada de los bandidos", "La puerta trasera estalla en astillas. Cuatro figuras encapuchadas entran con las espadas en alto.")
	Prep.anadir_tirada(d1, "Percepción del guardia", "1d20+3")
	Prep.anadir_tirada(d1, "Daño de la ballesta", "2d6+2")
	var m := Prep.crear_momento(d1, "Llegan los bandidos")
	d1["preparado"]["momentos"][0]["acciones"] = [
		{"tipo": "texto", "texto": txt}, {"tipo": "hora", "hora": 23.0}, {"tipo": "musica", "nombre": "batalla"},
		{"tipo": "encuentro", "encuentro": enc, "visibles": true, "iniciativa": true},
	]
	Prep.crear_momento(d1, "Amanece en la taberna")
	d1["preparado"]["momentos"][1]["acciones"] = [{"tipo": "hora", "hora": 7.5}, {"tipo": "musica", "nombre": "hoguera"}, {"tipo": "imagen", "imagen": img}]
	_datos_de["s1"] = d1
	_datos_de["s2"] = Prep.escena_vacia(32, 20)
	_datos_de["s3"] = Prep.escena_vacia(20, 20)
	_datos_de["s3"]["preparado"]["notas"] = "Cripta: tres sarcófagos, el del centro tiene la trampa de dardos."


func _escena(id: String) -> Dictionary:
	for e in _escenas:
		if e["id"] == id:
			return e
	return {}


func _refrescar_lista() -> void:
	_panel.poner_escenas(_escenas, _viendo)


func _previsualizar(id: String) -> void:
	if id == "":
		id = _activa
	_viendo = id
	_panel.vincular(_datos_de[id], id != _activa)
	_refrescar_lista()
	_pintar_mesa()


func _activar(id: String) -> void:
	for e in _escenas:
		e["activa"] = (e["id"] == id)
		e["preparada"] = not e["activa"]
	_activa = id
	_cronica.apuntar("[color=#c9a56a]Evento escena {%s}: todos pasan a [b]%s[/b].[/color]" % [id, _escena(id)["nombre"]])
	_previsualizar(id)


func _nueva(nombre: String) -> void:
	var id := "s%d" % (_escenas.size() + 10)
	_escenas.append({"id": id, "nombre": nombre, "activa": false, "preparada": true, "orden": _escenas.size() + 1})
	_datos_de[id] = Prep.escena_vacia()
	_refrescar_lista()


func _duplicar(id: String) -> void:
	var nuevo := "s%d" % (_escenas.size() + 10)
	var nombres: Array = _escenas.map(func(e): return e["nombre"])
	_escenas.append({"id": nuevo, "nombre": Prep.nombre_copia(_escena(id)["nombre"], nombres), "activa": false, "preparada": true, "orden": _escenas.size() + 1})
	_datos_de[nuevo] = Prep.duplicar_datos(_datos_de[id])
	_refrescar_lista()


## Lo que hará main.gd: aplicar cada evento en local y, si no es local, mandarlo por el canal.
func _al_eventos(lista: Array) -> void:
	for ev in lista:
		var d: Dictionary = ev["datos"]
		match str(ev["evento"]):
			"ficha":
				_cronica.apuntar("[i]Entra %s.[/i]" % str(d["datos"].get("nombre", "?")) + ("  (oculto)" if bool(d["datos"].get("oculto", false)) else ""))
			"quitar":
				_cronica.apuntar("[i]Sale la ficha %s.[/i]" % str(d["id"]))
			"iniciativa":
				_cronica.apuntar("[i]Iniciativa: %d en el orden.[/i]" % d["orden"].size())
			"sonido":
				Sonido.tocar(str(d["grupo"]))
			"musica":
				Sonido.musica(str(d["nombre"]))
				_cronica.apuntar("[i]Música: %s[/i]" % str(d["nombre"]))
			"mostrar_imagen":
				_visor.mostrar(str(d["url"]), str(d["titulo"]))
			"cronica":
				_cronica.apuntar(str(d["texto"]))
			"tirada":
				Sonido.tocar("dado")
				_cronica.apuntar(str(d["texto"]))
			"mundo":
				_cronica.apuntar("[i]Hora del día: %s[/i]" % Prep.hora_texto(float(d["mundo"]["ambiente"]["hora"])))
			"niebla":
				_cronica.apuntar("[i]Niebla cambiada.[/i]")
	_pintar_mesa()


func _pintar_mesa() -> void:
	var datos: Dictionary = _datos_de.get(_viendo, {})
	if datos.is_empty():
		return
	var t := "[b]Mesa de prueba[/b]   viendo: %s%s\n" % [_escena(_viendo).get("nombre", ""), "  (solo tú)" if _viendo != _activa else ""]
	for id in datos["fichas"]:
		var f: Dictionary = datos["fichas"][id]
		t += "%s  %s  (%d,%d)  PG %d/%d%s\n" % ["o" if str(f.get("tipo")) == "pj" else "x", f.get("nombre", "?"), f.get("x", 0), f.get("y", 0),
			f.get("pg", 0), f.get("pg_max", 0), "  [oculto]" if bool(f.get("oculto", false)) else ""]
	if not _fantasmas.is_empty():
		t += "\n[i]Fantasmas translúcidos:[/i]\n"
		for id in _fantasmas:
			var f: Dictionary = _fantasmas[id]
			t += "  (%d,%d)  %s%s\n" % [f.get("x", 0), f.get("y", 0), f.get("nombre", "?"), "  <- colocando" if id.ends_with(_colocando) and _colocando != "" else ""]
	var ini: Dictionary = datos.get("iniciativa", {})
	if not ini.get("orden", []).is_empty():
		t += "\n[i]Iniciativa:[/i] " + ", ".join(PackedStringArray(ini["orden"].map(func(o): return "%s %d" % [datos["fichas"].get(o["id"], {}).get("nombre", "?"), o["valor"]])))
	_mesa.text = t


func _buscar_boton(n: Node, texto: String) -> Button:
	if n is Button and (n as Button).text == texto and (n as Button).is_visible_in_tree():
		return n
	for h in n.get_children():
		var r := _buscar_boton(h, texto)
		if r:
			return r
	return null


func _foto(nombre: String) -> void:
	for i in 14:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/%s.png" % nombre)


func _captura() -> void:
	await _foto("prep_1_escenas")
	_panel._botones_pestana[1].pressed.emit()
	_panel._botones_pestana[1].button_pressed = true
	await _foto("prep_2_encuentros")
	var b := _buscar_boton(_panel, "Activar")
	if b:
		b.pressed.emit()
	await _foto("prep_3_activado")
	_panel._botones_pestana[2].button_pressed = true
	_panel._botones_pestana[2].pressed.emit()
	await _foto("prep_4_momentos")
	_panel._botones_pestana[3].button_pressed = true
	_panel._botones_pestana[3].pressed.emit()
	var m := _buscar_boton(_panel, "Mostrar a todos")
	if m:
		m.pressed.emit()
	for i in 40:
		await get_tree().process_frame
	await _foto("prep_5_notas_visor")
	get_viewport().get_texture().get_image().save_png("/tmp/prep.png")
	get_tree().quit()
