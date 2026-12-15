extends FilaMenus
## Menú de abajo de la partida. El master: Herramientas, Escenas, Criaturas, Combate, Mapa, Cielo, Sonido, Dados, Mesa y Vista.
## El jugador, uno más corto. main.gd recibe `elegido(id)` y rellena lo dinámico (fondos, pistas, biblioteca...) en `grupo_abierto`.

var es_master := false


func _ready() -> void:
	name = "BarraInferior"
	iconos = {"construir": "mapa", "win:escenas": "mapa", "win:preparacion": "preparar", "win:enlaces": "movimiento", "nueva_escena": "inicio", "llevar": "grupo",
		"fondo": "imagen", "musica": "musica", "guardar": "guardar", "bestiario": "reglas", "prehechos": "enemigo", "enemigo": "enemigo", "win:ficha": "grupo",
		"win:stats": "buscar", "win:iniciativa": "encuentro", "ini_tirar": "dado", "win:cielo": "clima", "win:dados": "dado", "win:cronica": "chat",
		"win:libreta": "libreta", "win:ajustes": "ajustes", "niebla_sub": "niebla", "plantillas": "plantillas", "h_medir": "medir", "h_dibujar": "dibujar",
		"secreta": "tirada_secreta", "pausa": "pausa", "mi_foto": "imagen"}
	teclas = {"construir": KEY_B, "win:preparacion": KEY_P, "bestiario": KEY_L, "win:libreta": KEY_N, "cuadricula": KEY_G, "h_medir": KEY_2,
		"h_dibujar": KEY_4, "h_ping": KEY_6, "enemigo": KEY_7, "vent_barra": KEY_TAB}
	construir(definicion_master() if es_master else definicion_jugador())


static func definicion_master() -> Array:
	return [
		{"id": "herramientas", "t": "Herramientas", "icono": "seleccionar", "tip": "Seleccionar, medir, plantillas, dibujar, niebla y enemigo rápido", "ventana": "herramientas"},
		{"id": "escena", "t": "Escenas", "icono": "mapa", "tip": "Cambiar de escena, prepararla y construir el mapa", "items": [
			["win:escenas", "Tira de escenas"], ["win:preparacion", "Preparación"], ["win:enlaces", "Enlaces entre escenas"], ["construir", "Construir el mapa"],
			["-", "Escenas"],
			["nueva_escena", "Nueva escena", "sub", [
				["nueva:blanco", "En blanco"], ["nueva:imagen", "Desde una imagen..."],
				["nueva_plantilla", "Desde plantilla", "sub", [["nueva:plantilla:taberna", "Taberna"], ["nueva:plantilla:mazmorra", "Mazmorra"], ["nueva:plantilla:casa", "Casa"],
					["nueva:plantilla:cueva", "Cueva"], ["nueva:plantilla:torre", "Torre"], ["nueva:plantilla:calle_aldea", "Calle de aldea"], ["nueva:plantilla:plaza", "Plaza"]]],
				["biblioteca", "Desde la biblioteca de mapas", "sub", []],
				["nueva:importar", "Importar mapa (.tabmap)..."],
				["nueva_generado", "Mundo generado", "sub", [["nueva:generado:continente", "Continente"], ["nueva:generado:isla", "Isla"],
					["nueva:generado:valle", "Valle"], ["nueva:generado:montanoso", "Montañoso"], ["nueva:generado:archipielago", "Archipiélago"]]]]],
			["llevar", "Llevar al grupo a esta escena"],
			["-", "Esta escena"],
			["fondo", "Fondo", "sub", []], ["musica", "Música", "sub", []], ["guardar", "Guardar ahora"]]},
		{"id": "criaturas", "t": "Criaturas", "icono": "enemigo", "tip": "Bestiario, enemigos y fichas", "items": [
			["bestiario", "Bestiario"], ["prehechos", "Enemigos prehechos", "sub", []], ["enemigo", "Enemigo rápido (clic en una casilla)"],
			["-", "Ficha elegida"],
			["win:ficha", "Hoja de la ficha"], ["win:stats", "Detalles"], ["modo_sencillo", "Modo sencillo (solo ficha y nombre)", "check"],
			["sel", "Selección", "sub", [["sel_todos", "Seleccionar todas las fichas"], ["sel_ninguna", "Quitar la selección"], ["sel_ocultar", "Ocultar o mostrar"], ["sel_quitar", "Quitar de la mesa"]]]]},
		{"id": "combate", "t": "Combate", "icono": "encuentro", "tip": "Iniciativa y turnos", "items": [
			["win:iniciativa", "Iniciativa"], ["-", "Turnos"], ["ini_tirar", "Tirar iniciativa de todos"], ["ini_sig", "Siguiente turno"], ["ini_fin", "Terminar el combate"]]},
		{"id": "mundo", "t": "Mapa", "icono": "movimiento", "tip": "Cuadrícula, niebla, medir y marcar", "items": [
			["cuadricula", "Cuadrícula", "check"],
			["niebla_sub", "Niebla de guerra", "sub", [["niebla", "Activada", "check"], ["h_niebla_revelar", "Revelar casillas"], ["h_niebla_tapar", "Tapar casillas"]]],
			["-", "Medir y marcar"],
			["h_medir", "Medir"], ["plantillas", "Plantilla de área", "sub", [["h_circulo", "Círculo"], ["h_cono", "Cono"], ["h_linea", "Línea"], ["h_cubo", "Cubo"]]],
			["h_dibujar", "Dibujar"], ["h_ping", "Señalar"], ["borrar_marcas", "Borrar marcas y dibujos"],
			["-", "Grupo"],
			["aparicion_poner", "Punto de aparición (pulsa una casilla)"], ["aparicion_traer", "Traer al grupo al punto de aparición"],
			["-", "Objetos"],
			["gizmo_sub", "Mover, rotar o escalar", "sub", [["gizmo", "Activar (8)"], ["gz_mover", "Mover"], ["gz_rotar", "Rotar"], ["gz_escalar", "Escalar"]]]]},
		{"id": "luz", "t": "Cielo", "icono": "clima", "tip": "Cielo, hora, clima y tipo de espacio", "items": [
			["win:cielo", "Cielo y clima"], ["-", "Cambio rápido"],
			["hora", "Hora del día", "sub", [["hora:6", "Amanecer (6:00)"], ["hora:12", "Mediodía (12:00)"], ["hora:18", "Atardecer (18:00)"], ["hora:22", "Noche (22:00)"], ["hora:2", "Madrugada (2:00)"]]],
			["clima", "Clima", "sub", [["clima:despejado", "Despejado"], ["clima:nubes", "Nubes"], ["clima:lluvia", "Lluvia"], ["clima:tormenta", "Tormenta"], ["clima:nieve", "Nieve"], ["clima:ventisca", "Ventisca"], ["clima:niebla", "Niebla"], ["clima:ceniza", "Ceniza"], ["clima:arena", "Arena"]]],
			["cielo", "Cielos", "sub", []], ["cielo_rec", "Cielos panorámicos", "sub", []], ["-"],
			["relampagos", "Relámpagos", "check"], ["interior", "Escena interior (sin cielo)", "check"]]},
		{"id": "sonido", "t": "Sonido", "icono": "musica", "tip": "Efectos para todos y volumen", "items": [
			["-", "Suena para todos"],
			["snd:campana", "Campana"], ["snd:golpe", "Golpe"], ["snd:critico", "Crítico"], ["snd:abrir", "Puerta"], ["-"],
			["ajustes_sonido", "Volumen y música"]]},
		{"id": "dados", "t": "Dados", "icono": "dado", "tip": "Bandeja y tiradas rápidas", "items": [
			["win:dados", "Bandeja de dados"], ["secreta", "Tirada secreta"], ["-", "Tirar"],
			["d:1d20", "d20"], ["d:2d20", "2d20 (ventaja o desventaja)"], ["d:1d4", "d4"], ["d:1d6", "d6"], ["d:1d8", "d8"], ["d:1d10", "d10"], ["d:1d12", "d12"], ["d:1d100", "d100"]]},
		{"id": "sesion", "t": "Mesa", "icono": "grupo", "tip": "Crónica, libreta, pausa y ajustes", "items": [
			["win:cronica", "Crónica de la mesa"], ["win:libreta", "Libreta"], ["-", "Jugadores"],
			["pausa", "Pausar la mesa", "check"], ["mov_libre", "Movimiento libre", "check"], ["forzar_camara", "Obligar a todos a mirar aquí"], ["-", "Mi foto"],
			["mi_foto", "Cambiar mi foto..."], ["mi_foto_quitar", "Usar la de Discord"], ["-"], ["win:ajustes", "Ajustes"]]},
		{"id": "vista", "t": "Vista", "icono": "buscar", "tip": "Cámara y ventanas", "items": [
			["-", "Cámara"],
			["cam:cenital", "Cenital (2D)"], ["cam:libre", "Libre (3D)"], ["cam:seguir", "Seguir mi ficha"], ["cam:tercera", "Tercera persona"], ["cam:primera", "Primera persona"],
			["-", "Ventanas"],
			["vent_cerrar", "Cerrar todas"], ["vent_barra", "Plegar este menú"]]},
	]


static func definicion_jugador() -> Array:
	return [
		{"id": "herramientas", "t": "Herramientas", "icono": "seleccionar", "tip": "Seleccionar, medir, plantillas y señalar", "ventana": "herramientas"},
		{"id": "personaje", "t": "Mi personaje", "icono": "grupo", "tip": "Tu ficha y tu posición", "items": [
			["mi_ficha", "Abrir mi ficha"], ["mirar_mi", "Centrar la vista en mi personaje"],
			["-", "Mi foto"], ["mi_foto", "Cambiar mi foto..."], ["mi_foto_quitar", "Usar la de Discord"]]},
		{"id": "dados", "t": "Dados", "icono": "dado", "tip": "Bandeja y tiradas rápidas", "items": [
			["win:dados", "Bandeja de dados"], ["-", "Tirar"],
			["d:1d20", "d20"], ["d:2d20", "2d20 (ventaja o desventaja)"], ["d:1d4", "d4"], ["d:1d6", "d6"], ["d:1d8", "d8"], ["d:1d10", "d10"], ["d:1d12", "d12"], ["d:1d100", "d100"]]},
		{"id": "notas", "t": "Mesa", "icono": "libreta", "tip": "Crónica, libreta, iniciativa y ajustes", "items": [
			["win:cronica", "Crónica de la mesa"], ["win:libreta", "Libreta"], ["win:iniciativa", "Orden de iniciativa"], ["win:stats", "Detalles"], ["-"], ["win:ajustes", "Ajustes"]]},
		{"id": "vista", "t": "Vista", "icono": "buscar", "tip": "Cámara, cuadrícula y ventanas", "items": [
			["-", "Cámara"],
			["cam:cenital", "Cenital (2D)"], ["cam:libre", "Libre (3D)"], ["cam:seguir", "Seguir mi ficha"], ["cam:tercera", "Tercera persona"], ["cam:primera", "Primera persona"], ["-"],
			["cuadricula", "Cuadrícula", "check"], ["vent_cerrar", "Cerrar todas las ventanas"], ["vent_barra", "Plegar este menú"]]},
	]
