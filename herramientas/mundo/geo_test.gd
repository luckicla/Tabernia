extends SceneTree
## godot --headless --path juego -s ../herramientas/mundo/geo_test.gd -- --semilla=1234 --tipo=continente --ancho=512 [--volcar=/tmp/geo_gd.json]
const GEO := preload("res://scripts/mundo/geografia.gd")

func _init() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var p := s.trim_prefix("--").split("=")
		a[p[0]] = p[1] if p.size() > 1 else "1"
	var op := {"ancho": int(a.get("ancho", 512)), "tipo": str(a.get("tipo", "continente"))}
	var t0 := Time.get_ticks_msec()
	var g = GEO.new(int(a.get("semilla", 1234)), op)
	g.calcular(true)
	print("geografia ms=", Time.get_ticks_msec() - t0, " macro=", g.nxm, "x", g.nzm, " rios=", g.rutas.size(), " lugares=", g.lugares.size(), " vias=", g.vias.size(), " cordilleras=", g.cordilleras.size())
	if a.has("volcar"):
		var lug := []
		for p in g.lugares:
			lug.append([p["tipo"], snappedf(p["x"], 0.001), snappedf(p["z"], 0.001)])
		var rs := []
		for r in g.rutas:
			rs.append(Array(r["c"]))
		var vs := []
		for v in g.vias:
			var pp := []
			for q in v["pts"]:
				pp.append([snappedf(q.x, 0.001), snappedf(q.y, 0.001)])
			vs.append(pp)
		var f := FileAccess.open(str(a["volcar"]), FileAccess.WRITE)
		f.store_string(JSON.stringify({"y": Array(g.y), "lugares": lug, "rios": rs, "vias": vs, "umbral_bosque": g.umbral_bosque, "alt_max": g.alt_max, "mar": g.lmar}))
		f.close()
	quit()
