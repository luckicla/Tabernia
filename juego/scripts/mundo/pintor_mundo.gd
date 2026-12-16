extends RefCounted
## Modelo del Pintor de mundos (sin interfaz). Guarda un mapa de TIPOS de terreno por vértice (océano, llanura, montañas...)
## y deriva de él las alturas del terreno 3D: cada tipo aporta altura base, amplitud, cresta y rugosidad; esas cuatro
## magnitudes se mezclan con un suavizado (rejilla gruesa + caja doble + interpolación bilineal) para que las costas
## tengan pendiente y las cordilleras se fundan con las llanuras, y encima va ruido fractal por tipo.
##
##   alturas = relieve_del_tipo(tipos) + delta        (delta = lo esculpido a mano, los cauces de río, los lagos)
##
## Un vértice con tipo LIBRE (mapas generados o abiertos de una partida) no tiene relieve derivado: su altura es entera delta,
## y al pintarle un tipo encima se funde con el relieve nuevo. Así cualquier mapa existente se puede seguir editando.
##
## Lo que se guarda: el terreno en el formato estándar (datos["mundo"]["terreno"], con "materiales_capas" nuevo), el bosque
## v3 con máscara (datos["mundo"]["bosque"]) y el estado del pintor (datos["mundo"]["pintor"], "v":1) para poder seguir
## pintando tipos: tipos, delta, texturas manuales, máscara de árboles.
##
## Rendimiento: pintar solo recalcula el rectángulo tocado (+ el radio de suavizado); la malla 3D se refresca por chunks
## (terreno.refrescar_zona) y el mapa 2D solo cambia los píxeles tocados. Deshacer guarda teselas de 32x32 vértices
## (solo las tocadas en el trazo) y agrupa el trazo entero.

const T := preload("res://scripts/mundo/pintor_tipos.gd")
const TERRENO := preload("res://scripts/mundo/terreno.gd")

const VERSION := 1
const TES := 32            ## lado de la tesela del deshacer (vértices)
const S := 2               ## paso de la rejilla gruesa del suavizado
const MAX_HIST := 30
const PX_MAX_MAPA := 640   ## el mapa 2D tiene como mucho este lado (más grande: un píxel = varios vértices)

signal meta_cambiada       ## ríos, lagos, vegetación suelta, caminos u objetos cambiaron (deshacer/rehacer)

var ancho := 0
var alto := 0
var w1 := 1
var semilla := 1
var suavidad := 6
var mar := 0.0
var nieve := 46.0
var terreno: Node3D = null

var alt := PackedFloat32Array()
var delta := PackedFloat32Array()
var tipos := PackedByteArray()
var manual := PackedByteArray()     ## 1 = la textura de este vértice se pintó a mano (no la pisa el tipo)
var masc := PackedByteArray()       ## densidad de árboles 0..255
var capas := PackedByteArray()      ## RGBA por vértice; vacío = nada pintado (automático)
var capas_mat: Dictionary = {}      ## "hierba"|"tierra"|"roca"|"nieve" -> id de material
var estilo := "templado"

var rios: Array = []                ## [{"puntos":[[x,z]],"alturas":[],"anchos":[]}]
var lagos: Array = []               ## [{"uid","pos":[x,nivel,z],"r","color"}]
var disp: Dictionary = {}           ## modelo -> PackedFloat32Array (x, z, rot, esc, nx, nz)
var caminos: Array = []
var objetos: Array = []
var luces: Array = []
var lugares: Array = []
var limpio: Array = []              ## bosque["limpio"]: zonas y árboles sueltos que el master ha quitado a mano
var bosque_v2: Dictionary = {}      ## bosque generado (humedad) si se partió de una semilla y aún no se convirtió en máscara

var mapa: Image = null
var ps := 1                         ## vértices por píxel del mapa 2D
var mapa_w := 0
var mapa_h := 0
var hmax_mapa := 40.0

var _n_bajo: FastNoiseLite
var _n_alto: FastNoiseLite
var _n_cresta: FastNoiseLite
var _tb := PackedFloat32Array()
var _ta := PackedFloat32Array()
var _tc := PackedFloat32Array()
var _tr := PackedFloat32Array()

var sucio_alt := false              ## alturas cambiadas desde la última subida al mapa 2D (las lee la vista 2D y lo apaga)
var sucio_capas := false            ## texturas pintadas cambiadas
var sucio_masc := false             ## árboles cambiados
var rect_restaurado := Rect2i()     ## zona tocada por el último deshacer o rehacer (vértices)

const CHUNK_3D := 32                ## lado de los chunks del terreno 3D (igual que Terreno.TAM_CHUNK)
const MS_3D_POR_PASO := 7.0         ## presupuesto de mallas 3D por fotograma (al menos un chunk)
const CHUNKS_3D_POR_PASO := 2
const BANDA_RELIEVE := 8            ## filas por banda al recalcular el relieve (entre bandas se puede ceder el fotograma)

var _d2d := Rect2i()
var _h2d := false
var _cola3d: Dictionary = {}        ## Vector2i de chunk -> true: mallas 3D por rehacer (se reparten entre fotogramas)
var _orden3d: Array = []
var _p_tipos := Rect2i()            ## cambios de tipo pendientes de recalcular
var _h_tipos := false

var _historia: Array = []
var _rehacer: Array = []
var _rec: Dictionary = {}
var _meta_antes: Dictionary = {}
var _en_trazo := false
var _cierre := false                ## trazo terminado pero aún no apuntado en el historial (espera al relieve pendiente)
var _nombre_trazo := ""
var _ref_aplanar := NAN
var _uid_n := 0


# ------------------------------------------------------------------ creación
func nuevo(w: int, h: int, sem: int = 1, nivel_mar: float = 0.0) -> void:
	ancho = maxi(w, 8)
	alto = maxi(h, 8)
	w1 = ancho + 1
	semilla = sem
	mar = nivel_mar
	var n := w1 * (alto + 1)
	alt = PackedFloat32Array()
	alt.resize(n)
	delta = alt.duplicate()
	tipos = PackedByteArray()
	tipos.resize(n)
	tipos.fill(T.OCEANO)
	manual = PackedByteArray()
	manual.resize(n)
	masc = PackedByteArray()
	masc.resize(n)
	capas = PackedByteArray()
	rios = []
	lagos = []
	disp = {}
	caminos = []
	objetos = []
	luces = []
	lugares = []
	bosque_v2 = {}
	limpio = []
	_historia.clear()
	_rehacer.clear()
	_preparar_ruidos()
	_tablas()
	poner_estilo(estilo)
	preparar_mapa()


func _preparar_ruidos() -> void:
	_n_bajo = FastNoiseLite.new()
	_n_bajo.seed = semilla
	_n_bajo.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_bajo.fractal_type = FastNoiseLite.FRACTAL_FBM
	_n_bajo.fractal_octaves = 3
	_n_bajo.frequency = 0.018
	_n_alto = FastNoiseLite.new()
	_n_alto.seed = semilla + 17
	_n_alto.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_alto.fractal_type = FastNoiseLite.FRACTAL_FBM
	_n_alto.fractal_octaves = 4
	_n_alto.frequency = 0.085
	_n_cresta = FastNoiseLite.new()
	_n_cresta.seed = semilla + 31
	_n_cresta.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_cresta.fractal_type = FastNoiseLite.FRACTAL_FBM
	_n_cresta.fractal_octaves = 3
	_n_cresta.frequency = 0.021


func _tablas() -> void:
	var n := T.n()
	_tb.resize(n)
	_ta.resize(n)
	_tc.resize(n)
	_tr.resize(n)
	for i in n:
		var d: Dictionary = T.DEFS[i]
		_tb[i] = float(d["base"])
		_ta[i] = float(d["amp"])
		_tc[i] = float(d["cresta"])
		_tr[i] = float(d["rugo"])


func poner_estilo(e: String) -> void:
	if not T.ESTILOS.has(e):
		return
	estilo = e
	var lista: Array = T.ESTILOS[e]["capas"]
	var rec := _recursos()
	for i in 4:
		var id := str(lista[i])
		if rec != null and rec.has_method("tiene_material") and not rec.call("tiene_material", id):
			continue
		capas_mat[T.CLAVES_CAPA[i]] = id
	aplicar_materiales()


func poner_material_capa(capa: int, id: String) -> void:
	capas_mat[T.CLAVES_CAPA[clampi(capa, 0, 3)]] = id
	aplicar_materiales()


func aplicar_materiales() -> void:
	if terreno != null and is_instance_valid(terreno):
		terreno.materiales_capas = capas_mat.duplicate()
		terreno.refrescar_materiales()


static func _recursos() -> Node:
	var arbol := Engine.get_main_loop() as SceneTree
	return arbol.root.get_node_or_null("Recursos") if arbol else null


## Engancha el nodo Terreno (el que dibuja el 3D) y le pasa todos los datos.
func vincular(t: Node3D) -> void:
	terreno = t
	terreno.ancho = ancho
	terreno.alto = alto
	terreno.alturas = alt
	terreno.capas = capas
	terreno.nivel_agua = mar
	terreno.nieve_altura = nieve
	terreno.rios = rios.duplicate(true)
	terreno.materiales_capas = capas_mat.duplicate()
	terreno._reconstruir_todo()
	_cola3d.clear()
	_orden3d.clear()


func idx(x: int, z: int) -> int:
	return z * w1 + x


func alt_en(x: float, z: float) -> float:
	var fx := clampf(x, 0.0, float(ancho) - 0.0001)
	var fz := clampf(z, 0.0, float(alto) - 0.0001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var k := iz * w1 + ix
	var a := lerpf(alt[k], alt[k + 1], tx)
	var b := lerpf(alt[k + w1], alt[k + w1 + 1], tx)
	return lerpf(a, b, tz)


## Pendiente (tangente: 1 = 45 grados) en un vértice.
func pend_en(x: int, z: int) -> float:
	var xl := maxi(x - 1, 0)
	var xr := mini(x + 1, ancho)
	var zu := maxi(z - 1, 0)
	var zd := mini(z + 1, alto)
	var gx := (alt[z * w1 + xr] - alt[z * w1 + xl]) / float(maxi(xr - xl, 1))
	var gz := (alt[zd * w1 + x] - alt[zu * w1 + x]) / float(maxi(zd - zu, 1))
	return sqrt(gx * gx + gz * gz)


func nuevo_uid(pref: String) -> String:
	_uid_n += 1
	return "%s_%d_%d" % [pref, semilla, _uid_n]


func rect_vertices(c: Vector2, r: float, margen: int = 1) -> Rect2i:
	var x0 := maxi(0, floori(c.x - r) - margen)
	var z0 := maxi(0, floori(c.y - r) - margen)
	var x1 := mini(ancho, ceili(c.x + r) + margen)
	var z1 := mini(alto, ceili(c.y + r) + margen)
	return Rect2i(x0, z0, maxi(x1 - x0 + 1, 0), maxi(z1 - z0 + 1, 0))


static func unir(a: Rect2i, b: Rect2i, vacio_a: bool) -> Rect2i:
	return b if vacio_a else a.merge(b)


# ------------------------------------------------------------------ relieve derivado de los tipos
## Recalcula las alturas de los vértices de r (Rect2i en vértices, fin exclusivo) a partir del mapa de tipos.
func recalcular(r: Rect2i) -> void:
	var x0 := clampi(r.position.x, 0, ancho)
	var z0 := clampi(r.position.y, 0, alto)
	var x1 := clampi(r.end.x - 1, 0, ancho)
	var z1 := clampi(r.end.y - 1, 0, alto)
	if x1 < x0 or z1 < z0:
		return
	var rc := maxi(1, roundi(suavidad / (2.0 * S)))
	var marg := 2 * rc * S + 2 * S
	var ex0 := maxi(0, (x0 - marg) / S * S)
	var ez0 := maxi(0, (z0 - marg) / S * S)
	var ex1 := mini(ancho, x1 + marg)
	var ez1 := mini(alto, z1 + marg)
	var nc := (ex1 - ex0) / S + 2
	var nz := (ez1 - ez0) / S + 2
	var cb := PackedFloat32Array()
	var ca := PackedFloat32Array()
	var cr := PackedFloat32Array()
	var cg := PackedFloat32Array()
	cb.resize(nc * nz)
	ca.resize(nc * nz)
	cr.resize(nc * nz)
	cg.resize(nc * nz)
	for j in nz:
		var z := mini(ez0 + j * S, alto)
		var fila := z * w1
		for i in nc:
			var x := mini(ex0 + i * S, ancho)
			var k := fila + x
			var t := tipos[k]
			var o := j * nc + i
			if t == T.LIBRE:
				cb[o] = alt[k]
			else:
				cb[o] = _tb[t]
				ca[o] = _ta[t]
				cr[o] = _tc[t]
				cg[o] = _tr[t]
	for _p in 2:
		cb = _caja(cb, nc, nz, rc)
		ca = _caja(ca, nc, nz, rc)
		cr = _caja(cr, nc, nz, rc)
		cg = _caja(cg, nc, nz, rc)
	for z in range(z0, z1 + 1):
		var fz := float(z - ez0) / S
		var jz := mini(int(fz), nz - 2)
		var tz := fz - jz
		for x in range(x0, x1 + 1):
			var k := z * w1 + x
			if tipos[k] == T.LIBRE:
				continue
			var fx := float(x - ex0) / S
			var ix := mini(int(fx), nc - 2)
			var tx := fx - ix
			var o := jz * nc + ix
			var b := lerpf(lerpf(cb[o], cb[o + 1], tx), lerpf(cb[o + nc], cb[o + nc + 1], tx), tz)
			var a := lerpf(lerpf(ca[o], ca[o + 1], tx), lerpf(ca[o + nc], ca[o + nc + 1], tx), tz)
			var h := b
			if a > 0.02:
				var c := lerpf(lerpf(cr[o], cr[o + 1], tx), lerpf(cr[o + nc], cr[o + nc + 1], tx), tz)
				var g := lerpf(lerpf(cg[o], cg[o + 1], tx), lerpf(cg[o + nc], cg[o + nc + 1], tx), tz)
				var lo := _n_bajo.get_noise_2d(x, z) if g < 0.98 else 0.0
				var hi := _n_alto.get_noise_2d(x, z) if g > 0.02 or c > 0.02 else 0.0
				var n := lerpf(lo, hi, g)
				if c > 0.02:
					var rd := 1.0 - minf(absf(_n_cresta.get_noise_2d(x, z)) * 1.7, 1.0)
					rd = rd * rd
					n = lerpf(n, rd * 2.0 - 0.8 + hi * 0.25, c)
				h = b + a * n
			alt[k] = h + delta[k]
	marcar(Rect2i(x0, z0, x1 - x0 + 1, z1 - z0 + 1))


static func _caja(a: PackedFloat32Array, w: int, h: int, r: int) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(w * h)
	var inv := 1.0 / float(2 * r + 1)
	for j in h:
		var f := j * w
		var s := 0.0
		for i in range(-r, r + 1):
			s += a[f + clampi(i, 0, w - 1)]
		for i in w:
			o[f + i] = s * inv
			s += a[f + mini(i + r + 1, w - 1)] - a[f + maxi(i - r, 0)]
	var p := PackedFloat32Array()
	p.resize(w * h)
	for i in w:
		var s2 := 0.0
		for j in range(-r, r + 1):
			s2 += o[clampi(j, 0, h - 1) * w + i]
		for j in h:
			p[j * w + i] = s2 * inv
			s2 += o[mini(j + r + 1, h - 1) * w + i] - o[maxi(j - r, 0) * w + i]
	return p


## Recalcula el mapa entero por bandas (mundos grandes). cb(fraccion) se llama tras cada banda; el que llama puede ceder un fotograma.
func recalcular_todo(cb: Callable = Callable()) -> void:
	var banda := 96
	var z := 0
	while z <= alto:
		recalcular(Rect2i(0, z, w1, mini(banda, alto + 1 - z)))
		z += banda
		if cb.is_valid():
			cb.call(float(z) / float(alto + 1))


# ------------------------------------------------------------------ marcas de zona sucia
func marcar(r: Rect2i, alt_tocada: bool = true) -> void:
	_d2d = r if not _h2d else _d2d.merge(r)
	_h2d = true
	if alt_tocada:
		sucio_alt = true
	_encolar_3d(r)


## Apunta los chunks 3D que toca el rectángulo (vértices) en la cola de mallas por rehacer.
func _encolar_3d(r: Rect2i) -> void:
	var c0x := maxi(0, (r.position.x - 1) / CHUNK_3D)
	var c1x := mini((ancho - 1) / CHUNK_3D, (r.end.x) / CHUNK_3D)
	var c0z := maxi(0, (r.position.y - 1) / CHUNK_3D)
	var c1z := mini((alto - 1) / CHUNK_3D, (r.end.y) / CHUNK_3D)
	for cz in range(c0z, c1z + 1):
		for cx in range(c0x, c1x + 1):
			var k := Vector2i(cx, cz)
			if not _cola3d.has(k):
				_cola3d[k] = true
				_orden3d.append(k)


func marcar_2d(r: Rect2i) -> void:
	_d2d = r if not _h2d else _d2d.merge(r)
	_h2d = true


func hay_pendiente_2d() -> bool:
	return _h2d


func hay_pendiente_3d() -> bool:
	return not _orden3d.is_empty()


func chunks_pendientes_3d() -> int:
	return _orden3d.size()


## Recalcula el relieve de los cambios de tipo pendientes por bandas de filas. Con presupuesto_ms >= 0 se detiene al gastarlo (lo
## que falte se hace en el fotograma siguiente; siempre se hace al menos una banda); con -1 lo hace todo ahora. Cuando no queda
## nada pendiente cierra el trazo terminado (deshacer).
func procesar(presupuesto_ms: float = -1.0) -> void:
	if _h_tipos:
		var t0 := Time.get_ticks_usec()
		var r := _p_tipos
		var z := r.position.y
		var fin := r.end.y
		while z < fin:
			var h := mini(clampi(int(320.0 / float(maxi(r.size.x, 1))), 2, BANDA_RELIEVE), fin - z)
			recalcular(Rect2i(r.position.x, z, r.size.x, h))
			z += h
			if presupuesto_ms >= 0.0 and float(Time.get_ticks_usec() - t0) / 1000.0 >= presupuesto_ms:
				break
		if z < fin:
			_p_tipos = Rect2i(r.position.x, z, r.size.x, fin - z)
			return
		_h_tipos = false
	if _cierre:
		_cerrar_trazo()


## true si queda relieve por recalcular o un trazo por cerrar.
func hay_trabajo_pendiente() -> bool:
	return _h_tipos or _cierre


## Termina todo lo pendiente ya (relieve y trazo): antes de guardar, deshacer o empezar otro trazo.
func cerrar_todo() -> void:
	if _en_trazo:
		fin_trazo()
	procesar(-1.0)
	if _cierre:
		_cerrar_trazo()


## Toma la zona 2D sucia (la vista 2D sube los datos a la GPU, que dibuja el mapa con shader). Devuelve el rectángulo en vértices
## (o Rect2i() si no había nada).
func actualizar_mapa() -> Rect2i:
	if not _h2d:
		return Rect2i()
	var r := _d2d
	_h2d = false
	return r


## Manda las alturas y texturas al terreno 3D rehaciendo las mallas de los chunks pendientes: los que quepan en el presupuesto
## (como mucho CHUNKS_3D_POR_PASO y MS_3D_POR_PASO ms, siempre uno), el resto queda para el fotograma siguiente. Devuelve ms gastados.
func actualizar_3d(todos: bool = false, presupuesto_ms: float = MS_3D_POR_PASO) -> float:
	if _orden3d.is_empty() or terreno == null or not is_instance_valid(terreno):
		return 0.0
	var t0 := Time.get_ticks_usec()
	terreno.alturas = alt
	terreno.capas = capas
	var hechos := 0
	while not _orden3d.is_empty():
		var k: Vector2i = _orden3d.pop_front()
		_cola3d.erase(k)
		var x0 := k.x * CHUNK_3D + 1
		var z0 := k.y * CHUNK_3D + 1
		terreno.refrescar_zona(x0, z0, mini(x0 + CHUNK_3D - 3, ancho), mini(z0 + CHUNK_3D - 3, alto), true, true)
		hechos += 1
		if todos:
			continue
		if hechos >= CHUNKS_3D_POR_PASO or float(Time.get_ticks_usec() - t0) / 1000.0 >= presupuesto_ms:
			break
	return float(Time.get_ticks_usec() - t0) / 1000.0


func refrescar_todo_3d() -> void:
	marcar(Rect2i(0, 0, w1, alto + 1))
	sucio_capas = true
	sucio_masc = true
	if terreno != null:
		_cola3d.clear()
		_orden3d.clear()
		terreno.alturas = alt
		terreno.capas = capas
		terreno.poner_rios(rios)
		terreno.poner_nivel_agua(mar)
		terreno.nieve_altura = nieve
		terreno._reconstruir_todo()


func poner_mar(v: float) -> void:
	mar = v
	_h2d = true
	sucio_alt = true
	_d2d = Rect2i(0, 0, w1, alto + 1)
	if terreno != null:
		terreno.poner_nivel_agua(v)


# ------------------------------------------------------------------ deshacer
func iniciar_trazo(nombre: String = "") -> void:
	cerrar_todo()
	_en_trazo = true
	_nombre_trazo = nombre
	_rec = {}
	_meta_antes = _meta()
	_ref_aplanar = NAN


## Termina el trazo: el historial se apunta en cuanto el relieve pendiente esté recalculado (normalmente ya, o en los
## fotogramas siguientes si el trazo fue grande), así soltar el ratón nunca gasta más que un paso.
func fin_trazo() -> void:
	if not _en_trazo:
		return
	_en_trazo = false
	_ref_aplanar = NAN
	_cierre = true
	if not _h_tipos:
		_cerrar_trazo()


func _cerrar_trazo() -> void:
	_cierre = false
	var md := _meta()
	if _rec.is_empty() and md.hash() == _meta_antes.hash():
		return
	var tiles := {}
	for k: Vector2i in _rec:
		tiles[k] = [_rec[k], _leer_tesela(k.x, k.y)]
	_historia.append({"nombre": _nombre_trazo, "tiles": tiles, "ma": _meta_antes, "md": md})
	_rec = {}
	_rehacer.clear()
	while _historia.size() > MAX_HIST:
		_historia.pop_front()


func puede_deshacer() -> bool:
	return not _historia.is_empty() or _cierre or _en_trazo


func puede_rehacer() -> bool:
	return not _rehacer.is_empty()


func deshacer() -> bool:
	cerrar_todo()
	if _historia.is_empty():
		return false
	var e: Dictionary = _historia.pop_back()
	_restaurar(e, 0)
	_rehacer.append(e)
	return true


func rehacer() -> bool:
	cerrar_todo()
	if _rehacer.is_empty():
		return false
	var e: Dictionary = _rehacer.pop_back()
	_restaurar(e, 1)
	_historia.append(e)
	return true


func _restaurar(e: Dictionary, lado: int) -> void:
	var r := Rect2i()
	var hay := false
	for k: Vector2i in e["tiles"]:
		var d: Dictionary = (e["tiles"][k] as Array)[lado]
		_escribir_tesela(k.x, k.y, d)
		var tr := Rect2i(k.x * TES, k.y * TES, mini(TES, w1 - k.x * TES), mini(TES, alto + 1 - k.y * TES))
		r = tr if not hay else r.merge(tr)
		hay = true
	_aplicar_meta(e["ma"] if lado == 0 else e["md"])
	rect_restaurado = r
	sucio_capas = true
	sucio_masc = true
	if hay:
		marcar(r)
	meta_cambiada.emit()


func _preparar(r: Rect2i) -> void:
	if not _en_trazo:
		return
	var tx0 := maxi(r.position.x, 0) / TES
	var tz0 := maxi(r.position.y, 0) / TES
	var tx1 := mini(r.end.x - 1, ancho) / TES
	var tz1 := mini(r.end.y - 1, alto) / TES
	for tz in range(tz0, tz1 + 1):
		for tx in range(tx0, tx1 + 1):
			var k := Vector2i(tx, tz)
			if not _rec.has(k):
				_rec[k] = _leer_tesela(tx, tz)


func _leer_tesela(tx: int, tz: int) -> Dictionary:
	var x0 := tx * TES
	var z0 := tz * TES
	var x1 := mini(x0 + TES, w1)
	var z1 := mini(z0 + TES, alto + 1)
	var a := PackedFloat32Array()
	var dl := PackedFloat32Array()
	var t := PackedByteArray()
	var m := PackedByteArray()
	var v := PackedByteArray()
	var c := PackedByteArray()
	var hay_c := not capas.is_empty()
	for z in range(z0, z1):
		var o := z * w1
		a.append_array(alt.slice(o + x0, o + x1))
		dl.append_array(delta.slice(o + x0, o + x1))
		t.append_array(tipos.slice(o + x0, o + x1))
		m.append_array(manual.slice(o + x0, o + x1))
		v.append_array(masc.slice(o + x0, o + x1))
		if hay_c:
			c.append_array(capas.slice(4 * (o + x0), 4 * (o + x1)))
	return {"a": a, "d": dl, "t": t, "m": m, "v": v, "c": c}


func _escribir_tesela(tx: int, tz: int, d: Dictionary) -> void:
	var x0 := tx * TES
	var z0 := tz * TES
	var x1 := mini(x0 + TES, w1)
	var z1 := mini(z0 + TES, alto + 1)
	var a: PackedFloat32Array = d["a"]
	var dl: PackedFloat32Array = d["d"]
	var t: PackedByteArray = d["t"]
	var m: PackedByteArray = d["m"]
	var v: PackedByteArray = d["v"]
	var c: PackedByteArray = d["c"]
	var hay_c := not c.is_empty()
	if not capas.is_empty() or hay_c:
		if capas.is_empty():
			capas.resize(4 * alt.size())
			capas.fill(0)
	var q := 0
	var qc := 0
	for z in range(z0, z1):
		var o := z * w1
		for x in range(x0, x1):
			var k := o + x
			alt[k] = a[q]
			delta[k] = dl[q]
			tipos[k] = t[q]
			manual[k] = m[q]
			masc[k] = v[q]
			if not capas.is_empty():
				for j in 4:
					capas[4 * k + j] = c[qc + j] if hay_c else 0
			q += 1
			qc += 4


func _meta() -> Dictionary:
	return {"rios": rios.duplicate(true), "lagos": lagos.duplicate(true), "disp": disp.duplicate(), "caminos": caminos.duplicate(true),
		"objetos": objetos.duplicate(true), "luces": luces.duplicate(true), "mar": mar}


func _aplicar_meta(m: Dictionary) -> void:
	rios = (m["rios"] as Array).duplicate(true)
	lagos = (m["lagos"] as Array).duplicate(true)
	disp = (m["disp"] as Dictionary).duplicate()
	caminos = (m["caminos"] as Array).duplicate(true)
	objetos = (m["objetos"] as Array).duplicate(true)
	luces = (m["luces"] as Array).duplicate(true)
	mar = float(m["mar"])
	if terreno != null and is_instance_valid(terreno):
		terreno.poner_rios(rios)
		terreno.poner_nivel_agua(mar)


# ------------------------------------------------------------------ pincel de tipos de terreno
## Filas [z0, z1) de un rectángulo de vértices recortadas a la banda (z0b, z1b); la banda -1 = todo.
static func _filas(rb: Rect2i, z0b: int, z1b: int) -> Vector2i:
	var zi := rb.position.y
	var zf := rb.end.y
	if z0b >= 0:
		zi = maxi(zi, z0b)
		zf = mini(zf, z1b)
	return Vector2i(zi, maxi(zf, zi))


## Pinta el tipo t con un pincel circular (c y r en casillas). dureza 0..1: con 1 el borde es neto, con 0 el tipo solo llena el centro.
## z0b/z1b: solo las filas de la banda (el pincel grande se reparte en bandas entre fotogramas).
func pintar_tipo(t: int, c: Vector2, r: float, dureza: float = 0.7, z0b: int = -1, z1b: int = -1) -> void:
	var rb := rect_vertices(c, r, 1)
	var marg := 2 * maxi(1, roundi(suavidad / (2.0 * S))) * S + 2
	var rg := Rect2i(maxi(rb.position.x - marg, 0), maxi(rb.position.y - marg, 0), 0, 0)
	rg.end = Vector2i(mini(rb.end.x + marg, w1), mini(rb.end.y + marg, alto + 1))
	_preparar(rg)
	var fl := _filas(rb, z0b, z1b)
	var rr := lerpf(0.55, 1.0, clampf(dureza, 0.0, 1.0))
	var lim := rr * r
	var lim2 := lim * lim
	var inv := 1.0 / r
	var dens := 0
	if t != T.LIBRE:
		dens = roundi(float(T.DEFS[t]["arboles"]) * 255.0)
	var pesos: Array = T.DEFS[t]["capas"] if t != T.LIBRE else [0, 0, 0, 0]
	var p0 := int(pesos[0])
	var p1 := int(pesos[1])
	var p2 := int(pesos[2])
	var p3 := int(pesos[3])
	if capas.is_empty() and t != T.LIBRE:
		capas.resize(4 * alt.size())
		capas.fill(0)
	var bx0 := 1 << 30
	var bx1 := -1
	var bz0 := 1 << 30
	var bz1 := -1
	for z in range(fl.x, fl.y):
		var dz := float(z) - c.y
		var dz2 := dz * dz
		if dz2 > lim2:
			continue
		var hx := sqrt(lim2 - dz2)
		var xa := maxi(rb.position.x, ceili(c.x - hx))
		var xb := mini(rb.end.x - 1, floori(c.x + hx))
		var fila := z * w1
		for x in range(xa, xb + 1):
			var k := fila + x
			if tipos[k] == t:
				continue
			var dx := float(x) - c.x
			var d := sqrt(dz2 + dx * dx) * inv
			var f := 1.0 - smoothstep(0.0, 1.0, d)
			delta[k] *= (1.0 - f)
			tipos[k] = t
			if x < bx0:
				bx0 = x
			if x > bx1:
				bx1 = x
			if z < bz0:
				bz0 = z
			bz1 = z
			masc[k] = dens
			if manual[k] == 0 and t != T.LIBRE:
				var o := 4 * k
				capas[o] = p0
				capas[o + 1] = p1
				capas[o + 2] = p2
				capas[o + 3] = p3
	if bx1 >= 0:
		# solo se recalcula el relieve alrededor de lo que de verdad cambió de tipo (al arrastrar, la media luna nueva del pincel)
		var rgb := Rect2i(maxi(bx0 - marg, 0), maxi(bz0 - marg, 0), 0, 0)
		rgb.end = Vector2i(mini(bx1 + 1 + marg, w1), mini(bz1 + 1 + marg, alto + 1))
		_p_tipos = rgb if not _h_tipos else _p_tipos.merge(rgb)
		_h_tipos = true
		sucio_capas = true
		sucio_masc = true
		marcar_2d(Rect2i(bx0, bz0, bx1 - bx0 + 1, bz1 - bz0 + 1))


# ------------------------------------------------------------------ pincel de texturas (las 4 capas del terreno)
## capa 0..3, o -1 para borrar la pintura (vuelve al automático). fuerza 0..1 por segundo. filtro: pend_min/pend_max (tangente),
## h_min/h_max (altura en casillas).
func pintar_capa(capa: int, c: Vector2, r: float, fuerza: float, dureza: float, dt: float, filtro: Dictionary = {}, z0b: int = -1, z1b: int = -1) -> void:
	var rb := rect_vertices(c, r, 0)
	_preparar(rb)
	if capas.is_empty():
		capas.resize(4 * alt.size())
		capas.fill(0)
	var fl := _filas(rb, z0b, z1b)
	var pmin := float(filtro.get("pend_min", 0.0))
	var pmax := float(filtro.get("pend_max", 99.0))
	var hmin := float(filtro.get("h_min", -1e9))
	var hmax := float(filtro.get("h_max", 1e9))
	var usa_pend := pmin > 0.001 or pmax < 90.0
	var r2 := r * r
	var inv := 1.0 / r
	for z in range(fl.x, fl.y):
		var dz := float(z) - c.y
		var dz2 := dz * dz
		if dz2 >= r2:
			continue
		var hx := sqrt(r2 - dz2)
		var xa := maxi(rb.position.x, ceili(c.x - hx))
		var xb := mini(rb.end.x - 1, floori(c.x + hx))
		for x in range(xa, xb + 1):
			var k := z * w1 + x
			var h := alt[k]
			if h < hmin or h > hmax:
				continue
			if usa_pend:
				var p := pend_en(x, z)
				if p < pmin or p > pmax:
					continue
			var dx := float(x) - c.x
			var f := _caida(sqrt(dz2 + dx * dx) * inv, dureza)
			var q := clampf(f * fuerza * dt, 0.0, 1.0)
			if q <= 0.0:
				continue
			_pintar_vertice(k, capa, q)
			manual[k] = 1 if capa >= 0 else (1 if _suma_capas(k) > 0 else 0)
	if fl.y > fl.x:
		sucio_capas = true
		marcar(Rect2i(rb.position.x, fl.x, rb.size.x, fl.y - fl.x), false)


func _suma_capas(k: int) -> int:
	return capas[4 * k] + capas[4 * k + 1] + capas[4 * k + 2] + capas[4 * k + 3]


func _pintar_vertice(k: int, capa: int, q: float) -> void:
	var ci := 4 * k
	var c := Vector4(capas[ci], capas[ci + 1], capas[ci + 2], capas[ci + 3]) / 255.0
	var s := c.x + c.y + c.z + c.w
	if capa < 0:
		s = maxf(0.0, s - q)
		var cn := c / maxf(c.x + c.y + c.z + c.w, 0.0001)
		c = cn * s
	else:
		var n := Vector4(0, 0, 0, 0)
		if s > 0.001:
			n = c / s
		else:
			n[capa] = 1.0
		var objetivo := Vector4(0, 0, 0, 0)
		objetivo[capa] = 1.0
		n = n.lerp(objetivo, q)
		s = minf(1.0, s + q)
		c = n * s
	for j in 4:
		capas[ci + j] = clampi(roundi(c[j] * 255.0), 0, 255)


## Cuántos vértices (muestreados) tienen dominante cada capa; el resto es automático. Devuelve [hierba, tierra, roca, nieve, auto] en 0..1.
func uso_capas() -> Array:
	var cuentas := [0, 0, 0, 0, 0]
	var paso := maxi(1, ceili(float(alt.size()) / 40000.0))
	var total := 0
	var k := 0
	while k < alt.size():
		total += 1
		if capas.is_empty() or _suma_capas(k) < 20:
			cuentas[4] += 1
		else:
			var mx := 0
			var mi := 0
			for j in 4:
				if capas[4 * k + j] > mx:
					mx = capas[4 * k + j]
					mi = j
			cuentas[mi] += 1
		k += paso
	var r: Array = []
	for i in 5:
		r.append(float(cuentas[i]) / float(maxi(total, 1)))
	return r


static func _caida(d: float, dureza: float) -> float:
	var interior := clampf(dureza, 0.0, 1.0) * 0.9
	if d <= interior:
		return 1.0
	var s := (1.0 - d) / maxf(1.0 - interior, 0.0001)
	return s * s * (3.0 - 2.0 * s)


# ------------------------------------------------------------------ escultura básica (la usan pintor_esculpir y agua)
## Suma dh a la altura y a delta (así sobrevive a repintar el tipo).
func sumar(k: int, dh: float) -> void:
	alt[k] += dh
	delta[k] += dh


func fijar_ref_aplanar(h: float) -> void:
	_ref_aplanar = h


func ref_aplanar() -> float:
	return _ref_aplanar


## Antes de tocar alturas en r (Rect2i en vértices): guarda para deshacer.
func tocar(r: Rect2i) -> void:
	_preparar(r)


# ------------------------------------------------------------------ mapa 2D
func preparar_mapa() -> void:
	ps = maxi(1, ceili(float(maxi(ancho, alto) + 1) / float(PX_MAX_MAPA)))
	mapa_w = (ancho + 1 + ps - 1) / ps
	mapa_h = (alto + 1 + ps - 1) / ps
	mapa = Image.create(mapa_w, mapa_h, false, Image.FORMAT_RGBA8)
	hmax_mapa = 10.0
	for k in range(0, alt.size(), 5):
		hmax_mapa = maxf(hmax_mapa, alt[k])


## Repinta los píxeles del mapa 2D que cubren el rectángulo de vértices r.
func pintar_mapa(r: Rect2i) -> void:
	if mapa == null:
		return
	var px0 := maxi(0, r.position.x / ps - 1)
	var pz0 := maxi(0, r.position.y / ps - 1)
	var px1 := mini(mapa_w - 1, (r.end.x - 1) / ps + 1)
	var pz1 := mini(mapa_h - 1, (r.end.y - 1) / ps + 1)
	for pz in range(pz0, pz1 + 1):
		for px in range(px0, px1 + 1):
			mapa.set_pixel(px, pz, _color_mapa(mini(px * ps, ancho), mini(pz * ps, alto)))


func pintar_mapa_todo() -> void:
	pintar_mapa(Rect2i(0, 0, w1, alto + 1))


func _color_mapa(x: int, z: int) -> Color:
	var k := z * w1 + x
	var h := alt[k]
	var t := tipos[k]
	var c: Color
	if h < mar:
		return T.COLOR_AGUA_POCA.lerp(T.COLOR_AGUA_HONDA, clampf((mar - h) / 9.0, 0.0, 1.0))
	if t == T.LIBRE:
		c = T.color_libre(h, mar, pend_en(x, z), hmax_mapa)
	else:
		c = T.color(t)
	if masc[k] > 30 and t != T.BOSQUE:
		c = c.lerp(Color("2f6b34"), float(masc[k]) / 255.0 * 0.55)
	var xl := maxi(x - ps, 0)
	var xr := mini(x + ps, ancho)
	var zu := maxi(z - ps, 0)
	var zd := mini(z + ps, alto)
	var sh := (alt[z * w1 + xr] - alt[z * w1 + xl]) + (alt[zd * w1 + x] - alt[zu * w1 + x])
	var f := clampf(1.0 + sh * 0.085 * ps, 0.55, 1.5)
	if f >= 1.0:
		return c.lerp(Color(1, 1, 0.9), (f - 1.0) * 0.8)
	return c.lerp(Color(0.1, 0.07, 0.15), (1.0 - f) * 0.9)


# ------------------------------------------------------------------ vegetación (máscara de árboles)
func pintar_arboles(c: Vector2, r: float, densidad: float, dureza: float, borrar: bool, z0b: int = -1, z1b: int = -1) -> Rect2i:
	var rb := rect_vertices(c, r, 0)
	_preparar(rb)
	var fl := _filas(rb, z0b, z1b)
	var r2 := r * r
	var inv := 1.0 / r
	var meta := int(255.0 * clampf(densidad, 0.0, 1.0))
	if not borrar and not limpio.is_empty():   # plantar encima de una zona limpiada la recupera
		limpio = limpio.filter(func(q: Array) -> bool: return Vector2(float(q[0]), float(q[1])).distance_to(c) > r or float(q[2]) < 0.2)
	for z in range(fl.x, fl.y):
		var dz := float(z) - c.y
		var dz2 := dz * dz
		if dz2 >= r2:
			continue
		var hx := sqrt(r2 - dz2)
		var xa := maxi(rb.position.x, ceili(c.x - hx))
		var xb := mini(rb.end.x - 1, floori(c.x + hx))
		for x in range(xa, xb + 1):
			var k := z * w1 + x
			var dx := float(x) - c.x
			var f := _caida(sqrt(dz2 + dx * dx) * inv, dureza)
			if borrar:
				masc[k] = maxi(0, masc[k] - int(255.0 * f * 0.6))
			else:
				masc[k] = clampi(int(lerpf(float(masc[k]), float(meta), f * 0.7 + 0.3 * (1.0 if f > 0.5 else 0.0))), 0, 255)
	var rz := Rect2i(rb.position.x, fl.x, rb.size.x, maxi(fl.y - fl.x, 0))
	sucio_masc = true
	marcar_2d(rz)
	return rz


# ------------------------------------------------------------------ guardado
static func _comp(b: PackedByteArray) -> String:
	if b.is_empty():
		return ""
	return Marshalls.raw_to_base64(b.compress(FileAccess.COMPRESSION_ZSTD)) + "|" + str(b.size())


static func _desc(s: String) -> PackedByteArray:
	if s == "":
		return PackedByteArray()
	var p := s.split("|")
	if p.size() != 2:
		return PackedByteArray()
	return Marshalls.base64_to_raw(p[0]).decompress(int(p[1]), FileAccess.COMPRESSION_ZSTD)


## Estado del pintor (para datos["mundo"]["pintor"]).
func a_datos_pintor() -> Dictionary:
	var dl := delta.duplicate()
	for k in dl.size():
		if tipos[k] == T.LIBRE:
			dl[k] = 0.0
	var hay_libre := false
	for k in range(0, tipos.size(), 7):
		if tipos[k] == T.LIBRE:
			hay_libre = true
			break
	var todo_tipo := tipos.size() > 0 and not hay_libre
	return {"v": VERSION, "ancho": ancho, "alto": alto, "semilla": semilla, "suavidad": suavidad, "estilo": estilo,
		"tipos": _comp(tipos), "manual": _comp(manual), "delta": _comp(dl.to_byte_array()),
		"solo_tipos": todo_tipo}


## Terreno en el formato estándar (datos["mundo"]["terreno"]).
func a_datos_terreno() -> Dictionary:
	if terreno == null or not is_instance_valid(terreno):
		var t := TERRENO.new()
		t.ancho = ancho
		t.alto = alto
		t.alturas = alt
		t.capas = capas
		t.nivel_agua = mar
		t.nieve_altura = nieve
		t.rios = rios
		t.materiales_capas = capas_mat
		var d := t.a_dict()
		t.free()
		return d
	terreno.alturas = alt
	terreno.capas = capas
	terreno.nivel_agua = mar
	terreno.nieve_altura = nieve
	terreno.rios = rios.duplicate(true)
	terreno.materiales_capas = capas_mat.duplicate()
	return terreno.a_dict()


## Bosque v3: máscara de densidad + parámetros (vacío si no hay ni un árbol).
func a_datos_bosque() -> Dictionary:
	var hay := false
	for k in range(0, masc.size(), 3):
		if masc[k] > 0:
			hay = true
			break
	if not hay:
		return bosque_v2 if not bosque_v2.is_empty() else {}
	var mx := 20.0
	for k in range(0, alt.size(), 5):
		mx = maxf(mx, alt[k])
	return {"v": 3, "semilla": semilla, "si": semilla, "ancho": ancho, "alto": alto, "umbral": 0.5, "linea": snappedf(mx * 0.62, 0.01),
		"paso": 1.7, "densidad": 1.0, "mw": w1, "mascara_z": Marshalls.raw_to_base64(masc.compress(FileAccess.COMPRESSION_ZSTD)),
		"mascara_n": masc.size(), "limpio": limpio.duplicate(true)}


## Escribe todo en el diccionario del mundo (datos["mundo"]): terreno, bosque, lagos, dispersión, caminos, objetos, luces y pintor.
func volcar_en(mundo: Dictionary) -> void:
	cerrar_todo()
	mundo["terreno"] = a_datos_terreno()
	var b := a_datos_bosque()
	if b.is_empty():
		mundo.erase("bosque")
	else:
		mundo["bosque"] = b
	mundo["lagos"] = lagos.duplicate(true)
	var lista: Array = []
	const EXTRAS := preload("res://scripts/ui/creador/extras.gd")
	for id: String in disp:
		var a: PackedFloat32Array = disp[id]
		if a.is_empty():
			continue
		lista.append({"modelo": id, "n": a.size() / 6, "d": EXTRAS.codificar(a), "col": false})
	if lista.is_empty():
		mundo.erase("dispersion")
	else:
		mundo["dispersion"] = lista
	mundo["caminos"] = caminos.duplicate(true)
	mundo["objetos"] = objetos.duplicate(true)
	mundo["luces"] = luces.duplicate(true)
	mundo["lugares"] = lugares.duplicate(true)
	mundo["pintor"] = a_datos_pintor()


## Carga el estado desde datos["mundo"] (terreno estándar + pintor si existe). El terreno puede estar vacío: se parte de mar abierto.
func desde_mundo(m: Dictionary) -> bool:
	var td: Dictionary = m.get("terreno", {})
	if not bool(td.get("activo", false)):
		return false
	var w := int(td.get("ancho", 0))
	var h := int(td.get("alto", 0))
	if w < 8 or h < 8:
		return false
	var pd: Dictionary = m.get("pintor", {})
	nuevo(w, h, int(pd.get("semilla", 1)), float(td.get("agua", 0.0)))
	var n := w1 * (alto + 1)
	var a := PackedFloat32Array()
	if td.has("alturas_z"):
		a = TERRENO.descomprimir_alturas(td, n)
	elif str(td.get("alturas", "")) != "":
		a = Marshalls.base64_to_raw(str(td["alturas"])).to_float32_array()
	if a.size() == n:
		alt = a
	if td.has("capas_z"):
		capas = Marshalls.base64_to_raw(str(td["capas_z"])).decompress(int(td.get("capas_n", 4 * n)), FileAccess.COMPRESSION_ZSTD)
	elif str(td.get("capas", "")) != "":
		capas = Marshalls.base64_to_raw(str(td["capas"]))
	if capas.size() != 4 * n:
		capas = PackedByteArray()
	if td.has("nieve"):
		nieve = float(td["nieve"])
	if td.get("materiales_capas") is Dictionary:
		capas_mat = (td["materiales_capas"] as Dictionary).duplicate()
	rios = (td.get("rios", []) as Array).duplicate(true)
	lagos = (m.get("lagos", []) as Array).duplicate(true)
	caminos = (m.get("caminos", []) as Array).duplicate(true)
	objetos = (m.get("objetos", []) as Array).duplicate(true)
	luces = (m.get("luces", []) as Array).duplicate(true)
	lugares = (m.get("lugares", []) as Array).duplicate(true)
	const EXTRAS2 := preload("res://scripts/ui/creador/extras.gd")
	disp = {}
	for g: Variant in m.get("dispersion", []):
		var gd := g as Dictionary
		disp[str(gd.get("modelo", ""))] = EXTRAS2.decodificar(str(gd.get("d", "")))
	var b: Dictionary = m.get("bosque", {})
	limpio = (b.get("limpio", []) as Array).duplicate(true)
	if int(b.get("v", 0)) == 3 and b.has("mascara_z"):
		var mm := Marshalls.base64_to_raw(str(b["mascara_z"])).decompress(int(b.get("mascara_n", 0)), FileAccess.COMPRESSION_ZSTD)
		if mm.size() == n:
			masc = mm
	elif not b.is_empty():
		bosque_v2 = b
	if int(pd.get("v", 0)) >= 1 and int(pd.get("ancho", -1)) == ancho and int(pd.get("alto", -1)) == alto:
		var t := _desc(str(pd.get("tipos", "")))
		if t.size() == n:
			tipos = t
		var mn := _desc(str(pd.get("manual", "")))
		if mn.size() == n:
			manual = mn
		var dl := _desc(str(pd.get("delta", ""))).to_float32_array()
		if dl.size() == n:
			delta = dl
		suavidad = int(pd.get("suavidad", 6))
		if T.ESTILOS.has(str(pd.get("estilo", ""))):
			estilo = str(pd["estilo"])
		for k in n:
			if tipos[k] == T.LIBRE:
				delta[k] = alt[k]
	else:
		tipos.fill(T.LIBRE)
		delta = alt.duplicate()
	if capas_mat.is_empty():
		poner_estilo(estilo)
	return true
