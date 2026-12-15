extends Node
## Prueba de nube.gd y creador_campana.gd sin servidor: conversión a WebP, rutas, referencias y mapas locales.
const Nube := preload("res://scripts/nube.gd")
const Camp := preload("res://scripts/creador_campana.gd")


func _ready() -> void:
	var fallos := 0
	var im := Image.create(3000, 1000, false, Image.FORMAT_RGB8)
	im.fill(Color.RED)
	im.save_png("user://prueba_nube.png")
	var b: PackedByteArray = Nube.a_webp("user://prueba_nube.png")
	var r := Image.new()
	var ok := r.load_webp_from_buffer(b) == OK
	print("webp: %d bytes, %dx%d" % [b.size(), r.get_width(), r.get_height()])
	if not ok or r.get_width() != 2048 or r.get_height() != 683:
		print("FALLO conversion"); fallos += 1
	var ref := Nube.PREFIJO + "abc/def.webp?v=3"
	if Nube.ruta_de(ref) != "abc/def.webp" or not Nube.es_ref(ref) or Nube.es_ref("res://x.png"):
		print("FALLO ruta"); fallos += 1
	var local: String = await Nube.subir_imagen("user://prueba_nube.png", "x")
	print("sin nube: ", local)
	if not local.begins_with("file://"):
		print("FALLO sin nube"); fallos += 1
	var t: Texture2D = await Nube.textura(local)
	if t == null or t.get_width() != 3000:
		print("FALLO textura local"); fallos += 1
	if Nube.hay_nube() or Camp.en_nube():
		print("FALLO nube sin sesion"); fallos += 1
	var g := {"v": 2, "generar": {"semilla": 3, "tipo": "isla", "tam": 512}}
	if not Camp.necesita_generar(g) or int(Camp.opciones_generar(g)["ancho"]) != 512:
		print("FALLO generar"); fallos += 1
	Camp.quitar_generar(g)
	var ruta := Camp.guardar_mapa_local("prueba nube", {"v": 2, "ancho": 4, "alto": 4})
	var lista := Camp.mapas_locales()
	if lista.is_empty() or Camp.leer_mapa_local(ruta).get("ancho", 0) != 4:
		print("FALLO mapas locales"); fallos += 1
	DirAccess.remove_absolute(ruta)
	var d := {"a": {"img": "user://prueba_nube.png"}, "l": ["res://x.png"]}
	var n: int = await Camp.subir_locales(d)
	if n != 0:
		print("FALLO subir_locales"); fallos += 1
	print("prueba_nube: ", "OK" if fallos == 0 else "%d fallos" % fallos)
	get_tree().quit(1 if fallos else 0)
