'use strict';
// Proceso principal del launcher de Tabernia.
const { app, BrowserWindow, ipcMain, shell, session, clipboard, dialog, Tray, Menu, nativeImage, net } = require('electron');
const path = require('path');
const fs = require('fs');
const juegoLib = require('./lib/juego');
const ajustesLib = require('./lib/ajustes');

const PUERTO_AUTH = 47821;
const PROTOCOLO = 'tabernia';
const ICONO = path.join(__dirname, 'renderer', 'img', 'icono.png');
let ventana = null;
let juego = null;
let aj = null;
let bandeja = null;
let jugando = false;
let saliendo = false;
let rendererListo = false;
let invitacionPendiente = null;

// ---------------------------------------------------------------- protocolo tabernia://invitar?de=<usuario>&c=<código>
try {
  if (process.defaultApp) {
    if (process.argv.length >= 2) app.setAsDefaultProtocolClient(PROTOCOLO, process.execPath, [path.resolve(process.argv[1])]);
  } else {
    app.setAsDefaultProtocolClient(PROTOCOLO);
  }
} catch (e) { /* sin permisos para registrarlo: el launcher sigue funcionando */ }

// Devuelve { de, c } si el enlace es una invitación válida; nunca fía de lo que llega.
function leerEnlace(texto) {
  if (typeof texto !== 'string' || !texto.toLowerCase().startsWith(PROTOCOLO + '://')) return null;
  try {
    const u = new URL(texto);
    if (u.hostname.toLowerCase() !== 'invitar') return null;
    const de = (u.searchParams.get('de') || '').trim();
    const c = (u.searchParams.get('c') || '').trim().toUpperCase();
    if (!/^[\w.\-]{2,40}$/.test(de)) return null;
    return { de, c: /^[A-Z0-9\-]{3,10}$/.test(c) ? c : '' };
  } catch (e) { return null; }
}

function recibirEnlace(texto) {
  const inv = leerEnlace(texto);
  if (!inv) return;
  if (rendererListo) enviar('proto:invitacion', inv);
  else invitacionPendiente = inv;
  mostrarVentana();
}

function mostrarVentana() {
  if (!ventana || ventana.isDestroyed()) return;
  if (ventana.isMinimized()) ventana.restore();
  ventana.show();
  ventana.focus();
}

if (!app.requestSingleInstanceLock()) {
  app.quit();
}
app.on('second-instance', (_e, argv) => {
  const enlace = (argv || []).find((a) => typeof a === 'string' && a.toLowerCase().startsWith(PROTOCOLO + '://'));
  if (enlace) recibirEnlace(enlace); else if (!jugando) mostrarVentana();
});
app.on('open-url', (e, url) => { e.preventDefault(); recibirEnlace(url); });

// ---------------------------------------------------------------- ventana
function crearVentana() {
  ventana = new BrowserWindow({
    width: 1280,
    height: 760,
    minWidth: 1000,
    minHeight: 640,
    backgroundColor: '#1a110a',
    title: 'Tabernia',
    icon: ICONO,
    autoHideMenuBar: true,
    show: false,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
    },
  });
  ventana.once('ready-to-show', () => {
    if (process.argv.includes('--oculto')) {
      if (!aj.datos().launcher.minimizar_a_bandeja) ventana.showInactive(), ventana.minimize();
    } else ventana.show();
  });
  ventana.webContents.on('did-finish-load', () => aplicarZoom());
  ventana.loadFile(path.join(__dirname, 'renderer', 'index.html'));
  // los enlaces externos se abren en el navegador
  ventana.webContents.setWindowOpenHandler(({ url }) => {
    if (/^https:\/\//.test(url)) shell.openExternal(url);
    return { action: 'deny' };
  });
  ventana.webContents.on('will-navigate', (e, url) => { if (!String(url).startsWith('file://')) e.preventDefault(); });
  ventana.on('minimize', (e) => {
    if (aj.datos().launcher.minimizar_a_bandeja && bandeja) { e.preventDefault(); ventana.hide(); }
  });
}

const enviar = (canal, datos) => { if (ventana && !ventana.isDestroyed()) ventana.webContents.send(canal, datos); };

// ---------------------------------------------------------------- ajustes que se aplican en el momento
function aplicarZoom() {
  if (!ventana || ventana.isDestroyed()) return;
  ventana.webContents.setZoomFactor(aj.datos().graficos.escala_ui / 100);
}

function aplicarBandeja() {
  const quiere = aj.datos().launcher.minimizar_a_bandeja;
  if (quiere && !bandeja) {
    try {
      const img = nativeImage.createFromPath(ICONO).resize({ width: 24, height: 24 });
      bandeja = new Tray(img);
      bandeja.setToolTip('Tabernia');
      bandeja.setContextMenu(Menu.buildFromTemplate([
        { label: 'Abrir Tabernia', click: () => mostrarVentana() },
        { type: 'separator' },
        { label: 'Salir', click: () => { saliendo = true; app.quit(); } },
      ]));
      bandeja.on('click', () => mostrarVentana());
    } catch (e) { bandeja = null; }
  } else if (!quiere && bandeja) {
    bandeja.destroy();
    bandeja = null;
  }
}

function aplicarInicio() {
  if (!app.isPackaged || process.platform === 'linux') return;
  try { app.setLoginItemSettings({ openAtLogin: aj.datos().launcher.arrancar_con_windows, args: ['--oculto'] }); } catch (e) { /* nada */ }
}

function aplicarTodo() {
  aplicarZoom();
  aplicarBandeja();
  aplicarInicio();
  enviar('ajustes:cambio', aj.datos());
}

ipcMain.handle('ajustes:leer', () => aj.datos());
ipcMain.handle('ajustes:guardar', (_e, parcial) => {
  const antes = aj.datos().juego.carpeta;
  aj.guardar(parcial);
  if (aj.datos().juego.carpeta !== antes) juego.cambiarCarpeta(aj.datos().juego.carpeta);
  aplicarTodo();
  return aj.datos();
});
ipcMain.handle('ajustes:restablecer', (_e, seccion) => {
  aj.restablecer(typeof seccion === 'string' ? seccion : null);
  juego.cambiarCarpeta(aj.datos().juego.carpeta);
  aplicarTodo();
  return aj.datos();
});
ipcMain.handle('ajustes:ruta', () => aj.ruta);

// ---------------------------------------------------------------- inicio de sesión con Discord
// Abre la página de Discord en una ventana del launcher y se queda con la redirección a localhost (no hay servidor:
// se intercepta antes de que salga la petición).
ipcMain.handle('auth:discord', (_e, url) => new Promise((resolver) => {
  if (typeof url !== 'string' || !url.startsWith('https://')) return resolver(null);
  const ses = session.fromPartition('persist:discord');
  const win = new BrowserWindow({
    parent: ventana, modal: true, width: 520, height: 780, autoHideMenuBar: true, backgroundColor: '#313338',
    title: 'Entrar con Discord', webPreferences: { session: ses, contextIsolation: true, nodeIntegration: false },
  });
  let hecho = false;
  const terminar = (valor) => {
    if (hecho) return;
    hecho = true;
    ses.webRequest.onBeforeRequest(null);
    resolver(valor);
    if (!win.isDestroyed()) win.close();
  };
  ses.webRequest.onBeforeRequest({ urls: [`http://localhost:${PUERTO_AUTH}/*`, `http://127.0.0.1:${PUERTO_AUTH}/*`] }, (det, cb) => {
    cb({ cancel: true });
    terminar(det.url);
  });
  win.on('closed', () => terminar(null));
  win.loadURL(url);
}));

// ---------------------------------------------------------------- juego
ipcMain.handle('juego:estado', () => ({ instalado: juego.instalado(), jugando, plataforma: process.platform, carpeta: juego.raiz(), cache: juego.cache().tam }));
ipcMain.handle('juego:buscar', (_e, beta) => juego.buscar(!!beta));
ipcMain.handle('juego:instalar', async (_e, info) => {
  try {
    const r = await juego.instalar(info, (p) => enviar('juego:progreso', p));
    return { ok: true, instalado: r };
  } catch (e) {
    return { ok: false, error: e.message };
  }
});
ipcMain.handle('juego:jugar', (_e, sesion, extra) => {
  if (jugando) return { ok: false, error: 'ya_jugando' };
  try {
    const separar = aj.datos().launcher.cerrar_al_jugar;
    juego.jugar(sesion, (codigo) => {
      jugando = false;
      if (saliendo) return;
      mostrarVentana();
      enviar('juego:cerrado', codigo);
    }, { ajustes: aj.ruta, separar, extra: (Array.isArray(extra) ? extra : []).filter((a) => ['--demo', '--creador', '--jugador'].includes(a)) });
    jugando = true;
    if (ventana) ventana.hide();
    if (separar) setTimeout(() => { if (jugando) { saliendo = true; app.quit(); } }, 1500);
    return { ok: true };
  } catch (e) {
    return { ok: false, error: e.message };
  }
});
// Paquete de recursos 3D: se baja una vez (y al cambiar de versión) antes de abrir el juego. Si falla, el juego abre igual.
ipcMain.handle('recursos:asegurar', async () => {
  try {
    const inst = juego.recursosInstalados();
    const info = await juego.buscarRecursos();
    if (!info || (inst && inst.version === info.version)) return { ok: true, version: inst && inst.version };
    enviar('juego:progreso', { fase: 'recursos', progreso: 0 });
    const r = await juego.instalarRecursos(info, (p) => enviar('juego:progreso', { fase: 'recursos', progreso: p }));
    return { ok: true, version: r && r.version, nueva: true };
  } catch (e) { return { ok: false, error: e.message }; }
});
ipcMain.handle('juego:reinstalar', () => {
  if (jugando) return { ok: false, error: 'ya_jugando' };
  try { juego.borrar(); return { ok: true }; } catch (e) { return { ok: false, error: e.message }; }
});
ipcMain.handle('juego:elegir_carpeta', async () => {
  const r = await dialog.showOpenDialog(ventana, { title: 'Carpeta donde instalar el juego', properties: ['openDirectory', 'createDirectory'] });
  if (r.canceled || !r.filePaths[0]) return null;
  const dir = r.filePaths[0];
  try { fs.accessSync(dir, fs.constants.W_OK); } catch (e) { return { error: 'sin_permiso' }; }
  aj.guardar({ juego: { carpeta: dir } });
  juego.cambiarCarpeta(dir);
  aplicarTodo();
  return { carpeta: juego.raiz() };
});
ipcMain.handle('juego:abrir_carpeta', async () => {
  fs.mkdirSync(juego.raiz(), { recursive: true });
  return shell.openPath(juego.raiz());
});
ipcMain.handle('juego:borrar_cache', async () => {
  const liberado = juego.borrarCache();
  try { await session.defaultSession.clearCache(); } catch (e) { /* nada */ }
  return liberado;
});

// ---------------------------------------------------------------- mapas del creador (user://mapas del juego)
// Godot guarda user:// en la carpeta de datos de usuario del proyecto "Tabernia".
function carpetaMapas() {
  const os = require('os');
  let base;
  if (process.platform === 'win32') base = path.join(process.env.APPDATA || path.join(os.homedir(), 'AppData', 'Roaming'), 'Godot', 'app_userdata', 'Tabernia');
  else if (process.platform === 'darwin') base = path.join(os.homedir(), 'Library', 'Application Support', 'Godot', 'app_userdata', 'Tabernia');
  else base = path.join(process.env.XDG_DATA_HOME || path.join(os.homedir(), '.local', 'share'), 'godot', 'app_userdata', 'Tabernia');
  return path.join(base, 'mapas');
}
const MAX_MAPA = 40 * 1048576;
// Restaura los valores por defecto que el juego quita al compactar un mapa (opt:1).
function expandirMapa(d) {
  if (d && d.opt) {
    delete d.opt;
    const objs = d.mundo && Array.isArray(d.mundo.objetos) ? d.mundo.objetos : [];
    for (const o of objs) {
      if (!o || typeof o !== 'object') continue;
      if (o.rot === undefined) o.rot = 0;
      if (o.esc === undefined) o.esc = 1;
      if (o.oculto === undefined) o.oculto = false;
    }
  }
  return d;
}
// Biblioteca de mapas del creador: biblioteca.json es el índice; cada mapa es <id>.json.
function indiceBiblioteca(dir) {
  try {
    const i = JSON.parse(fs.readFileSync(path.join(dir, 'biblioteca.json'), 'utf8'));
    return i && i.mapas && typeof i.mapas === 'object' ? i.mapas : {};
  } catch (e) { return {}; }
}
ipcMain.handle('mapas:listar', () => {
  const dir = carpetaMapas();
  const lista = [];
  const indice = indiceBiblioteca(dir);
  try {
    for (const f of fs.readdirSync(dir)) {
      if (!/\.json$/i.test(f) || /^biblioteca\.json$/i.test(f)) continue;
      const p = path.join(dir, f);
      try {
        const st = fs.statSync(p);
        if (!st.isFile() || st.size > MAX_MAPA) continue;
        const d = JSON.parse(fs.readFileSync(p, 'utf8'));
        if (!d || typeof d !== 'object' || Array.isArray(d)) continue;
        const id = f.replace(/\.json$/i, '');
        const meta = indice[id] || {};
        lista.push({
          archivo: f, nombre: String(meta.nombre || id),
          ancho: Number(d.ancho) || Number(meta.ancho) || 0, alto: Number(d.alto) || Number(meta.alto) || 0,
          favorito: !!meta.favorito, modificado: st.mtimeMs,
        });
      } catch (e) { /* archivo ilegible: se salta */ }
    }
  } catch (e) { /* no hay carpeta aún */ }
  lista.sort((a, b) => (b.favorito - a.favorito) || (b.modificado - a.modificado));
  return { carpeta: dir, mapas: lista };
});
// Devuelve los datos del mapa y las imágenes locales que menciona (rutas absolutas), para subirlas a la campaña.
ipcMain.handle('mapas:leer', (_e, archivo) => {
  if (typeof archivo !== 'string' || archivo !== path.basename(archivo) || !/\.json$/i.test(archivo) || /^biblioteca\.json$/i.test(archivo)) return null;
  try {
    const p = path.join(carpetaMapas(), archivo);
    if (fs.statSync(p).size > MAX_MAPA) return null;
    const datos = expandirMapa(JSON.parse(fs.readFileSync(p, 'utf8')));
    const imagenes = [];
    const vistas = new Set();
    (function rec(v) {
      if (typeof v === 'string') {
        const r = v.replace(/^file:\/\//, '');
        if (!vistas.has(v) && imagenes.length < 30 && /\.(png|jpe?g|webp)$/i.test(r) && path.isAbsolute(r)) {
          vistas.add(v);
          try {
            const st = fs.statSync(r);
            if (st.isFile() && st.size <= 12 * 1048576) imagenes.push({ ruta: v, b64: fs.readFileSync(r).toString('base64') });
          } catch (e) { /* no existe */ }
        }
      } else if (Array.isArray(v)) v.forEach(rec);
      else if (v && typeof v === 'object') Object.values(v).forEach(rec);
    })(datos);
    return { datos, imagenes };
  } catch (e) { return null; }
});

// ---------------------------------------------------------------- modelos 3D de criaturas (bajo demanda, no van en el instalador)
// Se bajan del repositorio público una sola vez y se guardan en userData/cache_modelos/. Sin conexión: si ya estaba en la caché se usa; si no, el
// renderer enseña la miniatura.
const URL_MODELOS = 'https://raw.githubusercontent.com/luckicla/Tabernia/main/arte/generado/chatgpt/modelos/criaturas/';
const bajando = new Map();
async function modeloCriatura(id) {
  if (typeof id !== 'string' || !/^[a-z0-9_]{1,60}_v[0-9]{1,2}$/.test(id)) return { ok: false, error: 'Modelo no válido.' };
  const carpeta = path.join(app.getPath('userData'), 'cache_modelos');
  const archivo = path.join(carpeta, id + '.glb');
  try {
    const b = fs.readFileSync(archivo);
    if (b.length > 1024 && b.toString('latin1', 0, 4) === 'glTF') return { ok: true, datos: b, cache: true };
  } catch (e) { /* no está en la caché */ }
  if (bajando.has(id)) return bajando.get(id);
  const p = (async () => {
    try {
      const ctl = new AbortController();
      const t = setTimeout(() => ctl.abort(), 60000);
      let r;
      try { r = await net.fetch(URL_MODELOS + id + '.glb', { signal: ctl.signal }); } finally { clearTimeout(t); }
      if (!r.ok) return { ok: false, error: r.status === 404 ? 'Ese modelo aún no está publicado.' : 'No se pudo descargar el modelo (' + r.status + ').' };
      const b = Buffer.from(await r.arrayBuffer());
      if (b.length < 1024 || b.length > 40 * 1048576 || b.toString('latin1', 0, 4) !== 'glTF') return { ok: false, error: 'El archivo descargado no es un modelo válido.' };
      fs.mkdirSync(carpeta, { recursive: true });
      const tmp = archivo + '.parte';
      fs.writeFileSync(tmp, b);
      fs.renameSync(tmp, archivo);
      return { ok: true, datos: b, cache: false };
    } catch (e) { return { ok: false, error: 'Sin conexión: no se puede bajar el modelo 3D.' }; }
    finally { bajando.delete(id); }
  })();
  bajando.set(id, p);
  return p;
}
ipcMain.handle('modelos:criatura', (_e, id) => modeloCriatura(id));

// ---------------------------------------------------------------- varios
ipcMain.handle('app:estado', () => ({ version: app.getVersion(), empaquetada: app.isPackaged, plataforma: process.platform }));
ipcMain.handle('app:abrir', (_e, url) => {
  if (typeof url === 'string' && /^https:\/\//.test(url)) shell.openExternal(url);
});
ipcMain.handle('app:copiar', (_e, texto) => { if (typeof texto === 'string' && texto.length < 2000) clipboard.writeText(texto); return true; });
ipcMain.handle('proto:pendiente', () => {
  rendererListo = true;
  const p = invitacionPendiente;
  invitacionPendiente = null;
  return p;
});

// ---------------------------------------------------------------- actualizaciones del launcher
function prepararActualizaciones() {
  let autoUpdater = null;
  if (app.isPackaged) { try { ({ autoUpdater } = require('electron-updater')); } catch (e) { autoUpdater = null; } }
  // Botón "Buscar actualizaciones" de los ajustes: launcher y juego.
  ipcMain.handle('act:buscar', async () => {
    const r = { actual: app.getVersion(), launcher: null, juego: null };
    if (autoUpdater) {
      try { const c = await autoUpdater.checkForUpdates(); const v = c && c.updateInfo && c.updateInfo.version; r.launcher = v && v !== app.getVersion() ? v : null; } catch (e) { r.error = true; }
    }
    try { const j = await juego.buscar(!!(aj && aj.datos().juego && aj.datos().juego.canal_beta)); r.juego = j || null; } catch (e) { r.juego = null; }
    return r;
  });
  if (!autoUpdater) return;
  autoUpdater.autoDownload = true;
  autoUpdater.autoInstallOnAppQuit = true;
  autoUpdater.on('update-available', (i) => enviar('act:estado', { estado: 'descargando', version: i.version }));
  autoUpdater.on('download-progress', (p) => enviar('act:estado', { estado: 'descargando', progreso: p.percent / 100 }));
  autoUpdater.on('update-downloaded', (i) => enviar('act:estado', { estado: 'lista', version: i.version }));
  autoUpdater.on('error', () => enviar('act:estado', { estado: 'error' }));
  ipcMain.handle('act:instalar', () => autoUpdater.quitAndInstall(true, true));
  const mirar = () => autoUpdater.checkForUpdates().catch(() => {});
  mirar();
  setInterval(mirar, 30 * 60 * 1000);
}

app.whenReady().then(() => {
  const datos = app.getPath('userData');
  aj = ajustesLib.crear(datos);
  juego = juegoLib.crear(datos, aj.datos().juego.carpeta);
  // si el juego se quedó abierto al cerrar el launcher, borra la sesión que dejó
  try { if (!jugando) fs.rmSync(path.join(datos, 'sesion.json'), { force: true }); } catch (e) { /* nada */ }
  crearVentana();
  aplicarBandeja();
  aplicarInicio();
  prepararActualizaciones();
  // enlace con el que se arrancó la aplicación (Windows y Linux)
  const enlace = process.argv.find((a) => typeof a === 'string' && a.toLowerCase().startsWith(PROTOCOLO + '://'));
  if (enlace) invitacionPendiente = leerEnlace(enlace);
});
app.on('before-quit', () => { saliendo = true; });
app.on('window-all-closed', () => { if (!jugando) app.quit(); });
