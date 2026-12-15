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

## API 0.4.0 nube (imágenes en Storage y creador con campaña)

Piezas: `supabase/005_imagenes.sql` (sin aplicar), `juego/scripts/nube.gd`, `juego/scripts/creador_campana.gd`, prueba `escenas/prueba_nube.tscn`; launcher: `renderer/imagenes.js`, `renderer/editar.js`, `asistente.js`, `menus.js`, IPC `mapas:listar|leer` en `main.js`.

### Base de datos (005)
- Bucket privado `tab_imagenes` (8 MB, image/webp, png, jpeg). Rutas `<campana>/<uuid>.webp` (leen miembros, suben/borran masters) y `perfiles/<uid>/<archivo>.webp` (sube cada uno lo suyo, lee cualquiera con sesión). Funciones auxiliares `tab_ruta_campana`, `tab_ruta_perfil`. Columna `tab_perfiles.retrato text`.
- Las políticas sobre `storage.objects` se crean por SQL con el rol postgres de la API de gestión; debería funcionar. Si fallase por permisos, pegar el bloque de políticas en el editor SQL del panel. Nada de esto toca config de Auth.
- Referencia en los datos: `"sb://tab_imagenes/<ruta>"` (el retrato lleva `?v=<hora>` porque se sobrescribe).

### Nube (`const Nube := preload("res://scripts/nube.gd")`, todo static; las que hablan con red son corrutinas: await)
- `await Nube.subir_imagen(ruta_local, carpeta, nombre := "") -> String`: a WebP (calidad 85, 2048 px máx.), sube con `Sesion.token` y devuelve `sb://...`. Carpeta: `Nube.carpeta_campana()` o `Nube.carpeta_perfil()`. Con `nombre` fijo sobrescribe (retrato). Sin sesión real o en `--demo` devuelve `file://<ruta>`; "" si falla.
- `await Nube.textura(ref, forzar := false) -> Texture2D`: acepta `sb://` (descarga `object/authenticated`, caché en `user://cache_img/` y en memoria), `file://`, `res://`, rutas locales. `Nube.en_memoria(ref)` sin esperar. Otras: `subir_bytes`, `borrar(ref)`, `url_firmada(ref)`, `hay_nube()`, `es_ref(v)`, `a_webp(ruta)`.
- `Sesion.imagen(dir)` ya acepta `sb://` y `file://`. `mundo.gd`: `textura(url)` y `pedir_textura(url, cb)` aceptan `sb://` y `file://`.
- Para main.gd: la línea que carga `datos["fondo"]` solo entiende `res://`; si empieza por `sb://` o `file://`, usar `await Nube.textura(...)` (el asistente del launcher guarda las imágenes propias como `"fondo": "sb://..."`). Igual con cualquier visor, cartel o retrato nuevo: guardar la referencia que devuelva `subir_imagen`.

### Creador con campaña (`const Camp := preload("res://scripts/creador_campana.gd")`)
- `Camp.en_nube()`: `--creador` con sesión real y rol master. Si es false, trabajar con mapas locales como hasta ahora. En `_abrir_creador()`: `if Camp.en_nube(): ... else: (código actual)`; `Sesion.valida` ya es true con `--sesion`, así que el chequeo `not Sesion.valida and not creador` de `_ready` no cambia.
- `await Camp.cargar_escenas() -> Array` [{id,nombre,activa,preparada,orden}]; `await Camp.abrir(id) -> {id,nombre,datos,activa,preparada}` (pasar `datos` por `_migrar` y `Prep.asegurar`); `await Camp.guardar(id, datos) -> bool` (sube antes las imágenes locales a `sb://`, luego `tab_guardar_escena`); `await Camp.nueva(nombre, datos_base := {}) -> Dictionary` (`tab_crear_escena`); `renombrar(id, nombre)`, `activar(id)` (avisar por el canal con evento `escena {id}`), `borrar(id)`, `ordenar(ids)`.
- Mapas locales para importar: `Camp.mapas_locales() -> [{nombre,ruta,modificado}]`, `leer_mapa_local(ruta)`, `guardar_mapa_local(nombre, datos) -> ruta`, `await Camp.importar_local(ruta, nombre := "") -> fila`. `await Camp.subir_locales(datos) -> int` cambia en sitio las imágenes locales por `sb://`.
- Mundo generado: la escena creada por el asistente es `{"v":2,"ancho":n,"alto":n,"casilla_m":1.5,"fichas":{},"generar":{"semilla","tipo","tam"}}` (tipos `continente|isla|valle|montanoso|archipielago`, tam 128 a 2048). Al abrir: `if Camp.necesita_generar(datos): var op := Camp.opciones_generar(datos)` (da `{semilla, ancho, alto, tipo}` para `Generador.generar(op.semilla, op)`), meter el resultado en `datos["terreno"]` etc. y `Camp.quitar_generar(datos)`; guardar con `Camp.guardar`. Ojo: el generador actual no conoce `archipielago`; hasta que lo tenga cae en `continente`.

### Launcher
- Asistente: mapa inicial = catálogo, en blanco, mapa del creador (`tab.mapas.listar()` lee `user://mapas/*.json` de la carpeta de datos de Godot "Tabernia"; al crear, sus imágenes locales se suben a `<campana>/`), mundo generado o imagen propia (subida a `<campana>/` tras crear la campaña, `fondo: "sb://..."`). El mapa elegido se escribe con `tab_guardar_escena` en la primera escena.
- "Editar campaña" (clic derecho y detalle): nombre, descripción, portada (catálogo o imagen subida) y reglas, a `tab_campanas.ajustes`. "Preparar mapas": `TAB.acc.jugar(campana, ['--creador'])` abre el juego con sesión y `--creador`.
- Retrato: en "Tu perfil", "Cambiar retrato" sube `perfiles/<uid>/retrato.webp` y lo guarda en `tab_perfiles.retrato`. El juego puede mostrarlo con `Nube.textura(perfil.retrato)` (leer `retrato` en la consulta de perfiles de main.gd).
- La portada subida (`sb://`) se resuelve con URL firmada (`TAB.urlImagen`, `TAB.precargarImagenes`); `TAB.miniatura(valor)` sigue siendo síncrono.

## API cursores (para el integrador)
- Arte: `herramientas/cursores/preparar.py` (esquemas 32/40/48 y 32 especiales, catálogo `cursores.json`) y `herramientas/cursores/botones.py` (piezas de `juego/arte/ui/botones/`), ambos con `python3 -I`. Copias en `launcher/renderer/cursores/` y `juego/arte/cursores/`.
- Juego: autoload `Cursor` (`scripts/cursor.gd`) lee `Ajustes.datos["launcher"]["cursor"] = {esquema, especial, tamano}` y pone las 17 formas de Godot.
  - main.gd / mesa: al cambiar de herramienta llamar `Cursor.herramienta("medir")` (ver tabla `HERRAMIENTAS`: medir, plantilla, niebla, muros, luz, dibujar, mover, objetos, enemigo, efectos, tirada, enlace...); `Cursor.herramienta("")` vuelve al normal. Cambia solo la forma ARROW.
  - Si hay panel de ajustes en el juego: `Cursor.aplicar(esquema, especial, tamano)`, `Cursor.ids_esquemas()`, `Cursor.ids_especiales()`, señal `cambiado`.
  - Ventana: botones de barra son TextureButton con piezas de la hoja; para añadir uno más usar `Ventana._boton_barra(normal, iluminada)`.
- Launcher: `renderer/cursores.js` (CSS dinámico: reescribe todo `cursor:` de las hojas de estilo) + `lib/ajustes.js` (`launcher.cursor`, `launcher.cursor_elegido`). No hace falta tocar main.js ni app.js. El modal de la primera vez sale solo cuando `TAB.est.yo` existe.

## API 0.4.0 mapas (pestañas, interiores y cielos)

### PestanasMapas (`scripts/ui/pestanas_mapas.gd`, `extends PanelContainer`, prueba `escenas/prueba_pestanas.tscn`)
Tira compacta de miniaturas, estilo antiguo (Estilo). Se mete en el CanvasLayer de la interfaz anclada arriba (ya fija `theme`), p. ej. `PRESET_TOP_WIDE` con márgenes.
- `poner(lista: Array[{id, nombre, activa, preparada, miniatura: Texture2D}])`: repinta; conserva la selección (si no existe, elige la activa). `elegir(id)` marca sin emitir. `poner_miniatura(id, tex)`. `ids() -> Array`. Propiedad `seleccionada`.
- Miniatura: `static capturar_miniatura(viewport) -> Texture2D` (160 px de ancho, null si no hay imagen) y `static miniatura_de_imagen(img: Image)`. Llamar al guardar la escena y poner `datos`/lista con ella (p. ej. subirla o guardarla en user://).
- Señales: `abrir(id)` (doble clic: poner ese mapa en grande como mapa de trabajo y de fondo), `seleccionar(id)` (clic y clic derecho), `reordenar(ids)` (tras arrastrar; llamar a `tab_ordenar_escenas`), `accion(id, nombre)` con nombre `duplicar`, `activar`, `borrar` (ya confirmado por un diálogo; la activa no se puede borrar) y `crear_interior:<plantilla>` (taberna, mazmorra, casa, cueva, torre), `renombrada(id, nombre)` (el renombrado se edita en la propia pestaña; no hay `accion` "renombrar"), `nueva(opciones)`.
- `nueva(opciones)`: `{"tipo":"blanco","nombre"}`, `{"tipo":"plantilla","plantilla":id,"nombre"}` (`Editor._crear_plantilla`: taberna, mazmorra, casa, cueva, torre, calle_aldea, plaza) o `{"tipo":"generado","generado":"continente|isla|valle|montanoso","semilla":int,"nombre"}` (Generador).
- Integración en main.gd: al cambiar escenas, `poner(lista)`; `abrir`, `seleccionar` y `accion` -> `Prep`/`tab_*` como en el panel de preparación; no hace falta tocar nada del interior de la tira.

### Interiores (`editor.gd`, `editor_panel.gd`)
- Herramienta nueva `interior` (tecla N, botón "Crear interior aquí"): clic en una casilla o arrastrar un rectángulo; o botón "Crear interior en la selección" (usa la casilla del objeto, luz o imagen seleccionado). Plantilla elegida en `editor.p_interior_plantilla`.
- Señal `editor.crear_interior(casillas: Array, plantilla: String)`, `casillas = [[x,y],...]`. main.gd debe crear la escena nueva con `editor._crear_plantilla(plantilla)` (método interno; o `aplicar_plantilla` sobre un editor aparte) y añadir en la escena de origen `datos["enlaces"].append({id, nombre, casillas, escena_destino: <id nuevo>, aviso})` y en la nueva un enlace de vuelta a la casilla de origen. Función pública: `editor.crear_interior_aqui(casillas := [], plantilla := "")`.
- Plantillas nuevas en `aplicar_plantilla`/`_crear_plantilla`: `cueva` y `torre` (el panel las lista en "Plantillas rápidas").

### Cielos (`scripts/mundo/ambiente.gd`)
Claves nuevas en `datos["mundo"]["ambiente"]`, todas opcionales (sin ellas, todo igual que antes): `preajuste` (informativa), `color_cielo`, `color_horizonte`, `color_sol`, `color_ambiente`, `color_niebla` ("#rrggbb"), `nubes` 0-1, `estrellas` 0-1 (solo de noche), `sol_energia` y `ambiente_energia` (multiplicadores, 1 = normal), `nieve_suelo` 0-1, `relampagos` bool, `ceniza` bool (ceniza y brasas). Con cualquiera de ellas el cielo es el procedural con shader propio (nubes, estrellas, disco de sol o luna, halo), no el HDRI automático. La densidad de niebla es la clave `niebla` de siempre.
- Preajustes (`ambiente.gd`): `PREAJUSTES`, `ORDEN_PREAJUSTES` (despejado, atardecer, noche_estrellada, tormenta, nevado, niebla_espesa, infernal, oscuridad), `static lista_preajustes()`, `preajuste(id)`, `volcar_preajuste(ambiente, id)` (copia los valores, hora y clima incluidos), `quitar_personalizado(ambiente)`, `es_personalizado(ambiente)`. En el editor: `editor.aplicar_preajuste(id)` y `editor.restablecer_cielo()`; sección "Cielo" del panel de Ambiente.
- Tormenta: relámpagos que iluminan sol, ambiente y cielo, y `Sonido.tocar("golpe", 0.2)` lejano unos segundos después. `ambiente.relampago()` lo dispara a mano.
- Nieve: con `nieve_suelo > 0` ambiente.gd pone un `material_overlay` (shader de nieve, solo caras que miran arriba, borde irregular) en los MeshInstance3D de suelos, muros y terreno/caminos (no agua, ríos ni MultiMesh), y lo revisa cada 0.8 s por si el mundo se reconstruye. En el editor se muestra al 60 %. Sin tocar mundo.gd ni terreno.gd. Sin probar sobre un terreno generado real.
- Rendimiento: glow solo en calidad alta (antes también en media); la niebla volumétrica no existe en Compatibility y queda apagada; el shader del cielo usa 2/3/4 octavas según calidad (baja/media/alta) y estrellas apagadas en baja.
- Pruebas: `escenas/prueba_cielos.tscn` (`-- --captura` guarda `/tmp/cielo_<id>.png` y `/tmp/cielo_tormenta_rayo.png`; `--alta`, `--baja`) y `escenas/prueba_pestanas.tscn` (`-- --captura` simula clic, doble clic, arrastre y menús y escribe líneas OK/FALLO).

## API 0.4.0 mundos (mundos enormes y fluidos)

Todo en `juego/scripts/mundo/`. Medición: `escenas/prueba_mundo_enorme.tscn` (ver al final).

### generador.gd
- Nuevo tipo `"archipielago"`: isla central grande y de 3 a 6 continentes o islas alrededor, con mar entre ellos (`op["tipo"]`; `tierra` por defecto 0,34).
- Tamaños de 32 a **2048** casillas por lado (`TAM_MAX`). Por encima de `RES_CALCULO = 384` el relieve, la erosión, la hidrología, los lugares y los caminos se calculan en una rejilla menor (factor `f` = 2, 4 u 8) y se reescalan con `Image.resize` bicúbico más un ruido fino a tamaño completo; ríos, aplanado de asentamientos y nivelado de caminos se aplican ya a tamaño completo. `res["escala_calculo"]` dice el factor usado y `res["tiempos"]` los milisegundos de cada fase. En 2048 son unos 5 s (1024: unos 4 s).
- Generación en hilo: `var g = GEN.new(); g.progreso.connect(func(fraccion: float, texto: String): ...); g.terminado.connect(func(res: Dictionary): ...); g.generar_async(semilla, opciones)`. `g.cancelar()` para (y `terminado` llega con `{}`). `GEN.generar(semilla, opciones)` sigue siendo síncrono. Hay que conservar la referencia a `g` hasta `terminado`.
- `res["bosque"]` pasa a ser `{"v":2,"semilla","ancho","alto","umbral","linea","paso","densidad"}`: ya no lleva la lista de árboles (en 2048 serían millones); la vegetación genera los árboles de cada chunk al cargarlo, de forma determinista. El formato `"v":1` (lista `datos` en base64) se sigue leyendo.
- `GEN.construir_todo(padre, res, calidad)` devuelve `{"terreno": Terreno, "caminos": Caminos, "bosque": Vegetacion}`. `GEN.construir_bosque(padre, bosque, terreno, calidad, extras)` ahora devuelve el nodo `vegetacion.gd` (`extras = {"caminos":[...], "lugares":[...]}` para no plantar árboles sobre caminos ni aldeas; los ríos los toma de `terreno.rios`).

### terreno.gd (streaming)
- Datos serializados (`a_dict()`): `{"activo","res","fmt":2,"ancho","alto","alturas_z","alt_min","alt_esc","alt_n","capas_z","capas_n","agua","nieve","rios"}`. Alturas en u16 con escala (`alt_min + q * alt_esc`), diferencias entre casillas consecutivas, planos de bytes bajos y altos, zstd y base64: 2048x2048 pasa de unos 22 MB (float32 en base64) a unos 5 MB; 128x128 de 88 KB a 39 KB. Precisión mejor que 0,01 casillas. `capas_z` (u8 RGBA comprimido) solo existe si hay algo pintado; si no, `"capas": ""`. `cargar(d)` lee también el formato viejo (`"alturas"` float32 en base64 y `"capas"` en base64). `Terreno.comprimir_alturas(PackedFloat32Array) -> Dictionary` y `Terreno.descomprimir_alturas(d, n)` son estáticas. `terreno.capas` está vacío si no hay pintura (antes tenía siempre 4 bytes por vértice).
- `construir(d, ancho, alto)` existe (alias de `cargar`), que es lo que llama `Mundo._parte_terreno()`.
- Solo existen los chunks (32x32 casillas) a menos de `radio_vista` casillas de la cámara activa (o de `terreno.objetivo`, un Node3D opcional): baja 400 m (266 casillas), media 800 m (533), alta 1500 m (1000), según `Ajustes.calidad` (si no se fija `terreno.calidad` a mano) o `terreno.poner_radio_vista(casillas)`. Un chunk = un `MeshInstance3D` (de un pool) con una sola malla al LOD que toca: pasos 1, 2, 4 y 8 (LOD 0 a 60 casillas, 1 a 140, 2 a 300, 3 más allá, con histéresis). Las aristas pegadas a un vecino más grosero siguen sus segmentos (sin grietas, comprobado en `prueba_terreno`) y hay además un faldón de seguridad.
- La malla se calcula en hilos de `WorkerThreadPool` (trabajos más cercanos primero) y se aplica en el hilo principal como mucho `max_chunks_frame` (4, más si los fotogramas son lentos) por fotograma y 4 ms. La revisión de LOD y descargas se reparte en trozos de 2 ms por fotograma. Coste medido en el hilo principal: ver cifras abajo.
- Señales nuevas: `chunk_cargado(clave)`, `chunk_descargado(clave)`, `carga_completa`, `zona_cambiada(rect: Rect2i)` (la vegetación se recoloca al pintar con el pincel). Métodos nuevos: `cargar_ahora(centro := null)` (bloquea y construye todo lo que toca; pruebas y capturas), `listo()`, `stats()`, `poner_radio_vista(r)`, `niebla_rango() -> Vector2`, `aplicar_niebla(env: Environment)`, `poner_color_niebla(c)`, `reiniciar_medidas()`/`ms_process_medio()`.
- Niebla de distancia: `terreno.niebla_rango()` da (inicio, fin) = 58 % y 93 % del radio. `terreno.aplicar_niebla(env)` pone esa niebla de profundidad en el `Environment` (modo DEPTH, funciona en Compatibility) y toma su `fog_light_color`. Aunque nadie la llame, el terreno, el agua, los ríos y los caminos se desvanecen solos hacia `niebla_color` en ese rango (shader propio), así que el límite de carga nunca se ve. **Pendiente de integrar** (ambiente.gd, no tocado): llamar a `terreno.aplicar_niebla(entorno)` o `terreno.poner_color_niebla(color_del_horizonte)` al cambiar el cielo, para que el color coincida.
- Agua: un solo `PlaneMesh` que sigue a la cámara (saltos de 16 casillas, tamaño 2,3 x radio); la textura de alturas del agua se reduce por salto en mundos de más de 1024. Ríos: tramos de 24 puntos con `visibility_range`, construidos poco a poco (2,5 ms por fotograma).
- Los `MeshInstance3D` de los chunks cuelgan de `Terreno/Chunks` y se reutilizan (pool); ambiente.gd, que pone el `material_overlay` de nieve cada 0,8 s, sigue valiendo.

### vegetacion.gd (nuevo, `extends Node3D`)
- `iniciar(bosque, terreno, calidad, extras)`. Chunks de 32 casillas generados en hilo; un `MultiMesh` por modelo y parte con `visibility_range_end` hasta el radio de árboles (baja 60, media 100, alta 150 casillas); de ahí hasta el radio de impostores (110, 210, 360) un solo `MultiMesh` de quads por chunk con billboard sobre un atlas capturado al vuelo en un `SubViewport` (una vez por tipo de árbol; con renderizador "headless" no hay impostores); más lejos nada. Densidad por calidad: 50 %, 78 %, 100 %. Troncos y tocones se tratan como rocas, no como árboles.
- `disponible()`, `activo()`, `esta_listo()`, `cargar_ahora()`, `stats()`, `guardar_atlas(ruta)`, señal `listo`.
- Los modelos salen de `Recursos.modelos("naturaleza")`; sin paquete no hay vegetación y no da error.

### caminos.gd
- Nuevas propiedades `distancia_max` (parte los caminos largos en tramos de 24 puntos, cada uno con `visibility_range_end`) y `set_niebla(Vector2)`; el shader de caminos se desvanece con la niebla.

### Prueba
- `escenas/prueba_mundo_enorme.tscn` (`scripts/mundo/prueba_mundo_enorme.gd`): genera archipiélagos de 1024 y 2048 en hilo, los construye, recorre en espiral durante 20 s y escribe `/tmp/fps_<calidad>.txt`. Argumentos tras `--`: `--calidad=baja|media|alta`, `--tam=1024|2048`, `--segundos=20`, `--captura` (aire, lejos, suelo, malla en alambre, bosque y costa en `/tmp/mundo_<tam>_<calidad>_*.png`), `--sin-recorrido`, `--recursos=<recursos.pck>`. Con xvfb: `xvfb-run -a godot --path juego res://escenas/prueba_mundo_enorme.tscn --rendering-driver opengl3 --resolution 640x360 -- --calidad=media --recursos=...`.
- `prueba_terreno` ahora comprueba también la lectura del formato viejo y la ausencia de grietas entre LOD.

### Cifras medidas (xvfb, render por software con 2 núcleos, 640x360, recorrido de 20 s; los FPS absolutos no valen, vale la comparación y los tirones)
| calidad | mundo | FPS medio | fotograma medio / p99 / máx (ms) | CPU hilo principal terreno medio / máx (ms) | memoria estática pico |
|---|---|---|---|---|---|
| baja | 1024 | 17,8 | 56 / 80 / 88 | 1,1 / 3,2 | 81 MB |
| baja | 2048 | 20,4 | 49 / 74 / 95 | 1,2 / 2,3 | 161 MB |
| media | 1024 | 4,6 | 218 / 447 / 447 | 1,8 / 2,7 | 90 MB |
| media | 2048 | 11,3 | 88 / 328 / 392 | 1,9 / 3,3 | 168 MB |
| alta | 1024 | 1,9 | 516 / 816 / 816 | 2,0 / 4,1 | 97 MB |
| alta | 2048 | 1,8 | 563 / 995 / 995 | 3,5 / 7,6 | 207 MB |
Generación en hilo: 1024 en 4,2 s y 2048 en 5,2 s; el peor fotograma mientras genera 2048 fue de 13 ms (la interfaz no se congela). Construir el mundo generado en el hilo principal: 0,7 s (1024) y 1,4 s (2048); la carga inicial de chunks, con hilos, ronda 0,4 a 4,6 s según calidad. En baja el máximo es 1,9 veces la mediana (sin tirones); en media y alta el tiempo lo manda la rasterización por software (miles de píxeles de agua, árboles y 350 a 900 llamadas de dibujo), no el código del juego, que gasta de 1 a 8 ms por fotograma en el hilo principal.
Vistas de revisión: `/tmp/mundo_<tam>_<calidad>_{aire,lejos,suelo,malla,bosque,costa}.png`.
Pendiente fuera de esta parte: los árboles Kenney del paquete salen de color cian (material del modelo en el paquete de recursos, no del terreno); `scripts/dados/prueba_tiradas.gd` tiene un error de parseo (variable `c` repetida) ajeno a esto.

## API modelos ASTRA (GLB propios de Armen: objetos, peana, bandeja y dados)

Fuente: `arte/generado/modelos/` (30 objetos, `peana.glb`, `bandeja_dados.glb`, `dados/` con 44 dados). Pivote en la base (objetos) o en el centro (dados), metros, Y arriba.
- Paquete: `python3 -I herramientas/recursos/preparar.py --solo-locales` (sin red, sin borrar nada) copia los GLB a `juego/recursos/modelos/<id>/` y `recursos/dados/`, recorta las miniaturas de `Catalogo.jpg` y mezcla todo en `catalogo.json`. El modo normal también los incluye (lista `locales` de `seleccion.json`).
- Categorías nuevas en `Recursos.categorias_modelos()`: `taberna` (barra, barril con grifo, chimenea) y `exterior` (casa, torre, muro, puente, pozo, carreta, tienda). `peana` y `bandeja_dados` van en la categoría oculta `sistema` (solo por id).
- `Recursos.dado(tipo, material) -> PackedScene`, `tiene_dado`, `luz_modelo(id) -> {offset, llamas, color, energia, radio, tam}`.
- Luces con llama (antorcha_pared, candelabro, brasero, hoguera, chimenea): `mundo.gd` (`_anadir_llama`) pone una OmniLight3D que parpadea más CPUParticles3D ligeras. Sin tocar la escena: salen solas al colocar el objeto.
- Dados (`scripts/dados/`): `Dado.configurar(caras, decenas, material, visual, escala, tipo="")`. Con paquete usa el GLB, forma convexa de la malla y lectura por `juego/datos/caras_dados.json` (normal -> número tallado; modo `cara_arriba`, o `cara_abajo` en d3 y d4). Sin paquete queda la geometría de siempre (d2 y d3 sin paquete son un d6 con números repetidos). Fórmulas nuevas: `d2` (moneda, 1 corona, 2 calavera) y `d3`.
- Herramienta de caras: `xvfb-run -a godot --path juego -s ../herramientas/dados/caras.gd -- --tipos=d20 [--celda=300 --vista=1.5 --columnas=5 --salida=/tmp/caras]` saca las caras planas, comprueba que los 4 materiales comparten geometría (así es) y hace hojas de contacto con el índice.
- Pruebas: `escenas/prueba_tiradas.tscn` (`-- --tipos=d6,d20`, `-- --caida`; 30 tiradas por tipo y capturas en /tmp), `prueba_ficha.tscn`, `prueba_modelos.tscn`.

### Lo que debe hacer el integrador (main.gd)
1. Ajustes del jugador (sección `dados` de `Ajustes.datos`, lo lee `Lanzador.leer_ajustes()` al arrancar): `material_dados` (ya existe), `d100_una_pieza` (bool o "una"/"dos") y `d6_puntos` (bool). Si hay panel de ajustes en el juego, añadir los dos selectores y, al cambiar, poner `lanzador.d100_una_pieza` y `lanzador.d6_puntos` (y `lanzador.material_actual`).
2. La bandeja de la interfaz (`bandeja_dados.gd`) ya tiene botones d2 y d3. `bandeja_dados.glb` no se usa todavía como objeto 3D en el tablero (la bandeja del juego es un panel de interfaz); si se quiere, colocarla como objeto del mundo con `Recursos.instanciar("bandeja_dados")`.
3. Tiradas de otros jugadores: `cuerpos` ahora lleva `"t"` (tipo de pieza) y d100 de una pieza es un cuerpo con `c = 100`; las trayectorias viejas siguen valiendo.
4. Fichas: `ficha.gd` usa `peana.glb` solo si hay paquete; nada que hacer.

## Fase 0.5.0: pedido de Armen del 15 dic, 05:12 (NO PERDER NADA)

### Errores a arreglar
- E1 Música: la quiso quitar, PERO en los mapas sí le gusta. Volver a poner música de ambiente SOLO en los mapas (por escena, elegida por el master; pistas de juego/musica de Vesperial recuperables del commit anterior a 0.4.1) con AJUSTES de volumen de música en el launcher y dentro del juego.
- E2 En los mapas grandes (terreno, mundo generado) no hay cuadrícula donde poner a los personajes. Tiene que haberla siempre que se quiera.
- E3 En las vistas 3D (libre, tercera, primera) se pierde por completo la cuadrícula. No debe pasar: cuadrícula visible y pegada al terreno en todas las vistas (con interruptor).
- E4 Al hacer scroll en la tira de escenas (pestañas de mapas) también se hace scroll o zoom en el fondo. La interfaz debe consumir la rueda.
- E5 Las pestañas de escenas tienen que poder cerrarse y volver a abrirse desde el menú de abajo (barra de ventanas), como las demás ventanas.
- E6 Al añadir un estado a un personaje, la ficha vuelve al punto de salida (spawn), por lo menos en la mesa libre.
- E7 Los dados se buguean bastante al tirarlos (física: atraviesan, tiemblan, se quedan de canto o salen volando).
- E8 Mundos grandes: colisiones mal y generación con poco sentido en 3D (en 2D cuadra, en 3D es "bastante loco"): montañas, ríos, bosques y aldeas deben tener lógica geográfica creíble en 3D.

### Peticiones
- P1 Dados en la bandeja: botones con la imagen del modelo 3D de cada dado (miniatura renderizada del GLB), no con texto.
- P2 Master en partida con herramientas tipo motor 3D: gizmo con ejes X, Y y Z para mover, rotar y escalar (redimensionar), con encaje a la cuadrícula, sobre cualquier cosa de la escena: objetos, paredes, enemigos, fichas, luces...
- P3 Menú de opciones MUY extenso para el master abajo (barra inferior con todo); para el jugador, uno más básico centrado en sus personajes.
- P4 Enemigos:
  - unos cuantos prehechos con modelo, usando el bestiario y los modelos de criaturas;
  - creador de enemigos más simple en el propio launcher: subir modelo 3D o imagen 2D, crear sus ataques, habilidades y estadísticas siguiendo las normas de D&D 2024, con vista previa 3D;
  - guardado por usuario o campaña y usable en partida.
- P5 El master escoge el fondo de cada escena (catálogo, subido o generado) y mueve cosas de la misma escena (paredes, objetos, etc.).
- P6 Seleccionar varios jugadores o fichas a la vez (rectángulo de selección y Mayús o Ctrl+clic) y llevarlos todos juntos de un sitio a otro, arrastrando o mandándolos a un punto.
- P7 Antes de crear la partida, vista previa en 2D del mapa generado (semilla aleatoria o elegida), en el asistente del launcher.
- P8 Creador de mapas MUCHO más completo:
  - mismo sistema de ventanas que el juego; cada cosa separada en su panel o ventana, no todo en una pestaña; menús desplegables;
  - MUCHÍSIMAS herramientas de creación de mundos para mundos enormes: terreno, agua, ríos, caminos, dispersión de vegetación y rocas, poblados, acantilados, cuevas…;
  - colisiones bien;
  - vista 3D y 2D, con cambio de fondo en 2D;
  - efectos de lluvia, nieve, etc.;
  - iluminación realista (también sobre los fondos 2D);
  - optimización;
  - cielos personalizados subiendo imagen o HDRI, además de los preajustes;
  - objetos como en Garry's Mod: menú con categorías; un clic y el objeto aparece con el gizmo X, Y, Z para colocarlo, rotarlo y escalarlo;
  - lámparas, antorchas y velas que ya vienen con su luz; luces sueltas por separado;
  - camas, mesas y muchas más cosas.
- P9 Pedir a ChatGPT un ZIP con MUCHOS modelos 3D:
  - criaturas con animaciones (reposo, andar, atacar, recibir daño, morir) y texturas PBR;
  - un dragón MUY grande animado (reposo y más);
  - muchos objetos (camas, mesas, lámparas con su luz…) con muchas más texturas.
  Prompt dado en el chat.
