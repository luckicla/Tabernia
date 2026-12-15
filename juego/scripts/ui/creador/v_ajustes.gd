extends "res://scripts/ui/creador/base.gd"
## Ajustes del creador con subpestañas. Todo se aplica al momento y se guarda (AjustesCreador).
## Tipos de fila: [clave, "Etiqueta", "bool"] | [clave, "Etiqueta", "num", min, max, paso] | [clave, "Etiqueta", "color"] | [clave, "Etiqueta", "opc", [[v, "t"]...]]
const PESTANAS := {
	"Cuadrícula": [["rejilla_mostrar", "Mostrar cuadrícula", "bool"], ["rejilla_tam", "Tamaño de casilla", "num", 0.25, 4, 0.25],
		["rejilla_color", "Color", "color"], ["rejilla_opacidad", "Opacidad", "num", 0.05, 1, 0.05],
		["rejilla_tipo", "Tipo", "opc", [["cuadrada", "Cuadrada"], ["hexagonal", "Hexagonal"]]], ["rejilla_subdiv", "Subdivisiones", "num", 1, 10, 1],
		["encaje", "Encaje al mover", "num", 0, 2, 0.25]],
	"Gizmo": [["gizmo_tam", "Tamaño (px)", "num", 40, 220, 5], ["gizmo_paso_mover", "Encaje al mover (con Ctrl)", "opc", [[1.0, "Casilla completa"], [0.5, "Media casilla"], [0.25, "Cuarto de casilla"], [0.1, "0,1"]]],
		["gizmo_paso_rotar", "Encaje al girar (Ctrl, grados)", "num", 1, 90, 1], ["gizmo_paso_escalar", "Encaje al escalar (Ctrl)", "num", 0.01, 1, 0.01],
		["gizmo_local", "Ejes locales", "bool"]],
	"Cámara": [["cam_velocidad", "Velocidad", "num", 0.2, 5, 0.1], ["cam_sensibilidad", "Sensibilidad", "num", 0.2, 4, 0.1],
		["cam_invertir_y", "Invertir eje Y", "bool"], ["cam_fov", "Campo de visión", "num", 30, 110, 1], ["cam_zoom_max", "Zoom máximo", "num", 40, 600, 10],
		["cam_vista_inicial", "Vista inicial", "opc", [["2d", "2D"], ["3d", "3D"]]]],
	"Vista": [["ver_colisiones", "Mostrar colisiones", "bool"], ["ver_wireframe", "Malla de alambre", "bool"], ["ver_luces", "Iconos de luces", "bool"],
		["ver_zonas", "Zonas (niebla, etc.)", "bool"], ["ver_alturas", "Mostrar alturas", "bool"],
		["ver_info_tecnica", "Información técnica (FPS, memoria...)", "bool"], ["ver_rendimiento", "FPS y triángulos en la barra", "bool"]],
	"Rendimiento": [["rend_distancia", "Distancia de dibujado", "num", 50, 800, 10], ["rend_calidad", "Calidad de vista previa", "opc", [[0, "Baja"], [1, "Media"], [2, "Alta"]]],
		["rend_sombras", "Sombras mientras se edita", "bool"]],
	"Guardado": [["guardado_minutos", "Autoguardado (minutos, 0 = no)", "num", 0, 60, 1], ["guardado_copias", "Copias de seguridad", "num", 0, 30, 1]],
	"Catálogo": [["cat_miniatura", "Tamaño de miniatura", "num", 48, 160, 8]],
}


func _construir() -> void:
	var tc := TabContainer.new()
	tc.custom_minimum_size = Vector2(380, 380)
	tc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(tc)
	for nombre: String in PESTANAS:
		var caja := VBoxContainer.new()
		caja.name = nombre
		caja.add_theme_constant_override("separation", 6)
		for f: Array in PESTANAS[nombre]:
			caja.add_child(_fila_ajuste(f))
		tc.add_child(caja)
	tc.add_child(_pestana_sonido())
	var at := ScrollContainer.new()
	at.name = "Atajos"
	var ac := VBoxContainer.new()
	ac.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	at.add_child(ac)
	for ac_id: String in AjustesCreador.NOMBRES_ATAJOS:
		var b := Button.new()
		b.text = OS.get_keycode_string(AjustesCreador.tecla(ac_id))
		b.custom_minimum_size = Vector2(90, 0)
		b.pressed.connect(func() -> void:
			b.text = "Pulsa una tecla..."
			_esperando = [ac_id, b])
		ac.add_child(fila(AjustesCreador.NOMBRES_ATAJOS[ac_id], b, 170))
	tc.add_child(at)
	add_child(boton("Restablecer todos", func() -> void:
		AjustesCreador.restablecer()
		for h in get_children():
			remove_child(h)
			h.queue_free()
		_construir()))


var _esperando: Array = []


## Sonido del creador: volúmenes, música mientras se edita y pista de prueba (se oye al momento).
func _pestana_sonido() -> Control:
	var caja := VBoxContainer.new()
	caja.name = "Sonido"
	caja.add_theme_constant_override("separation", 8)
	caja.add_child(seccion("Volúmenes"))
	for f: Array in [["snd_musica", "Música"], ["snd_efectos", "Efectos"], ["snd_ambiente", "Ambiente"]]:
		var k: String = f[0]
		var h := HSlider.new()
		h.min_value = 0
		h.max_value = 100
		h.step = 5
		h.value = float(AjustesCreador.v(k))
		h.custom_minimum_size = Vector2(0, 22)
		h.focus_mode = Control.FOCUS_NONE
		var n := Label.new()
		n.text = "%d" % int(h.value)
		n.custom_minimum_size.x = 32
		h.value_changed.connect(func(x: float) -> void:
			n.text = "%d" % int(x)
			AjustesCreador.poner(k, int(x)))
		var fl := fila(str(f[1]), h, 90)
		fl.add_child(n)
		caja.add_child(fl)
	caja.add_child(seccion("Música"))
	caja.add_child(check("Música al editar", bool(AjustesCreador.v("snd_musica_editar")), func(x: bool) -> void: AjustesCreador.poner("snd_musica_editar", x)))
	var pistas: Array = [["silencio", "Silencio"]]
	for p: String in Sonido.PISTAS:
		pistas.append([p, p.replace("_", " ").capitalize()])
	caja.add_child(fila("Pista de prueba", opcion(pistas, str(AjustesCreador.v("snd_pista")), func(x: Variant) -> void: AjustesCreador.poner("snd_pista", str(x))), 120))
	var bs := HBoxContainer.new()
	bs.add_theme_constant_override("separation", 6)
	bs.add_child(boton("Escuchar", func() -> void:
		AjustesCreador.aplicar_sonido()
		Sonido.musica(str(AjustesCreador.v("snd_pista")))))
	bs.add_child(boton("Parar", func() -> void: Sonido.musica("silencio")))
	caja.add_child(bs)
	caja.add_child(etq("El volumen de ambiente se guarda para los sonidos de ambiente de los mapas.", 14, true))
	return caja


func _input(ev: InputEvent) -> void:
	if _esperando.is_empty() or not (ev is InputEventKey) or not (ev as InputEventKey).pressed:
		return
	var k := ev as InputEventKey
	if k.keycode != KEY_ESCAPE:
		AjustesCreador.poner_tecla(str(_esperando[0]), k.keycode)
	(_esperando[1] as Button).text = OS.get_keycode_string(AjustesCreador.tecla(str(_esperando[0])))
	_esperando = []
	get_viewport().set_input_as_handled()


func _fila_ajuste(f: Array) -> Control:
	var k: String = f[0]
	var v: Variant = AjustesCreador.v(k)
	match str(f[2]):
		"bool": return check(str(f[1]), bool(v), func(x: bool) -> void: AjustesCreador.poner(k, x))
		"num": return fila(str(f[1]), spin(f[3], f[4], f[5], float(v), func(x: float) -> void: AjustesCreador.poner(k, int(x) if typeof(v) == TYPE_INT else x)), 170)
		"color": return fila(str(f[1]), color(Color.html(str(v)), func(h: String) -> void: AjustesCreador.poner(k, h)), 170)
		_: return fila(str(f[1]), opcion(f[3], v, func(x: Variant) -> void: AjustesCreador.poner(k, x)), 170)
