class_name LibretaHistorial
extends RefCounted
## Deshacer y rehacer por pagina con instantaneas (JSON) del contenido. Maximo 40 pasos por pagina.

const MAX := 40
const CLAVES := ["bloques", "trazos", "formas", "casillas", "sellos", "imagenes", "relojes", "tablas"]
static var _pilas: Dictionary = {}   # id de pagina -> {"u": [String], "r": [String]}


static func instantanea(datos: Dictionary) -> String:
	var d := {}
	for k in CLAVES:
		if datos.has(k):
			d[k] = datos[k]
	return JSON.stringify(d)


static func _pila(id: String) -> Dictionary:
	if not _pilas.has(id):
		_pilas[id] = {"u": [], "r": []}
	return _pilas[id]


static func empujar(id: String, datos: Dictionary) -> void:
	var p := _pila(id)
	(p["u"] as Array).append(instantanea(datos))
	if (p["u"] as Array).size() > MAX:
		(p["u"] as Array).pop_front()
	(p["r"] as Array).clear()


static func descartar_ultimo(id: String) -> void:
	var p := _pila(id)
	if not (p["u"] as Array).is_empty():
		(p["u"] as Array).pop_back()


static func puede_deshacer(id: String) -> bool:
	return not (_pila(id)["u"] as Array).is_empty()


static func puede_rehacer(id: String) -> bool:
	return not (_pila(id)["r"] as Array).is_empty()


## Devuelve true si cambio algo. Pone en "datos" la instantanea anterior.
static func deshacer(id: String, datos: Dictionary) -> bool:
	var p := _pila(id)
	if (p["u"] as Array).is_empty():
		return false
	(p["r"] as Array).append(instantanea(datos))
	_aplicar(datos, (p["u"] as Array).pop_back())
	return true


static func rehacer(id: String, datos: Dictionary) -> bool:
	var p := _pila(id)
	if (p["r"] as Array).is_empty():
		return false
	(p["u"] as Array).append(instantanea(datos))
	_aplicar(datos, (p["r"] as Array).pop_back())
	return true


static func _aplicar(datos: Dictionary, js: String) -> void:
	var d = JSON.parse_string(js)
	if typeof(d) != TYPE_DICTIONARY:
		return
	for k in CLAVES:
		if d.has(k):
			datos[k] = d[k]
		else:
			datos.erase(k)


static func olvidar(id: String) -> void:
	_pilas.erase(id)
