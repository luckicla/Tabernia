extends RefCounted
## Imágenes en la nube (Supabase Storage, bucket privado "tab_imagenes"). Todo son funciones estáticas:
##   const Nube := preload("res://scripts/nube.gd")
##   var ref: String = await Nube.subir_imagen("C:/fotos/mapa.png", Nube.carpeta_campana())   # "sb://tab_imagenes/<campana>/<uuid>.webp"
##   var tex: Texture2D = await Nube.textura(ref)                                              # descarga y guarda en user://cache_img/
## Sin sesión, en modo demo o sin conexión no hay nube: subir_imagen devuelve "file://<ruta absoluta>" y textura()
## sabe cargar "file://", "res://" y rutas locales, así que el mismo código funciona en local.
## Las rutas de la nube son <campana>/<uuid>.webp (leen los miembros, suben los masters) y
## perfiles/<uid>/<archivo>.webp (cada uno sube lo suyo, lee cualquiera con sesión). Migración: supabase/005_imagenes.sql.

const BUCKET := "tab_imagenes"
const PREFIJO := "sb://tab_imagenes/"
const MAX_LADO := 2048
const CALIDAD := 0.85
const MAX_BYTES := 8 * 1024 * 1024
const CACHE := "user://cache_img/"

static var _memoria: Dictionary = {}    # ref -> Texture2D
static var _bajando: Dictionary = {}    # ref -> Array[Callable] (peticiones en curso)


## true si hay nube utilizable (sesión de verdad, no demo).
static func hay_nube() -> bool:
	return Sesion.valida and not Sesion.demo and Sesion.url != "" and Sesion.token != ""


static func es_ref(valor: Variant) -> bool:
	return typeof(valor) == TYPE_STRING and (valor as String).begins_with(PREFIJO)


## Carpeta donde suben los masters de la campaña abierta.
static func carpeta_campana() -> String:
	return str(Sesion.campana.get("id", ""))


## Carpeta personal del usuario ("perfiles/<uid>").
static func carpeta_perfil() -> String:
	return "perfiles/" + str(Sesion.usuario.get("id", ""))


## Ruta dentro del bucket de una referencia "sb://tab_imagenes/<ruta>[?v=..]" ("" si no lo es).
static func ruta_de(ref: String) -> String:
	if not ref.begins_with(PREFIJO):
		return ""
	return ref.substr(PREFIJO.length()).get_slice("?", 0)


static func _uuid() -> String:
	var b := Crypto.new().generate_random_bytes(16)
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	var h := b.hex_encode()
	return "%s-%s-%s-%s-%s" % [h.substr(0, 8), h.substr(8, 4), h.substr(12, 4), h.substr(16, 4), h.substr(20, 12)]


static func _arbol() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


static func _cabeceras(tipo := "") -> PackedStringArray:
	var c := PackedStringArray(["apikey: " + Sesion.clave, "Authorization: Bearer " + Sesion.token])
	if tipo != "":
		c.append("Content-Type: " + tipo)
	return c


## Lee una imagen del disco por su contenido, no por su extensión: muchas descargadas son WebP o JPG con nombre .png.
## null si no se puede.
static func leer_imagen(ruta_local: String) -> Image:
	var b := FileAccess.get_file_as_bytes(ruta_local.trim_prefix("file://"))
	if b.size() < 12:
		return null
	var im := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	if b[0] == 0x89 and b[1] == 0x50:
		err = im.load_png_from_buffer(b)
	elif b[0] == 0xFF and b[1] == 0xD8:
		err = im.load_jpg_from_buffer(b)
	elif b.slice(0, 4).get_string_from_ascii() == "RIFF" and b.slice(8, 12).get_string_from_ascii() == "WEBP":
		err = im.load_webp_from_buffer(b)
	elif b[0] == 0x42 and b[1] == 0x4D:
		err = im.load_bmp_from_buffer(b)
	return im if err == OK and not im.is_empty() else null


## Por qué falló la última subida, para poder decírselo al usuario ("" si fue bien).
static var ultimo_error := ""


## Carga una imagen del disco, la reduce a 2048 px como máximo y la devuelve en WebP (calidad 85). Vacío si falla.
static func a_webp(ruta_local: String) -> PackedByteArray:
	var im := leer_imagen(ruta_local)
	if im == null or im.is_empty():
		return PackedByteArray()
	return imagen_a_webp(im)


static func imagen_a_webp(im: Image, max_lado: int = MAX_LADO) -> PackedByteArray:
	var img := im.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	var m := maxi(img.get_width(), img.get_height())
	if m > max_lado:
		var k := float(max_lado) / float(m)
		img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	if img.get_format() != Image.FORMAT_RGBA8 and img.get_format() != Image.FORMAT_RGB8:
		img.convert(Image.FORMAT_RGBA8)
	return img.save_webp_to_buffer(true, CALIDAD)


## Convierte a WebP y sube. Devuelve "sb://tab_imagenes/<carpeta>/<uuid>.webp", o "file://<ruta>" si no hay nube,
## o "" si la imagen no se puede leer o la subida falla. "nombre" fijo (sin extensión) sobrescribe: sirve para el
## retrato (carpeta_perfil(), "retrato"); en ese caso la referencia lleva "?v=<hora>" para saltarse la caché.
## Es una corrutina: llámala con await.
static func subir_imagen(ruta_local: String, carpeta: String, nombre := "") -> String:
	var ruta_abs := ruta_local.trim_prefix("file://")
	if not hay_nube():
		return "file://" + (ProjectSettings.globalize_path(ruta_abs) if ruta_abs.begins_with("user://") else ruta_abs)
	var bytes := a_webp(ruta_local)
	if bytes.is_empty():
		push_warning("Nube: no se pudo leer la imagen " + ruta_local)
		return ""
	return await subir_bytes(bytes, carpeta, nombre)


## Sube bytes WebP ya preparados (por ejemplo, de una imagen generada). Mismas reglas que subir_imagen.
static func subir_bytes(bytes: PackedByteArray, carpeta: String, nombre := "") -> String:
	if not hay_nube():
		return ""
	ultimo_error = ""
	if bytes.size() > MAX_BYTES:
		ultimo_error = "pesa más de 8 MB"
		push_warning("Nube: la imagen pesa más de 8 MB")
		return ""
	var fijo := nombre != ""
	var ruta := "%s/%s.webp" % [carpeta.trim_prefix("/").trim_suffix("/"), nombre if fijo else _uuid()]
	var h := HTTPRequest.new()
	h.timeout = 60.0
	_arbol().root.add_child(h)
	var cab := _cabeceras("image/webp")
	if fijo:
		cab.append("x-upsert: true")
	var err := h.request_raw("%s/storage/v1/object/%s/%s" % [Sesion.url, BUCKET, ruta], cab, HTTPClient.METHOD_POST, bytes)
	if err != OK:
		h.queue_free()
		ultimo_error = "sin conexión"
		return ""
	var res: Array = await h.request_completed
	h.queue_free()
	if res[1] < 200 or res[1] >= 300:
		ultimo_error = "sin conexión" if res[1] == 0 else "el servidor responde %d" % res[1]
		push_warning("Nube: subida %d: %s" % [res[1], (res[3] as PackedByteArray).get_string_from_utf8().left(200)])
		return ""
	# lo que se acaba de subir se deja ya en la caché de disco
	var ref := PREFIJO + ruta + ("?v=%d" % int(Time.get_unix_time_from_system()) if fijo else "")
	_guardar_cache(ref, bytes)
	return ref


## Textura de una referencia: "sb://" (descarga con la sesión y cachea en user://cache_img/), "file://", "res://",
## una ruta local o "http(s)://". Devuelve null si no se puede. Es una corrutina: await.
static func textura(ref: String, forzar := false) -> Texture2D:
	if ref == "":
		return null
	if not ref.begins_with(PREFIJO):
		return _textura_local(ref)
	if not forzar and _memoria.has(ref):
		return _memoria[ref]
	var tex: Texture2D = null
	if not forzar:
		var b := _leer_cache(ref)
		if not b.is_empty():
			tex = _a_textura(b)
	if tex == null:
		if not hay_nube():
			return null
		if _bajando.has(ref):
			# ya se está bajando: esperar a que termine
			var espera := []
			_bajando[ref].append(func(t: Texture2D) -> void: espera.append(t))
			while espera.is_empty():
				await _arbol().process_frame
			return espera[0]
		_bajando[ref] = []
		var bytes := await _descargar(ref)
		if not bytes.is_empty():
			_guardar_cache(ref, bytes)
			tex = _a_textura(bytes)
		for f: Callable in _bajando[ref]:
			f.call(tex)
		_bajando.erase(ref)
	if tex != null:
		_memoria[ref] = tex
	return tex


## Lo que ya está en memoria, sin esperar (para código que no puede hacer await). null si aún no se ha bajado.
static func en_memoria(ref: String) -> Texture2D:
	return _memoria.get(ref, null)


## Borra una imagen de la nube (solo el master de esa campaña o el dueño del perfil).
static func borrar(ref: String) -> bool:
	var ruta := ruta_de(ref)
	if ruta == "" or not hay_nube():
		return false
	var h := HTTPRequest.new()
	_arbol().root.add_child(h)
	if h.request("%s/storage/v1/object/%s/%s" % [Sesion.url, BUCKET, ruta], _cabeceras(), HTTPClient.METHOD_DELETE) != OK:
		h.queue_free()
		return false
	var res: Array = await h.request_completed
	h.queue_free()
	_memoria.erase(ref)
	return res[1] >= 200 and res[1] < 300


## URL firmada (por si algún día hace falta pasársela a otra cosa): POST object/sign. "" si falla.
static func url_firmada(ref: String, segundos := 3600) -> String:
	var ruta := ruta_de(ref)
	if ruta == "" or not hay_nube():
		return ""
	var h := HTTPRequest.new()
	_arbol().root.add_child(h)
	if h.request("%s/storage/v1/object/sign/%s/%s" % [Sesion.url, BUCKET, ruta], _cabeceras("application/json"), HTTPClient.METHOD_POST, JSON.stringify({"expiresIn": segundos})) != OK:
		h.queue_free()
		return ""
	var res: Array = await h.request_completed
	h.queue_free()
	if res[1] != 200:
		return ""
	var d = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	if typeof(d) != TYPE_DICTIONARY or not d.has("signedURL"):
		return ""
	var s := str(d["signedURL"])
	return s if s.begins_with("http") else Sesion.url + "/storage/v1" + s


## Bytes de cualquier archivo de la nube (modelos GLB...), con la caché en disco. Vacío si falla.
static func bytes(ref: String) -> PackedByteArray:
	if ref.begins_with("file://") or FileAccess.file_exists(ref):
		return FileAccess.get_file_as_bytes(ref.trim_prefix("file://"))
	var b := _leer_cache(ref)
	if not b.is_empty():
		return b
	b = await _descargar(ref)
	if not b.is_empty():
		_guardar_cache(ref, b)
	return b


# ------------------------------------------------------------------ interno
static func _descargar(ref: String) -> PackedByteArray:
	var ruta := ruta_de(ref)
	if ruta == "":
		return PackedByteArray()
	var h := HTTPRequest.new()
	h.timeout = 30.0
	_arbol().root.add_child(h)
	if h.request("%s/storage/v1/object/authenticated/%s/%s" % [Sesion.url, BUCKET, ruta], _cabeceras()) != OK:
		h.queue_free()
		return PackedByteArray()
	var res: Array = await h.request_completed
	h.queue_free()
	if res[1] != 200:
		push_warning("Nube: descarga %d de %s" % [res[1], ruta])
		return PackedByteArray()
	return res[3]


static func _clave_cache(ref: String) -> String:
	return CACHE + ref.sha256_text().left(40) + ".img"


static func _leer_cache(ref: String) -> PackedByteArray:
	var p := _clave_cache(ref)
	if not FileAccess.file_exists(p):
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(p)


static func _guardar_cache(ref: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(CACHE)
	var f := FileAccess.open(_clave_cache(ref), FileAccess.WRITE)
	if f:
		f.store_buffer(bytes)


static func _a_textura(bytes: PackedByteArray) -> Texture2D:
	var im := Image.new()
	var ok := im.load_webp_from_buffer(bytes)
	if ok != OK:
		ok = im.load_png_from_buffer(bytes)
	if ok != OK:
		ok = im.load_jpg_from_buffer(bytes)
	if ok != OK:
		return null
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


static func _textura_local(ref: String) -> Texture2D:
	var r := ref.trim_prefix("file://")
	if r.begins_with("res://"):
		return load(r) as Texture2D
	if r.begins_with("http"):
		return null
	var im := leer_imagen(r)
	if im == null or im.is_empty():
		return null
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)
