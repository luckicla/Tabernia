extends Node3D
## Escena de prueba de la mesa sin servidor. Teclas: 1 seleccionar, 2 medir, 3 circulo, 4 cono, 5 linea, 6 cubo,
## 7 dibujar, 8 revelar niebla, 9 tapar niebla, 0 ping, E enemigo, C cenital, I iso, L libre, S seguir, N niebla, M master.

const MESA := preload("res://scripts/mesa/mesa.gd")

var mesa: MESA = MESA.new()
var _fotograma: int = 0


func _ready() -> void:
	add_child(mesa)
	var fondo := load("res://arte/fondo_taberna.webp") as Texture2D
	mesa.configurar(24, 16, fondo)
	mesa.es_master = true
	mesa.mi_ficha = "a"
	mesa.puede_mover = func(_id: String) -> bool: return true
	mesa.poner_ficha("a", {"x": 3, "y": 3, "tipo": "pj", "nombre": "Aldric", "color": "#c9a56a", "pg": 12, "pg_max": 12, "tam": 1})
	mesa.poner_ficha("b", {"x": 5, "y": 4, "tipo": "pj", "nombre": "Brisa", "color": "#4a8f5a", "pg": 5, "pg_max": 9, "tam": 1})
	mesa.poner_ficha("c", {"x": 4, "y": 7, "tipo": "pnj", "nombre": "Cora", "color": "#3a6fa0", "tam": 1})
	mesa.poner_ficha("e", {"x": 12, "y": 8, "tipo": "enemigo", "nombre": "Ogro", "color": "#7a1f22", "pg": 59, "pg_max": 59, "tam": 2, "oculto": true})
	mesa.textura_ficha("a", fondo)
	mesa.ficha_movida.connect(func(id: String, c: Vector2i) -> void: print("movida ", id, " ", c))
	mesa.marca_creada.connect(func(d: Dictionary) -> void: print("marca ", d))
	mesa.casilla_pulsada.connect(func(c: Vector2i, b: int) -> void: print("casilla ", c, " ", b))
	mesa.ficha_pulsada.connect(func(id: String) -> void: print("ficha ", id))
	mesa.niebla_cambiada.connect(func(r: PackedByteArray) -> void: print("niebla ", r.size()))
	mesa.ping_creado.connect(func(c: Vector2) -> void: print("ping ", c))


func _unhandled_key_input(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_1: mesa.herramienta = "seleccionar"
		KEY_2: mesa.herramienta = "medir"
		KEY_3: mesa.herramienta = "circulo"
		KEY_4: mesa.herramienta = "cono"
		KEY_5: mesa.herramienta = "linea"
		KEY_6: mesa.herramienta = "cubo"
		KEY_7: mesa.herramienta = "dibujar"
		KEY_8: mesa.herramienta = "niebla_revelar"
		KEY_9: mesa.herramienta = "niebla_tapar"
		KEY_0: mesa.herramienta = "ping"
		KEY_E: mesa.herramienta = "enemigo"
		KEY_C: mesa.modo_camara("cenital")
		KEY_I: mesa.modo_camara("iso")
		KEY_L: mesa.modo_camara("libre")
		KEY_S: mesa.modo_camara("seguir")
		KEY_N: mesa.poner_niebla(not mesa.niebla.activa, mesa.niebla.reveladas)
		KEY_M: mesa.es_master = not mesa.es_master


func _process(_dt: float) -> void:
	_fotograma += 1
	match _fotograma:
		5: mesa.modo_camara("cenital")
		10: mesa.modo_camara("libre")
		15: mesa.modo_camara("seguir")
		20: mesa.modo_camara("iso")
		25:
			for t: String in ["linea", "circulo", "cono", "cubo"]:
				mesa.poner_marca({"tipo": t, "puntos": [[2.5, 2.5], [6.5, 2.5]], "color": "#ff8800", "autor": "a"})
			mesa.poner_marca({"tipo": "trazo", "puntos": [[8.0, 8.0], [9.0, 8.5], [10.0, 8.0]], "color": "#ffffff", "autor": "a"})
		30: mesa.mostrar_ping(Vector2(6.5, 6.5), Color.RED)
		35: mesa.poner_niebla(true, PackedByteArray())
		40:
			mesa.herramienta = "niebla_revelar"
			mesa._izq_pulsado(Vector2(576, 324))
			mesa._movimiento(Vector2(640, 340))
			mesa._izq_soltado(Vector2(640, 340))
		50:
			for h: String in ["medir", "circulo", "cono", "linea", "cubo", "dibujar", "ping", "enemigo"]:
				mesa.herramienta = h
				mesa._izq_pulsado(Vector2(500, 300))
				mesa._movimiento(Vector2(600, 350))
				mesa._movimiento(Vector2(650, 400))
				mesa._izq_soltado(Vector2(650, 400))
		60:
			mesa.herramienta = "seleccionar"
			mesa.es_master = false
			mesa.mover_ficha("b", Vector2i(10, 10))
		70:
			mesa.es_master = true
			mesa.actualizar_ficha("b", {"pg": 2})
			mesa.seleccionar("a")
			mesa.borrar_marcas()
			mesa.quitar_ficha("c")
