class_name LibretaPlantillas
extends RefCounted
## Plantillas de pagina: devuelven {"titulo", "tipo_pagina", "datos"} con bloques ya colocados.

const D := preload("res://scripts/ui/libreta/libreta_dibujo.gd")

const TIPOS := ["lisa", "rayada", "cuadricula", "hexagonos", "puntos", "mapa"]
const NOMBRES_TIPO := {
	"lisa": "Lisa", "rayada": "Rayada", "cuadricula": "Cuadrícula", "hexagonos": "Hexágonos",
	"puntos": "Puntos", "mapa": "Mapa",
}

## id, nombre, solo master
const LISTA := [
	["diario", "Diario de sesión", false],
	["pnj", "Ficha de PNJ", false],
	["lugar", "Lugar", false],
	["mision", "Misión", false],
	["inventario", "Inventario", false],
	["mazmorra", "Mapa de mazmorra", false],
	["secretos", "Secretos", true],
	["relojes", "Relojes de amenaza", true],
	["calendario", "Calendario", true],
]


static func datos_vacios() -> Dictionary:
	return {"v": 1, "bloques": [], "trazos": [], "formas": [], "casillas": {}, "sellos": [], "imagenes": [], "relojes": [], "tablas": []}


static func _b(x: float, y: float, w: float, t: String, estilo := "normal", tam := 20, color := "#2b1b0e", neg := false, cur := false) -> Dictionary:
	return {"id": D.nuevo_id(), "x": x, "y": y, "w": w, "t": t, "tam": tam, "c": color, "e": estilo, "b": neg, "i": cur}


static func _rect(x: float, y: float, w: float, h: float, grosor := 2.0) -> Dictionary:
	return {"id": D.nuevo_id(), "t": "rect", "a": [x, y], "b": [x + w, y + h], "c": "#2b1b0e", "g": grosor, "o": 0.8, "r": false}


static func _linea(x1: float, y1: float, x2: float, y2: float, grosor := 1.5) -> Dictionary:
	return {"id": D.nuevo_id(), "t": "linea", "a": [x1, y1], "b": [x2, y2], "c": "#2b1b0e", "g": grosor, "o": 0.6}


## Alinea los bloques de una pagina reglada sobre sus lineas.
static func _alinear(d: Dictionary, tipo: String) -> void:
	for b in d["bloques"]:
		b["y"] = D.snap_y_texto(float(b["y"]), b, tipo)


static func construir(id: String) -> Dictionary:
	var d := datos_vacios()
	var tipo := "lisa"
	var titulo := "Página"
	match id:
		"diario":
			tipo = "rayada"
			titulo = "Diario de sesión"
			d["bloques"] = [
				_b(70, 24, 400, "Diario de sesión", "titulo"),
				_b(70, 92, 400, "Fecha:", "normal", 20, "#2b1b0e", true),
				_b(70, 120, 400, "Presentes:", "normal", 20, "#2b1b0e", true),
				_b(70, 148, 400, "Lugar:", "normal", 20, "#2b1b0e", true),
				_b(70, 204, 400, "Lo que ocurrió", "subtitulo", 20, "#7a1f22"),
				_b(70, 232, 410, "", "normal"),
			]
			_alinear(d, tipo)
		"pnj":
			titulo = "PNJ"
			d["bloques"] = [
				_b(40, 28, 300, "Nombre del PNJ", "titulo"),
				_b(40, 86, 300, "Especie y oficio:", "normal", 19, "#2b1b0e", true),
				_b(40, 118, 300, "", "normal", 19),
				_b(40, 268, 420, "Aspecto", "subtitulo", 20, "#7a1f22"),
				_b(40, 296, 420, "", "normal", 19),
				_b(40, 404, 420, "Personalidad y motivación", "subtitulo", 20, "#7a1f22"),
				_b(40, 432, 420, "", "normal", 19),
				_b(40, 540, 420, "Secretos y ganchos", "subtitulo", 20, "#7a1f22"),
				_b(40, 568, 420, "", "normal", 19),
			]
			d["formas"] = [_rect(352, 30, 120, 150, 2.5), _rect(346, 24, 132, 162, 1.0)]
			d["bloques"].append(_b(362, 96, 100, "Retrato", "normal", 16, "#4a3720", false, true))
		"lugar":
			titulo = "Lugar"
			d["bloques"] = [
				_b(40, 28, 420, "Nombre del lugar", "titulo"),
				_b(40, 86, 420, "Descripción", "subtitulo", 20, "#7a1f22"),
				_b(40, 114, 420, "", "normal", 19),
				_b(40, 380, 420, "Gente y criaturas", "subtitulo", 20, "#7a1f22"),
				_b(40, 408, 420, "", "normal", 19, "#2b1b0e", false, false),
				_b(40, 520, 420, "Ganchos y secretos", "subtitulo", 20, "#7a1f22"),
				_b(40, 548, 420, "", "normal", 19),
			]
			d["formas"] = [_rect(40, 182, 420, 180, 2.0)]
			d["bloques"].append(_b(50, 186, 200, "Croquis", "normal", 16, "#4a3720", false, true))
		"mision":
			tipo = "rayada"
			titulo = "Misión"
			d["bloques"] = [
				_b(70, 24, 400, "Misión", "titulo"),
				_b(70, 92, 400, "Encargo de:", "normal", 20, "#2b1b0e", true),
				_b(70, 120, 400, "Recompensa:", "normal", 20, "#2b1b0e", true),
				_b(70, 176, 400, "Objetivos", "subtitulo", 20, "#7a1f22"),
				_b(70, 204, 410, "Primer objetivo\nSegundo objetivo", "lista"),
				_b(70, 372, 400, "Pistas y notas", "subtitulo", 20, "#7a1f22"),
				_b(70, 400, 410, "", "normal"),
			]
			_alinear(d, tipo)
		"inventario":
			titulo = "Inventario"
			d["bloques"] = [_b(40, 28, 420, "Inventario", "titulo"), _b(40, 90, 420, "Monedas:", "normal", 20, "#2b1b0e", true)]
			d["tablas"] = [{"id": D.nuevo_id(), "x": 40, "y": 132, "w": 420, "h": 504, "cols": 4, "rows": 14, "cab": ["Objeto", "Cant.", "Peso", "Notas"], "c": "#2b1b0e"}]
		"mazmorra":
			tipo = "cuadricula"
			titulo = "Mapa de mazmorra"
			d["bloques"] = [_b(24, 30, 300, "Mazmorra:", "normal", 20, "#7a1f22", true)]
			_alinear(d, tipo)
		"secretos":
			titulo = "Secretos"
			d["bloques"] = [_b(40, 28, 420, "Secretos", "titulo"), _b(40, 84, 420, "Lo que el grupo no sabe todavía.", "normal", 18, "#4a3720", false, true)]
			d["tablas"] = [{"id": D.nuevo_id(), "x": 40, "y": 124, "w": 420, "h": 510, "cols": 3, "rows": 11, "cab": ["Secreto", "Quién lo sabe", "Cómo se descubre"], "c": "#2b1b0e"}]
		"relojes":
			titulo = "Relojes de amenaza"
			d["bloques"] = [_b(40, 28, 420, "Relojes de amenaza", "titulo"), _b(40, 84, 420, "Pulsa con la herramienta Reloj para avanzar un segmento.", "normal", 17, "#4a3720", false, true)]
			var nombres := ["El culto despierta", "La ciudad cae", "El ritual", "La cuenta atrás"]
			var segs := [6, 8, 4, 12]
			for i in 4:
				var cx := 140.0 + (i % 2) * 220.0
				var cy := 230.0 + (i / 2) * 250.0
				d["relojes"].append({"id": D.nuevo_id(), "x": cx, "y": cy, "r": 70.0 if i != 3 else 70.0, "n": segs[i], "v": 0, "c": "#7a1f22"})
				d["bloques"].append(_b(cx - 85, cy + 82, 170, nombres[i], "normal", 18, "#2b1b0e", true))
		"calendario":
			titulo = "Calendario"
			d["bloques"] = [_b(40, 24, 300, "Mes y año", "titulo"), _b(340, 36, 130, "Día actual:", "normal", 18, "#7a1f22", true)]
			d["tablas"] = [{"id": D.nuevo_id(), "x": 20, "y": 100, "w": 460, "h": 450, "cols": 7, "rows": 6, "cab": ["Lun", "Mar", "Mié", "Jue", "Vie", "Sáb", "Dom"], "c": "#2b1b0e"}]
			d["bloques"].append(_b(40, 570, 420, "Eventos del mes", "subtitulo", 20, "#7a1f22"))
			d["bloques"].append(_b(40, 598, 420, "", "normal", 18))
		_:
			pass
	return {"titulo": titulo, "tipo_pagina": tipo, "datos": d}


## Tipo de papel recomendado para una plantilla (para el dialogo de nueva pagina).
static func tipo_de(id: String) -> String:
	return str(construir(id)["tipo_pagina"])
