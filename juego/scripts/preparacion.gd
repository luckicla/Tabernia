extends RefCounted
## Preparación del master: lógica sin interfaz sobre el diccionario `datos` de una escena.
## Todas las funciones son estáticas. Las que cambian algo modifican `datos` en su sitio y devuelven
## una lista de eventos para emitir: [{"evento": "ficha", "datos": {...}}, ...].
## main.gd debe, para cada evento, aplicarlo en local (igual que si lo recibiera, ver PLAN.md) y mandarlo por el canal.
##
## datos["encuentros"] = [{id, nombre, fichas:{<id>: ficha}, estado:"preparado|activo|terminado", notas, tirar_iniciativa, visibles}]
## datos["preparado"]  = {notas:String, imagenes:[{id,titulo,url}], textos:[{id,titulo,texto}],
##                        tiradas:[{id,etiqueta,formula}], momentos:[{id,nombre,acciones:[{tipo,...}]}]}

const PISTAS := ["hoguera", "tienda", "bazar", "batalla", "batalla_jefe", "menu"]
const ESTADOS := ["preparado", "activo", "terminado"]
const TIPOS_ACCION := ["encuentro", "hora", "musica", "imagen", "niebla", "texto", "sonido"]
const PREFIJO_FANTASMA := "fantasma:"


# ------------------------------------------------------------------ utilidades
static func nuevo_id(prefijo: String = "p") -> String:
	return "%s_%d_%d" % [prefijo, Time.get_ticks_msec(), randi() % 100000]


## Deja `datos` con las claves de preparación (sin tocar lo que ya haya).
static func asegurar(datos: Dictionary) -> Dictionary:
	if typeof(datos.get("encuentros")) != TYPE_ARRAY:
		datos["encuentros"] = []
	if typeof(datos.get("preparado")) != TYPE_DICTIONARY:
		datos["preparado"] = {}
	var p: Dictionary = datos["preparado"]
	if typeof(p.get("notas")) != TYPE_STRING:
		p["notas"] = ""
	for k in ["imagenes", "textos", "tiradas", "momentos"]:
		if typeof(p.get(k)) != TYPE_ARRAY:
			p[k] = []
	for e in datos["encuentros"]:
		if typeof(e.get("fichas")) != TYPE_DICTIONARY:
			e["fichas"] = {}
		if not ESTADOS.has(str(e.get("estado", ""))):
			e["estado"] = "preparado"
	return datos


## Copia de la escena para los jugadores: sin encuentros ni preparación (que no se vean enemigos ni secretos).
static func datos_para_jugadores(datos: Dictionary) -> Dictionary:
	var d: Dictionary = datos.duplicate(true)
	d.erase("encuentros")
	d.erase("preparado")
	return d


## Datos de una escena nueva y vacía.
static func escena_vacia(ancho: int = 24, alto: int = 16, fondo: String = "") -> Dictionary:
	var d := {"v": 2, "ancho": ancho, "alto": alto, "casilla_m": 1.5, "fichas": {}}
	if fondo != "":
		d["fondo"] = fondo
	return asegurar(d)


## Copia para duplicar una escena: encuentros reiniciados a "preparado" y sin iniciativa en marcha.
static func duplicar_datos(datos: Dictionary) -> Dictionary:
	var d: Dictionary = datos.duplicate(true)
	asegurar(d)
	for e in d["encuentros"]:
		e["estado"] = "preparado"
	d["iniciativa"] = {"orden": [], "turno": 0, "ronda": 1}
	return d


## Nombre libre para una copia: "Taberna" -> "Taberna (copia)" -> "Taberna (copia 2)".
static func nombre_copia(nombre: String, existentes: Array) -> String:
	var base := nombre.strip_edges()
	var n := base + " (copia)"
	var i := 2
	while existentes.has(n):
		n = "%s (copia %d)" % [base, i]
		i += 1
	return n


# ------------------------------------------------------------------ encuentros
static func buscar_encuentro(datos: Dictionary, id: String) -> Dictionary:
	asegurar(datos)
	for e in datos["encuentros"]:
		if str(e.get("id", "")) == id:
			return e
	return {}


static func crear_encuentro(datos: Dictionary, nombre: String = "Encuentro nuevo") -> String:
	asegurar(datos)
	var id := nuevo_id("enc")
	datos["encuentros"].append({"id": id, "nombre": nombre, "fichas": {}, "estado": "preparado",
		"notas": "", "tirar_iniciativa": true, "visibles": true})
	return id


static func duplicar_encuentro(datos: Dictionary, id: String) -> String:
	var e := buscar_encuentro(datos, id)
	if e.is_empty():
		return ""
	var c: Dictionary = e.duplicate(true)
	c["id"] = nuevo_id("enc")
	c["nombre"] = str(e.get("nombre", "")) + " (copia)"
	c["estado"] = "preparado"
	var fichas := {}
	for fid in c["fichas"]:
		fichas[nuevo_id("e")] = c["fichas"][fid]
	c["fichas"] = fichas
	datos["encuentros"].append(c)
	return str(c["id"])


static func borrar_encuentro(datos: Dictionary, id: String) -> Array:
	var eventos := []
	var e := buscar_encuentro(datos, id)
	if e.is_empty():
		return eventos
	if str(e.get("estado", "")) == "activo":
		eventos = retirar_encuentro(datos, id)
	datos["encuentros"] = datos["encuentros"].filter(func(x): return str(x.get("id", "")) != id)
	return eventos


## Ficha nueva de enemigo o PNJ para un encuentro. Devuelve el id de la ficha.
static func anadir_ficha(datos: Dictionary, enc_id: String, ficha: Dictionary = {}) -> String:
	var e := buscar_encuentro(datos, enc_id)
	if e.is_empty():
		return ""
	var tipo := str(ficha.get("tipo", "enemigo"))
	var n := 1
	for f in e["fichas"].values():
		if str(f.get("tipo", "")) == tipo:
			n += 1
	var base := {"x": 0, "y": 0, "tipo": tipo, "nombre": ("Enemigo %d" if tipo == "enemigo" else "PNJ %d") % n,
		"color": "#7a1f22" if tipo == "enemigo" else "#8fb6e0", "imagen": "",
		"pg": 10, "pg_max": 10, "ca": 12, "estados": [], "oculto": false, "mult_dano": 1.0, "tam": 1}
	base.merge(ficha, true)
	var id := nuevo_id("e")
	e["fichas"][id] = base
	return id


static func quitar_ficha(datos: Dictionary, enc_id: String, ficha_id: String) -> void:
	var e := buscar_encuentro(datos, enc_id)
	if not e.is_empty():
		e["fichas"].erase(ficha_id)


static func poner_en_casilla(datos: Dictionary, enc_id: String, ficha_id: String, x: int, y: int) -> void:
	var e := buscar_encuentro(datos, enc_id)
	if e.is_empty() or not e["fichas"].has(ficha_id):
		return
	e["fichas"][ficha_id]["x"] = clampi(x, 0, int(datos.get("ancho", 24)) - 1)
	e["fichas"][ficha_id]["y"] = clampi(y, 0, int(datos.get("alto", 16)) - 1)


## Fichas fantasma de un encuentro para dibujarlas translúcidas en la mesa.
## Devuelve {"fantasma:<ficha>": ficha con "oculto": true}; la mesa ya pinta las ocultas a medias para el master.
static func fantasmas(datos: Dictionary, enc_id: String) -> Dictionary:
	var res := {}
	var e := buscar_encuentro(datos, enc_id)
	if e.is_empty():
		return res
	for fid in e["fichas"]:
		var f: Dictionary = e["fichas"][fid].duplicate(true)
		f["oculto"] = true
		f["fantasma"] = true
		res[PREFIJO_FANTASMA + fid] = f
	return res


static func es_fantasma(id: String) -> bool:
	return id.begins_with(PREFIJO_FANTASMA)


## Activa un encuentro: sus fichas pasan a datos["fichas"] (visibles u ocultas), opcionalmente se tira la
## iniciativa y suena el rugido. Eventos: ficha*, iniciativa?, sonido.
static func activar_encuentro(datos: Dictionary, enc_id: String, visibles: bool = true, tirar_iniciativa: bool = true) -> Array:
	var eventos := []
	var e := buscar_encuentro(datos, enc_id)
	if e.is_empty() or e["fichas"].is_empty():
		return eventos
	e["visibles"] = visibles
	e["tirar_iniciativa"] = tirar_iniciativa
	e["estado"] = "activo"
	var nuevas := []
	for fid in e["fichas"]:
		var f: Dictionary = e["fichas"][fid].duplicate(true)
		f["oculto"] = not visibles
		f["encuentro"] = enc_id
		datos["fichas"][fid] = f
		nuevas.append(fid)
		eventos.append({"evento": "ficha", "datos": {"id": fid, "datos": f}})
	if tirar_iniciativa:
		eventos.append(_tirar_iniciativa(datos, nuevas))
	eventos.append({"evento": "sonido", "datos": {"grupo": "rugido"}})
	return eventos


## Revela las fichas ocultas de un encuentro ya activo.
static func revelar_encuentro(datos: Dictionary, enc_id: String) -> Array:
	var eventos := []
	for fid in datos["fichas"]:
		var f: Dictionary = datos["fichas"][fid]
		if str(f.get("encuentro", "")) == enc_id and bool(f.get("oculto", false)):
			f["oculto"] = false
			eventos.append({"evento": "ficha", "datos": {"id": fid, "datos": f}})
	var e := buscar_encuentro(datos, enc_id)
	if not e.is_empty():
		e["visibles"] = true
	return eventos


## Quita de la mesa las fichas del encuentro (y de la iniciativa) y lo deja otra vez en "preparado".
## Antes de retirar se copia al encuentro el estado actual (PG, estados) para no perderlo.
static func retirar_encuentro(datos: Dictionary, enc_id: String) -> Array:
	var eventos := []
	var e := buscar_encuentro(datos, enc_id)
	if e.is_empty():
		return eventos
	for fid in e["fichas"].keys():
		if datos["fichas"].has(fid):
			var f: Dictionary = datos["fichas"][fid].duplicate(true)
			f.erase("encuentro")
			f["oculto"] = false
			e["fichas"][fid] = f
			datos["fichas"].erase(fid)
			eventos.append({"evento": "quitar", "datos": {"id": fid}})
	e["estado"] = "preparado"
	eventos.append_array(_limpiar_iniciativa(datos, e["fichas"].keys()))
	return eventos


## Marca el encuentro como terminado. Las fichas se quedan en la mesa (el master las borra cuando quiera),
## pero salen de la iniciativa; si ya no queda nadie, vuelve la música tranquila.
static func terminar_encuentro(datos: Dictionary, enc_id: String) -> Array:
	var e := buscar_encuentro(datos, enc_id)
	if e.is_empty():
		return []
	e["estado"] = "terminado"
	var eventos := _limpiar_iniciativa(datos, e["fichas"].keys())
	if datos["iniciativa"]["orden"].is_empty():
		eventos.append({"evento": "musica", "datos": {"nombre": "hoguera"}})
	return eventos


static func reabrir_encuentro(datos: Dictionary, enc_id: String) -> void:
	var e := buscar_encuentro(datos, enc_id)
	if not e.is_empty():
		e["estado"] = "preparado"


static func _tirar_iniciativa(datos: Dictionary, ids: Array) -> Dictionary:
	if typeof(datos.get("iniciativa")) != TYPE_DICTIONARY:
		datos["iniciativa"] = {"orden": [], "turno": 0, "ronda": 1}
	var ini: Dictionary = datos["iniciativa"]
	var orden: Array = ini.get("orden", [])
	var vacia := orden.is_empty()
	var lista: Array = datos["fichas"].keys() if vacia else ids   # sin combate en marcha, entran todos (como "Tirar todos")
	var presentes := {}
	for o in orden:
		presentes[str(o.get("id", ""))] = true
	for id in lista:
		if not presentes.has(id):
			orden.append({"id": id, "valor": randi_range(1, 20)})
	orden.sort_custom(func(a, b): return a["valor"] > b["valor"])
	ini["orden"] = orden
	if vacia:
		ini["turno"] = 0
		ini["ronda"] = 1
	return {"evento": "iniciativa", "datos": ini}


static func _limpiar_iniciativa(datos: Dictionary, ids: Array) -> Array:
	var ini = datos.get("iniciativa")
	if typeof(ini) != TYPE_DICTIONARY or ini.get("orden", []).is_empty():
		return []
	var antes: int = ini["orden"].size()
	ini["orden"] = ini["orden"].filter(func(o): return not ids.has(str(o.get("id", ""))))
	if ini["orden"].size() == antes:
		return []
	ini["turno"] = clampi(int(ini.get("turno", 0)), 0, maxi(0, ini["orden"].size() - 1))
	return [{"evento": "iniciativa", "datos": ini}]


# ------------------------------------------------------------------ imágenes, textos y tiradas guardadas
static func anadir_imagen(datos: Dictionary, titulo: String, url: String) -> String:
	asegurar(datos)
	var id := nuevo_id("img")
	datos["preparado"]["imagenes"].append({"id": id, "titulo": titulo, "url": url})
	return id


static func anadir_texto(datos: Dictionary, titulo: String, texto: String) -> String:
	asegurar(datos)
	var id := nuevo_id("txt")
	datos["preparado"]["textos"].append({"id": id, "titulo": titulo, "texto": texto})
	return id


static func anadir_tirada(datos: Dictionary, etiqueta: String, formula: String) -> String:
	asegurar(datos)
	var id := nuevo_id("tir")
	datos["preparado"]["tiradas"].append({"id": id, "etiqueta": etiqueta, "formula": formula})
	return id


static func quitar_de(datos: Dictionary, lista: String, id: String) -> void:
	asegurar(datos)
	if datos["preparado"].has(lista):
		datos["preparado"][lista] = datos["preparado"][lista].filter(func(x): return str(x.get("id", "")) != id)


static func buscar_en(datos: Dictionary, lista: String, id: String) -> Dictionary:
	asegurar(datos)
	for x in datos["preparado"].get(lista, []):
		if str(x.get("id", "")) == id:
			return x
	return {}


## Evento para enseñar una imagen a todos. `url` puede ser http(s) o res://.
static func mostrar_imagen(url: String, titulo: String) -> Array:
	if url.strip_edges() == "":
		return []
	return [{"evento": "mostrar_imagen", "datos": {"url": url.strip_edges(), "titulo": titulo}}]


## Evento de crónica con el texto para leer en voz alta (en cursiva y con marco, bbcode escapado).
static func texto_a_cronica(titulo: String, texto: String) -> Array:
	if texto.strip_edges() == "":
		return []
	var t := texto.strip_edges().replace("[", "[lb]")
	var cab := ("[b]%s[/b]\n" % titulo.replace("[", "[lb]")) if titulo != "" else ""
	return [{"evento": "cronica", "datos": {"texto": "[color=#c9a56a]%s[i]%s[/i][/color]" % [cab, t]}}]


## Resultado de una tirada guardada como evento "tirada" ya redactado (quien: nombre del master).
## Devuelve [] si la fórmula no es válida. `secreta` -> solo para el master (sin eventos).
static func tirar_guardada(formula: String, etiqueta: String, quien: String) -> Dictionary:
	var re := RegEx.new()
	re.compile("^(\\d*)d(\\d+)([+-]\\d+)?$")
	var m := re.search(formula.to_lower().replace(" ", ""))
	if m == null:
		return {}
	var n := clampi(int(m.get_string(1)) if m.get_string(1) != "" else 1, 1, 50)
	var caras := clampi(int(m.get_string(2)), 2, 1000)
	var suma := int(m.get_string(3)) if m.get_string(3) != "" else 0
	var total := suma
	var tiradas := []
	for i in n:
		var r := randi_range(1, caras)
		tiradas.append(str(r))
		total += r
	var detalle := ""
	if n > 1 or suma != 0:
		detalle = " [color=#a8916c](%s)[/color]" % ", ".join(PackedStringArray(tiradas))
	var texto := "[b]%s[/b] tira %s%s: [color=#e9c477][b]%d[/b][/color]%s" % [
		quien.replace("[", "[lb]"), formula, (" (" + etiqueta.replace("[", "[lb]") + ")") if etiqueta != "" else "", total, detalle]
	return {"evento": "tirada", "datos": {"texto": texto}}


# ------------------------------------------------------------------ momentos
## Momento: {id, nombre, acciones:[{tipo, ...}]}. Tipos de acción:
##  encuentro {encuentro:id, visibles:bool, iniciativa:bool}   hora {hora:float}   musica {nombre}
##  imagen {imagen:id}   niebla {accion:"revelar|tapar|activar|desactivar", rect:[x,y,w,h]?}
##  texto {texto:id}   sonido {grupo}
static func crear_momento(datos: Dictionary, nombre: String = "Momento nuevo") -> String:
	asegurar(datos)
	var id := nuevo_id("mom")
	datos["preparado"]["momentos"].append({"id": id, "nombre": nombre, "acciones": []})
	return id


static func descripcion_accion(datos: Dictionary, a: Dictionary) -> String:
	match str(a.get("tipo", "")):
		"encuentro":
			var e := buscar_encuentro(datos, str(a.get("encuentro", "")))
			return "Activar encuentro: %s" % str(e.get("nombre", "(borrado)"))
		"hora":
			return "Hora del día: %s" % hora_texto(float(a.get("hora", 12.0)))
		"musica":
			return "Música: %s" % str(a.get("nombre", "silencio") if str(a.get("nombre", "")) != "" else "silencio")
		"imagen":
			return "Mostrar imagen: %s" % str(buscar_en(datos, "imagenes", str(a.get("imagen", ""))).get("titulo", "(borrada)"))
		"niebla":
			return "Niebla: %s" % str(a.get("accion", "revelar"))
		"texto":
			return "Leer: %s" % str(buscar_en(datos, "textos", str(a.get("texto", ""))).get("titulo", "(borrado)"))
		"sonido":
			return "Sonido: %s" % str(a.get("grupo", ""))
	return "?"


static func hora_texto(h: float) -> String:
	var hh := int(floor(h)) % 24
	var mm := int(round((h - floor(h)) * 60.0)) % 60
	return "%02d:%02d" % [hh, mm]


## Ejecuta las acciones del momento en orden. Devuelve todos los eventos juntos.
static func ejecutar_momento(datos: Dictionary, momento_id: String) -> Array:
	var eventos := []
	var m := buscar_en(datos, "momentos", momento_id)
	for a in m.get("acciones", []):
		eventos.append_array(ejecutar_accion(datos, a))
	return eventos


static func ejecutar_accion(datos: Dictionary, a: Dictionary) -> Array:
	asegurar(datos)
	match str(a.get("tipo", "")):
		"encuentro":
			var e := buscar_encuentro(datos, str(a.get("encuentro", "")))
			return activar_encuentro(datos, str(a.get("encuentro", "")),
				bool(a.get("visibles", e.get("visibles", true))), bool(a.get("iniciativa", e.get("tirar_iniciativa", true))))
		"hora":
			return cambiar_hora(datos, float(a.get("hora", 12.0)))
		"musica":
			return [{"evento": "musica", "datos": {"nombre": str(a.get("nombre", ""))}}]
		"imagen":
			var im := buscar_en(datos, "imagenes", str(a.get("imagen", "")))
			return mostrar_imagen(str(im.get("url", "")), str(im.get("titulo", "")))
		"niebla":
			return cambiar_niebla(datos, str(a.get("accion", "revelar")), a.get("rect", []))
		"texto":
			var t := buscar_en(datos, "textos", str(a.get("texto", "")))
			return texto_a_cronica(str(t.get("titulo", "")), str(t.get("texto", "")))
		"sonido":
			return [{"evento": "sonido", "datos": {"grupo": str(a.get("grupo", ""))}}]
	return []


## Cambia datos["mundo"]["ambiente"]["hora"]. El evento "mundo" lleva el mundo entero (ya lo entiende main.gd).
static func cambiar_hora(datos: Dictionary, hora: float) -> Array:
	if typeof(datos.get("mundo")) != TYPE_DICTIONARY:
		datos["mundo"] = {}
	if typeof(datos["mundo"].get("ambiente")) != TYPE_DICTIONARY:
		datos["mundo"]["ambiente"] = {}
	datos["mundo"]["ambiente"]["hora"] = fposmod(hora, 24.0)
	return [{"evento": "mundo", "datos": {"mundo": datos["mundo"]}}]


## accion: "revelar" / "tapar" (casillas de `rect` [x,y,w,h]; sin rect, todo el mapa), "activar" / "desactivar" la niebla.
static func cambiar_niebla(datos: Dictionary, accion: String, rect: Array = []) -> Array:
	if typeof(datos.get("niebla")) != TYPE_DICTIONARY:
		datos["niebla"] = {"activa": false, "reveladas": ""}
	var n: Dictionary = datos["niebla"]
	var ancho := int(datos.get("ancho", 24))
	var alto := int(datos.get("alto", 16))
	match accion:
		"activar":
			n["activa"] = true
		"desactivar":
			n["activa"] = false
		"revelar", "tapar":
			var b := PackedByteArray()
			if str(n.get("reveladas", "")) != "":
				b = Marshalls.base64_to_raw(str(n["reveladas"]))
			b.resize(ceili(ancho * alto / 8.0))
			var x0 := 0
			var y0 := 0
			var x1 := ancho
			var y1 := alto
			if rect.size() == 4:
				x0 = clampi(int(rect[0]), 0, ancho)
				y0 = clampi(int(rect[1]), 0, alto)
				x1 = clampi(int(rect[0]) + int(rect[2]), 0, ancho)
				y1 = clampi(int(rect[1]) + int(rect[3]), 0, alto)
			for y in range(y0, y1):
				for x in range(x0, x1):
					var i := y * ancho + x
					if accion == "revelar":
						b[i >> 3] = b[i >> 3] | (1 << (i & 7))
					else:
						b[i >> 3] = b[i >> 3] & ~(1 << (i & 7))
			n["reveladas"] = Marshalls.raw_to_base64(b)
	return [{"evento": "niebla", "datos": n}]
