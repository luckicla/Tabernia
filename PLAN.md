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

## Fases

1. (esta) Mesa 3D con perspectivas, interfaz con el arte, herramientas del master básicas, niebla, iniciativa, enemigos rápidos, PG y estados.
2. Mapa del mundo (portar `luckicla/MapGenerator`) con caminos de casillas; escenas Y×X con fondos del catálogo y objetos de las hojas.
3. Launcher: pantalla de ajustes completa (gráficos, sonido, controles, cuenta, carpeta, beta) que el juego lee por `--ajustes=`; hoja de personaje D&D 2024 por campaña.
4. Bestiario SRD 5.2.1, daño por tipo con resistencias, libreta del master, reglas de la mesa, avisos de 20 y 1.
5. Dados 3D con física, efectos, clima, música.
