class_name BibliotecaMapas
extends RefCounted
## Biblioteca de mapas (creador, partida y launcher). Formato en disco (ver PLAN.md, "Biblioteca de mapas"):
##   <raiz>/                      (por defecto user://mapas, carpeta "Tabernia" de los datos de Godot)
##     <id>.json                  la escena v2 completa (mismo formato que una escena de campaña)
##     <id>.png                   miniatura (opcional, 320 px de ancho)
##     biblioteca.json            {"v":1, "carpetas":["Taberna",...], "mapas": {"<id>": {"nombre","carpeta","etiquetas":[],"favorito":bool,
##                                 "creado":unix,"modificado":unix,"ancho":n,"alto":n,"objetos":n,"origen":"creador|importado"}}}
##     imagenes/<id>/<archivo>    imágenes locales de mapas importados desde .tabmap
## Un .tabmap es un ZIP con mapa.json, miniatura.png, meta.json (nombre, etiquetas) e imagenes/<n>.<ext> (las imágenes locales que usa).
## Las imágenes de dentro se citan como "tabmap:imagenes/<n>.<ext>" (los .tabmapa de antes llevan "tabmapa:") en mapa.json y se reescriben al importar.

const RAIZ_DEFECTO := "user://mapas"
const EXT := "tabmap"
## Extensión de los mapas de antes: solo se leen (importar), no se escriben.
const EXT_VIEJA := "tabmapa"

static var raiz: String = RAIZ_DEFECTO


static func _indice() -> Dictionary:
	var ruta := raiz + "/biblioteca.json"
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta)) if FileAccess.file_exists(ruta) else null
	var idx: Dictionary = j if j is Dictionary else {}
	if not idx.has("mapas"):
		idx["mapas"] = {}
	if not idx.has("carpetas"):
		idx["carpetas"] = []
	idx["v"] = 1
	# mapas sueltos que aún no están en el índice (los guarda el creador como mapa_local.json)
	var d := DirAccess.open(raiz)
	if d != null:
		for f in d.get_files():
			if f.get_extension().to_lower() == "json" and f != "biblioteca.json":
				var id := f.get_basename()
				if not (idx["mapas"] as Dictionary).has(id):
					(idx["mapas"] as Dictionary)[id] = {"nombre": id, "carpeta": "", "etiquetas": [], "favorito": false,
						"creado": FileAccess.get_modified_time(raiz + "/" + f), "modificado": FileAccess.get_modified_time(raiz + "/" + f), "origen": "creador"}
	return idx


static func _guardar_indice(idx: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(raiz)
	var f := FileAccess.open(raiz + "/biblioteca.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(idx))


static func _id_libre(base: String, idx: Dictionary) -> String:
	var b := base.strip_edges().validate_filename()
	if b == "":
		b = "mapa"
	var id := b
	var n := 2
	while (idx["mapas"] as Dictionary).has(id) or FileAccess.file_exists("%s/%s.json" % [raiz, id]):
		id = "%s_%d" % [b, n]
		n += 1
	return id


## [{"id","nombre","carpeta","etiquetas","favorito","modificado","ancho","alto","objetos","origen","miniatura": ruta o ""}] más recientes primero.
static func listar() -> Array:
	var idx := _indice()
	var res: Array = []
	for id: String in idx["mapas"]:
		if not FileAccess.file_exists("%s/%s.json" % [raiz, id]):
			continue
		var m: Dictionary = (idx["mapas"][id] as Dictionary).duplicate()
		m["id"] = id
		var png := "%s/%s.png" % [raiz, id]
		m["miniatura"] = png if FileAccess.file_exists(png) else ""
		m["modificado"] = FileAccess.get_modified_time("%s/%s.json" % [raiz, id])
		res.append(m)
	res.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["modificado"]) > int(b["modificado"]))
	return res


static func carpetas() -> Array:
	var idx := _indice()
	var c: Array = (idx["carpetas"] as Array).duplicate()
	for id: String in idx["mapas"]:
		var f := str(idx["mapas"][id].get("carpeta", ""))
		if f != "" and not c.has(f):
			c.append(f)
	c.sort()
	return c


static func leer(id: String) -> Dictionary:
	var ruta := "%s/%s.json" % [raiz, id]
	if not FileAccess.file_exists(ruta):
		return {}
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta))
	if j is Dictionary and (j as Dictionary).has("opt"):
		return OptimizarMapa.expandir(j)   # guardado compacto: se devuelve como siempre
	return j if j is Dictionary else {}


## Guarda (o sobrescribe si `id` existe). Devuelve el id. miniatura: Image o null.
static func guardar(nombre: String, datos: Dictionary, miniatura: Image = null, id: String = "", meta: Dictionary = {}) -> String:
	DirAccess.make_dir_recursive_absolute(raiz)
	var idx := _indice()
	if id == "":
		id = _id_libre(nombre, idx)
	var f := FileAccess.open("%s/%s.json" % [raiz, id], FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(datos))
	f.close()
	if miniatura != null and not miniatura.is_empty():
		var im := miniatura.duplicate() as Image
		if im.get_width() > 320:
			im.resize(320, maxi(im.get_height() * 320 / im.get_width(), 1), Image.INTERPOLATE_BILINEAR)
		im.save_png("%s/%s.png" % [raiz, id])
	var m: Dictionary = idx["mapas"].get(id, {"carpeta": "", "etiquetas": [], "favorito": false, "creado": int(Time.get_unix_time_from_system()), "origen": "creador"})
	m["nombre"] = nombre if nombre != "" else str(m.get("nombre", id))
	m["modificado"] = int(Time.get_unix_time_from_system())
	m["ancho"] = int(datos.get("ancho", 0))
	m["alto"] = int(datos.get("alto", 0))
	m["objetos"] = ((datos.get("mundo", {}) as Dictionary).get("objetos", []) as Array).size() if datos.get("mundo") is Dictionary else 0
	m.merge(meta, true)
	idx["mapas"][id] = m
	_guardar_indice(idx)
	return id


static func _cambiar(id: String, clave: String, valor: Variant) -> bool:
	var idx := _indice()
	if not (idx["mapas"] as Dictionary).has(id):
		return false
	idx["mapas"][id][clave] = valor
	_guardar_indice(idx)
	return true


static func renombrar(id: String, nombre: String) -> bool:
	return _cambiar(id, "nombre", nombre)


static func poner_favorito(id: String, v: bool) -> bool:
	return _cambiar(id, "favorito", v)


static func poner_carpeta(id: String, carpeta: String) -> bool:
	var idx := _indice()
	if carpeta != "" and not (idx["carpetas"] as Array).has(carpeta):
		(idx["carpetas"] as Array).append(carpeta)
		_guardar_indice(idx)
	return _cambiar(id, "carpeta", carpeta)


static func poner_etiquetas(id: String, etiquetas: Array) -> bool:
	return _cambiar(id, "etiquetas", etiquetas)


static func duplicar(id: String) -> String:
	var d := leer(id)
	if d.is_empty():
		return ""
	var idx := _indice()
	var m: Dictionary = idx["mapas"][id]
	var png := "%s/%s.png" % [raiz, id]
	var im: Image = Image.load_from_file(png) if FileAccess.file_exists(png) else null
	return guardar(str(m.get("nombre", id)) + " (copia)", d, im, "", {"carpeta": m.get("carpeta", ""), "etiquetas": (m.get("etiquetas", []) as Array).duplicate(), "favorito": false})


static func borrar(id: String) -> bool:
	var idx := _indice()
	DirAccess.remove_absolute("%s/%s.json" % [raiz, id])
	DirAccess.remove_absolute("%s/%s.png" % [raiz, id])
	(idx["mapas"] as Dictionary).erase(id)
	_guardar_indice(idx)
	return true


# ------------------------------------------------------------------ .tabmap (y .tabmapa, solo lectura)
static func _es_local(s: String) -> bool:
	return s != "" and not s.begins_with("http") and not s.begins_with("sb://") and not s.begins_with("res://") and not s.begins_with("tabmap:") and not s.begins_with("tabmapa:") \
		and (s.begins_with("file://") or s.begins_with("user://") or s.begins_with("/") or (s.length() > 2 and s[1] == ":")) \
		and s.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp", "hdr", "exr"]


static func _recorrer(v: Variant, cb: Callable) -> Variant:
	if v is Dictionary:
		for k: Variant in (v as Dictionary).keys():
			(v as Dictionary)[k] = _recorrer(v[k], cb)
		return v
	if v is Array:
		for i in (v as Array).size():
			(v as Array)[i] = _recorrer(v[i], cb)
		return v
	if v is String:
		return cb.call(v)
	return v


## Exporta un mapa de la biblioteca (o unos datos sueltos) a un .tabmap. Devuelve {"ok", "bytes", "imagenes"}.
static func exportar(id: String, ruta: String, datos_alt: Dictionary = {}, nombre_alt: String = "") -> Dictionary:
	var datos: Dictionary = datos_alt.duplicate(true) if not datos_alt.is_empty() else leer(id)
	if datos.is_empty():
		return {"ok": false}
	var idx := _indice()
	var meta: Dictionary = (idx["mapas"].get(id, {"nombre": nombre_alt if nombre_alt != "" else "mapa", "etiquetas": []}) as Dictionary).duplicate()
	var zip := ZIPPacker.new()
	if zip.open(ruta) != OK:
		return {"ok": false}
	var imagenes: Dictionary = {}   # ruta local -> nombre en el zip
	datos = _recorrer(datos, func(s: String) -> Variant:
		if _es_local(s):
			var local := s.trim_prefix("file://")
			if not FileAccess.file_exists(local):
				return s
			if not imagenes.has(local):
				imagenes[local] = "imagenes/%d.%s" % [imagenes.size(), local.get_extension().to_lower()]
			return "tabmap:" + str(imagenes[local])
		return s)
	zip.start_file("mapa.json")
	zip.write_file(JSON.stringify(OptimizarMapa.compactar(datos)).to_utf8_buffer())
	zip.close_file()
	zip.start_file("meta.json")
	zip.write_file(JSON.stringify(meta).to_utf8_buffer())
	zip.close_file()
	var png := "%s/%s.png" % [raiz, id]
	if FileAccess.file_exists(png):
		zip.start_file("miniatura.png")
		zip.write_file(FileAccess.get_file_as_bytes(png))
		zip.close_file()
	for local: String in imagenes:
		zip.start_file(str(imagenes[local]))
		zip.write_file(FileAccess.get_file_as_bytes(local))
		zip.close_file()
	zip.close()
	return {"ok": true, "bytes": FileAccess.get_file_as_bytes(ruta).size(), "imagenes": imagenes.size()}


## Importa un .tabmap a la biblioteca. Devuelve el id nuevo o "".
static func importar(ruta: String) -> String:
	var zr := ZIPReader.new()
	if zr.open(ruta) != OK:
		return ""
	var archivos := zr.get_files()
	if not archivos.has("mapa.json"):
		zr.close()
		return ""
	var j: Variant = JSON.parse_string(zr.read_file("mapa.json").get_string_from_utf8())
	if not (j is Dictionary):
		zr.close()
		return ""
	var meta: Dictionary = {}
	if archivos.has("meta.json"):
		var mj: Variant = JSON.parse_string(zr.read_file("meta.json").get_string_from_utf8())
		if mj is Dictionary:
			meta = mj
	var idx := _indice()
	var nombre := str(meta.get("nombre", ruta.get_file().get_basename()))
	var id := _id_libre(nombre, idx)
	var carpeta_img := "%s/imagenes/%s" % [raiz, id]
	var usa_imagenes := false
	for f in archivos:
		if f.begins_with("imagenes/") and not f.ends_with("/"):
			DirAccess.make_dir_recursive_absolute(carpeta_img)
			var fa := FileAccess.open("%s/%s" % [carpeta_img, f.get_file()], FileAccess.WRITE)
			if fa:
				fa.store_buffer(zr.read_file(f))
				usa_imagenes = true
	var datos: Dictionary = OptimizarMapa.expandir(_recorrer(j, func(s: String) -> Variant:
		if s.begins_with("tabmap:imagenes/") or s.begins_with("tabmapa:imagenes/"):
			return "%s/%s" % [carpeta_img, s.get_file()]
		return s))
	var im: Image = null
	if archivos.has("miniatura.png"):
		im = Image.new()
		if im.load_png_from_buffer(zr.read_file("miniatura.png")) != OK:
			im = null
	zr.close()
	var m := {"carpeta": str(meta.get("carpeta", "")), "etiquetas": meta.get("etiquetas", []), "favorito": false, "origen": "importado"}
	guardar(nombre, datos, im, id, m)
	return id
