extends RefCounted
## Tipos de terreno del Pintor de mundos: cada tipo sabe qué relieve da (altura base, amplitud, cresta, rugosidad),
## qué textura pide (peso sobre las 4 capas del terreno: hierba, tierra, roca, nieve), qué densidad de árboles
## trae de serie y de qué color se pinta en el mapa 2D.
## Alturas en casillas (1 casilla = 1,5 m) con el mar a 0.

const LIBRE := 255          ## sin tipo: la altura viene entera del relieve ya existente (mapas generados o esculpidos)

const OCEANO := 0
const POCA_AGUA := 1
const PLAYA := 2
const LLANURA := 3
const PRADERA := 4
const BOSQUE := 5
const COLINAS := 6
const MONTANAS := 7
const NEVADAS := 8
const PANTANO := 9
const DESIERTO := 10

const DEFS := [
	{"id": "oceano", "nombre": "Océano profundo", "color": Color("1b3a6b"), "base": -9.0, "amp": 0.8, "cresta": 0.0, "rugo": 0.3,
		"capas": [0, 255, 0, 0], "arboles": 0.0, "ayuda": "Mar abierto, hondo y oscuro."},
	{"id": "poca", "nombre": "Agua poco profunda", "color": Color("3b78a8"), "base": -2.4, "amp": 0.4, "cresta": 0.0, "rugo": 0.3,
		"capas": [0, 255, 0, 0], "arboles": 0.0, "ayuda": "Bajíos y aguas de costa, claras."},
	{"id": "playa", "nombre": "Playa", "color": Color("e4d49a"), "base": 0.55, "amp": 0.12, "cresta": 0.0, "rugo": 0.2,
		"capas": [0, 255, 0, 0], "arboles": 0.0, "ayuda": "Arena justo sobre el mar."},
	{"id": "llanura", "nombre": "Llanura", "color": Color("a3c872"), "base": 1.7, "amp": 0.5, "cresta": 0.0, "rugo": 0.2,
		"capas": [255, 0, 0, 0], "arboles": 0.0, "ayuda": "Terreno llano y despejado."},
	{"id": "pradera", "nombre": "Pradera", "color": Color("7fae4e"), "base": 2.3, "amp": 1.4, "cresta": 0.0, "rugo": 0.4,
		"capas": [230, 25, 0, 0], "arboles": 0.04, "ayuda": "Lomas suaves con hierba y algún árbol suelto."},
	{"id": "bosque", "nombre": "Bosque", "color": Color("2f6b34"), "base": 2.8, "amp": 1.7, "cresta": 0.0, "rugo": 0.5,
		"capas": [205, 50, 0, 0], "arboles": 0.85, "ayuda": "Terreno ondulado con árboles."},
	{"id": "colinas", "nombre": "Colinas", "color": Color("a89a5c"), "base": 6.5, "amp": 4.5, "cresta": 0.0, "rugo": 0.5,
		"capas": [140, 40, 50, 0], "arboles": 0.12, "ayuda": "Cerros redondeados."},
	{"id": "montanas", "nombre": "Montañas", "color": Color("8a7f74"), "base": 16.0, "amp": 14.0, "cresta": 0.85, "rugo": 0.6,
		"capas": [12, 0, 230, 13], "arboles": 0.0, "ayuda": "Picos y crestas de roca."},
	{"id": "nevadas", "nombre": "Montañas nevadas", "color": Color("f0f3f7"), "base": 25.0, "amp": 17.0, "cresta": 1.0, "rugo": 0.6,
		"capas": [0, 0, 64, 191], "arboles": 0.0, "ayuda": "Cumbres altas cubiertas de nieve."},
	{"id": "pantano", "nombre": "Pantano", "color": Color("55704a"), "base": 0.35, "amp": 0.3, "cresta": 0.0, "rugo": 0.7,
		"capas": [115, 140, 0, 0], "arboles": 0.15, "ayuda": "Tierra encharcada, a ras del agua."},
	{"id": "desierto", "nombre": "Desierto", "color": Color("d8b46a"), "base": 2.2, "amp": 1.8, "cresta": 0.0, "rugo": 0.25,
		"capas": [0, 217, 38, 0], "arboles": 0.0, "ayuda": "Dunas y arena seca."},
]

const COLOR_AGUA_POCA := Color("4d93bd")
const COLOR_AGUA_HONDA := Color("1b3a6b")
const COLOR_RIO := Color("4a8fc0")
const COLOR_LAGO := Color("3f86b5")

## Estilos de suelo (qué material va en cada una de las 4 capas), por ids del paquete de recursos.
const ESTILOS := {
	"templado": {"nombre": "Templado", "capas": ["hierba_verde_v1", "arena_de_playa_v1", "roca_gris_v1", "nieve_v1"]},
	"arido": {"nombre": "Árido", "capas": ["hierba_seca_v1", "arena_de_desierto_v1", "roca_de_acantilado_v1", "grava_v1"]},
	"frio": {"nombre": "Frío", "capas": ["musgo_v1", "grava_v1", "roca_gris_v1", "nieve_v1"]},
	"oscuro": {"nombre": "Tierras oscuras", "capas": ["hojas_secas_v1", "terreno_barro_v1", "roca_de_acantilado_v1", "ceniza_volcanica_v1"]},
}
const NOMBRES_CAPA := ["Hierba", "Tierra o arena", "Roca", "Nieve o cumbres"]
const CLAVES_CAPA := ["hierba", "tierra", "roca", "nieve"]


static func def(t: int) -> Dictionary:
	return DEFS[clampi(t, 0, DEFS.size() - 1)]


static func n() -> int:
	return DEFS.size()


## Color del mapa para un tipo.
static func color(t: int) -> Color:
	if t == LIBRE or t < 0 or t >= DEFS.size():
		return Color("9aa07a")
	return DEFS[t]["color"]


## Color de un punto sin tipo (mapa generado): por altura sobre el mar relativa a la altura máxima del mapa.
static func color_libre(h: float, mar: float, pendiente: float, hmax: float = 40.0) -> Color:
	var n := (h - mar) / maxf(hmax - mar, 12.0)
	var c: Color
	if n < 0.025:
		c = Color("e4d49a")
	elif n < 0.12:
		c = Color("86b35a").lerp(Color("a3c872"), clampf((n - 0.025) / 0.095, 0.0, 1.0)).lerp(Color("86b35a"), 0.5)
	elif n < 0.3:
		c = Color("86b35a").lerp(Color("a89a5c"), clampf((n - 0.12) / 0.18, 0.0, 1.0))
	elif n < 0.55:
		c = Color("a89a5c").lerp(Color("8a7f74"), clampf((n - 0.3) / 0.25, 0.0, 1.0))
	else:
		c = Color("8a7f74").lerp(Color("f0f3f7"), clampf((n - 0.55) / 0.35, 0.0, 1.0))
	if pendiente > 0.45:
		c = c.lerp(Color("8a7f74"), clampf((pendiente - 0.45) * 1.4, 0.0, 0.7))
	return c
