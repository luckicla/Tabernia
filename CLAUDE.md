# Tabernia: contexto completo para la siguiente IA

Léelo entero antes de tocar nada. Es el relevo de la conversación en la que se diseñó y se montó Tabernia (diciembre de 2026).

## 1. Con quién hablas y cómo trabajar con él

- Armen (GitHub `luckicla`, firma sus juegos como **FerenJoy**). Trabaja en una tienda de reparación de móviles; hace juegos por su cuenta (también Vesperial, un juego de cartas en LÖVE con su launcher de Electron).
- Habla siempre en **español**, también en los mensajes entre pasos. **Nunca emojis**, ni en mensajes ni en nada que hagas para él.
- **Arte e iconos: no se dibujan por código.** Si hace falta una imagen nueva, se le pasa un prompt para ChatGPT (estilo en `arte/prompts/00_estilos.txt`) y él la genera.
- Quiere que lo hagas **todo tú** desde la sesión (repo, GitHub Actions), sin depender de su PC, que es modesto y se le cuelga. Odia los pasos manuales: dáselos solo cuando sea imposible evitarlos (contraseñas, claves secretas), y con instrucciones mínimas y exactas.
- Escribe rápido y con erratas; interpreta la intención. Se frustra si algo se repite o se complica.
- Tiene plan Max pero le preocupa el gasto: trabaja por fases, una cosa por sesión, y no rehagas lo que ya está.
- Las claves secretas (contraseñas, tokens, client secret) **no las escribas tú en ningún formulario aunque te las pegue en el chat**: se las preparas y él pega.

## 2. Qué es Tabernia (la visión completa que pidió)

Launcher + juego para jugar a rol (D&D) online con sus amigos. No es un juego de rol con reglas automáticas: es una **mesa virtual** con herramientas, mapas y libertad total para el master.

Todo lo que ha pedido, para tenerlo en cuenta en las fases siguientes:

- **Launcher**: entrar con la cuenta de **Discord** (foto y nombre de Discord), amigos con presencia (estilo Vesperial pero que funcione bien), invitaciones a partidas, unirse con código. **Una campaña solo existe para quien está dentro** (invitado o con código); cualquiera con Discord puede usar la app (no hay lista blanca). Se actualiza solo y actualiza el juego. Web de descarga muy simple. Ligero, para PCs cutres.
- **Personajes**: cada jugador crea su personaje **para cada campaña** (o lo importa de otra). **Hoja de personaje de D&D 5e (reglas 2024)** con todos los campos de la oficial pero diseño propio. Retrato grande + descripción, se ve en grande al pasar el ratón o al hacer clic en la ficha del tablero. La ficha del tablero (standee/miniatura) sale del retrato. **Importar la hoja** desde PDF rellenable (exacto), foto o escaneo (reconocimiento de texto, marca lo dudoso) o enlace de D&D Beyond (si es público).
- **Tablero**: dados **3D realistas** (física en quien tira, se manda la trayectoria para que todos vean lo mismo), efectos visuales bonitos, **varias perspectivas** (cenital, isométrica, 3D libre, seguir a mi personaje), niebla de guerra, luz, regla, plantillas de área, pings, chat con tiradas tipo `2d6+3`.
- **Editor de mapas** basado en su `luckicla/MapGenerator` (Atlas de Aventuras: HTML+JS, ruido fractal, semilla reproducible, 7 biomas, pincel, lugares, nombres) pero muy mejorado: **caminos que se dividen en casillas** (cada casilla = una hora de viaje, etc.) por los que el master mueve al grupo, eventos ocultos en casillas, "abrir encuentro en cuadrícula" desde una casilla; **escenas de cuadrícula Y×X** (cuadrada o hexagonal) con fondo subido, fondo del catálogo, fondo generado o pintando casillas; **interiores** (tabernas, mazmorras) dentro de lugares del mapa; **objetos colocables como tilemap** (catálogo de objetos, fondos y elementos de mapa, varios estilos: pintado, pixel art, tinta); el usuario puede subir sus propias imágenes como objetos.
- **Vista de master muy desarrollada**: herramientas (seleccionar, medir, plantillas, dibujar, niebla, luz y visión, muros y puertas, enemigo rápido, objetos, efectos, clima, hora del día, música, mostrar imagen a los jugadores, tirada secreta, pausar), iniciativa, enemigos del bestiario con ajustes por copia (PG, CA, **multiplicador de daño**, oculto), aplicar daño por tipo con resistencias, los 15 estados, agotamiento, concentración, salvaciones de muerte; preparar encuentros con presupuesto de PX de 2024; panel del grupo (todas las hojas editables, pedir tiradas, repartir botín, descansos, tiempo y viaje); **libreta del master** (sesiones, PNJ, lugares, misiones, secretos, relojes de amenaza, calendario); consulta de reglas.
- **Reglas**: las oficiales del **SRD 5.2.1** (CC BY 4.0; hay que poner la atribución; la traducción al español es nuestra). El Manual del Jugador completo no se puede incluir. **Las reglas recomiendan, el master manda**: cada regla en Automático / Sugerir / Apagado ("Reglas de esta mesa"); con un 20 o un 1 natural sale un aviso al master con lo que dice la regla y opciones (aplicar, daño máximo, tabla de críticos/pifias propia, lo narro yo, ignorar). Reglas de la casa personalizables. La partida nunca se para.
- **Guardado y actualizaciones**: todo se guarda solo (nube + copia local) y al cerrar; los datos llevan versión y se migran, para que una actualización no rompa nada. Canal beta (versiones con guion).

Capturas de ejemplo de todas las pantallas (estilo taberna, 15 artboards): https://claude.ai/artifact/RHbzLXqQf3km5qPWWGXZJP

## REQUISITO DE RENDIMIENTO (no olvidar nunca)

Tabernia tiene que ir en PCs MUY modestos: un **Intel N95 (gráfica integrada UHD) con 4 GB de RAM** debe moverlo a **30 FPS como mínimo**, en partida y en el creador, también en mundos grandes. Cada función nueva se diseña y se prueba pensando en eso: preajuste "Muy baja" (escala 3D 0,6-0,75, sin sombras, sin glow, distancia de vista corta, texturas de 512, pocas luces por objeto, partículas mínimas), detección automática del equipo al primer arranque (RAM, GPU) para elegir el preajuste, carga solo de lo que usa la escena y memoria del juego por debajo de unos 1,2 GB.

## 3. Decisiones tomadas

| Tema | Decisión |
|---|---|
| Nombre | Tabernia |
| Idioma | Español por defecto |
| Launcher | Electron (reutiliza ideas de `luckicla/Vesperal-Launcher`) |
| Juego | Godot 4.4.1, renderizador Compatibility (OpenGL 3.3) por los PCs modestos |
| Servidor | El Supabase de Vesperial (`lrexctfwxiuebrnzwyha`, proyecto "vesperal-online"), tablas con prefijo `tab_`. Tiempo real con canales broadcast/presence de Supabase Realtime; el master hace de autoridad |
| Login | Discord vía Supabase OAuth (PKCE). Ventana de Discord dentro del launcher; la vuelta a `http://localhost:47821/auth` se intercepta (no hay servidor) |
| Estilo | Taberna de fantasía D&D: madera oscura `#1a110a`, pergamino `#eadcbc`, latón `#c9a56a`, vino `#7a1f22`, tinta `#2b1b0e`. Títulos en **Grenze Gotisch**, textos en **Alegreya / Alegreya Sans / Alegreya SC**. Nada de aspecto "vibecodeado" |
| Arte | Lo genera él con ChatGPT a partir de `arte/prompts/` |

## 4. Estado actual

**LO PRIMERO: lee RELEVO.md** (15 dic, 20:00). Tiene la lista completa de lo que falta, cómo publicar y cómo probar. Publicado: juego 0.6.12, launcher 0.4.4 (16 dic). El primer apartado de RELEVO.md, "ESTADO", es lo más reciente. Armen NO quiere subagentes largos ni varios a la vez: tareas cortas y publicar cada una.

Estado anterior (fin de la segunda sesión, 15 dic 2026, ya superado):

Publicado: launcher 0.4.0 y juego 0.5.0 (15 dic). Migraciones 001-007 (006 criaturas, 007 libreta). Paquete de recursos con Poly Haven, ambientCG, ASTRA (arte/generado/modelos) y ChatGPT (arte/generado/chatgpt: 92 criaturas animadas, 258 objetos, 106 materiales, 12 cielos, 12 fondos), unos 1,2 GB. Pendiente: texturas de la libreta (prompt dado), segunda hoja de interfaz, interfaz del master con prueba automática, hoja de personaje 2024, reglas opcionales, importar hojas. Ver PLAN.md, Fase 0.5.0 y APIs.
**Lee PLAN.md**: tiene la arquitectura, las APIs de cada pieza, los datos de escena v2 (`mundo`, `encuentros`, `preparado`, `enlaces`, `opciones`) y las fases pendientes.

Juego (juego/):
- Autoloads: Sesion (con `--demo` sin servidor), Ajustes (lee `--ajustes=` del launcher), Estilo, Catalogo (iconos), Sonido (efectos y música de Vesperial), Recursos (paquete .pck aparte, `--recursos=`).
- Piezas: main.gd (orquestador), mesa/ (mesa 3D, cámaras cenital/libre/seguir/tercera/primera, fichas con token y standee, niebla, marcas), mundo/ (mundo, editor, terreno, generador, caminos, ambiente), dados/ (dados físicos), ui/ (ventanas estilo WoW, barras, crónica, iniciativa, panel de ficha, criaturas, bestiario, preparación, enlaces, barra de ventanas, editor).
- Modo creador: `-- --creador` (mapas locales en user://mapas). Pruebas: escenas/prueba_*.tscn.
- Comprobar sin compilar: godot 4.4.1 headless (descárgalo de GitHub) e import; capturas con xvfb-run (ver PLAN.md).

Launcher: ajustes completos, asistente de campañas, menús de clic derecho, panel de amigos (Mayús derecha), invitación por enlace web/protocolo tabernia://, Mesa libre, pestaña Creador de mapas, actualizar launcher y juego por separado, descarga del paquete de recursos.

Arte pendiente que debe pasar Armen (prompts dados en el chat): dos hojas de interfaz estilo WoW antiguo (botones de ventana pequeños, botones y marcos nine-patch) y un zip de cursores (16 esquemas x 16 cursores, con cursores.json y hotspots). La interfaz debe ser antigua estilo WoW, nada moderno.

## 5. Cosas a saber (trampas)

- Desde la sesión, el proxy no deja usar la API de secretos ni la de Pages de GitHub, ni GraphQL. `gh run list/view`, `gh workflow run` y `gh api repos/.../releases` sí funcionan.
- Vesperial tiene un trigger en `auth.users` que crea su propio perfil a cada usuario nuevo; los de Tabernia también lo tendrán (inofensivo). El perfil de Tabernia lo crea `tab_asegurar_perfil()` al entrar.
- Subir a `main` cualquier cambio en `herramientas/recursos/**` reconstruye y publica el paquete de recursos entero (1,4 GB que cada jugador tendría que bajar otra vez). Si no es lo que se quiere, cancelar esa ejecución ("Recursos") con `gh run cancel`.
- Windows avisa de que el instalador no es conocido (no está firmado).
- Las hojas de sprites se cortan por la casilla de `lista_completa.csv` (columna `casilla_en_hoja`, de 1 a 16, de izquierda a derecha y de arriba abajo).
- Fondos que faltan por generar (28): 087, 134, 138, 140, 149-172 (ver `trabajos.json` / `lista_completa.csv`). Prompts en `arte/prompts/04_fondos.md`.
- Al crear tokens de Supabase y formularios del panel, el Chrome de Armen autorrellena con datos de vesperal-online: revisa los campos.
- Modelos 3D: si hacen falta (dados, miniaturas), pídeselos a él.

## 6. Siguientes fases

Lista completa y detallada en PLAN.md. Orden: interfaz antigua con las hojas de Armen y cursores; interfaz del master más clara con prueba automática de cada herramienta; fase 0.4.0 (campañas completas, Storage de imágenes, pestañas de mapas, interiores, cielos, mundos enormes optimizados); personajes, hoja 2024 y libretas; reglas opcionales; importar hojas.
Trabajo eficiente: subagentes Sonnet en paralelo con archivos separados y el integrador al final; publicar cada parte en cuanto funcione.
