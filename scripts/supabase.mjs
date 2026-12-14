// Aplica los SQL de supabase/ y deja configurado el inicio de sesión con Discord.
// Usa la API de gestión de Supabase, así que no hace falta conexión directa a la base de datos.
// Variables: SUPABASE_ACCESS_TOKEN, SUPABASE_PROJECT_REF y, para Discord, DISCORD_CLIENT_ID y DISCORD_CLIENT_SECRET.
import fs from 'node:fs';
import path from 'node:path';

const TOKEN = process.env.SUPABASE_ACCESS_TOKEN;
const REF = process.env.SUPABASE_PROJECT_REF;
const API = `https://api.supabase.com/v1/projects/${REF}`;
const REDIRECCION = 'http://localhost:47821/**';

if (!TOKEN || !REF) {
  console.error('Faltan SUPABASE_ACCESS_TOKEN o SUPABASE_PROJECT_REF.');
  process.exit(1);
}

async function api(metodo, ruta, cuerpo) {
  const r = await fetch(API + ruta, {
    method: metodo,
    headers: { Authorization: `Bearer ${TOKEN}`, 'Content-Type': 'application/json' },
    body: cuerpo ? JSON.stringify(cuerpo) : undefined,
  });
  const texto = await r.text();
  if (!r.ok) throw new Error(`${metodo} ${ruta}: ${r.status} ${texto.slice(0, 800)}`);
  return texto ? JSON.parse(texto) : null;
}
const sql = (query) => api('POST', '/database/query', { query });

async function migrar() {
  await sql(`create table if not exists public.tab_migraciones (nombre text primary key, aplicada timestamptz not null default now());
             alter table public.tab_migraciones enable row level security;`);
  const hechas = new Set((await sql('select nombre from public.tab_migraciones')).map((f) => f.nombre));
  const dir = path.resolve('supabase');
  const archivos = fs.readdirSync(dir).filter((f) => /^\d+_.+\.sql$/.test(f)).sort();
  for (const f of archivos) {
    if (hechas.has(f)) { console.log(`Ya aplicada: ${f}`); continue; }
    console.log(`Aplicando ${f}...`);
    const contenido = fs.readFileSync(path.join(dir, f), 'utf8');
    await sql(`begin;\n${contenido}\ninsert into public.tab_migraciones (nombre) values ('${f.replace(/'/g, "''")}');\ncommit;`);
    console.log(`Hecha: ${f}`);
  }
}

async function configurarAuth() {
  const actual = await api('GET', '/config/auth');
  const cambios = {};
  const lista = String(actual.uri_allow_list || '').split(',').map((s) => s.trim()).filter(Boolean);
  if (!lista.includes(REDIRECCION)) {
    lista.push(REDIRECCION);
    cambios.uri_allow_list = lista.join(',');
  }
  const id = process.env.DISCORD_CLIENT_ID, secreto = process.env.DISCORD_CLIENT_SECRET;
  if (id && secreto) {
    if (!actual.external_discord_enabled || actual.external_discord_client_id !== id) {
      cambios.external_discord_enabled = true;
      cambios.external_discord_client_id = id;
      cambios.external_discord_secret = secreto;
    }
  } else if (!actual.external_discord_enabled) {
    console.log('Aviso: faltan DISCORD_CLIENT_ID y DISCORD_CLIENT_SECRET; el inicio de sesión con Discord no funcionará todavía.');
  }
  if (Object.keys(cambios).length) {
    await api('PATCH', '/config/auth', cambios);
    console.log('Configuración de inicio de sesión actualizada:', Object.keys(cambios).filter((k) => k !== 'external_discord_secret').join(', '));
  } else {
    console.log('El inicio de sesión ya estaba bien configurado.');
  }
}

await migrar();
try {
  await configurarAuth();
} catch (e) {
  // El token puede no tener permiso para tocar la configuración de Auth: entonces se configura a mano en el panel.
  console.log('Aviso: no he podido revisar la configuración de inicio de sesión (' + String(e.message).slice(0, 160) + ').');
}
console.log('Supabase listo.');
