extends "res://scripts/ui/creador/base.gd"
## Terreno, agua, ríos, vegetación, poblados y cuevas.

const MODOS := [["subir", "Subir"], ["bajar", "Bajar"], ["alisar", "Alisar"], ["aplanar", "Aplanar"], ["ruido", "Ruido"], ["erosion", "Erosión"],
	["terraza", "Terraza"], ["acantilado", "Acantilado (2 puntos)"], ["rampa", "Rampa (2 puntos)"], ["pintar", "Pintar capa"]]
const CAPAS := [[0, "Hierba"], [1, "Tierra"], [2, "Roca"], [3, "Nieve"], [-1, "Borrar pintura"]]
var _agua: SpinBox


func _construir() -> void:
	add_child(seccion("Terreno"))
	add_child(boton("Crear terreno plano", func() -> void: editor.crear_terreno(0.0, -0.5)))
	add_child(fila("Pincel", opcion(MODOS, editor.p_terr_modo, func(v: Variant) -> void:
		editor.p_terr_modo = str(v)
		editor.elegir_herramienta("terreno"))))
	add_child(fila("Radio", spin(1, 60, 0.5, editor.p_terr_radio, func(v: float) -> void: editor.p_terr_radio = v)))
	add_child(fila("Fuerza", spin(0.1, 20, 0.1, editor.p_terr_fuerza, func(v: float) -> void: editor.p_terr_fuerza = v)))
	add_child(fila("Capa", opcion(CAPAS, editor.p_terr_capa, func(v: Variant) -> void: editor.p_terr_capa = int(v))))
	add_child(fila("Escalón", spin(0.2, 10, 0.1, editor.p_terr_paso, func(v: float) -> void: editor.p_terr_paso = v)))
	add_child(fila("Alto acantilado", spin(-30, 30, 0.5, editor.p_terr_altura, func(v: float) -> void: editor.p_terr_altura = v)))
	add_child(fila("Ancho rampa", spin(1, 30, 0.5, editor.p_terr_ancho, func(v: float) -> void: editor.p_terr_ancho = v)))
	add_child(seccion("Agua"))
	_agua = spin(-20, 50, 0.1, 0.0, func(v: float) -> void: editor.poner_nivel_agua(v))
	add_child(fila("Nivel del mar", _agua))
	add_child(fila("Lago: radio", spin(1, 100, 0.5, editor.p_lago_radio, func(v: float) -> void: editor.p_lago_radio = v)))
	add_child(fila("Lago: fondo", spin(0.2, 10, 0.1, editor.p_lago_prof, func(v: float) -> void: editor.p_lago_prof = v)))
	add_child(boton("Herramienta lago (clic)", func() -> void: editor.elegir_herramienta("lago")))
	add_child(fila("Río: ancho", spin(0.5, 30, 0.5, editor.p_rio_ancho, func(v: float) -> void: editor.p_rio_ancho = v)))
	add_child(fila("Río: hondo", spin(0.2, 6, 0.1, editor.p_rio_prof, func(v: float) -> void: editor.p_rio_prof = v)))
	add_child(boton("Trazar río (Enter termina)", func() -> void: editor.elegir_herramienta("rio")))
	add_child(seccion("Vegetación y rocas"))
	var mods: Array = []
	for c: String in ["naturaleza"]:
		for e: Variant in editor.mundo.catalogo_modelos(c):
			mods.append(str((e as Dictionary).get("id", "")))
	var lista := ItemList.new()
	lista.select_mode = ItemList.SELECT_MULTI
	lista.custom_minimum_size = Vector2(0, 120)
	estilizar_lista(lista)
	for m: String in mods:
		lista.add_item(m.capitalize().replace("_", " "))
	lista.multi_selected.connect(func(_i: int, _s: bool) -> void:
		var r: Array = []
		for i in lista.get_selected_items():
			r.append(mods[i])
		editor.p_veg_modelos = r)
	add_child(lista)
	add_child(fila("Radio", spin(1, 40, 0.5, editor.p_veg_radio, func(v: float) -> void: editor.p_veg_radio = v)))
	add_child(fila("Densidad", spin(0.02, 2, 0.02, editor.p_veg_densidad, func(v: float) -> void: editor.p_veg_densidad = v)))
	add_child(fila("Escala mín.", spin(0.2, 3, 0.05, editor.p_veg_esc_min, func(v: float) -> void: editor.p_veg_esc_min = v)))
	add_child(fila("Escala máx.", spin(0.2, 4, 0.05, editor.p_veg_esc_max, func(v: float) -> void: editor.p_veg_esc_max = v)))
	add_child(fila("Alinear pendiente", slider(0, 1, 0.05, editor.p_veg_alinear, func(v: float) -> void: editor.p_veg_alinear = v)))
	add_child(check("Giro aleatorio", editor.p_veg_rot, func(v: bool) -> void: editor.p_veg_rot = v))
	add_child(check("Con colisión", editor.p_veg_col, func(v: bool) -> void: editor.p_veg_col = v))
	add_child(boton("Pintar vegetación (K)", func() -> void:
		editor.p_veg_borrar = false
		editor.elegir_herramienta("vegetacion")))
	add_child(boton("Limpiar zona (quita árboles y rocas)", func() -> void:
		editor.p_veg_borrar = true
		editor.elegir_herramienta("vegetacion")))
	add_child(seccion("Poblados, cuevas y niebla"))
	add_child(fila("Densidad poblado", spin(0.2, 2, 0.1, editor.p_pob_densidad, func(v: float) -> void: editor.p_pob_densidad = v)))
	add_child(boton("Aldea rápida (arrastra un rectángulo)", func() -> void: editor.elegir_herramienta("poblado")))
	add_child(boton("Cueva o entrada (clic)", func() -> void: editor.elegir_herramienta("cueva")))
	add_child(boton("Zona de niebla (clic)", func() -> void: editor.elegir_herramienta("niebla_zona")))


func refrescar() -> void:
	if _agua != null and editor.hay_terreno():
		_agua.set_value_no_signal(float(editor.terreno().nivel_agua))
