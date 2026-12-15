extends Node
## Autoload Cursor: cursores antiguos (esquemas de latón, hierro, madera y oro élfico) para TODAS las formas
## del ratón de Godot. Lee Ajustes.datos["launcher"]["cursor"] = {esquema, especial, tamano}:
##   esquema:  "laton" | "hierro" | "madera" | "oro_elfico"
##   especial: id de un cursor especial (se usa como cursor normal) o "" para el del esquema
##   tamano:   32 | 40 | 48
## La mesa llama a Cursor.herramienta("medir") al cambiar de herramienta y Cursor.herramienta("") al soltarla.
## El catálogo y las imágenes están en res://arte/cursores/ (los genera herramientas/cursores/preparar.py).

signal cambiado

const RUTA := "res://arte/cursores/"
const TAMANOS := [32, 40, 48]

## Forma de Godot -> cursor del esquema.
const FORMAS := {
	Input.CURSOR_ARROW: "normal",
	Input.CURSOR_IBEAM: "texto",
	Input.CURSOR_POINTING_HAND: "enlace",
	Input.CURSOR_CROSS: "precision",
	Input.CURSOR_WAIT: "segundo_plano",
	Input.CURSOR_BUSY: "ocupado",
	Input.CURSOR_DRAG: "agarrar",
	Input.CURSOR_CAN_DROP: "agarrar",
	Input.CURSOR_FORBIDDEN: "no_disponible",
	Input.CURSOR_VSIZE: "vertical",
	Input.CURSOR_HSIZE: "horizontal",
	Input.CURSOR_BDIAGSIZE: "diagonal_2",
	Input.CURSOR_FDIAGSIZE: "diagonal_1",
	Input.CURSOR_MOVE: "mover",
	Input.CURSOR_VSPLIT: "vertical",
	Input.CURSOR_HSPLIT: "horizontal",
	Input.CURSOR_HELP: "ayuda",
}

## Herramienta de la mesa -> cursor del esquema ("nombre") o especial ("@id"). Lo que no está aquí usa el normal.
const HERRAMIENTAS := {
	"medir": "precision", "regla": "precision", "plantilla": "precision", "plantillas": "precision",
	"niebla": "precision", "muros": "precision", "muro": "precision", "luz": "precision",
	"dibujar": "escritura", "escribir": "escritura", "texto": "texto", "nota": "escritura",
	"mover": "mover", "objetos": "alternativa", "objeto": "alternativa",
	"enemigo": "@calavera_flecha", "enemigo_rapido": "@calavera_flecha",
	"efectos": "@varita", "efecto": "@varita", "tirada": "@dado_flecha", "tirada_secreta": "@dado_flecha",
	"enlace": "enlace", "ping": "enlace",
}

var catalogo := {}
var esquema := "laton"
var especial := ""
var tamano := 32
var _herramienta := ""
var _cache := {}


func _ready() -> void:
	var f := FileAccess.open(RUTA + "cursores.json", FileAccess.READ)
	if f == null:
		push_warning("Cursor: no se encuentra el catálogo de cursores")
		return
	var j = JSON.parse_string(f.get_as_text())
	if typeof(j) == TYPE_DICTIONARY:
		catalogo = j
	recargar()


## Vuelve a leer Ajustes.datos["launcher"]["cursor"] y lo aplica.
func recargar() -> void:
	var l: Dictionary = Ajustes.datos.get("launcher", {}) if typeof(Ajustes.datos.get("launcher", {})) == TYPE_DICTIONARY else {}
	var c: Dictionary = l.get("cursor", {}) if typeof(l.get("cursor", {})) == TYPE_DICTIONARY else {}
	var pr: Dictionary = Ajustes.propios.get("cursor", {}) if typeof(Ajustes.propios.get("cursor", {})) == TYPE_DICTIONARY else {}
	aplicar(str(pr.get("esquema", c.get("esquema", "laton"))), str(pr.get("especial", c.get("especial", ""))), int(pr.get("tamano", c.get("tamano", 32))))


func aplicar(esquema_: String, especial_: String = "", tamano_: int = 32) -> void:
	if catalogo.is_empty():
		return
	esquema = esquema_ if _datos_esquema(esquema_) != null else "laton"
	especial = especial_ if _datos_especial(especial_) != null else ""
	tamano = tamano_ if tamano_ in TAMANOS else 32
	_aplicar_todo()


func ids_esquemas() -> Array:
	var r: Array = []
	for e in catalogo.get("esquemas", []):
		r.append(e["id"])
	return r


func ids_especiales() -> Array:
	var r: Array = []
	for e in catalogo.get("especiales", []):
		r.append(e["id"])
	return r


## Cambia el cursor "normal" según la herramienta activa de la mesa. "" (o desconocida) vuelve al normal.
func herramienta(nombre: String) -> void:
	if nombre == _herramienta:
		return
	_herramienta = nombre
	_poner(Input.CURSOR_ARROW, _clave_flecha())


func _clave_flecha() -> String:
	var h: String = str(HERRAMIENTAS.get(_herramienta, ""))
	if h != "":
		if h.begins_with("@"):
			if _datos_especial(h.substr(1)) != null:
				return h
		else:
			return h
	return "@" + especial if especial != "" else "normal"


func _aplicar_todo() -> void:
	for forma in FORMAS:
		var clave: String = FORMAS[forma]
		if forma == Input.CURSOR_ARROW:
			clave = _clave_flecha()
		_poner(forma, clave)
	cambiado.emit()


## Al cerrar se sueltan los cursores propios: si no, sus texturas siguen vivas cuando el motor cierra el renderizador y avisa de fugas.
func _exit_tree() -> void:
	for forma in FORMAS:
		Input.set_custom_mouse_cursor(null, forma as Input.CursorShape)
	_cache.clear()


func _poner(forma: int, clave: String) -> void:
	var d := _entrada(clave)
	if d.is_empty():
		return
	Input.set_custom_mouse_cursor(d["tex"], forma as Input.CursorShape, d["hot"])


## {"tex": Texture2D, "hot": Vector2} de un cursor del esquema ("normal") o especial ("@calavera_flecha").
func _entrada(clave: String) -> Dictionary:
	var k := "%s|%s|%d" % [esquema, clave, tamano]
	if _cache.has(k):
		return _cache[k]
	var ent = null
	if clave.begins_with("@"):
		ent = _datos_especial(clave.substr(1))
	else:
		var esq = _datos_esquema(esquema)
		if esq != null:
			ent = esq["cursores"].get(clave)
	if ent == null or not ent.has(str(tamano)):
		return {}
	var m: Dictionary = ent[str(tamano)]
	var tex: Texture2D = load("%s%s_%d.png" % [RUTA, ent["base"], tamano])
	if tex == null:
		return {}
	var r := {"tex": tex, "hot": Vector2(float(m["x"]), float(m["y"]))}
	_cache[k] = r
	return r


func _datos_esquema(id: String):
	for e in catalogo.get("esquemas", []):
		if e["id"] == id:
			return e
	return null


func _datos_especial(id: String):
	if id == "":
		return null
	for e in catalogo.get("especiales", []):
		if e["id"] == id:
			return e
	return null
