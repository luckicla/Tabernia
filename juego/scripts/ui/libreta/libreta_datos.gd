class_name LibretaDatos
extends RefCounted
## Modelo de una libreta: secciones y paginas (filas de tab_notas), copia local en user://libreta/ y sincronizacion.
## Funciona sin conexion: todo se guarda en local y lo pendiente se sube al volver (paginas con "sucia": true).
##
## Pagina: {id, seccion, orden, titulo, tipo_pagina, datos, compartida_con: [uuid], autor, mod (unix), sucia, borrada}
## datos: {v, bloques, trazos, formas, casillas, sellos, imagenes, relojes, tablas, fav, aviso}

const P := preload("res://scripts/ui/libreta/libreta_plantillas.gd")
const D := preload("res://scripts/ui/libreta/libreta_dibujo.gd")
const Nube := preload("res://scripts/nube.gd")

signal nota_recibida(pagina: Dictionary)
signal estado_cambiado(texto: String)
signal remoto_cambiado     ## llegaron cambios del servidor: la interfaz debe refrescar

const VERSION := 1
const DIR := "user://libreta/"
const DIR_IMG := "user://libreta/img/"
const NIL_UUID := "00000000-0000-0000-0000-000000000000"
const COLORES := ["#7a1f22", "#3f5a25", "#2f4a6b", "#8c6d3c", "#5a3a6b", "#a0521e", "#3b6b66", "#6b3a3a"]

static var texturas: Dictionary = {}       ## ref -> Texture2D (fotos pegadas, comunes a todas las libretas)
static var _pidiendo: Dictionary = {}

var campana := ""
var usuario := ""
var libreta := "personal"
var nombre_usuario := "Yo"
var secciones: Array = []        ## [{id, nombre, color}]
var paginas: Array = []
var recibidas: Array = []        ## paginas que otros comparten conmigo (solo lectura)
var visto: Dictionary = {}       ## id -> true: notas recibidas ya vistas
var marcapaginas := ""
var ult_seccion := ""
var ult_par := 0
var sucio := false
var meta_sucia := false
var ultimo_pull := ""
var estado := "local"            ## local | ok | sincronizando | sin_conexion
var nombres: Dictionary = {}     ## uuid -> nombre (miembros)
var _sync_en_curso := false


# ------------------------------------------------------------------ ids
static func uuid_det(clave: String) -> String:
	var h := clave.md5_text()
	var v := "89ab"[("0x" + h[16]).hex_to_int() & 3]
	return "%s-%s-5%s-%s%s-%s" % [h.substr(0, 8), h.substr(8, 4), h.substr(13, 3), v, h.substr(17, 3), h.substr(20, 12)]


static func uuid_nuevo() -> String:
	return uuid_det("%d|%d|%d|%d" % [randi(), randi(), Time.get_ticks_usec(), int(Time.get_unix_time_from_system() * 1000.0)])


func _limpio(s: String) -> String:
	return s.validate_filename().replace(" ", "_")


func ruta_local() -> String:
	return DIR + "%s_%s_%s.json" % [_limpio(campana), _limpio(usuario), libreta]


# ------------------------------------------------------------------ abrir y guardar
static func abrir(campana_: String, usuario_: String, libreta_: String, nombre_: String = "Yo"):
	var l = new()
	l.campana = campana_
	l.usuario = usuario_
	l.libreta = libreta_
	l.nombre_usuario = nombre_
	DirAccess.make_dir_recursive_absolute(DIR)
	DirAccess.make_dir_recursive_absolute(DIR_IMG)
	if not l.cargar_local():
		l.sembrar()
		l.guardar_local()
	return l


func cargar_local() -> bool:
	var ruta := ruta_local()
	for r in [ruta, ruta + ".bak"]:
		if not FileAccess.file_exists(r):
			continue
		var d = JSON.parse_string(FileAccess.get_file_as_string(r))
		if typeof(d) != TYPE_DICTIONARY:
			continue
		secciones = d.get("secciones", [])
		paginas = d.get("paginas", [])
		recibidas = d.get("recibidas", [])
		visto = d.get("visto", {})
		marcapaginas = str(d.get("marcapaginas", ""))
		ult_seccion = str(d.get("ult_seccion", ""))
		ult_par = int(d.get("ult_par", 0))
		ultimo_pull = str(d.get("ultimo_pull", ""))
		sucio = bool(d.get("sucio", false))
		meta_sucia = bool(d.get("meta_sucia", false))
		for p in paginas:
			_normalizar(p)
		return true
	return false


func _normalizar(p: Dictionary) -> void:
	if not p.has("datos") or typeof(p["datos"]) != TYPE_DICTIONARY:
		p["datos"] = P.datos_vacios()
	var d: Dictionary = p["datos"]
	for k in ["bloques", "trazos", "formas", "sellos", "imagenes", "relojes", "tablas"]:
		if not d.has(k):
			d[k] = []
	if not d.has("casillas"):
		d["casillas"] = {}
	if not p.has("compartida_con"):
		p["compartida_con"] = []
	if not p.has("tipo_pagina"):
		p["tipo_pagina"] = "lisa"


func guardar_local() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var d := {
		"v": VERSION, "campana": campana, "usuario": usuario, "libreta": libreta,
		"secciones": secciones, "paginas": paginas, "recibidas": recibidas, "visto": visto,
		"marcapaginas": marcapaginas, "ult_seccion": ult_seccion, "ult_par": ult_par,
		"ultimo_pull": ultimo_pull, "sucio": sucio, "meta_sucia": meta_sucia,
	}
	var ruta := ruta_local()
	var tmp := ruta + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Libreta: no se puede escribir " + tmp)
		return
	f.store_string(JSON.stringify(d))
	f.close()
	if FileAccess.file_exists(ruta):
		DirAccess.copy_absolute(ruta, ruta + ".bak")
	DirAccess.rename_absolute(tmp, ruta)


# ------------------------------------------------------------------ siembra
func sembrar() -> void:
	secciones = []
	paginas = []
	if libreta == "master":
		var def := [
			["sesiones", "Sesiones", "diario", 0],
			["pnj", "PNJ", "pnj", 1],
			["lugares", "Lugares", "lugar", 2],
			["misiones", "Misiones", "mision", 3],
			["secretos", "Secretos", "secretos", 4],
			["relojes", "Relojes de amenaza", "relojes", 5],
			["calendario", "Calendario", "calendario", 6],
		]
		for s in def:
			secciones.append({"id": s[0], "nombre": s[1], "color": COLORES[s[3]]})
			_pagina_sembrada(str(s[0]), str(s[2]))
	else:
		var def2 := [
			["diario", "Diario", "diario", 0],
			["personajes", "Personajes", "pnj", 1],
			["mapas", "Mapas", "mazmorra", 2],
			["pistas", "Pistas", "mision", 3],
		]
		for s in def2:
			secciones.append({"id": s[0], "nombre": s[1], "color": COLORES[s[3]]})
			_pagina_sembrada(str(s[0]), str(s[2]))
	ult_seccion = str(secciones[0]["id"])
	meta_sucia = true
	sucio = true


func _pagina_sembrada(seccion_id: String, plantilla: String) -> void:
	var pl := P.construir(plantilla)
	var p := {
		"id": uuid_det("sembrado|%s|%s|%s|%s" % [campana, usuario, libreta, seccion_id]),
		"seccion": seccion_id, "orden": 0, "titulo": str(pl["titulo"]), "tipo_pagina": str(pl["tipo_pagina"]),
		"datos": pl["datos"], "compartida_con": [], "autor": usuario, "mod": 0.0, "sucia": true, "borrada": false,
	}
	paginas.append(p)


# ------------------------------------------------------------------ consultas
func seccion(id: String) -> Dictionary:
	for s in secciones:
		if str(s["id"]) == id:
			return s
	return {}


func indice_seccion(id: String) -> int:
	for i in secciones.size():
		if str(secciones[i]["id"]) == id:
			return i
	return -1


## Paginas vivas de una seccion, en orden. "__recibidas" devuelve las que comparten otros.
func paginas_de(seccion_id: String) -> Array:
	if seccion_id == "__recibidas":
		return recibidas
	var r: Array = []
	for p in paginas:
		if str(p["seccion"]) == seccion_id and not bool(p.get("borrada", false)):
			r.append(p)
	r.sort_custom(func(a, b): return int(a["orden"]) < int(b["orden"]))
	return r


func buscar_pagina(id: String) -> Dictionary:
	for p in paginas:
		if str(p["id"]) == id:
			return p
	for p in recibidas:
		if str(p["id"]) == id:
			return p
	return {}


func nuevas_recibidas() -> int:
	var n := 0
	for p in recibidas:
		if not visto.has(str(p["id"])):
			n += 1
	return n


func favoritas() -> Array:
	var r: Array = []
	for p in paginas:
		if not bool(p.get("borrada", false)) and bool((p["datos"] as Dictionary).get("fav", false)):
			r.append(p)
	return r


# ------------------------------------------------------------------ cambios
func marcar_sucia(p: Dictionary) -> void:
	if p.is_empty():
		return
	p["sucia"] = true
	p["mod"] = Time.get_unix_time_from_system()
	sucio = true


func marcar_meta() -> void:
	meta_sucia = true
	sucio = true


func crear_seccion(nombre: String, color: String = "") -> Dictionary:
	var id := "s" + uuid_nuevo().substr(0, 8)
	var s := {"id": id, "nombre": nombre, "color": color if color != "" else COLORES[secciones.size() % COLORES.size()]}
	secciones.append(s)
	marcar_meta()
	crear_pagina(id, "lisa", "Página 1")
	return s


func borrar_seccion(id: String) -> void:
	var i := indice_seccion(id)
	if i < 0:
		return
	secciones.remove_at(i)
	for p in paginas:
		if str(p["seccion"]) == id:
			p["borrada"] = true
			marcar_sucia(p)
	marcar_meta()


func mover_seccion(id: String, delta: int) -> void:
	var i := indice_seccion(id)
	var j := clampi(i + delta, 0, secciones.size() - 1)
	if i < 0 or i == j:
		return
	var s: Dictionary = secciones[i]
	secciones.remove_at(i)
	secciones.insert(j, s)
	marcar_meta()


func crear_pagina(seccion_id: String, tipo: String, titulo: String, datos: Variant = null, tras_orden: int = -1) -> Dictionary:
	var lista := paginas_de(seccion_id)
	var orden := lista.size()
	if tras_orden >= 0 and tras_orden < lista.size():
		orden = tras_orden + 1
		for p in lista:
			if int(p["orden"]) >= orden:
				p["orden"] = int(p["orden"]) + 1
				marcar_sucia(p)
	else:
		orden = (int(lista[lista.size() - 1]["orden"]) + 1) if not lista.is_empty() else 0
	var d: Dictionary = datos if typeof(datos) == TYPE_DICTIONARY else P.datos_vacios()
	var p := {
		"id": uuid_nuevo(), "seccion": seccion_id, "orden": orden, "titulo": titulo, "tipo_pagina": tipo,
		"datos": d, "compartida_con": [], "autor": usuario, "mod": 0.0, "sucia": true, "borrada": false,
	}
	paginas.append(p)
	marcar_sucia(p)
	_renumerar(seccion_id)
	return p


func _renumerar(seccion_id: String) -> void:
	var i := 0
	for p in paginas_de(seccion_id):
		if int(p["orden"]) != i:
			p["orden"] = i
			marcar_sucia(p)
		i += 1


func borrar_pagina(id: String) -> void:
	var p := buscar_pagina(id)
	if p.is_empty() or recibidas.has(p):
		return
	p["borrada"] = true
	marcar_sucia(p)
	if marcapaginas == id:
		marcapaginas = ""
		marcar_meta()
	_renumerar(str(p["seccion"]))


func duplicar_pagina(id: String) -> Dictionary:
	var p := buscar_pagina(id)
	if p.is_empty():
		return {}
	var d: Dictionary = (p["datos"] as Dictionary).duplicate(true)
	d.erase("aviso")
	d["fav"] = false
	var lista := paginas_de(str(p["seccion"]))
	return crear_pagina(str(p["seccion"]), str(p["tipo_pagina"]), str(p["titulo"]) + " (copia)", d, lista.find(p))


func mover_pagina(id: String, delta: int) -> void:
	var p := buscar_pagina(id)
	if p.is_empty():
		return
	var lista := paginas_de(str(p["seccion"]))
	var i := lista.find(p)
	var j := clampi(i + delta, 0, lista.size() - 1)
	if i < 0 or i == j:
		return
	lista.remove_at(i)
	lista.insert(j, p)
	for k in lista.size():
		if int(lista[k]["orden"]) != k:
			lista[k]["orden"] = k
			marcar_sucia(lista[k])


func mover_pagina_a_seccion(id: String, seccion_id: String) -> void:
	var p := buscar_pagina(id)
	if p.is_empty() or seccion(seccion_id).is_empty():
		return
	var vieja := str(p["seccion"])
	p["seccion"] = seccion_id
	p["orden"] = 9999
	marcar_sucia(p)
	_renumerar(vieja)
	_renumerar(seccion_id)


func copiar_recibida(id: String, seccion_id: String) -> Dictionary:
	for r in recibidas:
		if str(r["id"]) == id:
			var d: Dictionary = (r["datos"] as Dictionary).duplicate(true)
			d.erase("aviso")
			d["fav"] = false
			return crear_pagina(seccion_id, str(r["tipo_pagina"]), str(r["titulo"]), d)
	return {}


func compartir(id: String, ids: Array) -> void:
	var p := buscar_pagina(id)
	if p.is_empty():
		return
	p["compartida_con"] = ids.duplicate()
	marcar_sucia(p)


## El master "pasa una nota": pagina nueva en la seccion "Notas pasadas" compartida con los elegidos y con aviso.
func pasar_nota(titulo: String, texto: String, para: Array) -> Dictionary:
	var sid := "notas_pasadas"
	if seccion(sid).is_empty():
		secciones.append({"id": sid, "nombre": "Notas pasadas", "color": COLORES[7]})
		marcar_meta()
	var pl := P.construir("")
	var d: Dictionary = P.datos_vacios()
	d["bloques"] = [
		{"id": D.nuevo_id(), "x": 40, "y": 56, "w": 420, "t": titulo, "tam": 20, "c": "#2b1b0e", "e": "titulo", "b": false, "i": false},
		{"id": D.nuevo_id(), "x": 40, "y": 130, "w": 420, "t": texto, "tam": 20, "c": "#2b1b0e", "e": "normal", "b": false, "i": false},
	]
	d["aviso"] = "El Master te pasa una nota"
	var p := crear_pagina(sid, "lisa", titulo, d)
	p["compartida_con"] = para.duplicate()
	marcar_sucia(p)
	return p


# ------------------------------------------------------------------ texto y busqueda
static func texto_de(p: Dictionary) -> String:
	var partes: Array = [str(p.get("titulo", ""))]
	var d: Dictionary = p.get("datos", {})
	for b in d.get("bloques", []):
		partes.append(str(b.get("t", "")))
	for t in d.get("tablas", []):
		partes.append(" ".join(PackedStringArray(t.get("cab", []))))
	for e in d.get("etiquetas", []):
		partes.append(str(e))
	for s in d.get("sellos", []):
		partes.append(Catalogo.nombre(str(s.get("k", ""))))
	return "\n".join(PackedStringArray(partes))


func buscar(q: String) -> Array:
	var res: Array = []
	var qq := q.strip_edges().to_lower()
	if qq == "":
		return res
	var todas: Array = []
	for p in paginas:
		if not bool(p.get("borrada", false)):
			todas.append(p)
	todas.append_array(recibidas)
	for p in todas:
		var t := texto_de(p)
		var i := t.to_lower().find(qq)
		if i < 0:
			continue
		var ini := maxi(0, i - 24)
		var extracto := t.substr(ini, 90).replace("\n", " ")
		var sec: Dictionary = seccion(str(p["seccion"])) if recibidas.find(p) < 0 else {"nombre": "Recibidas"}
		res.append({"id": str(p["id"]), "titulo": str(p.get("titulo", "")), "seccion": str(sec.get("nombre", "")), "extracto": extracto})
	return res


# ------------------------------------------------------------------ fotos
## Copia una imagen de disco a user://libreta/img/ (reducida) y devuelve la ruta local.
func importar_imagen(ruta: String) -> String:
	var im := preload("res://scripts/nube.gd").leer_imagen(ruta)
	if im == null or im.is_empty():
		return ""
	return guardar_imagen(im)


func guardar_imagen(im: Image) -> String:
	DirAccess.make_dir_recursive_absolute(DIR_IMG)
	var m := maxi(im.get_width(), im.get_height())
	if m > 1600:
		var k := 1600.0 / m
		im.resize(maxi(1, roundi(im.get_width() * k)), maxi(1, roundi(im.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	var ruta := DIR_IMG + uuid_nuevo().substr(0, 12) + ".png"
	im.save_png(ruta)
	return ruta


## Pide la textura de una foto (sb://, user://, file://) y la deja en memoria (reducida a 1024). cb() al llegar.
static func pedir_textura(ref: String, cb: Callable) -> void:
	if ref == "":
		return
	if texturas.has(ref):
		cb.call()
		return
	if _pidiendo.has(ref):
		(_pidiendo[ref] as Array).append(cb)
		return
	_pidiendo[ref] = [cb]
	var tex: Texture2D = null
	if ref.begins_with("sb://"):
		tex = await Nube.textura(ref)
	else:
		var im := Image.load_from_file(ref.trim_prefix("file://"))
		if im != null and not im.is_empty():
			tex = ImageTexture.create_from_image(im)
	if tex != null:
		var im2 := tex.get_image()
		if im2 != null and not im2.is_empty() and maxi(im2.get_width(), im2.get_height()) > 1024:
			if im2.is_compressed():
				im2.decompress()
			var k := 1024.0 / maxi(im2.get_width(), im2.get_height())
			im2.resize(maxi(1, roundi(im2.get_width() * k)), maxi(1, roundi(im2.get_height() * k)), Image.INTERPOLATE_BILINEAR)
			tex = ImageTexture.create_from_image(im2)
		texturas[ref] = tex
	var cbs: Array = _pidiendo[ref]
	_pidiendo.erase(ref)
	for c in cbs:
		if tex != null and (c as Callable).is_valid():
			(c as Callable).call()


# ------------------------------------------------------------------ red
static func hay_red() -> bool:
	return Sesion.valida and not Sesion.demo and Sesion.token != "" and Sesion.url != ""


func _fila(p: Dictionary) -> Dictionary:
	return {
		"id": p["id"], "campana": campana, "titulo": str(p.get("titulo", "")), "contenido": texto_de(p).left(20000),
		"libreta": libreta, "seccion": str(p.get("seccion", "")), "orden": int(p.get("orden", 0)),
		"tipo_pagina": str(p.get("tipo_pagina", "lisa")), "datos": p.get("datos", {}),
		"compartida_con": p.get("compartida_con", []), "borrada": bool(p.get("borrada", false)),
	}


func _fila_meta() -> Dictionary:
	return {
		"id": uuid_det("meta|%s|%s|%s" % [campana, usuario, libreta]), "campana": campana, "titulo": "__meta__", "contenido": "",
		"libreta": libreta, "seccion": "", "orden": 0, "tipo_pagina": "meta",
		"datos": {"v": VERSION, "secciones": secciones, "marcapaginas": marcapaginas}, "compartida_con": [], "borrada": false,
	}


func _poner_estado(e: String) -> void:
	estado = e
	estado_cambiado.emit(e)


## Sube lo pendiente y baja lo nuevo. Corrutina: await. Devuelve true si hubo conexion y todo fue bien.
func sincronizar() -> bool:
	if _sync_en_curso:
		return false
	if not hay_red():
		_poner_estado("local")
		return false
	_sync_en_curso = true
	_poner_estado("sincronizando")
	var ok := true
	# subir
	for p in paginas:
		if not bool(p.get("sucia", false)):
			continue
		await _subir_fotos(p)
		var r = await Sesion.rpc_sb("tab_guardar_nota", {"p_nota": _fila(p)})
		if r == null:
			ok = false
			break
		p["sucia"] = false
	if ok and meta_sucia:
		var rm = await Sesion.rpc_sb("tab_guardar_nota", {"p_nota": _fila_meta()})
		if rm == null:
			ok = false
		else:
			meta_sucia = false
	# bajar
	if ok:
		var desde: Variant = ultimo_pull if ultimo_pull != "" else null
		var filas = await Sesion.rpc_sb("tab_libreta_cambios", {"p_campana": campana, "p_desde": desde})
		if filas == null or typeof(filas) != TYPE_ARRAY:
			ok = false
		else:
			_fusionar(filas)
	sucio = false
	for p in paginas:
		if bool(p.get("sucia", false)):
			sucio = true
	sucio = sucio or meta_sucia
	guardar_local()
	_sync_en_curso = false
	_poner_estado("ok" if ok else "sin_conexion")
	return ok


func _subir_fotos(p: Dictionary) -> void:
	for im in p["datos"].get("imagenes", []):
		var ref := str(im.get("ref", ""))
		if ref != "" and not ref.begins_with("sb://") and Nube.hay_nube():
			var nueva: String = await Nube.subir_imagen(ref, Nube.carpeta_campana())
			if nueva != "" and nueva.begins_with("sb://"):
				texturas[nueva] = texturas.get(ref)
				im["ref"] = nueva


func _fusionar(filas: Array) -> void:
	var cambios := false
	var nuevas_recib: Array = []
	var recib_ids := {}
	for f in filas:
		var autor := str(f.get("autor", ""))
		var act := str(f.get("actualizado", ""))
		if autor == usuario:
			if str(f.get("libreta", "")) != libreta:
				continue
			if act > ultimo_pull:
				ultimo_pull = act
			if str(f.get("tipo_pagina", "")) == "meta":
				if not meta_sucia and typeof(f.get("datos")) == TYPE_DICTIONARY:
					var dm: Dictionary = f["datos"]
					if dm.has("secciones") and not (dm["secciones"] as Array).is_empty():
						secciones = dm["secciones"]
						marcapaginas = str(dm.get("marcapaginas", ""))
						cambios = true
				continue
			var local := {}
			for p in paginas:
				if str(p["id"]) == str(f["id"]):
					local = p
			var t_srv: float = float(Time.get_unix_time_from_datetime_string(act)) if act != "" else 0.0
			if not local.is_empty() and bool(local.get("sucia", false)) and float(local.get("mod", 0.0)) > t_srv:
				continue   # lo local es mas nuevo: se sube luego
			var nuevo := {
				"id": str(f["id"]), "seccion": str(f.get("seccion", "")), "orden": int(f.get("orden", 0)), "titulo": str(f.get("titulo", "")),
				"tipo_pagina": str(f.get("tipo_pagina", "lisa")), "datos": f.get("datos", {}), "compartida_con": f.get("compartida_con", []),
				"autor": usuario, "mod": t_srv, "sucia": false, "borrada": bool(f.get("borrada", false)),
			}
			_normalizar(nuevo)
			if local.is_empty():
				paginas.append(nuevo)
			else:
				paginas[paginas.find(local)] = nuevo
			cambios = true
		else:
			recib_ids[str(f["id"])] = true
			var pr := {
				"id": str(f["id"]), "seccion": "__recibidas", "orden": 0, "titulo": str(f.get("titulo", "")),
				"tipo_pagina": str(f.get("tipo_pagina", "lisa")), "datos": f.get("datos", {}), "compartida_con": f.get("compartida_con", []),
				"autor": autor, "mod": 0.0, "sucia": false, "borrada": false,
			}
			_normalizar(pr)
			nuevas_recib.append(pr)
	# lo compartido conmigo se reemplaza entero (si ya no se comparte, desaparece)
	var antes := {}
	for r in recibidas:
		antes[str(r["id"])] = true
	if nuevas_recib.size() != recibidas.size() or not antes.is_empty():
		cambios = true
	recibidas = nuevas_recib
	for pr in recibidas:
		if not antes.has(str(pr["id"])) and not visto.has(str(pr["id"])):
			nota_recibida.emit(pr)
	if cambios:
		remoto_cambiado.emit()
