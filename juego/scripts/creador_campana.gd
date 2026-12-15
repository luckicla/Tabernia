extends RefCounted
## Creador de mapas con campaña: con `--creador` y sesión válida (master) se trabaja con las escenas de esa campaña
## en la nube (tab_escenas, RPC de 004). Sin sesión, los mapas son locales (user://mapas/*.json).
## Todo son funciones estáticas; las que hablan con el servidor son corrutinas (await).
##   const Camp := preload("res://scripts/creador_campana.gd")
##   if Camp.en_nube(): var lista: Array = await Camp.cargar_escenas()
## Ver "API 0.4.0 nube" al final de PLAN.md.

const Nube := preload("res://scripts/nube.gd")
const CARPETA_LOCAL := "user://mapas"


## true si hay que trabajar con la nube: sesión real (no demo) y eres master de la campaña.
static func en_nube() -> bool:
	return Nube.hay_nube() and Sesion.es_master()


static func campana_id() -> String:
	return str(Sesion.campana.get("id", ""))


# ------------------------------------------------------------------ escenas en la nube
## Lista [{id, nombre, activa, preparada, orden}] ordenada. [] si falla o no hay nube.
static func cargar_escenas() -> Array:
	if not en_nube():
		return []
	var r = await Sesion.leer("tab_escenas?campana=eq.%s&select=id,nombre,activa,preparada,orden&order=orden.asc" % campana_id())
	return r if typeof(r) == TYPE_ARRAY else []


## {id, nombre, datos, activa} de una escena (datos tal cual están en la base: pásalos por _migrar y Prep.asegurar).
## {} si falla.
static func abrir(id: String) -> Dictionary:
	if not en_nube():
		return {}
	var r = await Sesion.leer("tab_escenas?id=eq.%s&select=id,nombre,datos,activa,preparada" % id)
	if typeof(r) != TYPE_ARRAY or (r as Array).is_empty():
		return {}
	var f: Dictionary = r[0]
	if typeof(f.get("datos")) != TYPE_DICTIONARY:
		f["datos"] = {}
	return f


## Guarda los datos con tab_guardar_escena (solo master). Antes sube a la nube las imágenes locales de `datos`
## (ver subir_locales). true si se guardó.
static func guardar(id: String, datos: Dictionary) -> bool:
	if not en_nube():
		return false
	await subir_locales(datos)
	var r = await Sesion.rpc_sb("tab_guardar_escena", {"p_escena": id, "p_datos": datos})
	return r != null


## Crea una escena preparada nueva (tab_crear_escena). datos_base vacío = escena vacía de Preparacion.
## Devuelve la fila {id, nombre, ...} o {} si falla.
static func nueva(nombre: String, datos_base: Dictionary = {}) -> Dictionary:
	if not en_nube():
		return {}
	var d := datos_base
	if not d.is_empty():
		await subir_locales(d)
	var args := {"p_campana": campana_id(), "p_nombre": nombre.left(80)}
	if not d.is_empty():
		args["p_datos"] = d
	var r = await Sesion.rpc_sb("tab_crear_escena", args)
	return r if typeof(r) == TYPE_DICTIONARY else {}


static func renombrar(id: String, nombre: String) -> bool:
	if not en_nube():
		return false
	return await Sesion.api(HTTPClient.METHOD_PATCH, "/rest/v1/tab_escenas?id=eq." + id, {"nombre": nombre.left(80)}) != null


## Pone la escena a la vista de los jugadores (la anterior pasa a preparada). El master debe avisar por el canal: evento "escena {id}".
static func activar(id: String) -> bool:
	if not en_nube():
		return false
	return await Sesion.rpc_sb("tab_activar_escena", {"p_escena": id}) != null


## Error si es la activa (devuelve false).
static func borrar(id: String) -> bool:
	if not en_nube():
		return false
	return await Sesion.rpc_sb("tab_borrar_escena", {"p_escena": id}) != null


static func ordenar(ids: Array) -> bool:
	if not en_nube():
		return false
	return await Sesion.rpc_sb("tab_ordenar_escenas", {"p_campana": campana_id(), "p_ids": ids}) != null


# ------------------------------------------------------------------ mapas locales (para importar a la campaña)
## [{nombre, ruta, modificado}] de user://mapas/*.json, el más reciente primero.
static func mapas_locales() -> Array:
	var res: Array = []
	var d := DirAccess.open(CARPETA_LOCAL)
	if d == null:
		return res
	# La biblioteca de mapas (BibliotecaMapas) guarda <id>.json y un índice biblioteca.json con los nombres.
	var nombres := {}
	for m: Variant in BibliotecaMapas.listar():
		nombres[str((m as Dictionary).get("id", ""))] = str((m as Dictionary).get("nombre", ""))
	for f in d.get_files():
		if f.get_extension().to_lower() != "json" or f == "biblioteca.json":
			continue
		var ruta := CARPETA_LOCAL + "/" + f
		var id := f.get_basename()
		res.append({"nombre": str(nombres.get(id, id)) if str(nombres.get(id, "")) != "" else id, "ruta": ruta, "modificado": FileAccess.get_modified_time(ruta), "id": id})
	res.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["modificado"] > b["modificado"])
	return res


static func leer_mapa_local(ruta: String) -> Dictionary:
	if not FileAccess.file_exists(ruta):
		return {}
	var j = JSON.parse_string(FileAccess.get_file_as_string(ruta))
	return j if typeof(j) == TYPE_DICTIONARY else {}


## Guarda un mapa local con ese nombre (sin extensión). Devuelve la ruta.
static func guardar_mapa_local(nombre: String, datos: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(CARPETA_LOCAL)
	var limpio := nombre.strip_edges().validate_filename()
	if limpio == "":
		limpio = "mapa"
	var ruta := "%s/%s.json" % [CARPETA_LOCAL, limpio]
	var f := FileAccess.open(ruta, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(datos))
	return ruta


## Importa un mapa local como escena nueva de la campaña (sube sus imágenes locales). Devuelve la fila o {}.
static func importar_local(ruta: String, nombre := "") -> Dictionary:
	var d := leer_mapa_local(ruta)
	if d.is_empty():
		return {}
	return await nueva(nombre if nombre != "" else ruta.get_file().get_basename(), d)


# ------------------------------------------------------------------ mundo generado al abrir
## true si la escena es un mundo por generar: {"v":2,"generar":{"semilla","tipo","tam"}} y aún sin terreno.
static func necesita_generar(datos: Dictionary) -> bool:
	return typeof(datos.get("generar")) == TYPE_DICTIONARY and not bool((datos.get("terreno", {}) as Dictionary).get("activo", false))


## Opciones para scripts/mundo/generador.gd: {"semilla": int, "ancho": tam, "tipo": String}. Tras generar, llama a quitar_generar.
static func opciones_generar(datos: Dictionary) -> Dictionary:
	var g: Dictionary = datos.get("generar", {})
	var tam := clampi(int(g.get("tam", 256)), 32, 2048)
	return {"semilla": int(g.get("semilla", 1)), "ancho": tam, "alto": tam, "tipo": str(g.get("tipo", "continente"))}


static func quitar_generar(datos: Dictionary) -> void:
	datos.erase("generar")


# ------------------------------------------------------------------ imágenes locales dentro de los datos
## Recorre `datos` y cambia cada imagen local ("file://..." o ruta absoluta png/jpg/webp existente) por su referencia
## "sb://" subiéndola a la carpeta de la campaña. Modifica `datos` en su sitio. Devuelve cuántas subió.
static func subir_locales(datos: Variant) -> int:
	var cache := {}
	return await _recorrer(datos, cache)


static func _es_local(s: String) -> bool:
	if s.begins_with("sb://") or s.begins_with("res://") or s.begins_with("http"):
		return false
	var ruta := s.trim_prefix("file://")
	if not (ruta.begins_with("/") or ruta.begins_with("user://") or (ruta.length() > 2 and ruta[1] == ":")):
		return false
	return ["png", "jpg", "jpeg", "webp"].has(ruta.get_extension().to_lower()) and FileAccess.file_exists(ruta)


static func _recorrer(v: Variant, cache: Dictionary) -> int:
	var n := 0
	if typeof(v) == TYPE_DICTIONARY:
		for k in (v as Dictionary).keys():
			var x = v[k]
			if typeof(x) == TYPE_STRING and _es_local(x):
				if not cache.has(x):
					cache[x] = await Nube.subir_imagen(x, Nube.carpeta_campana())
					if Nube.es_ref(cache[x]):
						n += 1
				if Nube.es_ref(cache[x]):
					v[k] = cache[x]
			elif typeof(x) == TYPE_DICTIONARY or typeof(x) == TYPE_ARRAY:
				n += await _recorrer(x, cache)
	elif typeof(v) == TYPE_ARRAY:
		for i in (v as Array).size():
			var x = v[i]
			if typeof(x) == TYPE_STRING and _es_local(x):
				if not cache.has(x):
					cache[x] = await Nube.subir_imagen(x, Nube.carpeta_campana())
					if Nube.es_ref(cache[x]):
						n += 1
				if Nube.es_ref(cache[x]):
					v[i] = cache[x]
			elif typeof(x) == TYPE_DICTIONARY or typeof(x) == TYPE_ARRAY:
				n += await _recorrer(x, cache)
	return n
