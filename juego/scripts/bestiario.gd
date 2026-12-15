class_name Bestiario
extends RefCounted
## Bestiario del SRD 5.2 (CC BY 4.0) en español. Carga res://datos/bestiario.json una sola vez.
## Atribución completa en res://datos/LICENCIA_SRD.md.
##
## Bestiario.buscar("trasgo")                -> Array de criaturas (Dictionary)
## Bestiario.buscar("", 0.0, 2.0, "dragon")  -> filtra por VD (mín. y máx.) y tipo ("dragon", "beast"...)
## Bestiario.criatura("goblin-warrior")      -> Dictionary (vacío si no existe)
## Campos: id, nombre, nombre_en, es, tamano, tipo, tipo_clave, alineamiento, ca, pg, dados_pg, velocidad,
## car {fue, des, con, int, sab, car}, salvaciones, habilidades, resistencias, vulnerabilidades, inmunidades,
## inmunidades_estado, sentidos, idiomas, vd, vd_num, px, bon_comp, rasgos, acciones, acciones_adicionales,
## reacciones, acciones_legendarias (cada una {nombre, desc}).

const RUTA := "res://datos/bestiario.json"
const TIPOS := {
	"aberration": "Aberración", "beast": "Bestia", "celestial": "Celestial", "construct": "Constructo",
	"dragon": "Dragón", "elemental": "Elemental", "fey": "Feérico", "fiend": "Infernal", "giant": "Gigante",
	"humanoid": "Humanoide", "monstrosity": "Monstruosidad", "ooze": "Cieno", "plant": "Planta",
	"undead": "No muerto", "swarm of tiny beasts": "Enjambre de bestias", "swarm of tiny undead": "Enjambre de no muertos",
}
const LICENCIA := "Contiene material del SRD 5.2.1 de Wizards of the Coast LLC (CC BY 4.0). Traducción de Tabernia."

static var _lista: Array = []
static var _por_id: Dictionary = {}
static var _cargado := false


static func _cargar() -> void:
	if _cargado:
		return
	_cargado = true
	var f := FileAccess.open(RUTA, FileAccess.READ)
	if f == null:
		push_warning("Bestiario: no se puede abrir " + RUTA)
		return
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		push_warning("Bestiario: JSON no válido")
		return
	for c in d.get("criaturas", []):
		_lista.append(c)
		_por_id[str(c["id"])] = c


## Añade (o reemplaza) una criatura creada por un usuario (tab_criaturas). Lleva "origen": "propia" y, si tiene modelo, "modelo"/"escala".
static func registrar(c: Dictionary) -> void:
	_cargar()
	var id := str(c.get("id", ""))
	if id == "":
		return
	if _por_id.has(id):
		_lista.erase(_por_id[id])
	_lista.append(c)
	_por_id[id] = c


## Minúsculas y sin tildes, para buscar "dragon" y encontrar "Dragón".
static func normalizar(t: String) -> String:
	var r := t.to_lower()
	for par in [["á", "a"], ["é", "e"], ["í", "i"], ["ó", "o"], ["ú", "u"], ["ü", "u"], ["ñ", "n"]]:
		r = r.replace(par[0], par[1])
	return r


static func todas() -> Array:
	_cargar()
	return _lista


static func criatura(id: String) -> Dictionary:
	_cargar()
	return (_por_id.get(id, {}) as Dictionary).duplicate(true)


## Busca por nombre (español o inglés). vd_min/vd_max < 0 = sin límite; tipo "" = todos.
static func buscar(texto: String = "", vd_min: float = -1.0, vd_max: float = -1.0, tipo: String = "") -> Array:
	_cargar()
	var q := normalizar(texto.strip_edges())
	var res: Array = []
	for c in _lista:
		var vd := float(c.get("vd_num", 0))
		if vd_min >= 0.0 and vd < vd_min:
			continue
		if vd_max >= 0.0 and vd > vd_max:
			continue
		if tipo != "" and str(c.get("tipo_clave", "")) != tipo:
			continue
		if q != "" and not (normalizar(str(c["nombre"])).contains(q) or normalizar(str(c["nombre_en"])).contains(q)):
			continue
		res.append(c)
	return res


## Tipos que existen, como [[clave, nombre], ...] ordenados por nombre.
static func tipos() -> Array:
	_cargar()
	var vistos := {}
	for c in _lista:
		vistos[str(c["tipo_clave"])] = str(c["tipo"])
	var res: Array = []
	for k in vistos:
		res.append([k, vistos[k]])
	res.sort_custom(func(a, b): return a[1] < b[1])
	return res


## Modificador de una característica (10 -> 0, 15 -> +2).
static func mod(valor: int) -> int:
	return int(floor((valor - 10) / 2.0))


static func texto_mod(m: int) -> String:
	return ("+%d" % m) if m >= 0 else ("%d" % m)
