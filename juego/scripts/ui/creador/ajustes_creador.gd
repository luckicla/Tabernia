class_name AjustesCreador
extends RefCounted
## Ajustes del creador de mapas (se guardan en user://creador_ajustes.json y se aplican al momento).
## Uso: AjustesCreador.v("rejilla_opacidad"), AjustesCreador.poner("gizmo_tam", 110.0). Señal estática: AjustesCreador.avisador.cambiado(clave).

class Avisador extends RefCounted:
	signal cambiado(clave: String)

const ARCHIVO := "user://creador_ajustes.json"
const DEFECTOS := {
	# cuadrícula
	"rejilla_mostrar": true, "rejilla_tam": 1.0, "rejilla_color": "#f5e6b8", "rejilla_opacidad": 0.4, "rejilla_tipo": "cuadrada",
	"rejilla_subdiv": 5, "encaje": 0.5,
	# gizmo
	"gizmo_tam": 90.0, "gizmo_paso_mover": 0.5, "gizmo_paso_rotar": 15.0, "gizmo_paso_escalar": 0.1, "gizmo_local": false,
	# cámara
	"cam_velocidad": 1.0, "cam_sensibilidad": 1.0, "cam_invertir_y": false, "cam_fov": 60.0, "cam_zoom_max": 160.0, "cam_vista_inicial": "2d",
	# vista
	"ver_colisiones": false, "ver_wireframe": false, "ver_luces": true, "ver_zonas": true, "ver_alturas": false, "ver_info_tecnica": false, "ver_rendimiento": false,
	# rendimiento
	"rend_distancia": 400.0, "rend_calidad": 1, "rend_sombras": false,
	# guardado
	"guardado_minutos": 5, "guardado_copias": 5, "guardado_carpeta": "user://mapas",
	# sonido (0 a 100)
	"snd_musica": 60, "snd_efectos": 80, "snd_ambiente": 70, "snd_musica_editar": false, "snd_pista": "hoguera",
	# catálogo
	"cat_miniatura": 84, "cat_favoritas": [],
	# atajos de herramientas (código de tecla)
	"atajos": {},
}
const ATAJOS_DEFECTO := {
	"seleccionar": KEY_V, "suelo": KEY_F, "muro": KEY_M, "habitacion": KEY_H, "hueco": KEY_P, "objeto": KEY_O, "imagen": KEY_I,
	"luz": KEY_L, "calle": KEY_C, "interior": KEY_N, "terreno": KEY_B, "vegetacion": KEY_K, "rio": KEY_J,
}
const NOMBRES_ATAJOS := {
	"seleccionar": "Seleccionar", "suelo": "Suelo", "muro": "Muro", "habitacion": "Habitación", "hueco": "Puerta o ventana",
	"objeto": "Objeto (pincel)", "imagen": "Imagen", "luz": "Luz", "calle": "Calle", "interior": "Interior",
	"terreno": "Terreno", "vegetacion": "Vegetación", "rio": "Río",
}

static var avisador := Avisador.new()
static var _d: Dictionary = {}
static var _cargado := false


static func _cargar() -> void:
	if _cargado:
		return
	_cargado = true
	_d = DEFECTOS.duplicate(true)
	if FileAccess.file_exists(ARCHIVO):
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(ARCHIVO))
		if typeof(j) == TYPE_DICTIONARY:
			for k: String in (j as Dictionary):
				if DEFECTOS.has(k):
					_d[k] = j[k]


static func v(clave: String) -> Variant:
	_cargar()
	return _d.get(clave, DEFECTOS.get(clave))


static func poner(clave: String, valor: Variant, guardar_ahora: bool = true) -> void:
	_cargar()
	_d[clave] = valor
	if guardar_ahora:
		guardar()
	avisador.cambiado.emit(clave)


## Pasa los volúmenes del creador al autoload Sonido (misma escala que ajustes.gd: música * 0,6).
static func aplicar_sonido() -> void:
	var raiz := Engine.get_main_loop() as SceneTree
	var so: Node = raiz.root.get_node_or_null("Sonido") if raiz != null else null
	if so == null:
		return
	so.set("volumen", float(v("snd_efectos")) / 100.0)
	so.set("volumen_musica", float(v("snd_musica")) / 100.0 * 0.6)
	so.call("aplicar_volumen_musica")


static func guardar() -> void:
	_cargar()
	var f := FileAccess.open(ARCHIVO, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_d))


static func restablecer() -> void:
	_cargado = true
	_d = DEFECTOS.duplicate(true)
	guardar()
	avisador.cambiado.emit("todo")


static func tecla(accion: String) -> int:
	_cargar()
	var a: Dictionary = _d.get("atajos", {})
	return int(a.get(accion, ATAJOS_DEFECTO.get(accion, KEY_NONE)))


static func poner_tecla(accion: String, codigo: int) -> void:
	_cargar()
	var a: Dictionary = (_d.get("atajos", {}) as Dictionary).duplicate()
	a[accion] = codigo
	poner("atajos", a)


static func mapa_teclas() -> Dictionary:
	var r := {}
	for k: String in ATAJOS_DEFECTO:
		r[tecla(k)] = k
	return r
