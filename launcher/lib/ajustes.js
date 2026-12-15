'use strict';
// Ajustes del launcher y del juego: se guardan en userData/ajustes.json y el juego los lee con --ajustes=<ruta>.
const fs = require('fs');
const path = require('path');

const ATAJOS = {
  amigos: 'ShiftRight',
  inicio: 'Ctrl+Digit1',
  campanas: 'Ctrl+Digit2',
  ajustes: 'Ctrl+Comma',
  nueva: 'Ctrl+KeyN',
  jugar: 'Ctrl+Enter',
  buscar_amigo: 'Ctrl+KeyF',
};

// Cursores: esquemas y especiales disponibles (se leen del catálogo que usa el renderer).
const TAMANOS_CURSOR = [32, 40, 48];
let CATALOGO_CURSORES = { esquemas: ['laton', 'hierro', 'madera', 'oro_elfico'], especiales: null };
try {
  const c = JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'renderer', 'cursores', 'cursores.json'), 'utf8'));
  if (Array.isArray(c.esquemas) && c.esquemas.length) CATALOGO_CURSORES.esquemas = c.esquemas.map((e) => e.id);
  if (Array.isArray(c.especiales)) CATALOGO_CURSORES.especiales = c.especiales.map((e) => e.id);
} catch (e) { /* sin catálogo: se valida solo la forma */ }

const POR_DEFECTO = {
  v: 1,
  graficos: { calidad: 'media', resolucion: 'auto', pantalla_completa: false, vsync: true, limite_fps: 60, escala_ui: 100 },
  sonido: { general: 80, efectos: 80, musica: 60, ambiente: 60 },
  controles: Object.assign({}, ATAJOS),
  juego: { carpeta: '', canal_beta: false, material_dados: 'hueso', d100_una_pieza: false, d6_puntos: false },
  launcher: { arrancar_con_windows: false, minimizar_a_bandeja: false, cerrar_al_jugar: false, animaciones: true, idioma: 'es', cursor: { esquema: 'laton', especial: '', tamano: 32 }, cursor_elegido: false },
};

const RESOLUCIONES = ['auto', '1280x720', '1366x768', '1600x900', '1920x1080', '2560x1440'];
const FPS = [0, 30, 60, 90, 120, 144];
const MATERIALES_DADOS = ['hueso', 'resina', 'laton', 'madera'];

const entero = (v, min, max, def) => { const n = Math.round(Number(v)); return Number.isFinite(n) ? Math.min(max, Math.max(min, n)) : def; };
const logico = (v, def) => (typeof v === 'boolean' ? v : def);

// Deja el objeto con la forma y los límites correctos, sea lo que sea lo que venga del disco o de la ventana.
function sanear(x, base) {
  const o = x && typeof x === 'object' ? x : {};
  const d = base || POR_DEFECTO;
  const g = o.graficos || {}, s = o.sonido || {}, c = o.controles || {}, j = o.juego || {}, l = o.launcher || {};
  const cu = l.cursor && typeof l.cursor === 'object' ? l.cursor : {};
  const dc = d.launcher.cursor || POR_DEFECTO.launcher.cursor;
  const esqOk = (v) => typeof v === 'string' && CATALOGO_CURSORES.esquemas.includes(v);
  const espOk = (v) => typeof v === 'string' && (CATALOGO_CURSORES.especiales ? CATALOGO_CURSORES.especiales.includes(v) : /^[a-z_]{1,40}$/.test(v));
  const controles = {};
  for (const k of Object.keys(ATAJOS)) controles[k] = typeof c[k] === 'string' && /^[A-Za-z0-9+]{2,40}$/.test(c[k]) ? c[k] : d.controles[k];
  return {
    v: 1,
    graficos: {
      calidad: ['baja', 'media', 'alta'].includes(g.calidad) ? g.calidad : d.graficos.calidad,
      resolucion: RESOLUCIONES.includes(g.resolucion) ? g.resolucion : d.graficos.resolucion,
      pantalla_completa: logico(g.pantalla_completa, d.graficos.pantalla_completa),
      vsync: logico(g.vsync, d.graficos.vsync),
      limite_fps: FPS.includes(Number(g.limite_fps)) ? Number(g.limite_fps) : d.graficos.limite_fps,
      escala_ui: entero(g.escala_ui, 80, 150, d.graficos.escala_ui),
    },
    sonido: {
      general: entero(s.general, 0, 100, d.sonido.general),
      efectos: entero(s.efectos, 0, 100, d.sonido.efectos),
      musica: entero(s.musica, 0, 100, d.sonido.musica),
      ambiente: entero(s.ambiente, 0, 100, d.sonido.ambiente),
    },
    controles,
    juego: {
      carpeta: typeof j.carpeta === 'string' && j.carpeta.length < 500 ? j.carpeta : d.juego.carpeta,
      canal_beta: logico(j.canal_beta, d.juego.canal_beta),
      material_dados: MATERIALES_DADOS.includes(j.material_dados) ? j.material_dados : d.juego.material_dados,
      d100_una_pieza: logico(j.d100_una_pieza, d.juego.d100_una_pieza),
      d6_puntos: logico(j.d6_puntos, d.juego.d6_puntos),
    },
    launcher: {
      arrancar_con_windows: logico(l.arrancar_con_windows, d.launcher.arrancar_con_windows),
      minimizar_a_bandeja: logico(l.minimizar_a_bandeja, d.launcher.minimizar_a_bandeja),
      cerrar_al_jugar: logico(l.cerrar_al_jugar, d.launcher.cerrar_al_jugar),
      animaciones: logico(l.animaciones, d.launcher.animaciones),
      idioma: 'es',
      cursor: {
        esquema: esqOk(cu.esquema) ? cu.esquema : dc.esquema,
        especial: cu.especial === '' || espOk(cu.especial) ? cu.especial : dc.especial,
        tamano: TAMANOS_CURSOR.includes(Number(cu.tamano)) ? Number(cu.tamano) : dc.tamano,
      },
      cursor_elegido: logico(l.cursor_elegido, d.launcher.cursor_elegido),
    },
  };
}

function mezclar(actual, parcial) {
  const r = JSON.parse(JSON.stringify(actual));
  if (parcial && typeof parcial === 'object') {
    for (const sec of Object.keys(parcial)) {
      if (r[sec] && typeof r[sec] === 'object' && parcial[sec] && typeof parcial[sec] === 'object') Object.assign(r[sec], parcial[sec]);
    }
  }
  return r;
}

function crear(carpetaDatos) {
  const ruta = path.join(carpetaDatos, 'ajustes.json');
  let datos = sanear(null);

  function leer() {
    try { datos = sanear(JSON.parse(fs.readFileSync(ruta, 'utf8'))); } catch (e) { datos = sanear(null); }
    return datos;
  }
  function escribir() {
    try {
      fs.mkdirSync(carpetaDatos, { recursive: true });
      const tmp = ruta + '.tmp';
      fs.writeFileSync(tmp, JSON.stringify(datos, null, 2));
      fs.renameSync(tmp, ruta);
    } catch (e) { /* si no se puede escribir, se queda en memoria */ }
  }
  function guardar(parcial) {
    datos = sanear(mezclar(datos, parcial), datos);
    escribir();
    return datos;
  }
  function restablecer(seccion) {
    if (seccion && POR_DEFECTO[seccion]) {
      const nuevo = JSON.parse(JSON.stringify(POR_DEFECTO[seccion]));
      if (seccion === 'launcher') nuevo.cursor_elegido = datos.launcher.cursor_elegido; // no vuelve a salir el modal
      datos = sanear(Object.assign({}, datos, { [seccion]: nuevo }));
    }
    else datos = sanear(null);
    escribir();
    return datos;
  }
  leer();
  if (!fs.existsSync(ruta)) escribir();
  return { ruta, datos: () => datos, leer, guardar, restablecer };
}

module.exports = { crear, sanear, POR_DEFECTO, ATAJOS, MATERIALES_DADOS };
