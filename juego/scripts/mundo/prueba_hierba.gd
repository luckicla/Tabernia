extends Control
## Prueba de la hierba alta, las rocas y el bosque del Pintor de mundos: pinta, mira que haya instancias en 3D, que se vean
## (captura con --captura), que se guarden y se carguen. Argumentos: --captura, --tam=256
const PM := preload("res://scripts/mundo/pintor_mundo.gd")
const T := preload("res://scripts/mundo/pintor_tipos.gd")
var ui: PintorMundoUI
var args := {}
var fallos := 0
var datos_mundo: Dictionary = {}
var cap := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.trim_prefix("--").split("=")
		args[p[0]] = p[1] if p.size() > 1 else "1"
	cap = args.has("captura") and DisplayServer.get_name() != "headless"
	_secuencia.call_deferred()


func ok(c: bool, m: String) -> void:
	if not c:
		fallos += 1
	print(("OK    " if c else "FALLO ") + m)


func f(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame


func foto(nombre: String) -> void:
	await f(6)
	if cap:
		get_viewport().get_texture().get_image().save_png("/tmp/ph_%s.png" % nombre)


func _n_disp(m: PM) -> int:
	var t := 0
	for id: String in m.disp:
		t += (m.disp[id] as PackedFloat32Array).size() / 6
	return t


func _contar(raiz: Node) -> Array:
	var n := 0
	var inst := 0
	var vis := 0
	for h in raiz.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := h as MultiMeshInstance3D
		n += 1
		inst += mmi.multimesh.instance_count
		if mmi.is_visible_in_tree():
			vis += 1
	return [n, inst, vis]


func _secuencia() -> void:
	var tam := int(args.get("tam", 256))
	ui = PintorMundoUI.abrir(self, datos_mundo, Callable(), {"calidad": 1})
	await f(4)
	ui._asistente.empezar.emit({"tam": tam, "forma": "blanco", "semilla": 5, "mar": 0.0, "estilo": "templado"})
	await ui.listo_para_pintar
	var m: PM = ui.modelo
	var c := Vector2(tam * 0.5, tam * 0.5)
	ui._v2d.suavizado = false
	ui._v3d.suavizado = false
	ui.poner_vista("3d")
	await f(4)
	# relieve y texturas para ver el mapa 2D con textura real
	for par: Array in [[T.MONTANAS, -50.0, -40.0, 22.0], [T.NEVADAS, -50.0, -40.0, 9.0], [T.BOSQUE, 45.0, 10.0, 24.0], [T.COLINAS, 10.0, 60.0, 20.0], [T.DESIERTO, 60.0, 55.0, 16.0]]:
		ui.poner_modo("dibujar")
		ui.poner_herramienta("tipo")
		ui.tipo_sel = int(par[0])
		ui.radio = float(par[3])
		ui._sincronizar_pinceles()
		var q := c + Vector2(float(par[1]), float(par[2]))
		ui.pincel_evento(0, q, 1)
		await f(1)
		ui.pincel_evento(2, q, 1)
		await f(2)
	ui.capa_sel = 1
	ui.poner_modo("texturas")
	ui.radio = 14.0
	ui._sincronizar_pinceles()
	ui.pincel_evento(0, c + Vector2(-10, 20), 1)
	for i in 8:
		await f(1)
		ui.pincel_evento(1, c + Vector2(-10 + i * 4.0, 20), 1)
	ui.pincel_evento(2, c + Vector2(22, 20), 1)
	await f(10)
	print("      chunks 3D pendientes: %d" % m.chunks_pendientes_3d())
	await foto("0_mapa_texturas")
	await f(60)
	print("      chunks 3D pendientes tras 60 fotogramas: %d" % m.chunks_pendientes_3d())
	await foto("0b_mapa_texturas")
	for par: Array in [["hierba", 0.0], ["rocas", 12.0], ["bosque", -12.0]]:
		ui.poner_modo("vida")
		ui.poner_herramienta(par[0])
		ui.radio = 14.0
		ui._sincronizar_pinceles()
		var pos := c + Vector2(float(par[1]), 0.0)
		ui.pincel_evento(0, pos, 1)
		await f(1)
		for i in 6:
			ui.pincel_evento(1, pos + Vector2(i * 3.0, i * 2.0), 1)
			await f(1)
		print("      antes de soltar %s: %d modelos con %d" % [par[0], m.disp.size(), _n_disp(m)])
		ui.pincel_evento(2, pos + Vector2(18, 12), 1)
		print("      tras soltar %s: %d" % [par[0], _n_disp(m)])
		await f(40)
		print("      40 fotogramas despues: %d" % _n_disp(m))
	var e = ui._v3d.mundo._extras
	var r := _contar(e)
	var tot := 0
	for id: String in m.disp:
		tot += (m.disp[id] as PackedFloat32Array).size() / 6
		print("      disp %s: %d" % [id, (m.disp[id] as PackedFloat32Array).size() / 6])
	ok(tot > 0, "hay instancias en el modelo (%d)" % tot)
	print("      MultiMeshInstance3D: %d, instancias %d, visibles %d" % r)
	ok(r[0] > 0 and r[1] >= tot, "el 3D las tiene montadas")
	ui._v3d.camara_aire(c, 40.0, 35.0, 40.0)
	ui._v3d.terreno.cargar_ahora(ui._v3d.cam.global_position)
	await f(20)
	await foto("1_aire")
	ui._v3d.camara_aire(c + Vector2(2, 0), 14.0, 35.0, 25.0)
	await f(20)
	await foto("2_cerca")
	ui.poner_vista("mapa")
	await f(6)
	await foto("3_mapa")
	await ui.aplicar(false)
	ok(datos_mundo.has("dispersion") and (datos_mundo["dispersion"] as Array).size() > 0, "se guarda la dispersión")
	var vuelta = JSON.parse_string(JSON.stringify(datos_mundo))
	var m2 := PM.new()
	m2.desde_mundo(vuelta)
	var tot2 := 0
	for id: String in m2.disp:
		tot2 += (m2.disp[id] as PackedFloat32Array).size() / 6
	ok(tot2 == tot, "se carga igual (%d de %d)" % [tot2, tot])
	print("RESULTADO: %s (%d fallos)" % ["TODO BIEN" if fallos == 0 else "HAY FALLOS", fallos])
	get_tree().quit(0 if fallos == 0 else 1)
