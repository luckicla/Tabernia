extends Control
## Prueba de las ventanas: iniciativa, crónica y ficha dentro de ventanas, tres criaturas y el bestiario.
## Captura: godot --path . res://escenas/prueba_ventanas.tscn -- --captura [--solo=trasgo|ogro|dragon|bestiario|paneles]

const BarraMaster := preload("res://scripts/ui/barra_master.gd")
const BarraCamara := preload("res://scripts/ui/barra_camara.gd")
const Cronica := preload("res://scripts/ui/cronica.gd")
const Iniciativa := preload("res://scripts/ui/iniciativa.gd")
const PanelFicha := preload("res://scripts/ui/panel_ficha.gd")

var _cronica: Cronica


func _ready() -> void:
	var fondo := TextureRect.new()
	fondo.texture = load("res://arte/fondo_taberna.webp")
	fondo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fondo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fondo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fondo)
	var raiz := Control.new()
	raiz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(raiz)
	Ventana.poner_raiz(raiz)

	var solo := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--solo="):
			solo = a.get_slice("=", 1)

	var ini := Iniciativa.new()
	_cronica = Cronica.new()
	var ficha := PanelFicha.new()
	var bm := BarraMaster.new()
	var bc := BarraCamara.new()
	if "--vertical" in OS.get_cmdline_user_args():
		bm.orientacion(false)
	var vs := Ventana.montar_paneles(raiz, ini, _cronica, ficha, solo == "" or solo == "paneles", bm, bc)
	if solo != "" and solo != "paneles":
		vs["cronica"].cerrar()
	ini.poner([{"id": "d", "valor": 19}, {"id": "a", "valor": 15}, {"id": "b", "valor": 12}, {"id": "c", "valor": 4}], 1, 3,
		{"a": "Milo", "b": "Trasgo guerrero", "c": "Ogro", "d": "Sir Aldric"})
	_cronica.escrito.connect(func(t: String) -> void: _log("[b]Tú[/b]: " + t))
	_log("[i]Te sientas a la mesa de prueba.[/i]")
	_log("[b]Milo[/b] tira 1d20: [b]17[/b]")
	if solo == "" or solo == "paneles":
		ficha.mostrar("b", {"nombre": "Trasgo guerrero", "tipo": "enemigo", "pg": 10, "pg_max": 10, "ca": 15, "mult_dano": 1.0,
			"oculto": false, "estados": ["envenenado"], "agotamiento": 0}, true)

	var pestana := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pestana="):
			pestana = int(a.get_slice("=", 1))
	var al_tirar := func(f: String, e: String) -> void: _log("[b]%s[/b] tira %s" % [e, f])
	if solo == "" or solo == "trasgo":
		var d := Bestiario.criatura("goblin-warrior")
		d["estados"] = ["envenenado", "derribado"]
		d["pg_actual"] = 6
		d["notas"] = "Huye si el jefe cae."
		var v := VentanaCriatura.abrir(d, true, false, al_tirar)
		if solo == "": v.pos_defecto = Vector2(380, 40)
		v.position = Vector2(380, 30) if solo == "" else Vector2(60, 30)
		(v.contenido as VentanaCriatura).elegir_pestana(pestana)
	if solo == "" or solo == "ogro":
		var v2 := VentanaCriatura.abrir(Bestiario.criatura("ogre"), true, false, al_tirar)
		v2.position = Vector2(440, 70) if solo == "" else Vector2(60, 30)
		(v2.contenido as VentanaCriatura).elegir_pestana(pestana)
		if solo == "ogro": v2.tam_defecto = Vector2(470, 700)
	if solo == "" or solo == "dragon":
		var v3 := VentanaCriatura.abrir(Bestiario.criatura("young-red-dragon"), false, false, al_tirar)
		v3.position = Vector2(500, 110) if solo == "" else Vector2(60, 30)
		(v3.contenido as VentanaCriatura).elegir_pestana(pestana)
	if solo == "" or solo == "bestiario":
		var vb := VentanaBestiario.abrir(true, func(id: String) -> void: _log("Añadir a la mesa: " + id), al_tirar)
		vb.position = Vector2(84, 300) if solo == "" else Vector2(60, 30)

	if OS.get_cmdline_user_args().has("--captura"):
		for i in 40:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/ventanas%s%s.png" % [("_" + solo if solo != "" else ""), "_p%d" % pestana if pestana > 0 else ""])
		get_tree().quit()


func _log(t: String) -> void:
	_cronica.apuntar(t)
