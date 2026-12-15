extends Node
## Autoload Cursor: cursores antiguos (esquemas de latón, hierro, madera y oro élfico) para TODAS las formas
## del ratón de Godot. Lee Ajustes.datos["launcher"]["cursor"] = {esquema, especial, tamano}:
##   esquema:  "laton" | "hierro" | "madera" | "oro_elfico"
##   especial: id de un cursor especial (se usa como cursor normal) o "" para el del esquema
##   tamano:   32 | 40 | 48
## MODELO: el cursor de cada momento se CALCULA cada fotograma, no se guarda como estado.
##   1. Ratón fuera de la ventana o ventana sin foco: flecha normal.
##   2. Mientras se mantiene un botón pulsado, manda el control donde se pulsó (arrastrar ventana, agarre, etc.).
##   3. Si hay un control bajo el ratón, manda su mouse_default_cursor_shape (subiendo por los padres PASS mientras sea flecha).
##   4. Si no hay control (vista 3D / mapa 2D) o está marcado con set_meta("vista", true), manda la herramienta activa.
## La mesa/editor solo dicen QUÉ herramienta hay con Cursor.herramienta("medir") ("" = ninguna); eso es un ajuste, no un estado
## del ratón: si la herramienta cambia o el ratón sale de la vista, el cursor se recalcula solo.
## El catálogo y las imágenes están en res://arte/cursores/ (los genera herramientas/cursores/preparar.py).
## Si falta el catálogo o una imagen, se deja el cursor del sistema para esa forma (nunca una imagen equivocada).

signal cambiado

const RUTA := "res://arte/cursores/"
const TAMANOS := [32, 40, 48]

## Forma de Godot -> cursor del esquema.
const FORMAS := {
	Input.CURSOR_ARROW: "normal",
	Input.CURSOR_IBEAM: "texto",
	Input.CURSOR_POINTING_HAND: "enlace",
	Input.CURSOR_CROSS: "precision",
	Input.CURSOR_WAIT: "ocupado",          # reloj de arena (bloqueado)
	Input.CURSOR_BUSY: "segundo_plano",    # flecha con reloj (se puede seguir usando)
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
var _clave_puesta := ""        # imagen que tiene ahora la forma ARROW
var _foco := true
var _dentro := true
var _pulsado := false
var _ancla: Control = null     # control donde se pulsó el botón (manda mientras dure la pulsación)
var ultimo := {"forma": Input.CURSOR_ARROW, "clave": "normal", "origen": "defecto"}   # último cálculo (para las pruebas)


func _ready() -> void:
	process_priority = 1000    # después de que Godot haya puesto su propia forma
	process_mode = Node.PROCESS_MODE_ALWAYS
	var f := FileAccess.open(RUTA + "cursores.json", FileAccess.READ)
	if f == null:
		push_warning("Cursor: no se encuentra el catálogo de cursores; se usa el cursor del sistema")
		return
	var j = JSON.parse_string(f.get_as_text())
	if typeof(j) == TYPE_DICTIONARY and j.get("esquemas") is Array:
		catalogo = j
		recargar()
	else:
		push_warning("Cursor: catálogo de cursores ilegible; se usa el cursor del sistema")


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_foco = false
			_ancla = null
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN:
			_foco = true
		NOTIFICATION_WM_MOUSE_EXIT:
			_dentro = false
		NOTIFICATION_WM_MOUSE_ENTER:
			_dentro = true


func _process(_dt: float) -> void:
	actualizar()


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


## Dice qué herramienta de la mesa/editor está activa. "" (o desconocida) = ninguna. Solo se usa sobre la vista, sin control encima.
func herramienta(nombre: String) -> void:
	_herramienta = nombre


func _clave_normal() -> String:
	return "@" + especial if especial != "" else "normal"


func _clave_herramienta() -> String:
	var h: String = str(HERRAMIENTAS.get(_herramienta, ""))
	if h == "":
		return _clave_normal()
	if h.begins_with("@"):
		return h if _datos_especial(h.substr(1)) != null else _clave_normal()
	return h


## Forma que pide un control (sube por los padres mientras sean PASS y pidan flecha).
func _forma_de(c: Control) -> int:
	var x := c
	while x != null:
		var f: int = x.get_cursor_shape(x.get_local_mouse_position())
		if f != Input.CURSOR_ARROW:
			return f
		if x.mouse_filter == Control.MOUSE_FILTER_STOP:
			break
		x = x.get_parent() as Control
	return Input.CURSOR_ARROW


## Un control a pantalla completa que hace de vista (3D o 2D del mapa) se marca con set_meta("vista", true).
func _es_vista(c: Control) -> bool:
	return c.has_meta("vista")


## Calcula el cursor que toca ahora: {"forma": Input.CursorShape, "clave": imagen de la forma ARROW, "origen": texto}.
func calcular() -> Dictionary:
	var vp := get_viewport()
	var normal := {"forma": Input.CURSOR_ARROW, "clave": _clave_normal(), "origen": "defecto"}
	if vp == null or not _foco or not _dentro:
		return normal
	if not Rect2(Vector2.ZERO, vp.get_visible_rect().size).has_point(vp.get_mouse_position()):
		return normal
	var sobre: Control = vp.gui_get_hovered_control()
	var pulsado := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)
	if pulsado and not _pulsado:
		_ancla = sobre
	elif not pulsado:
		_ancla = null
	_pulsado = pulsado
	if _ancla != null and (not is_instance_valid(_ancla) or not _ancla.is_visible_in_tree()):
		_ancla = null
	var c: Control = _ancla if (_pulsado and _ancla != null) else sobre
	if c != null and not _es_vista(c):
		var f := _forma_de(c)
		normal["forma"] = f
		normal["origen"] = "control:" + str(c.name)
		return normal
	normal["clave"] = _clave_herramienta()
	normal["origen"] = "herramienta" if _herramienta != "" else "vista"
	return normal


## Aplica el cálculo. Se llama cada fotograma; se puede llamar a mano (pruebas).
func actualizar() -> void:
	if catalogo.is_empty():
		return
	var r := calcular()
	ultimo = r
	if r["clave"] != _clave_puesta:
		_poner(Input.CURSOR_ARROW, r["clave"])
		_clave_puesta = r["clave"]
		if r["forma"] == Input.CURSOR_ARROW:
			DisplayServer.cursor_set_shape(DisplayServer.CURSOR_ARROW)
	if DisplayServer.cursor_get_shape() != r["forma"]:
		DisplayServer.cursor_set_shape(r["forma"] as DisplayServer.CursorShape)


func _aplicar_todo() -> void:
	for forma in FORMAS:
		var clave: String = FORMAS[forma]
		if forma == Input.CURSOR_ARROW:
			clave = _clave_normal()
		_poner(forma, clave)
	_clave_puesta = _clave_normal()
	cambiado.emit()


## Al cerrar se sueltan los cursores propios: si no, sus texturas siguen vivas cuando el motor cierra el renderizador y avisa de fugas.
func _exit_tree() -> void:
	for forma in FORMAS:
		Input.set_custom_mouse_cursor(null, forma as Input.CursorShape)
	_cache.clear()


func _poner(forma: int, clave: String) -> void:
	var d := _entrada(clave)
	if d.is_empty() and clave != _clave_normal() and forma == Input.CURSOR_ARROW:
		d = _entrada(_clave_normal())
	if d.is_empty():
		Input.set_custom_mouse_cursor(null, forma as Input.CursorShape)    # cursor del sistema, nunca una imagen equivocada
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
	if ent == null or not ent.has(str(tamano)) or not ent.has("base"):
		return {}
	var m: Dictionary = ent[str(tamano)]
	var ruta := "%s%s_%d.png" % [RUTA, ent["base"], tamano]
	if not ResourceLoader.exists(ruta):
		return {}
	var tex = load(ruta)
	if not (tex is Texture2D) or tex.get_width() < 1 or tex.get_width() > 256 or tex.get_height() > 256:
		return {}
	var hot := Vector2(clampf(float(m.get("x", 0)), 0.0, tex.get_width() - 1.0), clampf(float(m.get("y", 0)), 0.0, tex.get_height() - 1.0))
	var r := {"tex": tex, "hot": hot}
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
