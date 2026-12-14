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
  discord: (url) => ipcRenderer.invoke('auth:discord', String(url)),
  juego: {
    estado: () => ipcRenderer.invoke('juego:estado'),
    buscar: (beta) => ipcRenderer.invoke('juego:buscar', !!beta),
    instalar: (info) => ipcRenderer.invoke('juego:instalar', info),
    jugar: (sesion) => ipcRenderer.invoke('juego:jugar', sesion),
    alProgreso: (cb) => on('juego:progreso', cb),
    alCerrar: (cb) => on('juego:cerrado', cb),
  },
  act: {
    instalar: () => ipcRenderer.invoke('act:instalar'),
    alEstado: (cb) => on('act:estado', cb),
  },
});
