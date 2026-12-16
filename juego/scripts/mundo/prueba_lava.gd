extends Node3D
## La lava se ve naranja (no blanca) como suelo, de día y de noche. Con --captura guarda /tmp/lava_*.png. Necesita el paquete de recursos.
const EditorMundo := preload("res://scripts/mundo/editor.gd")
var _fallos := 0


func _ready() -> void:
	var editor: Node = EditorMundo.new()
	add_child(editor)
	var suelos := {}
	for y in 12:
		for x in 18:
			suelos["%d,%d" % [x + 3, y + 3]] = "lava_v1" if x < 6 else ("lava_v2" if x < 12 else "ceniza_volcanica_v1")
	for hora: float in [13.0, 23.0]:
		editor.abrir({"suelos": suelos.duplicate(), "muros": [], "huecos": [], "objetos": [], "imagenes": [], "luces": [], "caminos": [],
			"ambiente": {"hora": hora, "cielo": "", "niebla": 0.0, "interior": false}}, null, 24, 18)
		editor._poner_vista("3d")
		editor._objetivo = Vector3(12, 0, 9)
		editor._dist = 15.0
		editor._aplicar_camara()
		await get_tree().create_timer(2.5).timeout
		var im := get_viewport().get_texture().get_image()
		if "--captura" in OS.get_cmdline_user_args():
			im.save_png("/tmp/lava_%d.png" % int(hora))
		for c: Array in [["lava_v1", 6.0], ["lava_v2", 12.0]]:
			var s := Vector3.ZERO
			var n := 0
			for dz in range(-12, 13):
				for dx in range(-12, 13):
					var p: Vector2 = editor._cam.unproject_position(Vector3(float(c[1]) + dx * 0.15, 0.0, 9.0 + dz * 0.15))
					if p.x >= 0 and p.y >= 0 and p.x < im.get_width() and p.y < im.get_height():
						var q := im.get_pixelv(Vector2i(p))
						s += Vector3(q.r, q.g, q.b)
						n += 1
			s /= maxf(n, 1.0)
			var bien := s.x > 0.25 and s.x > s.z * 1.8
			_fallos += 0 if bien else 1
			print("%s %s a las %d: color medio %s" % ["OK   " if bien else "FALLO", c[0], int(hora), s])
	print("FIN fallos=%d" % _fallos)
	get_tree().quit(_fallos)
