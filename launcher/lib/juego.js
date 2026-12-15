'use strict';
// Busca, descarga, instala y arranca el juego (releases juego-v<versión> de luckicla/Tabernia).
const fs = require('fs');
const path = require('path');
const os = require('os');
const { spawn } = require('child_process');
const AdmZip = require('adm-zip');
const crypto = require('crypto');

const REPO = 'luckicla/Tabernia';
const PREFIJO = 'juego-v';
const UA = 'Tabernia-Launcher';

const ARCHIVO = { win32: 'Tabernia-Juego-Windows.zip', linux: 'Tabernia-Juego-Linux.zip' };
const EJECUTABLE = { win32: 'Tabernia.exe', linux: 'Tabernia.x86_64' };

function partes(v) { return String(v).replace(/^v/, '').split(/[.-]/).map((n) => (isNaN(+n) ? 0 : +n)); }
function comparar(a, b) {
  const pa = partes(a), pb = partes(b);
  for (let i = 0; i < Math.max(pa.length, pb.length); i++) {
    if ((pa[i] || 0) !== (pb[i] || 0)) return (pa[i] || 0) > (pb[i] || 0) ? 1 : -1;
  }
  return 0;
}

// carpetaJuego: carpeta elegida por el usuario para instalar el juego ('' = dentro de los datos del launcher).
function crear(carpetaDatos, carpetaJuego) {
  let raiz = carpetaJuego ? path.join(carpetaJuego, 'Tabernia-juego') : path.join(carpetaDatos, 'juego');
  const fichaInstalado = () => path.join(raiz, 'instalado.json');

  function cambiarCarpeta(nueva) {
    raiz = nueva ? path.join(nueva, 'Tabernia-juego') : path.join(carpetaDatos, 'juego');
    return raiz;
  }

  function instalado() {
    try {
      const j = JSON.parse(fs.readFileSync(fichaInstalado(), 'utf8'));
      if (j && j.version && fs.existsSync(path.join(raiz, j.version, EJECUTABLE[process.platform] || ''))) return j;
    } catch (e) { /* no hay juego instalado */ }
    return null;
  }

  async function buscar(beta) {
    const archivo = ARCHIVO[process.platform];
    if (!archivo) return { error: 'sistema_no_soportado' };
    let lista;
    try {
      const r = await fetch(`https://api.github.com/repos/${REPO}/releases?per_page=40`, { headers: { 'User-Agent': UA, Accept: 'application/vnd.github+json' } });
      if (!r.ok) return { error: 'github_' + r.status };
      lista = await r.json();
    } catch (e) { return { error: 'sin_conexion' }; }
    const validas = lista
      .filter((x) => x && !x.draft && typeof x.tag_name === 'string' && x.tag_name.startsWith(PREFIJO) && (beta || !x.prerelease))
      .map((x) => ({ version: x.tag_name.slice(PREFIJO.length), asset: (x.assets || []).find((a) => a.name === archivo), notas: x.body || '' }))
      .filter((x) => x.asset)
      .sort((a, b) => comparar(b.version, a.version));
    if (!validas.length) return { error: 'sin_versiones' };
    const v = validas[0];
    return { version: v.version, url: v.asset.browser_download_url, tam: v.asset.size, notas: v.notas };
  }

  async function instalar(info, progreso) {
    fs.mkdirSync(raiz, { recursive: true });
    const tmp = path.join(os.tmpdir(), `tabernia-${info.version}-${Date.now()}.zip`);
    const r = await fetch(info.url, { headers: { 'User-Agent': UA } });
    if (!r.ok || !r.body) throw new Error('descarga_' + r.status);
    const total = Number(r.headers.get('content-length')) || info.tam || 0;
    const out = fs.createWriteStream(tmp);
    let hecho = 0, ultimo = 0;
    const lector = r.body.getReader();
    for (;;) {
      const { done, value } = await lector.read();
      if (done) break;
      hecho += value.length;
      if (!out.write(Buffer.from(value))) await new Promise((res) => out.once('drain', res));
      const ahora = Date.now();
      if (ahora - ultimo > 200) { ultimo = ahora; progreso(total ? hecho / total : 0); }
    }
    await new Promise((res, rej) => out.end((e) => (e ? rej(e) : res())));
    progreso(1);
    const destino = path.join(raiz, info.version);
    fs.rmSync(destino, { recursive: true, force: true });
    new AdmZip(tmp).extractAllTo(destino, true);
    fs.rmSync(tmp, { force: true });
    const exe = path.join(destino, EJECUTABLE[process.platform]);
    if (!fs.existsSync(exe)) throw new Error('falta_ejecutable');
    if (process.platform !== 'win32') fs.chmodSync(exe, 0o755);
    fs.writeFileSync(fichaInstalado(), JSON.stringify({ version: info.version, fecha: new Date().toISOString() }));
    // borrar versiones viejas
    for (const d of fs.readdirSync(raiz)) {
      const p = path.join(raiz, d);
      if (d !== info.version && fs.statSync(p).isDirectory()) fs.rmSync(p, { recursive: true, force: true });
    }
    return instalado();
  }

  // ---------------------------------------------------------- paquete de recursos 3D (release recursos-v*, aparte del juego)
  const carpetaRecursos = path.join(carpetaDatos, 'recursos');
  const pck = path.join(carpetaRecursos, 'recursos.pck');
  function recursosInstalados() {
    try { return fs.existsSync(pck) ? JSON.parse(fs.readFileSync(path.join(carpetaRecursos, 'instalado.json'), 'utf8')) : null; } catch (e) { return null; }
  }
  async function buscarRecursos() {
    try {
      const r = await fetch(`https://api.github.com/repos/${REPO}/releases?per_page=40`, { headers: { 'User-Agent': UA, Accept: 'application/vnd.github+json' } });
      if (!r.ok) return null;
      const rel = (await r.json()).filter((x) => String(x.tag_name).startsWith('recursos-v') && !x.draft)
        .sort((a, b) => String(b.published_at).localeCompare(String(a.published_at)))[0];
      const a = rel && rel.assets.find((x) => x.name === 'recursos.json');
      if (!a) return null;
      const j = await (await fetch(a.browser_download_url, { headers: { 'User-Agent': UA } })).json();
      return j && j.url && j.version ? j : null;
    } catch (e) { return null; }
  }
  // Descarga reanudable (Range): si se corta, la siguiente vez sigue donde se quedó. El paquete viejo no se toca hasta tener el nuevo entero y verificado.
  async function instalarRecursos(info, progreso) {
    fs.mkdirSync(carpetaRecursos, { recursive: true });
    const tmp = pck + '.descarga';
    const marca = tmp + '.version';
    if (fs.existsSync(tmp) && (!fs.existsSync(marca) || fs.readFileSync(marca, 'utf8') !== String(info.version))) fs.rmSync(tmp, { force: true });
    fs.writeFileSync(marca, String(info.version));
    const total = Number(info.tamano) || 0;
    for (let intento = 0; intento < 6; intento++) {
      const hecho0 = fs.existsSync(tmp) ? fs.statSync(tmp).size : 0;
      if (total && hecho0 >= total) break;
      try {
        const cab = { 'User-Agent': UA };
        if (hecho0 > 0) cab.Range = 'bytes=' + hecho0 + '-';
        const r = await fetch(info.url, { headers: cab });
        if (!r.ok || !r.body) throw new Error('descarga_' + r.status);
        const seguir = hecho0 > 0 && r.status === 206;
        const out = fs.createWriteStream(tmp, { flags: seguir ? 'a' : 'w' });
        let hecho = seguir ? hecho0 : 0, ultimo = 0;
        const lector = r.body.getReader();
        for (;;) {
          const { done, value } = await lector.read();
          if (done) break;
          hecho += value.length;
          if (!out.write(Buffer.from(value))) await new Promise((res) => out.once('drain', res));
          const ahora = Date.now();
          if (ahora - ultimo > 250) { ultimo = ahora; progreso(total ? hecho / total : 0); }
        }
        await new Promise((res, rej) => out.end((e) => (e ? rej(e) : res())));
        if (!total || hecho >= total) break;
      } catch (e) {
        if (intento === 5) throw e;
        await new Promise((res) => setTimeout(res, 2000 * (intento + 1)));
      }
    }
    if (total && fs.statSync(tmp).size !== total) throw new Error('descarga_incompleta');
    if (info.sha256) {
      const h = crypto.createHash('sha256');
      await new Promise((res, rej) => fs.createReadStream(tmp).on('data', (d) => h.update(d)).on('end', res).on('error', rej));
      if (h.digest('hex') !== String(info.sha256).toLowerCase()) { fs.rmSync(tmp, { force: true }); throw new Error('recursos_corruptos'); }
    }
    try { fs.renameSync(tmp, pck); } catch (e) {
      // En Windows el paquete viejo puede estar en uso si el juego sigue abierto.
      throw new Error('cierra_el_juego');
    }
    fs.rmSync(marca, { force: true });
    fs.writeFileSync(path.join(carpetaRecursos, 'instalado.json'), JSON.stringify({ version: info.version, fecha: new Date().toISOString() }));
    progreso(1);
    return recursosInstalados();
  }

  // opciones: { ajustes: ruta del ajustes.json, separar: true para que el juego siga vivo aunque se cierre el launcher }
  function jugar(sesion, alCerrar, opciones) {
    const op = opciones || {};
    const inst = instalado();
    if (!inst) throw new Error('no_instalado');
    const fichaSesion = path.join(carpetaDatos, 'sesion.json');
    if (sesion) fs.writeFileSync(fichaSesion, JSON.stringify(sesion), { mode: 0o600 });
    const exe = path.join(raiz, inst.version, EJECUTABLE[process.platform]);
    const args = sesion ? ['--', '--sesion=' + fichaSesion] : ['--'];
    (op.extra || []).forEach((a) => args.push(a));
    if (op.ajustes) args.push('--ajustes=' + op.ajustes);
    if (fs.existsSync(pck)) args.push('--recursos=' + pck);
    const hijo = spawn(exe, args, { cwd: path.dirname(exe), detached: !!op.separar, stdio: 'ignore' });
    if (op.separar) hijo.unref();
    hijo.on('exit', (code) => {
      try { fs.rmSync(fichaSesion, { force: true }); } catch (e) { /* nada */ }
      alCerrar(code);
    });
    hijo.on('error', () => alCerrar(-1));
    return true;
  }

  // Borra el juego instalado (el siguiente "Entrar a la mesa" lo vuelve a descargar).
  function borrar() {
    fs.rmSync(raiz, { recursive: true, force: true });
  }

  // Descargas a medias que se quedan en la carpeta temporal.
  function cache() {
    const tmp = os.tmpdir();
    let tam = 0;
    const lista = [];
    try {
      for (const f of fs.readdirSync(tmp)) {
        if (/^tabernia-.*\.zip$/.test(f)) {
          const p = path.join(tmp, f);
          try { tam += fs.statSync(p).size; lista.push(p); } catch (e) { /* nada */ }
        }
      }
    } catch (e) { /* nada */ }
    return { tam, lista };
  }
  function borrarCache() {
    const c = cache();
    c.lista.forEach((p) => { try { fs.rmSync(p, { force: true }); } catch (e) { /* nada */ } });
    return c.tam;
  }

  return { recursosInstalados, buscarRecursos, instalarRecursos, instalado, buscar, instalar, jugar, borrar, cache, borrarCache, cambiarCarpeta, raiz: () => raiz };
}

module.exports = { crear, comparar };
