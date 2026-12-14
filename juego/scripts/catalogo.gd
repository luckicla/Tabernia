extends Node
## Catálogo de iconos de Tabernia: corta las hojas ui_iconos_* (cuadrícula 4x4) según datos/iconos.json.
## Autoload "Catalogo".

const RUTA_DATOS := "res://datos/iconos.json"
const COLUMNAS := 4
## Las hojas son de 1024 px; se reducen una vez (Lanczos) para que los iconos se vean nítidos a 32-48 px.
const TAM_HOJA := 384

const GRUPOS := {
	"01": "launcher", "02": "master", "03": "estados", "04": "dano",
	"05": "acciones", "06": "anillos", "07": "efectos",
}

var _datos: Dictionary = {}
var _hojas: Dictionary = {}    # ruta -> ImageTexture
var _cache: Dictionary = {}    # clave -> AtlasTexture


func _init() -> void:
	var f := FileAccess.open(RUTA_DATOS, FileAccess.READ)
	if f == null:
		push_warning("Catalogo: no se puede abrir " + RUTA_DATOS)
		return
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) == TYPE_DICTIONARY:
		_datos = d


func existe(clave: String) -> bool:
	return _datos.has(clave)


func nombre(clave: String) -> String:
	return str(_datos.get(clave, {}).get("nombre", clave))


func _hoja(ruta: String) -> Texture2D:
	if _hojas.has(ruta):
		return _hojas[ruta]
	var t: Texture2D = load(ruta)
	if t == null:
		return null
	var im := t.get_image()
	if im.is_compressed():
		im.decompress()
	if im.get_width() > TAM_HOJA:
		im.resize(TAM_HOJA, TAM_HOJA, Image.INTERPOLATE_LANCZOS)
	var r := ImageTexture.create_from_image(im)
	_hojas[ruta] = r
	return r


## Icono de una clave corta ("envenenado", "medir", "niebla"...). Devuelve null si no existe.
func icono(clave: String) -> AtlasTexture:
	if _cache.has(clave):
		return _cache[clave]
	if not _datos.has(clave):
		push_warning("Catalogo: icono desconocido '%s'" % clave)
		return null
	var d: Dictionary = _datos[clave]
	var hoja := _hoja(str(d["hoja"]))
	if hoja == null:
		return null
	var tam := hoja.get_width() / COLUMNAS
	var n := int(d["casilla"]) - 1
	var a := AtlasTexture.new()
	a.atlas = hoja
	a.region = Rect2((n % COLUMNAS) * tam, (n / COLUMNAS) * tam, tam, tam)
	_cache[clave] = a
	return a


## Claves de un grupo ("launcher", "master", "estados", "dano", "acciones", "anillos", "efectos"),
## en el orden de la hoja. Sin argumento, todas.
func claves(grupo: String = "") -> Array:
	var res: Array = []
	for k in _datos:
		if grupo == "" or _grupo_de(str(_datos[k]["hoja"])) == grupo:
			res.append(k)
	res.sort_custom(func(a, b):
		var da: Dictionary = _datos[a]
		var db: Dictionary = _datos[b]
		if da["hoja"] != db["hoja"]:
			return str(da["hoja"]) < str(db["hoja"])
		return int(da["casilla"]) < int(db["casilla"]))
	return res


func _grupo_de(ruta: String) -> String:
	var n := ruta.get_file().substr(9, 2)
	return GRUPOS.get(n, "")
