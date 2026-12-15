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
  "huecos": [ {"muro":i, "t":0.5, "tipo":"puerta|puerta_doble|porton|reja|rastrillo|verja|secreta|arco|ventana|ventana_grande", "ancho":1.0, "alto":2.1, "zocalo":0.0, "abierta":false} ],   # alto y zocalo (m) opcionales: si faltan, los del catalogo TIPOS_HUECO de mundo.gd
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
  - MODELO (corregido): el cursor se CALCULA cada fotograma (`Cursor.calcular()` / `actualizar()`), no hay estados pegados. Orden: sin foco o ratón fuera = flecha normal; con un botón pulsado manda el control donde se pulsó; si hay un control bajo el ratón manda su `mouse_default_cursor_shape` (sube por padres PASS mientras pida flecha); si no hay control (vista 3D o plano 2D) o el control está marcado con `set_meta("vista", true)`, manda la herramienta activa. Cerrar una ventana, soltar o perder el foco recalculan solo.
  - main.gd / editor: `Cursor.herramienta("medir")` solo dice qué herramienta hay activa (`""` = ninguna); no toca el cursor por sí mismo. Tabla `HERRAMIENTAS`: medir, plantilla, niebla, muros, luz, dibujar, mover, objetos, enemigo, efectos, tirada, enlace...
  - Si falta el catálogo o una imagen (o es mayor de 256 px), esa forma usa el cursor del sistema (`set_custom_mouse_cursor(null, ...)`), nunca una imagen equivocada.
  - Prueba: `escenas/prueba_cursor.tscn` (`godot --headless escenas/prueba_cursor.tscn`, sale con código 1 si algo falla).
  - Si hay panel de ajustes en el juego: `Cursor.aplicar(esquema, especial, tamano)`, `Cursor.ids_esquemas()`, `Cursor.ids_especiales()`, señal `cambiado`.
  - Tabla forma de Godot -> imagen del esquema (cursores.json; hotspot por tamaño en el propio json):

| Forma de Godot | Imagen | Uso |
|---|---|---|
| CURSOR_ARROW | normal (o el especial elegido) | por defecto; en la vista, la de la herramienta |
| CURSOR_IBEAM | texto | campos de texto |
| CURSOR_POINTING_HAND | enlace | botones y enlaces |
| CURSOR_CROSS | precision | medir, plantillas, niebla, muros, luz |
| CURSOR_WAIT | ocupado (reloj de arena) | bloqueado (estaba cruzado con BUSY, corregido) |
| CURSOR_BUSY | segundo_plano (flecha con reloj) | ocupado pero usable (corregido) |
| CURSOR_DRAG, CURSOR_CAN_DROP | agarrar | arrastrar y soltar |
| CURSOR_FORBIDDEN | no_disponible | acción no permitida |
| CURSOR_VSIZE, CURSOR_VSPLIT | vertical | redimensionar arriba/abajo |
| CURSOR_HSIZE, CURSOR_HSPLIT | horizontal | redimensionar izquierda/derecha |
| CURSOR_FDIAGSIZE | diagonal_1 (NO-SE) | agarre de la esquina de la ventana |
| CURSOR_BDIAGSIZE | diagonal_2 (NE-SO) | esquina opuesta |
| CURSOR_MOVE | mover | barra de título de las ventanas (solo con el ratón encima o arrastrando) |
| CURSOR_HELP | ayuda | ayuda |
| Herramienta dibujar/escribir/nota | escritura | pluma |
| Herramienta objetos | alternativa | flecha hacia arriba |
| Herramienta enemigo / efectos / tirada | especiales calavera_flecha / varita / dado_flecha | |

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

### Pedido del 15 dic, 05:22 (también 0.5.0)
- P10 Gizmos GENERALES e iguales en todo (creador y partida): un solo archivo `scripts/comun/gizmo.gd`.
  - API: `var g = Gizmo.new()`, `g.poner_objetivos(nodos: Array[Node3D])`, `g.modo = "mover"|"rotar"|"escalar"`, `g.encaje = 1.0` (0 = libre; Alt lo desactiva al vuelo), `g.espacio_local := false`.
  - Señales: `arrastrando(nodos)` y `terminado(nodos, antes: Array[Transform3D])` (para deshacer y sincronizar).
  - Teclas: G, R, E y Esc para soltar.
- P11 TODO ESTÁNDAR: el mapa del creador es exactamente el mismo formato que una escena de campaña (`datos` v2 con `mundo`, etc.). Guardar en el creador, importarlo en una campaña y abrirlo en partida debe dar lo mismo, sin romper nada (prueba de ida y vuelta automática que compare los diccionarios).
- P12 Navegador de mapas: ventana para buscar mapas propios (user://mapas), guardados en una carpeta elegida o importados, con vista previa (miniatura y detalles) y búsqueda.
  - Exportar e importar mapas como archivo `.tabmapa`: ZIP con mapa.json, miniatura.png y las imágenes locales que use.
  - Es la MISMA ventana (componente común `scripts/ui/navegador.gd`) que el catálogo de objetos 3D, también con vista previa: miniatura grande y vista 3D girable del objeto seleccionado.

### Pedido del 15 dic, 05:30 (también 0.5.0)
- P13 Ajustes > Información técnica:
  - superposición opcional con FPS, tiempo de fotograma, memoria, llamadas de dibujo, triángulos, chunks cargados y luces activas;
  - red: latencia con Supabase y el canal, mensajes por segundo, reconexiones y estado;
  - versión de juego, paquete y launcher.
  En la mesa y en el creador.
- P14 Optimización al guardar o exportar un mapa ("como un comprimido, sin perder calidad"):
  - datos compactos: alturas u16+zstd, dispersión empaquetada, objetos repetidos deduplicados por referencia, imágenes en WebP sin pérdida visible y un .tabmapa comprimido;
  - un "horneado" en tiempo de carga: lo estático se agrupa por material (MultiMesh o mallas combinadas por chunk) y se generan LOD y colisiones simplificadas;
  - PERO los objetos siguen siendo entradas separadas en los datos, así que en partida se pueden seleccionar y mover (al tocar uno, se saca de su grupo);
  - el mapa optimizado se vuelve a abrir en el editor sin pérdida: los datos fuente son los de siempre y lo horneado es solo caché reconstruible;
  - informe al guardar: tamaño antes y después, y objetos agrupados.
- P15 Biblioteca de mapas: guardar, organizar (carpetas o etiquetas, favoritos), duplicar, renombrar, borrar y editar después. Es el navegador de mapas de P12 y está conectada con:
  - el creador (abrir y guardar);
  - el asistente de campaña del launcher (mapa del creador = biblioteca);
  - la partida (el master importa un mapa de su biblioteca como escena nueva);
  - exportar e importar .tabmapa.

### REQUISITO DE RENDIMIENTO (15 dic, 05:32), PRIORIDAD MÁXIMA
Debe ir a 30 FPS mínimo en un Intel N95 (iGPU) con 4 GB de RAM, en partida y en el creador. Lo detallado está en CLAUDE.md. Hace falta:
- preajuste "Muy baja" y detección automática del equipo;
- escala 3D (render scale) en Ajustes;
- carga de recursos bajo demanda;
- presupuestos de memoria;
- prueba de rendimiento que simule ese perfil (calidad mínima, escala 0,6) sin pasar de 33 ms de fotograma en la CPU por el código del juego.

## API creador 0.5.0 (P8, P10-P15; agente del creador)

Archivos: `scripts/mundo/editor.gd`, `scripts/ui/editor_panel.gd` (gestor: barra superior + ventanas `ed_*` + barra inferior filtrada; `EditorPanel.new()`, `vincular(ed)`, señales `cerrar_pedido` y `abrir_mapa(datos, nombre)`, `abrir_ventana(id)`, `ventana(id)`), `scripts/ui/creador/*` (v_objetos, v_props, v_capas, v_terreno, v_mundo [ambiente|fondo2d|luces], v_ajustes, v_mapas, v_clasico = herramientas, extras, terraformar, poblado, ajustes_creador, base), `scripts/comun/*` (gizmo, info_tecnica, optimizar_mapa, horneado, biblioteca_mapas), `scripts/ui/navegador.gd`. Prueba: `escenas/prueba_creador.tscn` (comprobaciones; con `-- --captura` y xvfb guarda /tmp/cr_*.png).

### Lo que debe hacer el integrador (main.gd / mundo.gd)
- main.gd: conectar `editor.tamano_cambiado`, `editor.subir_archivo(ruta, que)` (que = "cielo"|"fondo2d"; subir y cambiar la referencia), `editor.mensaje`, y `panel.abrir_mapa(datos, nombre)` (cargar el mapa de la biblioteca en el editor).
- mundo.gd debe leer claves nuevas: objetos `rotx`, `rotz`, `esc3:[x,y,z]`, `bloq`, `ed_oculto`; luces `padre`, `off`, `tipo` (puntual|foco|ambiental), `sombras`; `datos["lagos"]`, `datos["zonas_niebla"]`, `datos["dispersion"]`, `datos["fondo2d"]`, ambiente `cielo_imagen/cielo_rot/cielo_energia/particulas`, `datos["horneado"]` (cache).
- Instanciar `ExtrasMundo` (`scripts/ui/creador/extras.gd`): `construir(mundo, datos["mundo"], false)` para lagos, niebla, dispersion (MultiMesh por chunk + visibility_range) y colisiones correctas; y `Horneado` (`scripts/comun/horneado.gd`) con `OptimizarMapa.asegurar_cache`.
- Bug de mundo.gd: `_colision_objeto` descarta objetos con y absoluta > 0.9 (colinas sin colision); Extras lo resuelve con altura relativa al terreno.
- Pedido a terreno.gd: hacer publica `refrescar_zona(x0,z0,x1,z1,parcial,agua)` (hoy se llama la privada `_refrescar_zona`).
- Pendiente del creador: luces foco/ambiental en extras (`reconstruir_luces`), ventana Generador y ventana Propiedades de lagos/zonas probadas en pantalla.

### Rendimiento (requisito N95 / 4 GB)
Miniaturas del catalogo = texturas precocinadas de Recursos (sin SubViewport por objeto). El Navegador tiene UN SubViewport con `UPDATE_DISABLED`: solo se redibuja al cambiar (giro automatico 6 s a 15 fps, arrastre, rueda) y solo para el item elegido. La ventana Capas se refresca con retardo (0.25 s) solo si es visible. Info tecnica, colisiones, wireframe: apagados por defecto.

### Formato en disco de la biblioteca (para el launcher)
Raiz `user://mapas` (`BibliotecaMapas.raiz`): `<id>.json` (escena completa v2 = lo que guarda `Camp.guardar_mapa_local`), `<id>.png` (miniatura), `biblioteca.json` = `{"v":1,"carpetas":[],"mapas":{id:{nombre,carpeta,etiquetas,favorito,creado,modificado,ancho,alto,objetos,origen}}}`, `imagenes/<id>/<archivo>`. `.tabmapa` = ZIP con `mapa.json` (compactado, imagenes locales como `tabmapa:imagenes/N.ext`), `meta.json`, `miniatura.png`, `imagenes/N.ext`. API estatica: `listar, carpetas, leer, guardar, renombrar, poner_favorito, poner_carpeta, poner_etiquetas, duplicar, borrar, exportar, importar`.

### Componentes comunes
- `Gizmo` (`comun/gizmo.gd`): `poner_objetivos(Array[Node3D])`, `modo`, `encaje`, `espacio_local`, señales `arrastrando(nodos)`, `terminado(nodos, antes)`; teclas G/R/E/Esc; `auto_entrada=false` si el dueño reenvia eventos.
- `InfoTecnica` (`comun/info_tecnica.gd`): PanelContainer oculto por defecto; `alternar()`, `texto()`, `fuente_chunks`, `fuente_red`.
- `OptimizarMapa`: `compactar/expandir/hornear/asegurar_cache/informe`; datos originales intactos, cache reconstruible por hash; `Horneado.sacar(uid)` al tocar un objeto.
- `Navegador` (`ui/navegador.gd`): `poner_items`, `poner_botones`, señales `elegido/activado/accion`, `construir_3d`.
- Ajustes del creador: `AjustesCreador.v/poner` (user://creador_ajustes.json, señal `AjustesCreador.avisador.cambiado`); ventana `v_ajustes.gd` con subpestañas (Cuadricula, Gizmo, Camara, Vista, Rendimiento, Guardado, Catalogo, Atajos). Si el agente de Ajustes quiere una pestaña "Creador", puede instanciar `v_ajustes.gd` y llamar `vincular(null)`.

### Creador 0.5.0: adiciones (generador, luces, clima)
- Ventana Generador (`v_mundo.gd` modo "generador"): semilla con dado, tipo y tamaño, vista previa 2D con `Generador.vista_previa` (ya existe), boton generar con progreso; aplica con `editor.aplicar_generado(res)` (terreno, caminos, bosque, lugares; se puede deshacer) y `cambiar_tamano`.
- Luces `tipo` foco/ambiental: las crea `ExtrasMundo.luz_especial(d)` como hija del nodo de luz de mundo.gd (que se apaga con `light_cull_mask = 0`). mundo.gd, para la partida, debe hacer lo mismo (SpotLight3D con `incl`, `angulo`; Omni suave para ambiental).
- Lluvia y nieve en el creador: ambiente.gd las apaga con `editando`; el creador dibuja las suyas (`ExtrasMundo.poner_clima/seguir_clima`, 350-1400 particulas segun `rend_calidad`). Si se quiere unificar, pedir a ambiente.gd un parametro para permitirlas en edicion.
- Con terreno creado, el fondo 2D queda tapado por el terreno (es lo esperado).
- Ventanas nuevas: `ed_plant` (plantillas y edicion), `ed_gen`. Herramientas queda como barra pura (props, ambiente y catalogo ocultos en ella).

## API mundos 0.5.0: geografía coherente (E8) y vista previa (P7)

### geografia.gd (`scripts/mundo/geografia.gd`, `class_name Geografia`, RefCounted)
- Geografía portable en una malla macro de 128 celdas en el lado largo: relieve por tipo (continente, isla, valle, montanoso, archipielago), nivel del mar por cuantil, cordilleras continuas, mesetas, playas, hidrología (priority-flood), ríos que nacen en las montañas y bajan siempre al mar, lugares (llanura junto a río o costa) y caminos (A* con coste de pendiente, río y reutilización). `calcular(con_vias)` y después `y`, `rio_m`, `lugares`, `vias`, `alt_en()`, `pend_en()`, `a_mundo()`.
- `generador.gd` interpola esa malla (cúbica) a la resolución completa y añade detalle fino, valle de río, aplanado de aldeas, nivelado de caminos y puentes. `camino["puentes"] = [{a:[x,z], b:[x,z], ya, yb, ancho}]`; `caminos.gd` pone el tablero a la altura recta entre orillas y, si existe `puente_piedra` en Recursos, lo instancia estirado al tramo.
- `Generador.vista_previa(semilla, opciones, tam_px=256) -> Image`: mapa 2D con relieve sombreado, agua, bosques, aldeas y caminos (0,5 s a 256 px en GDScript).

### Misma geografía en el launcher (garantía)
`launcher/renderer/geografia.js` es una traducción línea a línea de `geografia.gd`: mismo hash entero, mismo PRNG (mulberry32), mismo ruido de valor con los mismos desfases, mismo orden de pasadas, montón binario con desempate por inserción y doble precisión. Se comprueba con `node herramientas/mundo/comparar.js` (vuelca la geografía de Godot con `herramientas/mundo/geo_test.gd --volcar` y la compara con la de JS): en 5 casos (continente 512, archipielago 1024, montanoso 256, isla 128, valle 2048) la altura difiere como mucho 5e-13 y lugares, ríos, caminos y umbral de bosque son idénticos. Lo único que difiere es el detalle fino del juego (ruido de detalle, valle y aplanado), que no cambia la geografía general. Al tocar `geografia.gd` hay que tocar `geografia.js` y pasar `comparar.js`.
- Asistente del launcher: al elegir mundo generado se ve el mapa 2D (canvas 224 px, ~130 ms) con semilla, dado, tipo y tamaño; se regenera con un retardo de 60 ms. La vista es ligera y sin dependencias.

### Colisiones (N95) y calidad
- `terreno.gd`: `objetivo` (Node3D o posición que sigue la carga y la colisión; el integrador debe fijarlo al jugador o a la ficha), `colision_activa`, `radio_colision` (40 / 72 / 96 m según calidad), `colision_stats()`. Un `StaticBody3D` con `HeightMapShape3D` (33x33) por trozo de 32 casillas, solo en el radio, 3 trozos por llamada cada 0,25 s.
- `vegetacion.gd`: `colision_activa`, `radio_colision` (14 / 26 / 30 m), `colision_stats()`. Cilindros para árboles y esferas para rocas en un único cuerpo de `PhysicsServer3D`, reconstruido al moverse el objetivo.
- Calidad baja: `RADIO_METROS` 240 / 800 / 1500, LOD mínimo 1, árboles con impostor desde muy cerca (`R_ARBOL` 36 / 100 / 150, `R_IMP` 90 / 210 / 360), densidad 0,35 / 0,78 / 1.
- Árboles solo con pendiente <= 0,42, altitud >= 1,5 y bajo el límite arbolado; nada dentro del agua ni del cauce.
- Prueba: `escenas/prueba_geografia.tscn` (`--tipo --tam --semilla --calidad --salida --caminar --sin-capturas --recursos`): capturas cenital y de suelo, informe de pendientes y ríos, y con `--caminar` un cuerpo en tercera persona que recorre un camino y el bosque sin atravesar troncos ni flotar.

### Cifras medidas (perfil mínimo, `--calidad=baja`, mundo 2048, xvfb por software, 2 núcleos, 640x360)
29,2 FPS de media (antes 20,4), memoria máxima 133 MB (antes 161), terreno 3,2 MB, 122 trozos, 23 llamadas de dibujo, unos 10k triángulos. Generación de 2048 en 1,6 s (antes unos 5 s; 1024 pasó de 10,7 s a menos de 1 s). Hay un error intermitente `Bad address index` en `altura_en` en alguna ejecución de 2048 (condición de carrera entre hilos de vegetación y terreno, no diagnosticada del todo); se añadieron guardas de NaN y de límites.

## API criaturas (P4; creador en el launcher)

- Pestaña "Criaturas" del launcher (`renderer/criaturas.js`, `renderer/reglas5e.js`): formulario D&D 2024 (nombre, tipo, tamaño, alineamiento, CA, PG con fórmula de dados, velocidades, características, salvaciones, habilidades, resistencias, inmunidades, sentidos, idiomas, VD con PX y bonificador de competencia calculados, rasgos, acciones, acciones adicionales, reacciones y acciones legendarias con tirada de ataque y daño por tipo) y validación contra las reglas. Visor 3D (three.js r160 empaquetado en `renderer/vendor/three-visor.js`, sin CDN) con rotar, zoom y animaciones del GLB.
- Reconstruir el visor: `launcher/scripts/visor3d.entry.js` (instrucciones de esbuild en la cabecera) genera `vendor/three-visor.js` como IIFE y expone `window.TabThree.crearVisor(contenedor)`. Hace falta porque la CSP prohíbe importmaps y CDN.
- Formato: el `datos` guardado es idéntico al de `Bestiario.criatura()` más `modelo`, `imagen`, `escala` y, en cada acción, `ataque` y `vel`. `aBestiario()` / `desdeBestiario()` en `criaturas.js` convierten.
- Tabla `tab_criaturas` (`supabase/006_criaturas.sql`, NO aplicada): id, autor, campana (opcional), nombre, datos jsonb, version, modelo, imagen, archivos text[], fechas. RLS: lee el autor o un miembro de la campaña (`tab_es_miembro`); inserta, edita y borra solo el autor. Archivos en Storage `tab_imagenes` bajo `criaturas/<uid>/` (límite 25 MB, `model/gltf-binary`).
- Cómo las carga el juego: consultar `tab_criaturas` (propias más las de la campaña), usar `datos`, resolver `modelo` / `imagen` (`sb://tab_imagenes/...`) con URL firmada o `Nube.textura`, cargar el GLB con `GLTFDocument` en tiempo de ejecución.
- `juego/datos/enemigos_prehechos.json`: 30 enemigos del bestiario con `modelo_paquete` (id real del modelo animado, p. ej. `trasgo_v1`, sacado de `criaturas_modelos.json`), `modelo_exacto`, `modelo` ("", reservado a GLB subidos), `imagen`, `escala`, `origen`. Harpía y cubo gelatinoso usan modelos parecidos (murciélago_v2, mímico_v2). Copia en `launcher/renderer/datos/`. Se regenera con `herramientas/bestiario/prehechos.py`.

## API paquete ChatGPT (criaturas, objetos, materiales, cielos y fondos; lo hizo el agente de recursos, 15 dic)

Fuente: `arte/generado/chatgpt/` (modelos y texturas de Armen). `python3 -I herramientas/recursos/preparar.py --solo-locales` (sin red, unos 5 min) lo prepara en `juego/recursos/` y lo mezcla en `catalogo.json`; el modo normal también (`seleccion.json`, bloque `chatgpt`). Los 350 GLB comparten casi todas las texturas (normal y ORM idénticos en 348), así que preparar.py los reescribe SIN texturas incrustadas y saca las texturas una sola vez a `modelos_cg/tex/` (comprimidas en VRAM al importar). Cada modelo tiene dos GLB: `modelos_cg/<id>.glb` (1024, el dragón anciano a 2048) y `<id>_512.glb` (512, para calidad baja). Los `.glb.import` llevan `meshes/generate_lods=true`.
- Objetos: ids `cama_sencilla_v1` y `cama_sencilla_v2` (dos variantes de color). Categorías (merge con las existentes): dormitorio, taberna (comedor), cocina, luces, estudio_magia, templo, mazmorra, tesoro, armas, exterior, naturaleza, arquitectura. Un nombre repetido entre categorías se desambigua (`arco_arquitectura_v1`). Luces: `Recursos.luz_modelo(id)` da `{offset, llamas, color, energia, radio, tam}` sacado del nodo "luz" del GLB; mundo.gd ya pone la llama y la luz solas.
- Materiales nuevos (106, ids `tablones_de_madera_oscura_v1`, `ladrillo_viejo_v1`...): suelo, muro, tejado, camino, terreno y la categoría NUEVA `especial` (agua, oro, cuero, lino, lava con emisión...). `.tres` PBR en 1024 y `_512`; suelo, camino y terreno en triplanar de mundo. Dos ids repetidos entre categorías llevan prefijo (`tejado_paja_v1`). Los mapas de altura no se usan.
- Cielos: `Recursos.cielo(id)` y `Recursos.cielos()` con 12 panoramas de 2048x1024 (`atardecer_naranja`, `noche_estrellada_con_luna`, `tormenta`...); cada entrada trae `hora`. El ambiente (`ambiente.gd`) podría listarlos junto a los HDRI.
- Fondos de escena: `Recursos.fondos() -> Array[Dictionary]` ({id, nombre, miniatura, ruta}) y `Recursos.fondo(id) -> Texture2D` (2048; 1024 con `Recursos.calidad_alta = false`). Son 12 cenitales (taberna, bosque, cueva, mazmorra, templo...). Falta enlazarlos en el selector de fondo de la escena (P5): ui/editor y creador.
- Criaturas (46, 92 GLB): `Recursos.criaturas()` ({id, nombre, tamano_dnd, medidas_m, animaciones, variantes, voladora, miniatura}), `Recursos.criatura(id)`, `Recursos.modelo_criatura(id, variante)`. En `modelos("criaturas")` salen las dos variantes (`trasgo_v1`, `trasgo_v2`).
- Bestiario: `juego/datos/criaturas_modelos.json` (154 ids del bestiario SRD -> {modelo, variante, exacto}) y `Recursos.criatura_de_bestiario("goblin-warrior")`. Integrador (main.gd / "Añadir a la mesa"): si devuelve algo, crear la ficha con un `Criatura3D` en vez del standee.
- `scripts/comun/criatura3d.gd` (`extends Node3D`, `const Criatura3D := preload(...)`): `poner(id, variante) -> bool`, `animar("atacar"|"atacar_2"|"recibir_golpe"|"morir"|"rugir"|"aliento_fuego"|"aterrizar"|"reposo"|"andar"|"correr"|"volar"|"planear")`, `atacar()`, `mover(velocidad)` (reposo/andar/correr), `en_vuelo`, `estado(pg_relativo 0..1)` (baja: recibir_golpe; 0: morir y queda tumbada; sube desde 0: se levanta), `tiene_animacion(n)`, `tam_casillas` (Pequeño y Mediano 1, Grande 2, Enorme 3, Gargantuesco 4), señales `accion_terminada(nombre)` y `murio`. Sin animar si está a más de `distancia_anim` (45; 22 en baja) o fuera de pantalla; sombras fuera en calidad baja. La escala es el tamaño real (1 unidad = 1,5 m) limitado a entre el 50 % y el 95 % de las casillas.
- Pendiente para otros (no tocado): poner `Viewport.mesh_lod_threshold` más alto en calidad baja (LOD de malla más agresivo); que ajustes ponga `Recursos.calidad_alta = false` en "Muy baja" ANTES de cargar modelos (los GLB y materiales ya cargados no se cambian); ofrecer los fondos y cielos nuevos en los selectores.
- Prueba: `escenas/prueba_paquete.tscn` (`-- --captura --calidad=baja|alta --fotogramas=N`; con `--headless` mide la CPU del código sin rasterizar). Capturas en `/tmp/paq_*.png`.

## API libreta (agente de la libreta; "DE LO MAS IMPORTANTE" segun Armen)

Archivos: `juego/scripts/ui/libreta/` (`libreta.gd` = el cuaderno y su barra, `pagina_vista.gd` = una pagina con sus herramientas, `libreta_dibujo.gd` = dibujo y geometria, `libreta_datos.gd` = modelo, copia local y sincronizacion, `libreta_plantillas.gd`, `libreta_historial.gd`, `libreta_opciones.gd`, `libreta_lienzo.gd`, `libreta_pestanas.gd`, `prueba_libreta.gd`), `supabase/007_libreta.sql` (SIN aplicar), prueba `escenas/prueba_libreta.tscn` (`-- --captura` con xvfb: comprobaciones OK/FALLO y capturas `/tmp/lib_*.png`).

### Lo que debe hacer main.gd (todo lo demas esta dentro)
```
var v_libreta := Libreta.en_ventana(raiz_ui)   # Ventana "libreta" (icono "libreta"); la barra de ventanas la lista sola
var libreta: Libreta = v_libreta.contenido
libreta.iniciar()                              # toma campana, usuario y rol de Sesion; o iniciar(campana, usuario, es_master, nombre)
libreta.nota_recibida.connect(func(titulo, de): ...)   # aviso: el master te paso una nota (toast o linea de crónica)
# boton o tecla (p. ej. N): v_libreta.alternar()
```
- Opcional: `libreta.miembros = [{id, nombre, rol}]` antes de `iniciar()` (si no, los pide con `tab_libreta_miembros`). `libreta.guardar_ahora()` al cerrar la partida (ya se guarda sola cada 3 s al cambiar, al cerrar la ventana y al salir). `libreta.pasar_nota(titulo, texto, ids_jugadores)` (solo master) por si hay un boton "pasar nota" en otra parte. `libreta.ir_a_pagina(id)`, `libreta.elegir_herramienta("pluma")`, `await libreta.exportar_pagina_a(ruta_png)`.
- Atajos con la libreta enfocada: Ctrl+Z/Y deshacer y rehacer, Ctrl+F buscar, Ctrl+V pegar imagen, Ctrl+S guardar, Re Pag/Av Pag pasar pagina, V/H/T/P/L/G herramientas, Supr borra, Ctrl+D duplica, Ctrl+rueda zoom, rueda desplaza, boton central arrastra. Solo actuan si el foco esta dentro de la libreta (no pisan los atajos de la mesa).
- La libreta no toca la mesa ni la red salvo `Sesion.rpc_sb` y `Nube.subir_imagen`. En `--demo` o sin sesion todo funciona en local.

### Datos (`tab_notas`, migracion 007)
- Una fila = una pagina: `libreta` ('personal' | 'master'), `seccion` (id de seccion), `orden`, `tipo_pagina` (lisa, rayada, cuadricula, hexagonos, puntos, mapa; 'meta' = la fila con las secciones y el marcapaginas de esa libreta, id determinista), `datos` jsonb, `compartida_con uuid[]` (el uuid nulo `00000000-0000-0000-0000-000000000000` = todos los miembros), `borrada` (borrado suave para que se propague), `actualizado` (lo pone el servidor). Trigger: `actualizado = now()`, `privada` derivada, autor y campana inmutables.
- RLS: lees lo tuyo y lo compartido contigo (siendo miembro); no hay clausula de master: el master NO lee lo privado de los jugadores. Funciones: `tab_guardar_nota(p_nota jsonb)` (upsert de una pagina propia), `tab_libreta_cambios(p_campana, p_desde)` (mis filas nuevas + todo lo compartido conmigo), `tab_libreta_miembros(p_campana)`.
- `datos` (version 1): `bloques` [{id,x,y,w,t,tam,c,e: normal|titulo|subtitulo|lista|numerada,b,i}], `trazos` [{id,t: pluma|lapiz,c,g,o,p:[x,y,ancho,...]}], `formas` [{id,t: linea|flecha|rect|circulo|hex,a,b,c,g,o,r}], `casillas` {"x,y": "#color"} (rejilla cuadrada o de hexagonos segun el papel), `sellos` [{id,k: clave del Catalogo,x,y,s}], `imagenes` [{id,ref: sb:// o user://,x,y,w,h,rot}], `relojes` [{id,x,y,r,n,v,c}], `tablas` [{id,x,y,w,h,cols,rows,cab}], `etiquetas`, `fav`, `aviso`. Coordenadas logicas de pagina 500x680. El texto tiene formato por bloque (negrita, cursiva, tamano, color, titulo, lista), no por palabra.
- Copia local `user://libreta/<campana>_<usuario>_<libreta>.json` (+ `.bak`, fotos en `user://libreta/img/`). Guardado cada 3 s si hay cambios; sincroniza cada 8 s si hay cambios pendientes y cada 30 s para bajar lo nuevo. Sin conexion no se pierde nada: las paginas quedan con `sucia` y suben al volver. Conflicto: gana lo mas reciente (hora local de edicion contra `actualizado`).
- Compartir: menu Pagina > Compartir con jugadores (solo lectura para ellos). El master "pasa una nota": crea una pagina en su libreta Master (seccion "Notas pasadas") compartida con los elegidos y con `aviso`; al jugador le llega a la seccion virtual "Recibidas" (pestana con contador), con banda de aviso y boton "Copiar a mi libreta".

### Rendimiento (N95 / 4 GB)
- Cada pagina visible (solo 2) es UNA textura de un SubViewport (500x680 a 1x, 1,5x o 2x segun el zoom) que se actualiza por ciclos: lo nuevo se anade sobre lo que hay y solo deshacer, goma, mover o texto repintan todo. Los trazos en curso, la seleccion y la goma se pintan en una capa ligera. Sin un nodo por elemento (solo existe un TextEdit mientras se edita un bloque). Paginas no visibles: no existen. Medido: repintado completo de 300 trazos de 60 puntos = 15-20 ms de CPU en este equipo.
- Cerrada la ventana no hay coste: SubViewport en UPDATE_DISABLED y solo un temporizador de 1 s.

### Arte (Armen) y rejillas
- Texturas opcionales en `juego/arte/libreta/` (PNG, se detectan solas; tras copiarlas hay que importar): `tapa_cuero`, `tapa_cuero_master`, `lomo`, `pagina_lisa`, `pagina_rayada`, `pagina_cuadricula`, `pagina_hexagonos`, `pagina_puntos`, `pagina_mapa`, `doble_pagina_fondo`, `cinta_marcapaginas`, `pestanas` (forma de pestana, se tine con el color de la seccion), `clip_laton` (clip de las fotos y cierre de la tapa), `mancha_tinta`, `pluma` (icono de la herramienta). Hasta entonces: papel liso con grano de ruido y solo las lineas funcionales por codigo.
- Las casillas de la cuadricula (17x22 de 28 px, origen 12,14) y de los hexagonos (14x22, radio 18) estan fijas en `libreta_dibujo.gd`. Si una textura `pagina_*` ya trae sus propias lineas, el codigo NO las dibuja encima (salvo `arte/libreta/rejilla.json` con `{"siempre_lineas": true}`); entonces el relleno de casillas solo encaja si la rejilla del arte coincide con esas medidas. Lo mas seguro: generar los papeles de cuadricula, hexagonos y puntos SIN rejilla (solo el papel) o ajustar las constantes.


### Modelos del paquete en el creador de criaturas (launcher)
- `datos.modelo = {"tipo":"paquete","id":"trasgo_v1"}` en `tab_criaturas.datos` (la columna `modelo` queda vacía; un GLB subido sigue siendo un texto `sb://...`). main.gd (`_cargar_criaturas_nube`) lo pasa a `modelo_paquete` y `_al_anadir_bestiario` crea la ficha con `criatura3d = {id, v}` (Criatura3D). Prueba: `prueba_05` (los 30 prehechos y una criatura de tipo paquete).
- Launcher: `renderer/modelos_paquete.js` (catálogo `datos/criaturas_paquete.json`, miniaturas `img/criaturas/criaturas_<id>_v<n>.webp`, selector con búsqueda y filtro por tamaño), pestaña "Ya hechas" y vista previa con "Duplicar para editar" en `criaturas.js`. Los GLB NO van en el instalador: el IPC `modelos:criatura` (main.js) los baja de raw.githubusercontent.com (rama main, solo se publican con el push) a `userData/cache_modelos/`; sin red se ve la miniatura. Regenerar catálogo y miniaturas: `python3 -I herramientas/bestiario/criaturas_launcher.py`.
- `renderer/vendor/three-visor.js` ya NO está ignorado por git (antes no se publicaba y el visor no existía en el instalador); se reconstruye con las instrucciones de `scripts/visor3d.entry.js` (ahora mide la caja con la postura de reposo y soporta animaciones de una sola pasada).

## Arte pendiente: barra (barra superior del creador)
Poner los archivos en `juego/arte/ui/barra/` (.png o .webp) con estos nombres; `barra_creador.gd` los usa solos si existen (si no, madera y latón sutiles):
`hueco_normal`, `hueco_hover` (iluminado), `hueco_sel` (seleccionado), `hueco_pulsado` (nine-patch, borde 8 px, detrás de cada icono redondo), `barra_accion` (nine-patch 10 px, detrás de cada grupo de herramientas), `separador`, `flecha` (desplegables), `remate_izq`, `remate_der`, `menu_panel` (nine-patch 10 px, fondo de los menús), `fila_resaltada` (nine-patch 6 px), `marco_barra` (nine-patch 12 px, fondo de toda la barra).

### Creador: sonido y arrastre (15 dic)
- Ajustes del creador > pestaña Sonido: `snd_musica`, `snd_efectos`, `snd_ambiente` (0-100), `snd_musica_editar`, `snd_pista` (AjustesCreador). `AjustesCreador.aplicar_sonido()` los pasa a Sonido.
- Ventana Ambiente > Música del mapa: `datos["mundo"]["ambiente"]` `musica` (pista, "silencio" o sin clave = hoguera), `volumen_musica` (0-1), `fundido_musica` (s). `Sonido.musica(nombre, vol_mapa, fundido)` ya los admite; main.gd (`_aplicar_musica`) aún no pasa volumen ni fundido: pendiente del integrador.
- Arrastrar un objeto del catálogo al mapa: `Navegador.arrastrable`, `editor.iniciar_arrastre/soltar_arrastre` (fantasma, encaje, R o rueda giran, soltar sobre ventana cancela). Probado en prueba_creador.

## API pintor de mundos

Herramienta grande para crear mundos: asistente de inicio (tamano 128-1024, forma, nivel del mar, estilo, semilla), y modos Dibujar (tipos de terreno sobre mapa 2D), Esculpir, Texturas (4 capas), Agua (rios, lagos) y Vida (bosque, rocas, aldeas, caminos). Vista mapa / partida / 3D (Tab), deshacer por trazo.

Enganche (desde un boton "Mundo" del creador):

    PintorMundoUI.abrir(raiz_interfaz, datos["mundo"], func(m: Dictionary) -> void:
        # igual que editor.aplicar_generado: reasignar datos["mundo"] = m, mundo.construir(datos, ancho, alto), _post_construir()
        , {"calidad": n})

Senales: aplicado, cerrado, listo_para_pintar. Metodos: pincel_evento, poner_modo, poner_herramienta, poner_vista, deshacer, rehacer, aplicar(salir), cerrar.

Guarda en el dict: terreno (alturas_z estandar + materiales_capas), bosque v3 (mascara por vertice zstd+base64), lagos, dispersion, caminos, objetos, luces, lugares y pintor (v1: tipos, delta, capas, masc).

Archivos nuevos: scripts/mundo/pintor_{tipos,mundo,esculpir,agua,vida,forma}.gd, scripts/ui/creador/pintor_mundo{,_vista2d,_vista3d,_paleta,_asistente}_*.gd (pintor_mundo_ui.gd), scripts/mundo/prueba_pintor.gd + escenas/prueba_pintor.tscn.
Retoques en archivos existentes: terreno.gd (a_dict/cargar de materiales_capas) y vegetacion.gd (mascara v3 compatible con v1/v2).
Mapa 2D (vista2d): lo dibuja la GPU. Un shader canvas_item lee tres texturas de datos (alturas RF, capas RGBA8, árboles R8; `modelo.sucio_alt/capas/masc` dicen cuál subir con `_v2d.actualizar()`) y pinta cada punto con la textura real del material de su capa (agrandada por octavas al alejar para que se vea el grano), mezclada por los pesos de capa (o el automático por pendiente y altura, igual que el shader del terreno 3D), hillshade, agua con profundidad y espuma, línea de costa y bosque como copas. Se renderiza en un SubViewport solo cuando algo cambia. Hierba alta y rocas esparcidas se dibujan como grano en la capa fija. Cámara 2D: zoom al cursor, arrastre central o Espacio, doble clic central centra, F encuadra, suavizado y el mapa nunca sale entero de la pantalla.

Cámara 3D (vista3d): órbita alrededor de un foco SOBRE el terreno, sin roll, pitch 10-85 grados, zoom con la rueda hacia el cursor (límites), central desplaza, WASD relativo a la vista, doble clic central o Alt+doble clic centra, F encuadra todo, suavizado. Si el rayo foco-cámara roza el suelo se sube el ángulo (nunca entra en el terreno). Con la cámara lejos el radio de carga del terreno crece hasta la esquina más lejana.

Rendimiento del pincel (objetivo: un paso < 16 ms de CPU, N95): el pincel ancho se reparte en bandas de ~1800 vértices (`ESC.banda`, z0/z1 en `pintar_tipo/capa/arboles`), el relieve de los tipos se recalcula por bandas con presupuesto (`modelo.procesar(ms)`), las mallas 3D se rehacen por chunks pendientes (`modelo.actualizar_3d`, como mucho 2 chunks o 7 ms por fotograma), el historial se cierra cuando acaba el trabajo pendiente (`cerrar_todo()` antes de guardar o deshacer) y las rocas y la hierba entran en Extras por chunks (`extras.agregar/borrar_en`). La barra de estado enseña `paso: X ms (máx. Y)` y `trazo: Z ms`. `ui.ocupado()` y `await ui.esperar_fin()` para esperar al trabajo pendiente en pruebas.

Hierba alta: arbustos, helechos y flores del paquete más matas propias (`mata_hierba`, dos planos cruzados con la textura de hierba del paquete y viento en el shader, ver extras.gd). Las instancias van en `modelo.disp` (modelo -> x, z, rot en grados, esc, nx, nz) y se guardan en `datos["dispersion"]`.

Prueba: `prueba_pintor.tscn -- --captura --tam=512 --forma= --calidad=` (capturas en /tmp/pm_*.png; incluye cámaras y la regla de la rueda), `-- --formas` para tiempos, `-- --pasos --tam=512|1024` mide el coste de un paso de pincel por herramienta y radio (va en headless), `prueba_hierba.tscn -- --captura` comprueba hierba, rocas y bosque (3D, 2D, guardar y cargar). Medido: mundo 512 en ~1 s, 1024 en ~3 s, ~9 ms por sello de pincel, deshacer ~15 ms, guardar 512 ~0,6 s.

## Reglas de estilo

- Toda ventana nueva DEBE usar `Ventana.crear(id, titulo, contenido, icono)` (barra de título de madera, botones redondos de latón: candado, minimizar, maximizar, cerrar; marco común) y los colores, cajas y botones de `Estilo`. Prohibido: botones planos de Godot, "x" cuadradas, asas propias, `ConfirmationDialog`/`AcceptDialog` (usar `Ventana.confirmar`) y paneles sueltos con marco propio.
- La tira de escenas es la Ventana "Escenas" (`pestanas_mapas.gd` dentro de `Ventana.crear("escenas", ...)`; en el modo construcción es "ed_escenas", añadida con `EditorPanel.agregar_ventana`). Se minimiza, se cierra y se reabre desde la barra de ventanas o el menú Ventanas. `con_grupo=false` en el creador (sin "Activar para el grupo").
- El modo construcción de la partida y `--creador` usan el mismo `EditorPanel` (no hay variante antigua).

## Estado de pruebas (15 dic 2026)

Se ejecutan con xvfb (`xvfb-run -a godot --rendering-driver opengl3 --resolution 1600x900 --quit-after N <escena> -- <args>`) y sin "SCRIPT ERROR" ni "Parse Error" en ninguna. Las interactivas se lanzan con `-- --captura`.

| Prueba | Resultado |
|---|---|
| `godot --headless --import --quit` | OK, 0 errores de script |
| main `--demo` (master), `--demo --jugador`, `--creador`, `--demo --creador` | OK, arrancan sin errores |
| prueba_scroll (`--demo`, `--demo --jugador`, `--demo --creador`) | OK, 0 fallos (espera ahora a que exista mesa/editor; necesita pantalla, no va en headless puro) |
| prueba_creador | OK, 0 fallos (incluye gizmo libre: plano XZ, eje, Ctrl, giro; arrastre real 2D y 3D) |
| prueba_05 (`--demo --prueba05`) | OK, 0 fallos (3 pasadas; "anda al moverse" ya se mira fotograma a fotograma) |
| prueba_pintor (`--captura --tam=512`) | OK, 0 fallos |
| prueba_pestanas | OK |
| prueba_preparacion, prueba_nube, prueba_paquete, prueba_modelos | OK |
| prueba_mesa, prueba_ficha, prueba_criatura_ficha, prueba_inmersivo | OK |
| prueba_dados, prueba_geografia | OK |
| prueba_tiradas (`--tipos=d4,d12,d20,d100`; d6, d6 puntos, d8 y d10 en la pasada anterior) | OK (la tanda completa pasa de 200 s en software) |
| prueba_cielos, prueba_mundo, prueba_terreno, prueba_mundo_enorme (`--captura`) | OK |
| prueba_libreta, prueba_ui, prueba_ventanas (`--captura`) | OK, 0 fallos |

### Pedido del 15 dic, 18:28 (0.6.2)
1. Cielo, clima y tipo de espacio con una opción CLARA y bien visible (botón en la barra del creador y en la del master):
   - ventana "Cielo y clima" con galería de miniaturas de TODOS los cielos (los 12 del paquete + preajustes);
   - climas: despejado, nubes, lluvia, tormenta, nieve, ventisca, niebla, ceniza y arena;
   - tipo de espacio: exterior, interior, cueva o subterráneo, y planos (astral, abismo, feérico);
   - hora del día.
2. Cuadrícula SIEMPRE disponible y visible por defecto en mapas 3D (también terreno grande) para mover personajes.
3. Escenas más claras y visibles: botón "Escenas" destacado. "Nueva escena" con: en blanco, plantilla, desde la biblioteca, importar mapa (.tabmap) y mundo generado.
4. Extensión de mapa: `.tabmap` (no .tabmapa); se siguen leyendo los .tabmapa viejos.
5. Iconos y fichas del mapa con el MISMO diseño: peana, anillo y retrato o figura; los marcadores de sustitución salen del mismo set de iconos. Nada de emblemas tumbados raros (como el del Tabernero).
6. Clic en un enemigo (y en cualquier ficha u objeto): abre su información y se queda abierta. Ahora solo sale mientras se mantiene y desaparece al soltar.
7. La zona de clic de las fichas debe ser del tamaño de la ficha (toda la peana), para cogerlas fácil.
8. Mayús+clic añade o quita fichas de la selección (seleccionar varios jugadores).
9. Mapas grandes: las fichas no se teletransportan al agua; aparecen donde el master quiera (punto de aparición colocable por el master y "traer aquí"); al soltar o mover nunca acaban en el agua salvo que el master lo haga a propósito.

## Huecos del muro: modelos a medida (15 dic 2026)
- `mundo.gd`: `TIPOS_HUECO` (medidas por defecto, forma del recorte rect/arco, modelos, abertura, paso), `spec_hueco(h)`, `tipos_hueco()`, `_ajustar_modelo` (escala por la AABB real del GLB: el modelo llena ancho x alto, apoyado en el suelo del hueco y centrado en el grosor del muro), `_marco_geometrico` (marco a medida si no hay modelo), `alternar_puerta(i)` (la hoja gira 100 grados sobre su bisagra y la colision se apaga; señal `hueco_alternado`). Clic del master con la herramienta seleccionar (mesa.gd, pick "hoja"). La puerta secreta cerrada es muro del mismo material; abierta, un hueco.
- El arco usa `abertura` [0.6587, 0.83]: la parte despejada del GLB `arco_arquitectura_modular_v1` (medida a partir de sus vertices) mide ancho x alto del hueco y el marco de piedra sobresale; el recorte del muro es la misma elipse (arranque de la curva al 60 % del alto).
- Con modelo real: puerta (puerta_madera), puerta_doble (large_castle_door), porton (puerta_de_castillo_v1), reja (puerta_mazmorra), verja (large_iron_gate), arco (arco_arquitectura_modular_v1), ventana y ventana_grande (ventana_piedra). Marco geometrico: rastrillo (reja de barras) y puerta secreta (no dibuja nada).
- MODELO PENDIENTE DE PEDIR A ARMEN: rastrillo (portcullis) de hierro/madera, de unos 2 x 2,5 m, sin pared alrededor. Las puertas dobles y verjas se abren como una sola hoja (el GLB es una pieza); si se quiere que cada hoja gire aparte, pedir las hojas por separado.
- Prueba: `escenas/prueba_huecos.tscn` (capturas en /tmp/huecos_*.png; `-- --sin-modelos` fuerza los marcos geometricos).

### Entrega 0.6.5 (parte 1 del pedido 18:28): hecho
- Barra UNICA arriba (ya no hay barra abajo ni barra de camara suelta). Orden: 6 herramientas (seleccionar, medir, plantillas, dibujar, niebla, enemigo rapido) | botones latón "Escenas" y "Cielo y clima" (solo master) | menus con icono (escena, criaturas, mundo, luz y clima, sonido, dados, sesion, libreta, vista) | botones de ventana con icono (Iniciativa, Bestiario, Cronica, Preparacion, Grupo, Libreta...) y "Mas" desplegable si no caben a 1280x720. El jugador ve un subconjunto. Atajos Mayus+letra se mantienen. Estilo comun en `scripts/ui/estilo_barra.gd`.
- Ventana "Cielo y clima" (`scripts/ui/ventana_cielo.gd`, id "cielo" en partida y "ed_cielo" en el creador): galeria de miniaturas (render una vez + cache), hora, 9 climas (incluye arena), tipos de espacio, niebla. `Ambiente.valores_clima/valores_espacio`, `Editor.aplicar_ambiente(cambios, quitar)` (un paso de deshacer), se sincroniza por `_cambiar_ambiente`.
- Escenas: boton "Escenas" destacado en ambas barras; menu "Nueva escena" (en blanco, plantilla, biblioteca, importar .tabmap, mundo generado) tambien en el "+" de la tira de pestanas.
- Extension `.tabmap` (se sigue leyendo `.tabmapa` y el prefijo de imagenes `tabmapa:`).
- Fichas homogeneas (peana + retrato/figura; sin icono plano tumbado salvo token sin retrato), zona de clic = cilindro de la peana (`FichaMesa.golpe_rayo`), Mayus/Ctrl+clic = seleccion multiple.
- Punto de aparicion (`datos["aparicion"]=[x,y]`, marcador de laton, Mundo > poner/traer aqui), fichas nuevas con `auto_pos`; al soltar o mover se encaja a tierra firme salvo Alt (`Mesa.tierra_cercana`, `Mundo.es_agua`). Al cargar el terreno se recolocan las fichas (`Mesa.recolocar_fichas`).
- Cuadricula 3D mas visible (elevacion 0.07, radio 22 en tercera persona) con interruptor.
- `Ventana.al_cerrar_alguna`: al cerrar cualquier ventana la herramienta vuelve a Seleccionar.
- Pruebas nuevas: `prueba_062` (cuadricula, fichas, hitbox, Mayus, agua, aparicion, .tabmap) y `prueba_062_ui` (`-- --demo [--jugador] [--fotos]`: barra, cielo, nueva escena, clic persistente, cerrar vuelve a Seleccionar, traer al punto). OJO: `--captura` en main lanza su propia secuencia que cierra ventanas; las pruebas nuevas usan `--fotos`.
- Pendiente (2a entrega): vegetacion/rocas seleccionables y "Limpiar zona", materiales de camino solo medievales, Dados/Cronica, Preparacion como Ventana + "Revision de ventanas", ventanas dentro del area util, arrastrar del Bestiario, dados que marcan otro numero, puertas/portones/arco (otro subagente toca mundo.gd).
