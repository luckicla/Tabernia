# Tabernia

Launcher y juego para jugar a rol (D&D) online con los amigos. Hecho por FerenJoy.

Descarga: https://luckicla.github.io/Tabernia/

## Qué hay aquí

- `launcher/`: el launcher (Electron). Entrar con Discord, campañas, amigos, invitaciones, y descargar y actualizar el juego.
- `juego/`: el juego (Godot 4.4, renderizador Compatibility para que vaya en PCs modestos).
- `supabase/`: la base de datos. Usa el mismo proyecto de Supabase que Vesperial; todas las tablas empiezan por `tab_`.
- `web/`: la página de descarga (GitHub Pages).
- `arte/prompts/`: los prompts para hacer las imágenes con ChatGPT.

## Cómo se publica

Todo lo hace GitHub Actions al subir cambios a `main`:

- Launcher: sube la versión en `launcher/package.json`. Sale la release `v<versión>` y los launchers instalados se actualizan solos.
- Juego: sube la versión en `juego/version.txt`. Sale la release `juego-v<versión>` y el launcher la instala al entrar a la mesa. Con guion (`0.2.0-beta.1`) sale como beta.
- Base de datos: cualquier cambio en `supabase/` se aplica solo.
- Web: cualquier cambio en `web/`.

## Configuración (una sola vez)

Secretos del repo (Settings > Secrets and variables > Actions):

| Secreto | De dónde sale |
|---|---|
| `SUPABASE_ACCESS_TOKEN` | https://supabase.com/dashboard/account/tokens |
| `SUPABASE_PROJECT_REF` | la parte `xxxx` de `https://xxxx.supabase.co` (la de Vesperial) |
| `DISCORD_CLIENT_ID` | Discord Developer Portal > tu app > OAuth2 |
| `DISCORD_CLIENT_SECRET` | Discord Developer Portal > tu app > OAuth2 |

En la app de Discord, en OAuth2 > Redirects, añade `https://xxxx.supabase.co/auth/v1/callback` (con tu `xxxx`).
