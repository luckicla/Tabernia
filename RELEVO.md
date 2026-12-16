# Relevo para la siguiente IA (15 dic 2026, 20:00)

Lee en este orden: CLAUDE.md (quién es Armen y cómo trabajar), este archivo (qué falta y cómo hacerlo), PLAN.md (arquitectura y APIs de cada pieza).

## ESTADO (16 dic, 17:45): publicado juego 0.6.12. Lo que sigue manda sobre el resto del archivo

Decisiones de Armen que no se discuten ni se cambian:
- UN solo menú, abajo, de UNA fila, con submenús (`ui/barra_ventanas.gd` = MenuInferior + `ui/fila_menus.gd` = FilaMenus), igual en partida, creador y pintor. Nada de barra arriba ni dos filas.
- Herramientas en su propia Ventana (`Ventana.crear_herramientas`), que se puede pegar arriba arrastrándola al borde, como en Windows.
- Ventanas SIN marco decorado: título, pergamino liso e información. Se estiran por los 4 lados y las 4 esquinas (`Ventana.Borde`), nunca se salen de la pantalla ni se meten bajo el menú (`Ventana.reservar_abajo`).
- Pinceles: clic izquierdo pone, clic derecho quita, y la cámara no se mueve (botón central gira; Mayús + central desplaza). Clic derecho sobre un objeto, luz, muro o puerta en el creador: sus Propiedades.
- Arrastrar una ficha no abre su hoja; un clic limpio, sí. Modo sencillo del master por defecto (`master.modo_sencillo`).
- Categorías de objetos en `comun/categorias.gd` (por reglas de nombre) y `ui/navegador.gd` (árbol, buscador sin tildes, variantes juntas).

Hecho: A1 (la tabla de caras del d6 estaba mal; `prueba_caras`, `prueba_dados_auto`), A2, A3, A4, A7, B11 para objetos y modelos de criatura, B12, foto propia (perfil `retrato`), imagen o modelo 3D de una ficha en partida, escena desde una imagen (`ui/escena_imagen.gd`).
También hecho: A8 (evento "puerta"), B10 (arrastrar del Bestiario, main `_soltar_bestia`), borrar plantillas y dibujos con clic derecho (evento "quitar_marca").
También hecho (0.6.10): A5 y A6.
- `mundo/zonas_libres.gd`: índice de caminos, ríos, lugares, edificios, muros y suelos; lo usan el bosque generado (`vegetacion.gd`) y lo pintado con pincel (`extras.gd`), que no dibuja nada encima. Se actualiza solo (`Mundo._avisar_zonas`).
- Un clic en un árbol o roca lo convierte en objeto normal (`Mundo.planta_en`, `planta_a_objeto`): en el creador con Seleccionar, en partida con Mover/Girar/Escalar (Supr lo borra). Lo quitado se guarda en `bosque["limpio"]` = [[x, z, r]].
- "Limpiar zona" en la ventana Terreno (o clic derecho con el pincel de vegetación): `Mundo.limpiar_zona`.
- Escala: `vegetacion.gd` mide cada modelo (árboles de 4,5 m o más, rocas de 0,7 a 3 m). Los árboles low-poly ya no se mezclan con los demás; los nevados solo cerca de las cumbres.
- Caminos: sin aceras; pavimentos modernos fuera de la lista y cambiados al dibujar (`Recursos.CAMINOS_MODERNOS`). No hizo falta rehacer el paquete de recursos.
- El último cambio del mapa en una racha ya se envía a los jugadores (antes se perdía si iba a menos de 2 s del anterior).
Pruebas: `prueba_bosque` (`--captura`) y `prueba_bosque_partida` (`-- --demo`).
También hecho (0.6.11):
- Clic derecho sobre una ficha (sin arrastrar) abre sus propiedades con cualquier herramienta (`Mesa.ficha_derecho`).
- `ui/encuadre_imagen.gd` (EncuadreImagen): encuadrar antes de poner la imagen de una ficha o la foto propia; también "Pegar" y soltar un archivo encima.
- La imagen no se veía porque `_poner_ficha_datos` pintaba el icono de relleno después de la imagen ya cacheada. Y el evento "ficha" ahora también cambia la imagen a los demás.
- Leer imágenes del usuario SIEMPRE con `Nube.leer_imagen` (por contenido, no por extensión); `Nube.ultimo_error` dice por qué falló una subida.
Hecho (0.6.12): la lava salía blanca (emisión blanca sumada a su textura). Se corrige al cargar en `Recursos.material` y en `preparar.py`; el paquete publicado no se ha rehecho. Prueba: `prueba_lava`.
Visto y sin arreglar: en mapas generados el terreno asoma a veces por encima de los ríos (manchas verdes en el agua).
Falta: A9 (cursor), que el launcher enseñe la foto propia, y las fases C.
La rama `wip-dados` no existe ni hace falta.
Pruebas: `prueba_066` (`-- --demo --fotos`, 1280x720; borra antes user://ventanas.json) cubre casi todo lo anterior.

## 0. Reglas de trabajo que Armen ha dejado claras hoy

- Español siempre, sin emojis.
- **GASTO DE TOKENS**: se enfadó mucho porque tres subagentes trabajaron a la vez más de una hora cada uno. Tareas CORTAS, de una en una, y publicar en cuanto funcionen. Nada de lotes de 9 puntos, ni de más de un subagente largo a la vez. Si usas un subagente, con un límite de tiempo (20-40 min) y archivos acotados.
- **REUTILIZA lo que ya existe** antes de escribir código nuevo. Ejemplo que dio él: arrastrar enemigos desde el Bestiario ya existe para los objetos del creador (arrastrar desde el catálogo al mapa); hay que usar ese mismo mecanismo.
- Todo con el MISMO estilo: cada panel es una `Ventana` (scripts/ui/ventana.gd) con `Estilo`; nada de botones planos de Godot, ni "x" cuadradas, ni barras de arrastre propias. Interfaz antigua estilo WoW.
- Nada de arte dibujado por código: si falta una imagen o un modelo, se le pasa un prompt (estilo en arte/prompts/00_estilos.txt).
- Rendimiento: 30 FPS en un Intel N95 con 4 GB (ver CLAUDE.md).

## 1. Cómo publicar (sin tocar el PC de Armen)

- Repo `luckicla/Tabernia` en /home/claude/tabernia. Commit como `Claude <noreply@anthropic.com>`; push con `git -c push.negotiate=true push -q origin HEAD:main`.
- Juego: subir `juego/version.txt` publica `juego-v*` (workflow juego.yml: importa, comprueba errores de script y exporta Windows y Linux). Launcher: subir la versión de `launcher/package.json`. Paquete de recursos: `gh workflow run recursos.yml` (solo si cambian materiales, modelos o seleccion.json).
- Comprobar el resultado: `gh run list -L 2`.
- Si hay cambios de varias tareas en el árbol, publica una por una con un worktree limpio: `git worktree add /tmp/wt HEAD`, copia solo los archivos de esa tarea, prueba allí, commit y push, y luego en el repo principal `git fetch && git reset --mixed origin/main` (NUNCA `--hard` con trabajo pendiente).
- Versiones publicadas hoy: juego 0.6.1 a 0.6.5, launcher 0.4.4, paquete de recursos de 1,47 GB.
- Icono: `juego/icono.ico` va en `config/windows_native_icon` y en `application/icon` del preset de Windows (Godot 4.4 lo incrusta sin rcedit).

## 2. Cómo probar sin compilar

- Godot 4.4.1 en /usr/local/bin/godot. Si no está, descárgalo de las releases de GitHub (Godot_v4.4.1-stable_linux.x86_64.zip).
- Importar y buscar errores: `cd juego && godot --headless --import --quit 2>&1 | grep -E "SCRIPT ERROR|Parse Error"`.
- Arrancar: `godot --headless --quit-after 400 -- --demo` (o `--demo --jugador`, `--creador`).
- Pruebas con pantalla: `xvfb-run -a -s "-screen 0 1280x760x24" godot --path . --rendering-driver opengl3 --audio-driver Dummy res://escenas/<prueba>.tscn -- <args>`. Las capturas van a /tmp y hay que mirarlas.
- Pruebas que existen (tabla completa en PLAN.md, "Estado de pruebas"): prueba_062 y prueba_062_ui (`-- --demo [--jugador]`, usan `--fotos`, no `--captura`), prueba_huecos (`-- --sin-modelos` para los marcos), prueba_cursor (headless), prueba_pintor (`--captura --tam=512`), prueba_hierba, prueba_creador, prueba_scroll, prueba_05, prueba_ui, prueba_ventanas, prueba_libreta, prueba_dados y prueba_tiradas.
- La máquina tiene 2 núcleos: las pruebas tardan. Lánzalas en segundo plano y mira el resultado después; no esperes mirando.

## 3. Lo que falta, por orden (cada punto es una entrega corta)

### A. Arreglos pendientes (bugs que ha visto Armen)
1. **Dados que marcan otro número**: el dado queda con un 6 arriba y el resultado dice otra cosa. Hay trabajo a medias en la rama `wip-dados` (lanzador.gd, datos/caras_dados.json, pruebas prueba_caras.gd y prueba_dados_auto.gd, herramientas/dados/hoja_caras.py). Plan: comprobar caras_dados.json cara a cara con capturas, leer la cara de arriba con la base global del dado, fijar el resultado solo cuando el dado esté de verdad quieto y volver a leerlo si se mueve. Objetivo: 200 tiradas por tipo con 0 fallos. Archivos: solo scripts/dados/.
2. **Ventanas que se salen de la pantalla** (captura: la ficha de la Araña más alta que la pantalla, la Crónica cortada por la derecha). En ventana.gd:
   - recolocar y encoger dentro del área útil (pantalla menos la barra superior) al abrir, mover, redimensionar, cambiar la resolución y cargar ventanas.json;
   - el contenido largo, con scroll dentro;
   - las ventanas nuevas, en cascada en un hueco libre;
   - maximizar, dentro del área útil;
   - prueba que abra todas las ventanas a 1280x720.
3. **Fondo gris plano** en las pestañas Resumen, Acciones, Rasgos y Notas de la ficha de criatura: pergamino de Estilo y pestañas de estilo antiguo.
4. **Preparación** no tiene minimizar, maximizar ni cerrar: convertirla en una Ventana estándar. Revisar sistemáticamente todos los paneles que no sean Ventana (lista "Revisión de ventanas" en PLAN.md) y añadir una prueba que falle si aparece un panel suelto.
5. **Vegetación y rocas generadas**:
   - seleccionables y movibles por el master (un pino roto no se podía mover);
   - pincel "Limpiar zona";
   - nunca árboles ni rocas sobre caminos, ríos o pueblos;
   - arreglar la escala de árboles y rocas.
6. **Caminos**: quitar los materiales de asfalto modernos, dejar solo los medievales (tierra, empedrado, losas, grava), un material por camino y migrar los caminos viejos. Toca seleccion.json, así que después hay que rehacer el paquete de recursos.
7. **Crónica legible**: tinta oscura sobre pergamino y números de tiradas en color. **Dados**: botones más grandes y un desplegable de material.
8. **Puertas**: sincronizar con los jugadores el abrir y cerrar (señal `Mundo.hueco_alternado`, sin conectar en main.gd; mandarla por el canal y guardarla en datos).
9. **Cursor**: si algún Control a pantalla completa tapa la vista 3D o el plano 2D, marcarlo con `set_meta("vista", true)` para que sobre él salga el cursor de la herramienta (API en PLAN.md, "API cursores"). Comprobar en el creador y en la partida.

### B. Cosas nuevas pedidas
10. **Arrastrar enemigos desde el Bestiario** a la mesa, REUTILIZANDO el arrastre de objetos del creador (catálogo al mapa, con vista previa fantasma):
    - al soltar, la criatura va a esa casilla, a la altura del terreno y nunca al agua;
    - Mayús al soltar pone otra copia;
    - si se suelta fuera del mapa, no se coloca nada;
    - el clic y el botón de añadir siguen como ahora.
11. **Categorías para TODO lo que se puede colocar** (objetos, enemigos o criaturas, huecos y arquitectura, luces, plantillas, fondos, materiales):
    - un mismo navegador por categorías y subcategorías con buscador en el creador, el Bestiario y la barra del master;
    - por ejemplo: Mobiliario > Taberna, Iluminación, Naturaleza > Árboles y Rocas, Arquitectura > Puertas y Ventanas, Criaturas > Bestias, No muertos y Humanoides (por tipo de criatura), Tesoros, Mazmorra...;
    - las categorías salen de los json de catálogo existentes (Catalogo, Recursos, criaturas) con un mapa de categorías, sin duplicar datos;
    - el mismo arrastre al mapa para todo.
12. **Barra superior**: Armen dijo que casi todas las herramientas de antes eran inútiles. En la 0.6.5 quedan seis: seleccionar, medir, plantillas, dibujar, niebla y enemigo rápido. Después van los menús y las ventanas con icono. Confírmalo con él con una captura y quita lo que siga sin hacer nada.

### C. Fases grandes que siguen (detalle en PLAN.md)
13. Hoja de personaje de D&D 2024 (diseño propio, todos los campos), retrato y standee, un personaje por campaña o importado de otra.
14. Reglas opcionales (Automático, Sugerir o Apagado), avisos de crítico o pifia y reglas de la casa.
15. Importar hojas de personaje: PDF rellenable, foto (OCR) y D&D Beyond.
16. Interfaz del master con una prueba automática de cada herramienta.

### D. Arte y modelos que hay que pedir a Armen (con prompt)
- Las dos hojas de interfaz estilo WoW antiguo: botones de ventana pequeños, botones y marcos nine-patch. El código ya carga automáticamente lo que haya en `juego/arte/ui/barra/` (PLAN.md, "Arte pendiente: barra").
- Modelo 3D de un **rastrillo** (portcullis) de unos 2 x 2,5 m, sin pared alrededor.
- Si se quiere que cada hoja de las puertas dobles y las verjas gire por separado, las hojas por separado.
- Los 28 fondos que faltan: 087, 134, 138, 140 y 149-172 (arte/prompts/04_fondos.md).

## 4. Dónde está cada cosa (resumen; detalle en PLAN.md)
- `juego/scripts/main.gd`: el orquestador.
- `mesa/`: mesa 3D, fichas (`ficha.gd`, `golpe_rayo`), cuadrícula, cámaras y niebla.
- `mundo/`: mundo.gd (suelos, muros, huecos, caminos, objetos, luces, ambiente, `altura_en`, `es_agua`), editor.gd, terreno, generador y pintor_* (pintor de mundos).
- `dados/`: lanzador y lectura de caras.
- `ui/`:
  - ventana.gd (todas las ventanas, `al_cerrar_alguna`);
  - estilo_barra.gd y barra_master.gd (la barra superior única);
  - ventana_cielo.gd;
  - bestiario y criaturas;
  - preparación, crónica, iniciativa y libreta;
  - creador/ (v_clasico, v_props, barra_creador, extras, pintor_mundo_ui, vistas 2D y 3D).
- Autoloads: Sesion, Ajustes, Estilo, Catalogo, Sonido, Recursos (el paquete .pck), Cursor (scripts/cursor.gd, el cursor calculado en cada fotograma).
- Launcher (Electron): `launcher/` (renderer/app.js, lib/juego.js con la descarga reanudable del paquete).
- Supabase: `supabase/` con las migraciones 001-007; las aplica un workflow al hacer push.
- Arte: `arte/prompts` (prompts para ChatGPT) y `arte/generado` (ChatGPT, ASTRA, cursores, dados). Blender: `arte/fuente/Tabernia.blend`.
