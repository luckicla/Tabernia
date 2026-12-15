# Plan de la primera versión jugable

Lee antes `CLAUDE.md` (secciones 1 y 3). Reglas: español, sin emojis, sin arte dibujado por código (solo se usa el arte de `arte/generado/`; formas funcionales como la cuadrícula, la regla o las plantillas sí se dibujan).
Comprobar sin compilar: `cd juego && godot --headless --import --quit` y después `godot --headless --quit-after 60 2>&1 | grep -iE "error|parse"`. Nada debe dar error.

## Arquitectura del juego (Godot 4.4, GL Compatibility)

```
juego/
  scripts/sesion.gd          (existe) autoload Sesion
  scripts/tiempo_real.gd     (existe) canal Realtime
  scripts/estilo.gd          autoload Estilo: colores, fuentes, Theme global, StyleBox de pergamino/madera/marco
  scripts/catalogo.gd        autoload Catalogo: icono(nombre) -> AtlasTexture, cortando las hojas por lista_completa.csv
  scripts/main.gd            orquestador: carga, sincroniza, conecta mesa + interfaz
  scripts/mesa/mesa.gd       Node3D: suelo con fondo, cuadrícula, fichas, cámara, niebla, marcas
  scripts/mesa/camara.gd     modos CENITAL, ISO, LIBRE, SEGUIR
  scripts/mesa/ficha.gd      standee 3D (retrato/avatar en Sprite3D con base de latón, anillo de color, barra de PG)
  scripts/mesa/niebla.gd     niebla por casillas (Image -> textura sobre el suelo); master la ve translúcida
  scripts/mesa/marcas.gd     regla, plantillas (círculo, cono, línea, cubo), dibujo libre, pings
  scripts/ui/barra_master.gd herramientas del master
  scripts/ui/barra_camara.gd botones de perspectiva
  scripts/ui/cronica.gd      chat + tiradas
  scripts/ui/iniciativa.gd   orden de turnos
  scripts/ui/panel_ficha.gd  editar ficha seleccionada (PG, CA, estados, mult. daño, oculto, daño/curación)
  arte/ui/                   iconos e interfaz copiados de arte/generado (solo lo que usa el juego)
  fuentes/                   Grenze Gotisch, Alegreya, Alegreya Sans, Alegreya SC (OFL)
```

## Datos de la escena (`tab_escenas.datos`, jsonb, `version` 2)

```
{ "v": 2, "ancho": 24, "alto": 16, "casilla_m": 1.5, "fondo": "res://arte/fondo_taberna.webp",
  "fichas": { "<id>": { "x":0,"y":0, "tipo":"pj|enemigo|pnj", "nombre":"", "color":"#rrggbb",
                         "imagen":"<url o res://>", "pg":10,"pg_max":10,"ca":12, "estados":["envenenado"],
                         "oculto":false, "mult_dano":1.0, "tam":1 } },
  "niebla": { "activa": false, "reveladas": "<base64 de 1 bit por casilla>" },
  "dibujos": [ {"tipo":"linea|circulo|cono|cubo|trazo", "puntos":[[x,y],...], "color":"#rrggbb", "autor":"<id>"} ],
  "iniciativa": { "orden": [ {"id":"<ficha>", "valor":15} ], "turno": 0, "ronda": 1 } }
```
Migración: si falta `v`, es v1 (`fichas` = {id:{x,y}}); se convierte al cargar.

## Eventos del canal (`mesa-<campana>`), el master es la autoridad

`mover {id,x,y}` · `ficha {id, datos}` (alta/cambio, solo master) · `quitar {id}` · `niebla {reveladas}` · `marca {dibujo}` · `borrar_marcas {}` ·
`ping {x,y,color,quien}` · `iniciativa {orden,turno,ronda}` · `camara {modo,x,y}` (master obliga a mirar) · `tirada {texto, secreta}` · `chat {quien,texto}`.
El master guarda la escena entera con `tab_guardar_escena(p_escena, p_datos)` (como mucho cada 2 s y al cerrar).

## API entre piezas (para trabajar en paralelo)

Mesa (`mesa.gd`, `extends Node3D`):
- señales: `casilla_pulsada(c: Vector2i, boton: int)`, `ficha_pulsada(id)`, `ficha_movida(id, c: Vector2i)`, `ficha_encima(id)` ("" al salir), `marca_creada(d: Dictionary)`, `ping_creado(c: Vector2)`, `niebla_cambiada(reveladas: PackedByteArray)`
- `configurar(ancho, alto, fondo: Texture2D)`, `poner_ficha(id, datos: Dictionary)`, `actualizar_ficha(id, datos)`, `textura_ficha(id, tex)`, `quitar_ficha(id)`, `mover_ficha(id, c)`, `seleccionar(id)`
- `herramienta` (String): "seleccionar", "medir", "circulo", "cono", "linea", "cubo", "dibujar", "niebla_revelar", "niebla_tapar", "ping", "enemigo"
- `es_master: bool`, `puede_mover: Callable`, `mi_ficha: String`
- `modo_camara(m: String)` con "cenital", "iso", "libre", "seguir"; `mirar(c: Vector2i)`
- `poner_marca(d)`, `borrar_marcas()`, `mostrar_ping(c, color)`, `poner_niebla(activa, reveladas)`
- Controles: rueda = zoom, botón central o derecho arrastrando = mover cámara, en libre Alt/derecho = girar. Escape = herramienta seleccionar.

Interfaz (todas `extends Control` o `PanelContainer`, sin red; solo señales):
- `barra_master.gd`: señal `herramienta_elegida(nombre)`, `accion(nombre)` con "niebla_activar", "borrar_marcas", "tirada_secreta", "forzar_camara", "pausa".
- `barra_camara.gd`: señal `modo_elegido(m)`.
- `cronica.gd`: `apuntar(bbcode)`, señal `escrito(texto)`.
- `iniciativa.gd`: `poner(orden, turno, ronda, nombres: Dictionary)`, señales `siguiente()`, `tirar_todos()`, `quitar(id)`, `ordenar(orden)`.
- `panel_ficha.gd`: `mostrar(id, datos, editable: bool)`, `ocultar()`, señales `cambiado(id, datos)`, `dano(id, cantidad, tipo)`, `curar(id, cantidad)`, `borrar(id)`.

## Peticiones añadidas por Armen (15 dic)

- Al pulsar una ficha se ve el personaje: retrato grande, nombre, clase/especie/nivel y una descripción básica (tarjeta animada). Tabla `tab_personajes` (campana, usuario, datos jsonb versionado).
- Libreta para cada persona (privada) y la del master (con apartados). Usa `tab_notas`; cada uno ve solo las suyas salvo que las comparta.
- El master con mucha libertad: editar cualquier ficha, crear PNJ/enemigos/objetos con imagen propia, cambiar fondo y tamaño de la escena, mover a todos, ocultar/mostrar cualquier cosa, dar o quitar permisos de mover.
- Antes de entrar a la partida (launcher): configurar perfil y personaje de esa campaña.
- Animaciones suaves en todo (paneles que se abren, botones, fichas) y sonidos de madera (clics, pergamino, dados, fichas). Los sonidos: buscar paquetes CC0 en GitHub; si no hay, sintetizarlos con cuidado y que suenen naturales.

## Constructor de mapas 2D + 3D realista (petición del 15 dic, la más importante)

Nada generado por código: todo con modelos e imágenes reales. Fuentes CC0 encontradas (se descargan archivo a archivo por raw.githubusercontent.com, cada repo tiene MANIFEST.tsv con tamaños):
- Texturas PBR realistas: `zuujis-cc0/ambientcg-materials-*` (bricks, paving-stones-7, road, rock-3, grass, gravel, snow, granite, facade-2, concrete-2, fabric-2) y `zuujis-cc0/polyhaven-textures-*` (wood, wood-2, stone, stone-2, stone-5, ground-and-terrain-2, organic). Carpetas 1K con color, normal GL, rugosidad, AO.
- Modelos glTF realistas: `zuujis-cc0/polyhaven-models-*` (furniture 83, containers-and-storage, lighting, food-and-kitchen, decor-and-art, weapons, tools-and-equipment, nature 1-5, architecture). Carpetas con .gltf, .bin y textures/ a 1K.
- Cielos HDRI: `zuujis-cc0/polyhaven-hdris-pure-skies`, `-fields-and-countryside`.
- Kenney 3D: `zuujis-cc0/opengameart-kenney-3d-art`. Lo que falte (fantasía: estandartes, altares, mapas pintados) se pide a ChatGPT como imagen.

Rendimiento: texturas reducidas a 512 px (calidad baja) y 1K (alta), comprimidas (VRAM compressed), mallas con LOD automático de Godot, MultiMesh para lo repetido (hierba, rocas, árboles), luces con sombras solo en calidad alta, oclusión por distancia. Todo el arte 3D va en un **paquete de recursos aparte** (.pck descargado por el launcher, fase 9 adelantada) para que el ejecutable siga pequeño.

Constructor (modo del master, también accesible desde el launcher al crear partida):
- Capa 2D primero: cuadrícula, pintar suelos con texturas (pincel, relleno, rectángulo), dibujar muros por segmentos sobre la cuadrícula, puertas y ventanas, caminos con curva (spline) que se adaptan al terreno.
- Vista 3D encima, en tiempo real: los muros se levantan con altura y textura (ladrillo, piedra, madera), suelos con relieve, techos ocultables para ver dentro.
- Objetos en categorías (muebles, contenedores, luces, comida, decoración, armas, herramientas, naturaleza, arquitectura, imágenes propias): colocar, girar, escalar, apilar, seleccionar, duplicar y borrar en 2D y en 3D.
- Imágenes propias: subir una imagen y usarla como suelo, cartel/cuadro, standee plano o objeto recortado.
- Terreno exterior: mapa de alturas pintable (subir, bajar, alisar, aplanar), texturas por capas (hierba, tierra, roca, nieve, arena) mezcladas por pendiente y altura, agua.
- Generador aleatorio con semilla (basado en el Atlas de Aventuras de `luckicla/MapGenerator`): montañas 3D reales en el terreno, ríos, bosques con árboles 3D, caminos y aldeas; todo editable después.
- Interiores: un lugar del mapa del mundo abre su escena interior (taberna, mazmorra); plantillas de habitaciones.
- Iluminación: sol con hora del día, antorchas y velas con parpadeo, luces de colores, niebla volumétrica ligera, interiores oscuros con luz de las antorchas.
- Fichas físicas: miniaturas tipo standee con base real (modelo 3D de peana) y el retrato a dos caras; más adelante miniaturas 3D.

## Master (sistema muy currado)

Libertad total con reglas opcionales: cada ayuda de reglas se puede usar, sugerir o apagar; el master puede saltarse cualquier cosa, editar cualquier valor, deshacer, crear sus propias tablas, tiradas y efectos, preparar encuentros y escenas antes de la sesión, y tener paneles personalizables.

## Fases

1. (esta) Mesa 3D con perspectivas, interfaz con el arte, herramientas del master básicas, niebla, iniciativa, enemigos rápidos, PG y estados.
2. Mapa del mundo (portar `luckicla/MapGenerator`) con caminos de casillas; escenas Y×X con fondos del catálogo y objetos de las hojas.
3. Launcher: pantalla de ajustes completa (gráficos, sonido, controles, cuenta, carpeta, beta) que el juego lee por `--ajustes=`; hoja de personaje D&D 2024 por campaña.
4. Bestiario SRD 5.2.1, daño por tipo con resistencias, libreta del master, reglas de la mesa, avisos de 20 y 1.
5. Dados 3D con física, efectos, clima, música.

## API del constructor (para trabajar en paralelo)

Datos dentro de la escena: `datos["mundo"]` (si falta, escena plana como ahora):
```
{ "suelos": {"x,y": "<material>"},                       # casillas pintadas
  "muros": [ {"a":[x,y], "b":[x,y], "mat":"<material>", "alto":3.0, "grosor":0.25} ],   # puntos en esquinas de casilla
  "huecos": [ {"muro":i, "t":0.5, "tipo":"puerta|ventana|arco", "ancho":1.0, "abierta":false} ],
  "objetos": [ {"uid":"..", "modelo":"<id>", "pos":[x,y,z], "rot":grados_y, "esc":1.0, "oculto":false} ],
  "imagenes": [ {"uid":"..", "url":"..", "modo":"suelo|cartel|standee", "pos":[x,y,z], "rot":0, "tam":[w,h]} ],
  "luces": [ {"uid":"..", "pos":[x,y,z], "color":"#ffb070", "energia":1.5, "radio":6, "parpadeo":true} ],
  "terreno": { "activo":false, "res":1, "alturas":"<base64 float32, (ancho+1)*(alto+1)>", "capas":"<base64 u8 RGBA por vértice: hierba,tierra,roca,nieve>", "agua":-0.5 },
  "caminos": [ {"puntos":[[x,y],...], "mat":"<material>", "ancho":2.0} ],
  "ambiente": { "hora":18.0, "cielo":"<hdri id>", "niebla":0.0, "interior":false } }
```
Unidades: 1 casilla = 1 unidad Godot = 1.5 m.

Autoload `Recursos` (scripts/recursos.gd), datos en `res://recursos/catalogo.json` (si no existe el paquete, todo devuelve null y el juego sigue):
- `material(id) -> Material` (StandardMaterial3D PBR con triplanar opcional), `materiales(categoria) -> Array[Dictionary]` ({id,nombre,categoria,miniatura})
- `modelo(id) -> PackedScene`, `modelos(categoria) -> Array[Dictionary]`, `categorias_modelos()`, `categorias_materiales()`
- `miniatura(id) -> Texture2D`, `cielo(id) -> Environment/Sky`
- Categorías de materiales: suelo, muro, tejado, camino, terreno. De modelos: muebles, contenedores, luces, cocina, decoracion, armas, herramientas, naturaleza, arquitectura.

Piezas:
- `scripts/mundo/mundo.gd` (Node3D): `construir(m: Dictionary)`, `actualizar_parte(tipo, indice)`, `altura_en(x, z) -> float`, señal `objeto_pulsado(uid)`. Lo usa la mesa para jugar y el editor para editar. Muros con mesh de caja texturizada en coordenadas de mundo (UV por metros), huecos recortan el muro.
- `scripts/mundo/terreno.gd`: malla del terreno con shader de 4 capas por pendiente/altura y pintura, agua, `generar(semilla, opciones)` (montañas, ríos, bosques MultiMesh con modelos de naturaleza, caminos y aldeas), herramientas de pincel (subir, bajar, alisar, aplanar, pintar capa).
- `scripts/mundo/caminos.gd`: caminos con curva que se pegan al terreno.
- `scripts/mundo/editor.gd` + `scripts/ui/editor_panel.gd`: modo construcción del master (tecla B o botón): vista 2D (cenital ortográfica con cuadrícula) y 3D (libre) cambiables con Tab, herramientas suelo/muro/puerta/objeto/imagen/luz/terreno/camino/generar, catálogo por categorías con miniaturas y búsqueda, gizmo mover/girar/escalar, duplicar (Ctrl+D), borrar (Supr), deshacer/rehacer (Ctrl+Z/Y), señal `cambiado(mundo)`.

## Creador de mapas desde el launcher (petición del 15 dic)
Botón "Creador de mapas" en el launcher: lanza el juego con `--creador` (sin campaña: mapas locales en userData/mapas/*.json, se pueden importar a una campaña) o con `--creador --sesion=...` desde el menú de una campaña ("Editar mapas": escenas de esa campaña en la nube). El juego, con `--creador`, abre directamente el editor (scripts/mundo/editor.gd) a pantalla completa con su lista de mapas.

## Interfaz del master más intuitiva (petición del 15 dic, después de integrar 0.3.0)
Revisión completa de la barra y herramientas del master:
- barra horizontal arriba; sin nombres visibles pero con tooltip rápido (0.12 s) que explica la herramienta y su atajo; agrupados por uso (Mover y mirar / Medir y marcar / Niebla y luz / Criaturas / Escena / Sesión);
- ayuda contextual en una franja inferior que explica la herramienta activa y sus atajos;
- atajos de teclado visibles;
- cursor según la herramienta;
- confirmación visual de cada acción;
- probar cada herramienta con entrada simulada (InputEvent) y arreglar las que fallen.

## API de preparación (escenas preparadas, encuentros y momentos)

Piezas: `supabase/004_preparacion.sql` (sin aplicar aún), `scripts/preparacion.gd` (lógica estática sobre `datos`), `scripts/ui/panel_preparacion.gd` (panel del master), `scripts/ui/visor_imagen.gd` (imagen grande), prueba en `escenas/prueba_preparacion.tscn`.

### Base de datos (004)
- `tab_escenas` gana `orden int`, `activa bool`, `preparada bool` (nunca las dos a la vez; solo una activa por campaña). La más antigua de cada campaña queda activa; una escena que sea la primera de su campaña nace activa (trigger), las demás preparadas al final.
- RLS: el master lee y escribe todo (`tab_escenas_master`, sin cambios); un jugador solo lee la escena `activa` de su campaña. `tab_mover_ficha` de un jugador solo vale en la activa.
- Funciones (solo master): `tab_crear_escena(p_campana, p_nombre, p_datos default null) -> tab_escenas`, `tab_activar_escena(p_escena)` (la anterior pasa a preparada), `tab_borrar_escena(p_escena)` (error `escena_activa` si es la activa), `tab_ordenar_escenas(p_campana, p_ids uuid[])`. Renombrar y duplicar: `update nombre` directo (PATCH) y `tab_crear_escena` con `Preparacion.duplicar_datos(datos)`.
- `tab_escena_activa(p_campana) -> (id, nombre, datos, orden)`: a un jugador le quita `encuentros` y `preparado` del jsonb (una política no puede ocultar claves). Los jugadores deben cargar con esta función (`Sesion.rpc_sb`), no con select directo.
- Carga en main.gd: master `tab_escenas?campana=eq.<id>&activa=eq.true&select=id,nombre,datos`; la lista para el panel `tab_escenas?campana=eq.<id>&select=id,nombre,activa,preparada,orden&order=orden.asc`. Hoy `_cargar()` pide `order=actualizado.asc&limit=1`: cambiarlo.
- El evento `estado` (master a quien entra) debe llevar `Preparacion.datos_para_jugadores(datos)`, no `datos`.

### Datos
`datos["encuentros"]` y `datos["preparado"]` como en la petición; extras en el encuentro: `visibles` (bool). Al activar, cada ficha se copia a `datos["fichas"]` con su mismo id y `"encuentro": <id>`. `Preparacion.asegurar(datos)` crea las claves que falten.

### Eventos del canal nuevos (main.gd debe manejarlos en `_al_recibir`)
- `escena {id}`: el master la manda tras `tab_activar_escena`; los jugadores recargan con `tab_escena_activa` y hacen `_aplicar_todo()`.
- `mostrar_imagen {url, titulo}`: `visor.mostrar(url, titulo)` (visor en un CanvasLayer alto, p. ej. layer 10).
- `cronica {texto}`: `_apuntar(texto)` (bbcode ya escapado).
- `sonido {grupo}`: `Sonido.tocar(grupo)`.
- `musica {nombre}`: `Sonido.musica(nombre)` ("" = silencio).
- Reutiliza los de siempre: `ficha {id,datos}`, `quitar {id}`, `iniciativa {...}`, `niebla {...}`, `mundo {mundo}` (la hora va dentro de `datos["mundo"]["ambiente"]["hora"]`), `tirada {texto}`.

### Preparacion (static, `const Prep := preload("res://scripts/preparacion.gd")`)
Todas las que cambian algo modifican `datos` en su sitio y devuelven `Array` de eventos `{"evento": String, "datos": Dictionary}` (a veces con `"local": true`: aplicar solo en tu PC, no enviar).
- General: `asegurar(d) -> Dictionary`, `datos_para_jugadores(d)`, `escena_vacia(ancho, alto, fondo) -> Dictionary`, `duplicar_datos(d)`, `nombre_copia(nombre, existentes)`, `nuevo_id(prefijo)`.
- Encuentros: `crear_encuentro(d, nombre) -> id`, `duplicar_encuentro`, `borrar_encuentro(d, id) -> Array`, `buscar_encuentro(d, id)`, `anadir_ficha(d, enc, ficha) -> id`, `quitar_ficha`, `poner_en_casilla(d, enc, ficha, x, y)`, `fantasmas(d, enc) -> {"fantasma:<id>": ficha oculta}`, `es_fantasma(id)`.
- Ciclo: `activar_encuentro(d, enc, visibles, tirar_iniciativa) -> Array` (ficha*, iniciativa?, sonido rugido), `revelar_encuentro`, `retirar_encuentro` (quitar*, iniciativa), `terminar_encuentro` (iniciativa, musica hoguera si ya no hay combate), `reabrir_encuentro`.
- Preparado: `anadir_imagen/anadir_texto/anadir_tirada`, `quitar_de(d, lista, id)`, `mostrar_imagen(url, titulo)`, `texto_a_cronica(titulo, texto)`, `tirar_guardada(formula, etiqueta, quien) -> Dictionary`.
- Momentos: `crear_momento`, `ejecutar_momento(d, id) -> Array`, `ejecutar_accion(d, accion)`, `cambiar_hora(d, hora)`, `cambiar_niebla(d, "revelar|tapar|activar|desactivar", rect)`. Acciones: `encuentro`, `hora`, `musica`, `imagen`, `niebla`, `texto`, `sonido`.

### PanelPreparacion (`extends PanelContainer`, solo para el master)
Se mete en el CanvasLayer de la interfaz (ya fija `theme = Estilo.tema`), p. ej. anclado al centro izquierda con ancho 640. Botón o tecla "P" llama a `panel.alternar()`.
- Funciones: `vincular(datos: Dictionary, previa := false)` (llamar al cargar y cada vez que cambie la escena que se ve; `previa` = escena preparada vista solo por el master: se puede montar pero no ejecutar), `poner_escenas(lista: Array[{id,nombre,activa,preparada,orden}], viendo_id)`, `abrir()`, `cerrar_panel()`, `alternar()`, `esta_abierto()`, `colocando() -> bool`, `casilla_pulsada(c: Vector2i) -> bool`; propiedad `nombre_master`.
- Señales de escenas: `escena_nueva(nombre)`, `escena_duplicada(id)`, `escena_renombrada(id, nombre)`, `escena_borrada(id)`, `escenas_ordenadas(ids)`, `escena_previsualizar(id)` ("" = volver a la activa), `escena_activar(id)`.
- Señales de datos: `cambiado()` (marcar `_sucio`), `eventos(lista)`, `fantasmas_cambiados(fantasmas)`, `modo_colocar(encuentro_id, ficha_id)`, `cerrado()`.

### Integración en main.gd (resumen)
1. `eventos(lista)`: por cada `ev`, aplicar en local (para `ficha`/`quitar`/`iniciativa`/`niebla`/`mundo`/`tirada` basta `_al_recibir(ev.evento, ev.datos)`; `sonido`, `musica`, `mostrar_imagen`, `cronica` igual con sus manejadores nuevos) y, si no trae `"local": true`, `tr.enviar(ev.evento, ev.datos)`. Después `_cambiado()`.
2. `fantasmas_cambiados(f)`: quitar de la mesa los ids `fantasma:*` anteriores (`mesa.quitar_ficha`) y poner los nuevos con `mesa.poner_ficha(id, ficha)` (van `oculto`: la mesa ya los pinta a media opacidad para el master). Con `{}` se retiran todos. No deben guardarse ni entrar en `datos["fichas"]`.
3. `_al_pulsar_casilla(c, b)`: al principio, `if _prep.colocando() and _prep.casilla_pulsada(c): return`.
4. Escenas: `escena_nueva/duplicada/renombrada/borrada/ordenadas` -> `Sesion.rpc_sb("tab_crear_escena" | "tab_borrar_escena" | "tab_ordenar_escenas")` o PATCH del nombre, y recargar la lista con `poner_escenas`. `escena_previsualizar(id)`: guardar antes la actual, leer `datos` de esa escena (`escena_id = id`, `datos = _migrar(...)`), `_aplicar_todo()`, `panel.vincular(datos, id != escena_activa_id)` y NO enviar nada a los jugadores (mientras `previa`, `tr.enviar` de cambios de ficha/niebla/mundo/marca debe suspenderse). `escena_activar(id)`: `rpc_sb("tab_activar_escena", {p_escena: id})`, cargar esa escena, `tr.enviar("escena", {"id": id})`, `vincular(datos, false)`.
5. Tras cargar o cambiar de escena: `Prep.asegurar(datos)` y `panel.vincular(datos)`. Al guardar, `tab_guardar_escena` ya guarda `encuentros` y `preparado` dentro de `datos`.

### VisorImagen (`extends Control`)
`var v := VisorImagen.new(); capa_alta.add_child(v); v.mostrar(url, titulo)` (http(s) por `Sesion.imagen`, o `res://`); `cerrar_visor()`; señal `cerrado()`. Se cierra con su botón, Escape o pulsando fuera. Los jugadores lo abren al recibir `mostrar_imagen`.

## Integración 0.3.0 + peticiones del 15 dic (01:56)
- Barra de ventanas (tipo barra de tareas, plegable, se pone o se quita con un botón o la tecla Tab):
  - lista todas las ventanas abiertas o cerradas (iniciativa, crónica, ficha, bestiario, preparación, criaturas abiertas, editor, dados, notas) para abrirlas o traerlas al frente;
  - todas las ventanas tienen minimizar, maximizar/restaurar, redimensionar y cerrar, y se pueden volver a abrir desde esa barra.
- El master maneja varios mapas a la vez:
  - pestañas de escena arriba: la activa de los jugadores marcada y las preparadas para previsualizar o editar sin que los jugadores las vean;
  - "enlaces" en el mapa: zona de casillas o puerta que lleva a otra escena (datos["enlaces"] = [{casillas, escena_destino, aviso}]);
  - cuando una ficha de jugador entra en un enlace, el master recibe un aviso con "Llevar al grupo a X" o "Ignorar", y puede preparar qué pasa al entrar o salir (momento asociado).
- Jugadores: clic en cualquier ficha (aliado, enemigo, PNJ) u objeto del mapa abre su ventana de stats. Para enemigos, el jugador ve solo lo que el master haya revelado (por defecto nombre, estado aproximado de salud "ileso / herido / malherido / casi muerto" y estados visibles); el master puede revelar CA, PG o la ficha entera con un clic.

## Fase 0.4.0: campañas completas y mundos enormes (petición del 15 dic, 02:06)
- Crear y editar campaña:
  - en el asistente del launcher, el mapa inicial se puede escoger entre fondo del catálogo, mapa del creador (user://mapas/*.json), mundo generado (semilla y tipo) o imagen subida;
  - "Editar campaña" (menú de la campaña) abre el juego en modo preparación con la sesión, `--creador --sesion=`, con todas las escenas de esa campaña en la nube.
- Subir imágenes: bucket de Supabase Storage `tab_imagenes` (campana/<uuid>.webp, máx. 8 MB, solo miembros leen y solo el master sube), con migración 005 y políticas. Se suben desde el juego (editor: suelo, cartel, standee, retratos, visor) y desde el launcher (portada, retrato). Se convierten a WebP antes de subir.
- Pestañas de mapas en el creador y en la vista del master: miniaturas en una tira; doble clic pone ese mapa en grande como mapa de trabajo y de fondo. Varias abiertas a la vez, arrastrables para ordenar, y un clic derecho para duplicar, renombrar, activar para el grupo o borrar.
- Interiores: un lugar del mapa grande abre su escena interior (enlace); "Crear interior aquí" crea la escena enlazada con plantilla.
- Cielos editables: preajustes (despejado, atardecer, noche estrellada, tormenta, nevado, niebla espesa, infernal y oscuridad total), más color del cielo, del sol y de la niebla, densidad, nubes y estrellas. Mapas nevados u oscuros: capa de nieve sobre suelos y terreno, y luz ambiental muy baja.
- Mundos enormes: generador con tipo "archipiélago con isla central y continentes alrededor", hasta 2048x2048 casillas.
  - Streaming del terreno por chunks alrededor de la cámara (cargar y descargar).
  - LOD con 4 niveles y faldones, árboles con MultiMesh y distancia de visibilidad, impostores (billboards) para árboles lejanos y agua con un solo plano.
  - Niebla de distancia para ocultar el límite de dibujado.
  - Presupuesto de dibujado según Ajustes.calidad (baja: 400 m de vista, sin sombras ni glow).
  - Medir FPS en la prueba y mantener 60 en calidad media con un PC modesto (iGPU).
