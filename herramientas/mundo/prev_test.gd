extends SceneTree
## godot --headless --path juego -s ../herramientas/mundo/prev_test.gd -- --semilla=1 --tipo=continente --ancho=512 --px=256 --salida=/tmp/prev.png
const GEN := preload("res://scripts/mundo/generador.gd")
func _init() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var p := s.trim_prefix("--").split("=")
		a[p[0]] = p[1] if p.size() > 1 else "1"
	var op := {"ancho": int(a.get("ancho", 512)), "tipo": str(a.get("tipo", "continente"))}
	var t0 := Time.get_ticks_msec()
	var img: Image = GEN.vista_previa(int(a.get("semilla", 1)), op, int(a.get("px", 256)))
	print("vista previa ms=", Time.get_ticks_msec() - t0, " ", img.get_size())
	img.save_png(str(a.get("salida", "/tmp/prev.png")))
	if a.has("completo"):
		t0 = Time.get_ticks_msec()
		var res: Dictionary = GEN.generar(int(a.get("semilla", 1)), op)
		print("generar ms=", Time.get_ticks_msec() - t0, " ", res["tiempos"])
	quit()
