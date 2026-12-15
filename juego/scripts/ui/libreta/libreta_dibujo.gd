class_name LibretaDibujo
extends RefCounted
## Dibujo y geometria de las paginas de la libreta. Todo estatico: fondo (rejillas funcionales), texto maquetado,
## trazos, formas, sellos, fotos, relojes, tablas y casillas, mas las pruebas de seleccion y de goma.
## Las texturas de arte/libreta/ se usan si existen; si no, solo se dibujan las lineas funcionales.

const PW := 500.0
const PH := 680.0
const MARGEN := 14.0
const PASO := 28.0
const HEX_R := 18.0
const HEX_W := 31.1769
const HEX_V := 27.0
const HEX_X0 := 39.5885     # centro de la primera columna: margen izquierdo (24) + HEX_W/2
const HEX_Y0 := 32.0        # centro de la primera fila: MARGEN + HEX_R
const HEX_COLS := 14
const HEX_FILAS := 22
const CUA_OX := 12.0
const CUA_OY := 14.0
const CUA_COLS := 17
const CUA_FILAS := 22
const RAYA_Y0 := 64.0
const RAYA_X := 58.0
const RUTA_ARTE := "res://arte/libreta/"
const TINTA := Color("2b1b0e")

static var _tex_cache := {}
static var _perg_plano: Texture2D = null
static var _cfg: Dictionary = {}
static var _cfg_leida := false


# ------------------------------------------------------------------ texturas opcionales
static func textura(nombre: String) -> Texture2D:
	if _tex_cache.has(nombre):
		return _tex_cache[nombre]
	var t: Texture2D = null
	var ruta := RUTA_ARTE + nombre + ".png"
	if ResourceLoader.exists(ruta):
		t = load(ruta) as Texture2D
	_tex_cache[nombre] = t
	return t


static func olvidar_texturas() -> void:
	_tex_cache.clear()
	_cfg_leida = false


## arte/libreta/rejilla.json (opcional) puede indicar que el papel trae sus propias lineas: {"siempre_lineas": true}.
static func cfg(clave: String, defecto: Variant = null) -> Variant:
	if not _cfg_leida:
		_cfg_leida = true
		var f := FileAccess.open(RUTA_ARTE + "rejilla.json", FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if typeof(d) == TYPE_DICTIONARY:
				_cfg = d
	return _cfg.get(clave, defecto)


# ------------------------------------------------------------------ geometria de rejillas
static func tiene_celdas(tipo: String) -> bool:
	return tipo in ["cuadricula", "hexagonos", "puntos", "mapa"]


static func es_hex(tipo: String) -> bool:
	return tipo == "hexagonos"


static func celda_valida(tipo: String, c: Vector2i) -> bool:
	if es_hex(tipo):
		return c.x >= 0 and c.y >= 0 and c.x < HEX_COLS and c.y < HEX_FILAS
	return c.x >= 0 and c.y >= 0 and c.x < CUA_COLS and c.y < CUA_FILAS


static func hex_centro(c: Vector2i) -> Vector2:
	return Vector2(HEX_X0 + c.x * HEX_W + (HEX_W * 0.5 if (c.y & 1) == 1 else 0.0), HEX_Y0 + c.y * HEX_V)


static func centro_de(tipo: String, c: Vector2i) -> Vector2:
	if es_hex(tipo):
		return hex_centro(c)
	return Vector2(CUA_OX + (c.x + 0.5) * PASO, CUA_OY + (c.y + 0.5) * PASO)


## Celda bajo un punto, o (-1, -1) si esta fuera de la rejilla.
static func celda_de(tipo: String, p: Vector2) -> Vector2i:
	if es_hex(tipo):
		var fila := roundi((p.y - HEX_Y0) / HEX_V)
		var mejor := Vector2i(-1, -1)
		var dmin := 1e9
		for r in range(fila - 1, fila + 2):
			var col0 := roundi((p.x - HEX_X0 - (HEX_W * 0.5 if (r & 1) == 1 else 0.0)) / HEX_W)
			for cc in range(col0 - 1, col0 + 2):
				var c := Vector2i(cc, r)
				if not celda_valida(tipo, c):
					continue
				var d := hex_centro(c).distance_squared_to(p)
				if d < dmin:
					dmin = d
					mejor = c
		if dmin > HEX_R * HEX_R * 1.05:
			return Vector2i(-1, -1)
		return mejor
	var c := Vector2i(floori((p.x - CUA_OX) / PASO), floori((p.y - CUA_OY) / PASO))
	return c if celda_valida(tipo, c) else Vector2i(-1, -1)


static func poligono_de(tipo: String, c: Vector2i) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if es_hex(tipo):
		var ce := hex_centro(c)
		for i in 6:
			var a := deg_to_rad(60.0 * i - 90.0)
			pts.append(ce + Vector2(cos(a), sin(a)) * HEX_R)
		return pts
	var o := Vector2(CUA_OX + c.x * PASO, CUA_OY + c.y * PASO)
	pts.append(o)
	pts.append(o + Vector2(PASO, 0))
	pts.append(o + Vector2(PASO, PASO))
	pts.append(o + Vector2(0, PASO))
	return pts


## Punto de iman: esquina de la cuadricula o centro del hexagono.
static func iman_a(tipo: String, p: Vector2) -> Vector2:
	if not tiene_celdas(tipo):
		return p
	if es_hex(tipo):
		var c := celda_de(tipo, p)
		return hex_centro(c) if c.x >= 0 else p
	return Vector2(CUA_OX + roundf((p.x - CUA_OX) / PASO) * PASO, CUA_OY + roundf((p.y - CUA_OY) / PASO) * PASO)


# ------------------------------------------------------------------ fondo
## Grano de papel (translucido, de ruido): no es arte, solo evita que la hoja sea un color plano.
static func _grano() -> Texture2D:
	if _perg_plano == null:
		var ruido := FastNoiseLite.new()
		ruido.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		ruido.frequency = 0.045
		ruido.seed = 7
		ruido.fractal_octaves = 3
		var im := Image.create(256, 256, false, Image.FORMAT_RGBA8)
		for y in 256:
			for x in 256:
				var v := (ruido.get_noise_2d(x, y) + 1.0) * 0.5
				var f := (ruido.get_noise_2d(x * 3.1 + 40.0, y * 3.1) + 1.0) * 0.5
				im.set_pixel(x, y, Color(0.42, 0.27, 0.1, clampf(v * 0.1 + f * 0.04, 0.0, 0.2)))
		_perg_plano = ImageTexture.create_from_image(im)
	return _perg_plano


static func dibujar_fondo(ci: CanvasItem, tipo: String) -> void:
	var r := Rect2(0, 0, PW, PH)
	var tex := textura("pagina_" + tipo)
	var propio := tex != null
	if tex == null:
		tex = textura("pagina_lisa")
	if tex != null:
		ci.draw_texture_rect(tex, r, false)
	else:
		ci.draw_rect(r, Color("eee0bf"))
		ci.draw_texture_rect(_grano(), r, true)
		# envejecido sutil en los bordes (sombra de papel, no es arte)
		for i in 6:
			ci.draw_rect(Rect2(i, i, PW - 2 * i, PH - 2 * i), Color(0.35, 0.22, 0.08, 0.035 * (6 - i)), false, 1.0)
	if propio and not bool(cfg("siempre_lineas", false)):
		return
	_lineas(ci, tipo)


static func _lineas(ci: CanvasItem, tipo: String) -> void:
	match tipo:
		"rayada":
			var col := Color("5f7488", 0.5)
			var y := RAYA_Y0
			while y < PH - 44.0:
				ci.draw_line(Vector2(MARGEN, y), Vector2(PW - MARGEN, y), col, 1.0, true)
				y += PASO
			ci.draw_line(Vector2(RAYA_X, 28), Vector2(RAYA_X, PH - 28), Color("a33a3a", 0.5), 1.4, true)
		"cuadricula":
			var col := Color("5f7488", 0.38)
			var pts := PackedVector2Array()
			for i in CUA_COLS + 1:
				pts.append(Vector2(CUA_OX + i * PASO, CUA_OY))
				pts.append(Vector2(CUA_OX + i * PASO, CUA_OY + CUA_FILAS * PASO))
			for j in CUA_FILAS + 1:
				pts.append(Vector2(CUA_OX, CUA_OY + j * PASO))
				pts.append(Vector2(CUA_OX + CUA_COLS * PASO, CUA_OY + j * PASO))
			ci.draw_multiline(pts, col, 1.0, true)
		"mapa":
			var col2 := Color("6d4a22", 0.2)
			var pts2 := PackedVector2Array()
			for i in CUA_COLS + 1:
				pts2.append(Vector2(CUA_OX + i * PASO, CUA_OY))
				pts2.append(Vector2(CUA_OX + i * PASO, CUA_OY + CUA_FILAS * PASO))
			for j in CUA_FILAS + 1:
				pts2.append(Vector2(CUA_OX, CUA_OY + j * PASO))
				pts2.append(Vector2(CUA_OX + CUA_COLS * PASO, CUA_OY + j * PASO))
			ci.draw_multiline(pts2, col2, 1.0, true)
			var marco := Rect2(CUA_OX - 4, CUA_OY - 4, CUA_COLS * PASO + 8, CUA_FILAS * PASO + 8)
			ci.draw_rect(marco, Color("6d4a22", 0.75), false, 2.0)
			ci.draw_rect(marco.grow(4), Color("6d4a22", 0.45), false, 1.0)
		"puntos":
			var col3 := Color("5f7488", 0.6)
			for i in CUA_COLS + 1:
				for j in CUA_FILAS + 1:
					ci.draw_circle(Vector2(CUA_OX + i * PASO, CUA_OY + j * PASO), 1.3, col3)
		"hexagonos":
			var col4 := Color("5f7488", 0.4)
			var pts4 := PackedVector2Array()
			for r in HEX_FILAS:
				for c in HEX_COLS:
					var poly := poligono_de("hexagonos", Vector2i(c, r))
					for k in 6:
						pts4.append(poly[k])
						pts4.append(poly[(k + 1) % 6])
			ci.draw_multiline(pts4, col4, 1.0, true)


# ------------------------------------------------------------------ texto
static func fuente_de(b: Dictionary) -> Font:
	var e := str(b.get("e", "normal"))
	if e == "titulo":
		return Estilo.fuente_titulo
	if e == "subtitulo":
		return Estilo.fuente_versalitas
	var neg := bool(b.get("b", false))
	var cur := bool(b.get("i", false))
	if neg and cur:
		return Estilo.fuente_negrita_cursiva
	if neg:
		return Estilo.fuente_negrita
	if cur:
		return Estilo.fuente_cursiva
	return Estilo.fuente_texto


static func tam_de(b: Dictionary) -> int:
	var t := int(b.get("tam", 20))
	match str(b.get("e", "normal")):
		"titulo":
			return int(round(t * 1.55))
		"subtitulo":
			return int(round(t * 1.05))
	return t


static func _reglada(tipo: String) -> bool:
	return tipo in ["rayada", "cuadricula"]


static func paso_de(b: Dictionary, tipo: String) -> float:
	var s := float(tam_de(b)) * 1.15
	if _reglada(tipo):
		return maxf(PASO, ceilf(s / 14.0) * 14.0)
	return roundf(float(tam_de(b)) * 1.28)


static func base0_de(b: Dictionary, tipo: String) -> float:
	var f := fuente_de(b)
	var tam := tam_de(b)
	var paso := paso_de(b, tipo)
	return (paso - f.get_height(tam)) * 0.5 + f.get_ascent(tam)


## y del bloque para que la primera linea de texto repose sobre una linea de la rejilla (en paginas regladas).
static func snap_y_texto(y: float, b: Dictionary, tipo: String) -> float:
	if not _reglada(tipo):
		return y
	var y0 := RAYA_Y0 if tipo == "rayada" else CUA_OY + PASO
	var base := base0_de(b, tipo)
	var k := roundf((y + base + 6.0 - y0) / PASO)
	k = maxf(k, 0.0)
	return y0 + k * PASO - 6.0 - base


static func _romper(texto: String, f: Font, tam: int, ancho: float) -> Array:
	var res: Array = []
	var actual := ""
	for palabra in texto.split(" "):
		var prueba := palabra if actual == "" else actual + " " + palabra
		if f.get_string_size(prueba, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x <= ancho or actual == "" and f.get_string_size(palabra, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x <= ancho:
			actual = prueba
		elif actual == "":
			# palabra mas ancha que la linea: partir por letras
			var trozo := ""
			for ch in palabra:
				if f.get_string_size(trozo + ch, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x > ancho and trozo != "":
					res.append(trozo)
					trozo = ch
				else:
					trozo += ch
			actual = trozo
		else:
			res.append(actual)
			if f.get_string_size(palabra, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x <= ancho:
				actual = palabra
			else:
				var trozo2 := ""
				for ch in palabra:
					if f.get_string_size(trozo2 + ch, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x > ancho and trozo2 != "":
						res.append(trozo2)
						trozo2 = ch
					else:
						trozo2 += ch
				actual = trozo2
	res.append(actual)
	return res


## Maqueta un bloque: {"lineas": [{"t","x","i"}], "marcas": [{"t","x","i"}], "alto", "paso", "base0"}.
static func maquetar(b: Dictionary, tipo: String) -> Dictionary:
	var f := fuente_de(b)
	var tam := tam_de(b)
	var paso := paso_de(b, tipo)
	var w := float(b.get("w", 200.0))
	var estilo := str(b.get("e", "normal"))
	var sangria := 0.0
	if estilo == "lista" or estilo == "numerada":
		sangria = tam * 1.1
	var lineas: Array = []
	var marcas: Array = []
	var i := 0
	var num := 0
	for parrafo in str(b.get("t", "")).split("\n"):
		var trozos := _romper(parrafo, f, tam, maxf(20.0, w - sangria))
		if sangria > 0.0 and parrafo.strip_edges() != "":
			num += 1
			marcas.append({"t": "%d." % num if estilo == "numerada" else "•", "x": 0.0, "i": i})
		for t in trozos:
			lineas.append({"t": t, "x": sangria, "i": i})
			i += 1
	return {"lineas": lineas, "marcas": marcas, "alto": maxf(1, i) * paso, "paso": paso, "base0": base0_de(b, tipo)}


static func dibujar_bloque(ci: CanvasItem, b: Dictionary, tipo: String) -> void:
	var f := fuente_de(b)
	var tam := tam_de(b)
	var col := Color(str(b.get("c", "#2b1b0e")))
	var m := maquetar(b, tipo)
	var x := float(b.get("x", 0.0))
	var y := float(b.get("y", 0.0))
	var paso: float = m["paso"]
	var base0: float = m["base0"]
	for l in m["lineas"]:
		ci.draw_string(f, Vector2(x + float(l["x"]), y + base0 + int(l["i"]) * paso), str(l["t"]), HORIZONTAL_ALIGNMENT_LEFT, -1, tam, col)
	for mk in m["marcas"]:
		var pos := Vector2(x + float(mk["x"]), y + base0 + int(mk["i"]) * paso)
		if str(mk["t"]) == "•":
			ci.draw_circle(pos + Vector2(tam * 0.22, -tam * 0.28), maxf(2.0, tam * 0.1), col)
		else:
			ci.draw_string(f, pos, str(mk["t"]), HORIZONTAL_ALIGNMENT_LEFT, -1, tam, col)
	if str(b.get("e", "normal")) == "titulo":
		var ult: float = y + base0 + (maxf(1, m["lineas"].size()) - 1) * paso + 5.0
		ci.draw_line(Vector2(x, ult), Vector2(x + float(b.get("w", 200.0)), ult), Color(col, 0.45), 1.4, true)


# ------------------------------------------------------------------ trazos y formas
static func dibujar_trazo(ci: CanvasItem, t: Dictionary) -> void:
	var p: Array = t["p"]
	var n := p.size() / 3
	if n == 0:
		return
	var col := Color(str(t.get("c", "#2b1b0e")))
	col.a = float(t.get("o", 1.0))
	var g := float(t.get("g", 3.0))
	if n == 1:
		ci.draw_circle(Vector2(p[0], p[1]), maxf(0.9, g * float(p[2]) * 0.5), col)
		return
	if col.a < 0.99:
		var pts := PackedVector2Array()
		var suma := 0.0
		for i in n:
			pts.append(Vector2(p[i * 3], p[i * 3 + 1]))
			suma += float(p[i * 3 + 2])
		ci.draw_polyline(pts, col, maxf(1.0, g * suma / n), true)
		return
	var prev_dir := Vector2.ZERO
	var w0 := maxf(0.9, g * float(p[2]))
	ci.draw_circle(Vector2(p[0], p[1]), w0 * 0.5, col)
	for i in n - 1:
		var a := Vector2(p[i * 3], p[i * 3 + 1])
		var b := Vector2(p[(i + 1) * 3], p[(i + 1) * 3 + 1])
		var w := maxf(0.9, g * (float(p[i * 3 + 2]) + float(p[(i + 1) * 3 + 2])) * 0.5)
		ci.draw_line(a, b, col, w, true)
		var dir := (b - a).normalized()
		if w > 1.8 and (i == n - 2 or dir.dot(prev_dir) < 0.97):
			ci.draw_circle(b, w * 0.5, col)
		prev_dir = dir


static func dibujar_forma(ci: CanvasItem, f: Dictionary) -> void:
	var a := Vector2(f["a"][0], f["a"][1])
	var b := Vector2(f["b"][0], f["b"][1])
	var col := Color(str(f.get("c", "#2b1b0e")))
	col.a = float(f.get("o", 1.0))
	var g := float(f.get("g", 3.0))
	var rel := bool(f.get("r", false))
	var rcol := Color(col, col.a * 0.3)
	match str(f.get("t", "linea")):
		"linea":
			ci.draw_line(a, b, col, g, true)
			ci.draw_circle(a, g * 0.5, col)
			ci.draw_circle(b, g * 0.5, col)
		"flecha":
			ci.draw_line(a, b, col, g, true)
			var dir := (b - a).normalized()
			if dir == Vector2.ZERO:
				return
			var tam := 9.0 + g * 2.2
			var perp := dir.orthogonal()
			ci.draw_colored_polygon(PackedVector2Array([b + dir * g, b - dir * tam + perp * tam * 0.5, b - dir * tam - perp * tam * 0.5]), col)
		"rect":
			var r := Rect2(a, b - a).abs()
			if rel:
				ci.draw_rect(r, rcol)
			ci.draw_polyline(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]), col, g, true)
		"circulo":
			var rad := a.distance_to(b)
			if rad < 0.5:
				return
			if rel:
				ci.draw_circle(a, rad, rcol)
			ci.draw_arc(a, rad, 0, TAU, clampi(int(rad * 0.9), 24, 96), col, g, true)
		"hex":
			var rad2 := a.distance_to(b)
			if rad2 < 0.5:
				return
			var ang := (b - a).angle()
			var pts := PackedVector2Array()
			for i in 7:
				var q := ang + TAU * float(i) / 6.0
				pts.append(a + Vector2(cos(q), sin(q)) * rad2)
			if rel:
				ci.draw_colored_polygon(pts.slice(0, 6), rcol)
			ci.draw_polyline(pts, col, g, true)


static func dibujar_sello(ci: CanvasItem, s: Dictionary) -> void:
	var tam := float(s.get("s", 44.0))
	var r := Rect2(float(s["x"]) - tam * 0.5, float(s["y"]) - tam * 0.5, tam, tam)
	var tex: Texture2D = Catalogo.icono(str(s.get("k", ""))) if Catalogo.existe(str(s.get("k", ""))) else null
	if tex == null:
		ci.draw_rect(r, Color(0.5, 0.3, 0.1, 0.4))
		return
	ci.draw_texture_rect(tex, r, false)


static func marco_imagen(im: Dictionary) -> Rect2:
	var w := float(im.get("w", 120.0))
	var h := float(im.get("h", 90.0))
	return Rect2(float(im["x"]) - w * 0.5 - 6.0, float(im["y"]) - h * 0.5 - 6.0, w + 12.0, h + 22.0)


static func dibujar_imagen(ci: CanvasItem, im: Dictionary, ctx: Dictionary) -> void:
	var c := Vector2(float(im["x"]), float(im["y"]))
	var w := float(im.get("w", 120.0))
	var h := float(im.get("h", 90.0))
	ci.draw_set_transform(c, deg_to_rad(float(im.get("rot", 0.0))), Vector2.ONE)
	var r := Rect2(-w * 0.5, -h * 0.5, w, h)
	var marco := Rect2(r.position - Vector2(6, 6), Vector2(w + 12.0, h + 22.0))
	for i in 3:
		ci.draw_rect(Rect2(marco.position + Vector2(3, 4) - Vector2(i, i), marco.size + Vector2(i, i) * 2.0), Color(0, 0, 0, 0.1))
	ci.draw_rect(marco, Color("f1e8d2"))
	ci.draw_rect(marco, Color("8c6d3c", 0.5), false, 1.0)
	var tex: Texture2D = (ctx.get("texturas", {}) as Dictionary).get(str(im.get("ref", "")))
	if tex != null:
		ci.draw_texture_rect(tex, r, false)
	else:
		ci.draw_rect(r, Color(0.45, 0.4, 0.32, 0.5))
	var clip := textura("clip_laton")
	if clip != null:
		ci.draw_texture_rect(clip, Rect2(-16, marco.position.y - 16, 32, 44), false)
	else:
		# marcador funcional hasta que exista clip_laton.png
		ci.draw_rect(Rect2(-9, marco.position.y - 7, 18, 26), Estilo.LATON_OSCURO)
		ci.draw_rect(Rect2(-7, marco.position.y - 5, 14, 22), Estilo.LATON_CLARO)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func dibujar_reloj(ci: CanvasItem, e: Dictionary) -> void:
	var c := Vector2(float(e["x"]), float(e["y"]))
	var r := float(e.get("r", 48.0))
	var n := maxi(2, int(e.get("n", 6)))
	var v := clampi(int(e.get("v", 0)), 0, n)
	var col := Color(str(e.get("c", "#7a1f22")))
	ci.draw_circle(c, r, Color(Estilo.PERGAMINO_CLARO, 0.6))
	var pasos := maxi(4, int(48.0 / n))
	for i in v:
		var pts := PackedVector2Array([c])
		var a0 := -PI * 0.5 + TAU * float(i) / n
		var a1 := -PI * 0.5 + TAU * float(i + 1) / n
		for k in pasos + 1:
			var a := lerpf(a0, a1, float(k) / pasos)
			pts.append(c + Vector2(cos(a), sin(a)) * (r - 1.0))
		ci.draw_colored_polygon(pts, Color(col, 0.85))
	for i in n:
		var a2 := -PI * 0.5 + TAU * float(i) / n
		ci.draw_line(c, c + Vector2(cos(a2), sin(a2)) * r, TINTA, 1.6, true)
	ci.draw_arc(c, r, 0, TAU, 64, TINTA, 3.0, true)


static func dibujar_tabla(ci: CanvasItem, t: Dictionary) -> void:
	var x := float(t["x"])
	var y := float(t["y"])
	var w := float(t["w"])
	var h := float(t["h"])
	var cols := maxi(1, int(t.get("cols", 3)))
	var rows := maxi(1, int(t.get("rows", 3)))
	var cab: Array = t.get("cab", [])
	var col := Color(str(t.get("c", "#2b1b0e")))
	var rh := h / rows
	if not cab.is_empty():
		ci.draw_rect(Rect2(x, y, w, rh), Color(col, 0.12))
	for i in range(1, cols):
		ci.draw_line(Vector2(x + w * i / cols, y), Vector2(x + w * i / cols, y + h), Color(col, 0.7), 1.2, true)
	for j in range(1, rows):
		ci.draw_line(Vector2(x, y + rh * j), Vector2(x + w, y + rh * j), Color(col, 0.7), 1.2, true)
	ci.draw_rect(Rect2(x, y, w, h), col, false, 2.0)
	for i in mini(cab.size(), cols):
		var f := Estilo.fuente_versalitas
		ci.draw_string(f, Vector2(x + w * i / cols, y + rh * 0.5 + f.get_ascent(15) * 0.45), str(cab[i]), HORIZONTAL_ALIGNMENT_CENTER, w / cols, 15, col)


static func dibujar_casillas(ci: CanvasItem, cas: Dictionary, tipo: String) -> void:
	for k in cas:
		dibujar_casilla(ci, str(k), str(cas[k]), tipo)


static func dibujar_casilla(ci: CanvasItem, k: String, color: String, tipo: String) -> void:
	var p := k.split(",")
	if p.size() != 2:
		return
	var c := Vector2i(int(p[0]), int(p[1]))
	var col := Color(color)
	col.a = 0.62
	if es_hex(tipo):
		ci.draw_colored_polygon(poligono_de(tipo, c), col)
	else:
		ci.draw_rect(Rect2(CUA_OX + c.x * PASO, CUA_OY + c.y * PASO, PASO, PASO), col)


# ------------------------------------------------------------------ conjunto
const ORDEN := ["casillas", "tablas", "imagenes", "bloques", "relojes", "sellos", "formas", "trazos"]


static func _pasa(ctx: Dictionary, id: String) -> bool:
	var solo: Dictionary = ctx.get("solo", {})
	if not solo.is_empty():
		return solo.has(id)
	return not (ctx.get("omitir", {}) as Dictionary).has(id)


static func dibujar_elemento(ci: CanvasItem, lista: String, e: Dictionary, tipo: String, ctx: Dictionary) -> void:
	match lista:
		"casillas":
			dibujar_casilla(ci, str(e["k"]), str(e["c"]), tipo)
		"tablas":
			dibujar_tabla(ci, e)
		"imagenes":
			dibujar_imagen(ci, e, ctx)
		"bloques":
			dibujar_bloque(ci, e, tipo)
		"relojes":
			dibujar_reloj(ci, e)
		"sellos":
			dibujar_sello(ci, e)
		"formas":
			dibujar_forma(ci, e)
		"trazos":
			dibujar_trazo(ci, e)


static func dibujar_contenido(ci: CanvasItem, d: Dictionary, tipo: String, ctx: Dictionary) -> void:
	var solo: Dictionary = ctx.get("solo", {})
	if solo.is_empty():
		dibujar_casillas(ci, d.get("casillas", {}), tipo)
	for lista in ORDEN:
		if lista == "casillas":
			continue
		for e in d.get(lista, []):
			if _pasa(ctx, str(e.get("id", ""))):
				dibujar_elemento(ci, lista, e, tipo, ctx)


# ------------------------------------------------------------------ cajas, distancias, mover
static func bbox_de(lista: String, e: Dictionary, tipo: String) -> Rect2:
	match lista:
		"bloques":
			var m := maquetar(e, tipo)
			return Rect2(float(e["x"]), float(e["y"]), float(e.get("w", 200.0)), float(m["alto"]))
		"trazos":
			var p: Array = e["p"]
			var mn := Vector2(1e9, 1e9)
			var mx := Vector2(-1e9, -1e9)
			for i in p.size() / 3:
				var q := Vector2(p[i * 3], p[i * 3 + 1])
				mn = mn.min(q)
				mx = mx.max(q)
			return Rect2(mn, mx - mn).grow(float(e.get("g", 3.0)))
		"formas":
			var a := Vector2(e["a"][0], e["a"][1])
			var b := Vector2(e["b"][0], e["b"][1])
			var g := float(e.get("g", 3.0))
			var t := str(e.get("t", "linea"))
			if t == "circulo" or t == "hex":
				var r := a.distance_to(b)
				return Rect2(a - Vector2(r, r), Vector2(r, r) * 2.0).grow(g)
			return Rect2(a, b - a).abs().grow(g + 4.0)
		"sellos":
			var s := float(e.get("s", 44.0))
			return Rect2(float(e["x"]) - s * 0.5, float(e["y"]) - s * 0.5, s, s)
		"imagenes":
			return marco_imagen(e)
		"relojes":
			var rr := float(e.get("r", 48.0))
			return Rect2(float(e["x"]) - rr, float(e["y"]) - rr, rr * 2.0, rr * 2.0)
		"tablas":
			return Rect2(float(e["x"]), float(e["y"]), float(e["w"]), float(e["h"]))
	return Rect2()


static func _dist_rect(r: Rect2, p: Vector2) -> float:
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dy := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	return Vector2(dx, dy).length()


static func _dist_segmento(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))


static func distancia_a(lista: String, e: Dictionary, p: Vector2, tipo: String) -> float:
	match lista:
		"trazos":
			var arr: Array = e["p"]
			var n := arr.size() / 3
			var mejor := 1e9
			if n == 1:
				return Vector2(arr[0], arr[1]).distance_to(p)
			for i in n - 1:
				mejor = minf(mejor, _dist_segmento(p, Vector2(arr[i * 3], arr[i * 3 + 1]), Vector2(arr[i * 3 + 3], arr[i * 3 + 4])))
			return maxf(0.0, mejor - float(e.get("g", 3.0)) * 0.5)
		"formas":
			var a := Vector2(e["a"][0], e["a"][1])
			var b := Vector2(e["b"][0], e["b"][1])
			var rel := bool(e.get("r", false))
			match str(e.get("t", "linea")):
				"linea", "flecha":
					return _dist_segmento(p, a, b)
				"rect":
					var r := Rect2(a, b - a).abs()
					if rel and r.has_point(p):
						return 0.0
					var q := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
					var m := 1e9
					for i in 4:
						m = minf(m, _dist_segmento(p, q[i], q[(i + 1) % 4]))
					return m
				_:
					var rad := a.distance_to(b)
					var d := a.distance_to(p)
					if rel and d <= rad:
						return 0.0
					return absf(d - rad)
		"relojes":
			return maxf(0.0, Vector2(e["x"], e["y"]).distance_to(p) - float(e.get("r", 48.0)))
		"tablas":
			var rt := bbox_de(lista, e, tipo)
			var borde := minf(absf(p.x - rt.position.x), absf(p.x - rt.end.x))
			borde = minf(borde, minf(absf(p.y - rt.position.y), absf(p.y - rt.end.y)))
			if rt.grow(5.0).has_point(p) and (borde < 6.0 or p.y < rt.position.y + rt.size.y / maxf(1.0, float(e.get("rows", 1)))):
				return 0.0
			return 1e9
	return _dist_rect(bbox_de(lista, e, tipo), p)


static func mover(lista: String, e: Dictionary, d: Vector2) -> void:
	match lista:
		"trazos":
			var p: Array = e["p"]
			for i in p.size() / 3:
				p[i * 3] = snappedf(float(p[i * 3]) + d.x, 0.1)
				p[i * 3 + 1] = snappedf(float(p[i * 3 + 1]) + d.y, 0.1)
		"formas":
			e["a"] = [float(e["a"][0]) + d.x, float(e["a"][1]) + d.y]
			e["b"] = [float(e["b"][0]) + d.x, float(e["b"][1]) + d.y]
		_:
			e["x"] = float(e["x"]) + d.x
			e["y"] = float(e["y"]) + d.y


## Goma: recorta trazos, borra formas, sellos, fotos, relojes y casillas cerca de p. true si cambio algo.
static func borrar_en(d: Dictionary, p: Vector2, radio: float, tipo: String) -> bool:
	var cambio := false
	# trazos: se parten
	var nuevos: Array = []
	for t in d.get("trazos", []):
		var bb := bbox_de("trazos", t, tipo).grow(radio)
		if not bb.has_point(p):
			nuevos.append(t)
			continue
		var arr: Array = t["p"]
		var n := arr.size() / 3
		if n == 1:
			if Vector2(arr[0], arr[1]).distance_to(p) > radio:
				nuevos.append(t)
			else:
				cambio = true
			continue
		var ok: Array = []
		var algun := false
		for i in n - 1:
			var tocado := _dist_segmento(p, Vector2(arr[i * 3], arr[i * 3 + 1]), Vector2(arr[i * 3 + 3], arr[i * 3 + 4])) <= radio
			ok.append(not tocado)
			if tocado:
				algun = true
		if not algun:
			nuevos.append(t)
			continue
		cambio = true
		var ini := -1
		for i in n - 1:
			if ok[i]:
				if ini < 0:
					ini = i
			elif ini >= 0:
				nuevos.append(_sub_trazo(t, ini, i))
				ini = -1
		if ini >= 0:
			nuevos.append(_sub_trazo(t, ini, n - 1))
	d["trazos"] = nuevos
	for lista in ["formas", "sellos", "imagenes", "relojes"]:
		var queda: Array = []
		for e in d.get(lista, []):
			var umbral := radio if lista == "formas" else radio * 0.4
			if distancia_a(lista, e, p, tipo) <= umbral:
				cambio = true
			else:
				queda.append(e)
		d[lista] = queda
	var cas: Dictionary = d.get("casillas", {})
	for k in cas.keys():
		var q := str(k).split(",")
		var c := Vector2i(int(q[0]), int(q[1]))
		if centro_de(tipo, c).distance_to(p) <= radio + PASO * 0.35:
			cas.erase(k)
			cambio = true
	return cambio


static func _sub_trazo(t: Dictionary, i0: int, i1: int) -> Dictionary:
	var n := t.duplicate(true)
	n["id"] = nuevo_id()
	n["p"] = (t["p"] as Array).slice(i0 * 3, (i1 + 1) * 3)
	return n


static func nuevo_id() -> String:
	return "%06x" % (randi() & 0xFFFFFF)


# ------------------------------------------------------------------ trazos: suavizado
static func suavizar(pts: Array) -> Array:
	## pts: Array[Vector3] (x, y, factor de ancho). Una pasada de Chaikin y se quitan los puntos casi repetidos.
	if pts.size() < 3:
		return pts
	var res: Array = [pts[0]]
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		res.append(a.lerp(b, 0.25))
		res.append(a.lerp(b, 0.75))
	res.append(pts[pts.size() - 1])
	var fin: Array = [res[0]]
	for i in range(1, res.size()):
		var q: Vector3 = res[i]
		var u: Vector3 = fin[fin.size() - 1]
		if Vector2(q.x, q.y).distance_to(Vector2(u.x, u.y)) >= 1.1 or i == res.size() - 1:
			fin.append(q)
	return fin


static func a_plano(pts: Array) -> Array:
	var r: Array = []
	for q in pts:
		r.append(snappedf((q as Vector3).x, 0.1))
		r.append(snappedf((q as Vector3).y, 0.1))
		r.append(snappedf((q as Vector3).z, 0.02))
	return r
