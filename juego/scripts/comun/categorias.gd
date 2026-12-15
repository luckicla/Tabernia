class_name Categorias
extends RefCounted
## Categoría y subcategoría de todo lo que se coloca. Sale del nombre y de la categoría del catálogo (sin duplicar datos): lo que se
## añada al paquete se clasifica solo. Orden de ORDEN = orden en que se enseñan. Uso: Categorias.de_objeto("Pino", "naturaleza") -> ["Naturaleza", "Árboles"]

const ORDEN := [
	["Mobiliario", "objeto"], ["Taberna y cocina", "ayudar"], ["Iluminación", "luz"], ["Contenedores y tesoro", "campanas"], ["Decoración", "imagen"],
	["Arquitectura", "muros"], ["Pueblo y camino", "inicio"], ["Naturaleza", "movimiento"], ["Mazmorra", "salvacion_muerte"], ["Templo y magia", "magia"],
	["Armas y herramientas", "atacar"], ["Criaturas", "enemigo"]]

## [palabras del nombre (sin tildes, la primera regla que encaja gana), categoría, subcategoría]
const REGLAS := [
	# luces
	["antorcha de pared|farol de pared", "Iluminación", "De pared"], ["arana de hierro|lampara de arana|colgante.*candel|candelabro colgante|farol colgante", "Iluminación", "Colgantes"],
	["antorcha|brasero|hoguera|farola|farol de pie|linterna de calle", "Iluminación", "De suelo y fuego"], ["vela|candel|lampara|farol", "Iluminación", "De mesa"],
	# arquitectura
	["puerta|porton|verja|cerrojo|ventana|arco \\(", "Arquitectura", "Puertas y ventanas"], ["tejado", "Arquitectura", "Tejados"], ["suelo de", "Arquitectura", "Suelos"],
	["escalera|rampa", "Arquitectura", "Escaleras y rampas"], ["columna|almena", "Arquitectura", "Columnas y almenas"], ["pared de|esquina|^pared con|muro de", "Arquitectura", "Muros"],
	# mazmorra
	["celda|grillete|potro|jaula$|^jaula \\(", "Mazmorra", "Celdas y tortura"], ["ataud|sarcofago|hueso|calavera", "Mazmorra", "Tumbas y huesos"], ["telarana|trampa", "Mazmorra", "Trampas y telarañas"],
	# tesoro y contenedores
	["cofre", "Contenedores y tesoro", "Cofres"], ["moneda|lingote|corona|caliz|gemas", "Contenedores y tesoro", "Tesoro"], ["barril|tonel|caja$|cajas|cajon de|caja de|saco", "Contenedores y tesoro", "Barriles, cajas y sacos"],
	["cesta|cubo", "Contenedores y tesoro", "Cestas y cubos"],
	# templo, magia, estudio
	["altar|iglesia|bautismal|estatua de dios|vidriera|^campana", "Templo y magia", "Templo"], ["alquimia|magico|runico", "Templo y magia", "Magia y alquimia"], ["atril|globo|escritorio", "Templo y magia", "Estudio"],
	# taberna y cocina
	["barra de|botellas", "Taberna y cocina", "Barra"], ["fogon|caldero|horno|chimenea|mesa de cocina|olla|sarten|cazo", "Taberna y cocina", "Fogones y ollas"],
	["jarra|plato|cubierto|copa|cuenco|cuchara|tabla de cortar|tinaja", "Taberna y cocina", "Vajilla"], ["cebolla|manzana|granada|ajos", "Taberna y cocina", "Comida"],
	# mobiliario
	["cama|litera|catre|cuna", "Mobiliario", "Camas"], ["mesa", "Mobiliario", "Mesas"], ["silla|sillon|mecedora|taburete|banco|trono", "Mobiliario", "Asientos"], ["libros|libreria|estante", "Mobiliario", "Estanterías"],
	["armario|comoda|mesilla|alacena|cajonera|arcon|tocador|consola", "Mobiliario", "Armarios y cómodas"], ["biombo", "Mobiliario", "Armarios y cómodas"],
	# naturaleza
	["tocon|tronco|lena$", "Naturaleza", "Troncos y leña"], ["roble|pino|abeto|sauce|arbol", "Naturaleza", "Árboles"], ["arbusto|helecho|flores|seta|jardinera|maceta", "Naturaleza", "Plantas"],
	["estalagmita|cristales", "Naturaleza", "Cueva"], ["roca|rocas|^piedra$|pena|canto|acantilado|rocosa", "Naturaleza", "Rocas"],
	# pueblo
	["casa|torre|establo|fuerte|puente|embarcadero", "Pueblo y camino", "Edificios y puentes"], ["valla", "Pueblo y camino", "Vallas"], ["carreta|carro|mercado|abrevadero", "Pueblo y camino", "Carros y mercado"],
	["tienda de campana", "Pueblo y camino", "Campamento"], ["pozo|poste|espantapajaros", "Pueblo y camino", "Calle y campo"],
	# armas
	["escudo|armadura", "Armas y herramientas", "Escudos y armaduras"], ["hacha de lenador|serrucho|martillo de madera|pala|pico|rueca|regadera|yunque", "Armas y herramientas", "Herramientas"],
	["espada|hacha|lanza|arco|daga|maza|martillo|sable|estoque|canon|armas|diana", "Armas y herramientas", "Armas"],
	# decoración
	["estatua|busto|cabeza", "Decoración", "Estatuas y trofeos"], ["jarron", "Decoración", "Jarrones"], ["espejo|cuadro|estandarte|jaula", "Decoración", "Paredes y techos"],
]
const REGLAS_CRIATURA := [
	["dragon|hidra", "Dragones e hidras"], ["esqueleto|zombi|necrofago|espectro|vampiro|liche", "No muertos"], ["golem|elemental|mimico", "Constructos y elementales"],
	["gigante de|ogro|^trol", "Gigantes"], ["lobo|huargo|oso|jabali|arana|rata|murcielago", "Bestias"], ["manticora|grifo|hipogrifo|basilisco|contemplador|minotauro|kraken", "Monstruos"],
	["trasgo|kobold|orco|gnoll|lagarto|osgo", "Pueblos salvajes"], ["bandido|cultista|caballero|arquero|mago|clerigo", "Personas"]]
## Si ninguna regla encaja, por la categoría original del catálogo.
const RESPALDO := {"muebles": ["Mobiliario", "Otros"], "dormitorio": ["Mobiliario", "Otros"], "taberna": ["Taberna y cocina", "Otros"], "cocina": ["Taberna y cocina", "Otros"], "contenedores": ["Contenedores y tesoro", "Otros"],
	"tesoro": ["Contenedores y tesoro", "Tesoro"], "luces": ["Iluminación", "Otros"], "decoracion": ["Decoración", "Otros"], "estudio_magia": ["Templo y magia", "Otros"], "templo": ["Templo y magia", "Templo"],
	"mazmorra": ["Mazmorra", "Otros"], "armas": ["Armas y herramientas", "Armas"], "herramientas": ["Armas y herramientas", "Herramientas"], "naturaleza": ["Naturaleza", "Otros"],
	"arquitectura": ["Arquitectura", "Otros"], "exterior": ["Pueblo y camino", "Otros"]}

static var _rx := {}


static func llano(t: String) -> String:
	var s := t.to_lower()
	for p: Array in [["á", "a"], ["é", "e"], ["í", "i"], ["ó", "o"], ["ú", "u"], ["ü", "u"], ["ñ", "n"]]:
		s = s.replace(p[0], p[1])
	return s


static func _encaja(patron: String, t: String) -> bool:
	if not _rx.has(patron):
		var r := RegEx.new()
		r.compile("\\b(?:%s)" % patron)      # siempre a principio de palabra: "trampa" no es "rampa"
		_rx[patron] = r
	return (_rx[patron] as RegEx).search(t) != null


static func de_objeto(nombre: String, cat: String) -> Array:
	var t := llano(nombre)
	if cat == "criaturas":
		for r: Array in REGLAS_CRIATURA:
			if _encaja(r[0], t):
				return ["Criaturas", r[1]]
		return ["Criaturas", "Otras"]
	for r: Array in REGLAS:
		if _encaja(r[0], t):
			return [r[1], r[2]]
	return RESPALDO.get(cat, ["Decoración", "Otros"])


static func icono(cat: String) -> String:
	for o: Array in ORDEN:
		if o[0] == cat:
			return o[1]
	return "objeto"


static func orden(cat: String) -> int:
	for i in ORDEN.size():
		if ORDEN[i][0] == cat:
			return i
	return 99


## "Pino (variante 2)" -> ["Pino", 2]
static func variante(nombre: String) -> Array:
	var i := nombre.find(" (variante ")
	return [nombre, 1] if i < 0 else [nombre.substr(0, i), int(nombre.substr(i + 11))]
