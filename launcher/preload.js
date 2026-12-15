'use strict';
// Puente entre la ventana del launcher y el proceso principal.
const { contextBridge, ipcRenderer } = require('electron');

function on(canal, cb) {
  const h = (_e, d) => { try { cb(d); } catch (e) { /* no romper el puente */ } };
  ipcRenderer.on(canal, h);
  return () => ipcRenderer.removeListener(canal, h);
}

contextBridge.exposeInMainWorld('tab', {
  app: () => ipcRenderer.invoke('app:estado'),
  abrir: (url) => ipcRenderer.invoke('app:abrir', String(url)),
  copiar: (texto) => ipcRenderer.invoke('app:copiar', String(texto)),
  discord: (url) => ipcRenderer.invoke('auth:discord', String(url)),
  ajustes: {
    leer: () => ipcRenderer.invoke('ajustes:leer'),
    guardar: (parcial) => ipcRenderer.invoke('ajustes:guardar', parcial),
    restablecer: (seccion) => ipcRenderer.invoke('ajustes:restablecer', seccion || null),
    ruta: () => ipcRenderer.invoke('ajustes:ruta'),
    alCambiar: (cb) => on('ajustes:cambio', cb),
  },
  mapas: {
    listar: () => ipcRenderer.invoke('mapas:listar'),
    leer: (archivo) => ipcRenderer.invoke('mapas:leer', String(archivo)),
  },
  modelos: { criatura: (id) => ipcRenderer.invoke('modelos:criatura', String(id)) },
  recursos: { asegurar: () => ipcRenderer.invoke('recursos:asegurar') },
  juego: {
    estado: () => ipcRenderer.invoke('juego:estado'),
    buscar: (beta) => ipcRenderer.invoke('juego:buscar', !!beta),
    instalar: (info) => ipcRenderer.invoke('juego:instalar', info),
    jugar: (sesion, extra) => ipcRenderer.invoke('juego:jugar', sesion, extra || []),
    reinstalar: () => ipcRenderer.invoke('juego:reinstalar'),
    elegirCarpeta: () => ipcRenderer.invoke('juego:elegir_carpeta'),
    abrirCarpeta: () => ipcRenderer.invoke('juego:abrir_carpeta'),
    borrarCache: () => ipcRenderer.invoke('juego:borrar_cache'),
    alProgreso: (cb) => on('juego:progreso', cb),
    alCerrar: (cb) => on('juego:cerrado', cb),
  },
  act: {
    instalar: () => ipcRenderer.invoke('act:instalar'),
    buscar: () => ipcRenderer.invoke('act:buscar'),
    alEstado: (cb) => on('act:estado', cb),
  },
  invitaciones: {
    pendiente: () => ipcRenderer.invoke('proto:pendiente'),
    alLlegar: (cb) => on('proto:invitacion', cb),
  },
});
