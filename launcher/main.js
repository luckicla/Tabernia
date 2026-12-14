'use strict';
// Proceso principal del launcher de Tabernia.
const { app, BrowserWindow, ipcMain, shell, session } = require('electron');
const path = require('path');
const juegoLib = require('./lib/juego');

const PUERTO_AUTH = 47821;
let ventana = null;
let juego = null;
let jugando = false;

if (!app.requestSingleInstanceLock()) {
  app.quit();
}
app.on('second-instance', () => {
  if (ventana) { if (ventana.isMinimized()) ventana.restore(); ventana.show(); ventana.focus(); }
});

function crearVentana() {
  ventana = new BrowserWindow({
    width: 1280,
    height: 760,
    minWidth: 1000,
    minHeight: 640,
    backgroundColor: '#1a110a',
    title: 'Tabernia',
    icon: path.join(__dirname, 'renderer', 'img', 'icono.png'),
    autoHideMenuBar: true,
    show: false,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
    },
  });
  ventana.once('ready-to-show', () => ventana.show());
  ventana.loadFile(path.join(__dirname, 'renderer', 'index.html'));
  // los enlaces externos se abren en el navegador
  ventana.webContents.setWindowOpenHandler(({ url }) => {
    if (/^https:\/\//.test(url)) shell.openExternal(url);
    return { action: 'deny' };
  });
}

const enviar = (canal, datos) => { if (ventana && !ventana.isDestroyed()) ventana.webContents.send(canal, datos); };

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
ipcMain.handle('juego:estado', () => ({ instalado: juego.instalado(), jugando, plataforma: process.platform }));
ipcMain.handle('juego:buscar', (_e, beta) => juego.buscar(!!beta));
ipcMain.handle('juego:instalar', async (_e, info) => {
  try {
    const r = await juego.instalar(info, (p) => enviar('juego:progreso', p));
    return { ok: true, instalado: r };
  } catch (e) {
    return { ok: false, error: e.message };
  }
});
ipcMain.handle('juego:jugar', (_e, sesion) => {
  if (jugando) return { ok: false, error: 'ya_jugando' };
  try {
    juego.jugar(sesion, (codigo) => {
      jugando = false;
      if (ventana) { ventana.show(); ventana.focus(); }
      enviar('juego:cerrado', codigo);
    });
    jugando = true;
    if (ventana) ventana.hide();
    return { ok: true };
  } catch (e) {
    return { ok: false, error: e.message };
  }
});

// ---------------------------------------------------------------- varios
ipcMain.handle('app:estado', () => ({ version: app.getVersion(), empaquetada: app.isPackaged }));
ipcMain.handle('app:abrir', (_e, url) => {
  if (typeof url === 'string' && /^https:\/\//.test(url)) shell.openExternal(url);
});

// ---------------------------------------------------------------- actualizaciones del launcher
function prepararActualizaciones() {
  if (!app.isPackaged) return;
  let autoUpdater;
  try { ({ autoUpdater } = require('electron-updater')); } catch (e) { return; }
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
  juego = juegoLib.crear(app.getPath('userData'));
  crearVentana();
  prepararActualizaciones();
});
app.on('window-all-closed', () => { if (!jugando) app.quit(); });
