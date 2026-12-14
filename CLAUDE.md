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

## 4. Estado actual (fin de la primera sesión)

Repo: `luckicla/Tabernia` (público). Web: https://luckicla.github.io/Tabernia/

```
launcher/   Electron. main.js (ventanas, login Discord, juego, autoactualización), preload.js,
            lib/juego.js (busca releases juego-v*, descarga, instala en userData/juego, arranca con --sesion=),
            renderer/ (index.html, app.js, estilo.css, config.js, img/ con logo, icono y fondos)
juego/      Godot. scripts/sesion.gd (autoload: lee la sesión del launcher, API de Supabase, avatares, renueva token),
            scripts/tiempo_real.gd (Realtime por WebSocket, protocolo Phoenix vsn 1.0.0),
            scripts/tablero.gd (cuadrícula 64 px, fichas con avatar recortado en círculo, arrastrar y encajar, cámara),
            scripts/main.gd (carga escena y miembros, fichas, crónica, dados, chat), arte/fondo_taberna.webp
supabase/   001_base.sql (tablas tab_*, RLS, funciones tab_*). Se aplica solo con scripts/supabase.mjs
web/        página de descarga
arte/prompts/   prompts de ChatGPT, lista_completa.csv (cada pieza con su archivo y su casilla en la hoja)
arte/generado/  todo el arte ya generado en WebP: fondos/ (222 de 250), hojas/ (16 de objetos, 16 de mapa, 8 de iconos;
                cuadrícula 4x4 de 256 px por pieza), interfaz/ (logo, emblema, icono, fondos, texturas, marco)
.github/workflows/  launcher.yml, juego.yml, web.yml, supabase.yml
```

Funciona (compilado y publicado, aún sin probar a fondo por usuarios reales):
- Launcher: entrar con Discord, perfil, campañas (crear, código ABC-123, abrir), amigos por usuario de Discord (solicitudes), presencia (en la taberna / en la mesa), invitaciones con carta para aceptar, descarga e instalación del juego, autoactualización. Logo, icono y fondos ya puestos (v0.1.1).
- Juego: tablero 24x16 con el fondo de la taberna, fichas de los jugadores con su foto de Discord, moverlas en tiempo real (cada uno la suya, el master todas; se guarda la posición), dados d4-d100 y fórmulas, chat.
- Base de datos aplicada. Discord activado en Supabase (a mano, en el panel), URL de vuelta `http://localhost:47821/**` añadida.

Datos de configuración:
- App de Discord "Tabernia": Client ID `1581831463312302082`, redirect `https://lrexctfwxiuebrnzwyha.supabase.co/auth/v1/callback`.
- Secretos del repo: `SUPABASE_PROJECT_REF`, `SUPABASE_ACCESS_TOKEN` (token "Tabernia GitHub": solo el proyecto vesperal-online, Database y Auth config en lectura/escritura; **no** tiene `project_admin_write`, por eso el script no puede tocar la config de Auth y avisa sin fallar), `DISCORD_CLIENT_ID`, `DISCORD_CLIENT_SECRET` (este último ya no vale, se regeneró; no se usa).
- Publicación: subir `launcher/package.json` publica `v<versión>` (es la release "latest": de ahí lee el autoactualizador, proveedor generic). Subir `juego/version.txt` publica `juego-v<versión>` con `make_latest: false` (muy importante, o rompería la autoactualización del launcher). Con guion = beta.

## 5. Cosas a saber (trampas)

- Desde la sesión, el proxy no deja usar la API de secretos ni la de Pages de GitHub, ni GraphQL. `gh run list/view`, `gh workflow run` y `gh api repos/.../releases` sí funcionan.
- Vesperial tiene un trigger en `auth.users` que crea su propio perfil a cada usuario nuevo; los de Tabernia también lo tendrán (inofensivo). El perfil de Tabernia lo crea `tab_asegurar_perfil()` al entrar.
- Windows avisa de que el instalador no es conocido (no está firmado).
- Las hojas de sprites se cortan por la casilla de `lista_completa.csv` (columna `casilla_en_hoja`, de 1 a 16, de izquierda a derecha y de arriba abajo).
- Fondos que faltan por generar (28): 087, 134, 138, 140, 149-172 (ver `trabajos.json` / `lista_completa.csv`). Prompts en `arte/prompts/04_fondos.md`.
- Al crear tokens de Supabase y formularios del panel, el Chrome de Armen autorrellena con datos de vesperal-online: revisa los campos.
- Modelos 3D: si hacen falta (dados, miniaturas), pídeselos a él.

## 6. Siguientes fases (en orden propuesto)

1. Que los amigos prueben el launcher y la mesa; arreglar lo que falle.
2. Interfaz del juego con el arte (marco, pergamino, iconos de las hojas `ui_iconos_*`), tipografías.
3. Hoja de personaje (tabla `tab_personajes`, datos jsonb versionados) en launcher y juego, retrato, ficha del tablero desde el retrato, tarjeta al pasar el ratón.
4. Dados 3D con física (Jolt) y trayectoria compartida.
5. Escenas: crear escena Y×X, elegir fondo del catálogo (`arte/generado/fondos`), subir imagen y calibrar cuadrícula, objetos desde las hojas.
6. Vista de master: iniciativa, enemigos y bestiario SRD, daño y estados, libreta, reglas de la mesa (automático / sugerir / apagado), decisiones de 20 y 1.
7. Editor del mapa del mundo (portar el Atlas de Aventuras a Godot) con caminos de casillas y sellos de `mapa_*`.
8. Importar hoja (PDF, foto, D&D Beyond), perspectivas 3D, efectos, clima, música.
9. Arte pesado fuera del ejecutable: paquete de recursos descargable aparte por el launcher (para que una actualización de código no vuelva a bajar todo el arte).
