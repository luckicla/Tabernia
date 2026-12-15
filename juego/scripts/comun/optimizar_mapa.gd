class_name OptimizarMapa
extends RefCounted
## Optimización de mapas al guardar y exportar, "como un comprimido, sin perder calidad".
## - Los datos fuente (datos["mundo"]...) NO cambian de significado: compactar() solo quita valores por defecto y redondea a 0,001;
##   expandir() los devuelve. Un mapa compactado se abre igual en el editor.
## - hornear() crea la caché reconstruible datos["horneado"] (grupos por chunk y modelo con los uid de los objetos). Quien la use
##   (scripts/comun/horneado.gd) dibuja lo estático con MultiMesh y, si un objeto se toca o se mueve, lo saca de su grupo.
## - informe() da tamaños antes y después y objetos agrupados.
const TAM_CHUNK := 16
const DEFECTOS_OBJ := {"rot": 0.0, "esc": 1.0, "oculto": false}


static func _redondear(v: Variant) -> Variant:
	if v is float:
		return snappedf(v, 0.001)
	if v is Array:
		var r: Array = []
		for e: Variant in v:
			r.append(_redondear(e))
		return r
	if v is Dictionary:
		var d := {}
		for k: Variant in v:
			d[k] = _redondear(v[k])
		return d
	return v


## Copia compacta (sin valores por defecto, floats a 3 decimales). No toca el original.
static func compactar(datos: Dictionary) -> Dictionary:
	var d: Dictionary = _redondear(datos.duplicate(true))
	var m: Variant = d.get("mundo")
	if m is Dictionary:
		for o: Variant in (m as Dictionary).get("objetos", []):
			for k: String in DEFECTOS_OBJ:
				if (o as Dictionary).has(k) and (o as Dictionary)[k] == DEFECTOS_OBJ[k]:
					(o as Dictionary).erase(k)
		(m as Dictionary).erase("horneado")
		for k: String in ["lagos", "zonas_niebla", "dispersion", "caminos", "imagenes", "luces"]:
			if (m as Dictionary).has(k) and (m[k] as Array).is_empty():
				(m as Dictionary).erase(k)
	d["opt"] = 1
	return d


## Vuelve a poner los valores por defecto que compactar() quitó.
static func expandir(datos: Dictionary) -> Dictionary:
	var d: Dictionary = datos.duplicate(true)
	d.erase("opt")
	var m: Variant = d.get("mundo")
	if m is Dictionary:
		for o: Variant in (m as Dictionary).get("objetos", []):
			for k: String in DEFECTOS_OBJ:
				if not (o as Dictionary).has(k):
					(o as Dictionary)[k] = DEFECTOS_OBJ[k]
	return d


static func _estatico(o: Dictionary) -> bool:
	return not bool(o.get("oculto", false)) and not o.has("esc3") and not o.has("rotx") and not o.has("rotz") and not o.has("padre")


## Caché horneada: {"v":1, "hash":int, "chunk":16, "grupos":[{"modelo","cx","cz","uids":[...]}], "agrupados":n}.
static func hornear(mundo: Dictionary) -> Dictionary:
	var por: Dictionary = {}
	var n := 0
	for o: Variant in mundo.get("objetos", []):
		var od := o as Dictionary
		if not _estatico(od):
			continue
		var p: Array = od.get("pos", [0, 0, 0])
		var cx := floori(float(p[0]) / TAM_CHUNK)
		var cz := floori(float(p[2]) / TAM_CHUNK)
		var k := "%s|%d|%d" % [str(od.get("modelo", "")), cx, cz]
		if not por.has(k):
			por[k] = {"modelo": str(od.get("modelo", "")), "cx": cx, "cz": cz, "uids": []}
		(por[k]["uids"] as Array).append(str(od.get("uid", "")))
		n += 1
	var grupos: Array = []
	for k: String in por:
		if (por[k]["uids"] as Array).size() >= 2:   # un objeto solo no se agrupa
			grupos.append(por[k])
	var agr := 0
	for g: Dictionary in grupos:
		agr += (g["uids"] as Array).size()
	return {"v": 1, "hash": hash_objetos(mundo), "chunk": TAM_CHUNK, "grupos": grupos, "agrupados": agr, "objetos": n}


static func hash_objetos(mundo: Dictionary) -> int:
	return JSON.stringify(mundo.get("objetos", [])).hash()


## La caché sirve si el hash de los objetos coincide; si no hay que reconstruirla.
static func cache_valida(mundo: Dictionary) -> bool:
	var h: Variant = mundo.get("horneado")
	return h is Dictionary and int((h as Dictionary).get("hash", 0)) == hash_objetos(mundo)


static func asegurar_cache(mundo: Dictionary) -> Dictionary:
	if not cache_valida(mundo):
		mundo["horneado"] = hornear(mundo)
	return mundo["horneado"]


## Tamaños: JSON original, compacto y comprimido (zstd), y objetos agrupados.
static func informe(datos: Dictionary) -> Dictionary:
	var original := JSON.stringify(datos).to_utf8_buffer()
	var compacto := JSON.stringify(compactar(datos)).to_utf8_buffer()
	var comp := compacto.compress(FileAccess.COMPRESSION_ZSTD)
	var m: Dictionary = datos.get("mundo", {})
	var h := hornear(m)
	return {"original": original.size(), "compacto": compacto.size(), "comprimido": comp.size(),
		"objetos": (m.get("objetos", []) as Array).size(), "agrupados": int(h["agrupados"]), "grupos": (h["grupos"] as Array).size(),
		"texto": "Antes %s, compacto %s, comprimido %s. Objetos agrupados %d de %d en %d grupos." % [_kb(original.size()), _kb(compacto.size()), _kb(comp.size()),
			int(h["agrupados"]), (m.get("objetos", []) as Array).size(), (h["grupos"] as Array).size()]}


static func _kb(n: int) -> String:
	return "%.1f KB" % (n / 1024.0) if n < 1048576 else "%.2f MB" % (n / 1048576.0)
