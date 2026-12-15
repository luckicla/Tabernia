'use strict';
// Cursores antiguos del launcher: esquemas (latón, hierro, madera, oro élfico) y cursores especiales.
// Se aplican por CSS (cursor: url(...) x y, respaldo) y se leen de ajustes.launcher.cursor.
// La primera vez (launcher.cursor_elegido = false) se enseña un modal para elegir.
(function () {
  const { esc } = window.TAB;
  const TAB = window.TAB;
  const BASE = 'cursores/';
  let cat = null;
  let actual = { esquema: 'laton', especial: '', tamano: 32 };
  let estilo = null;
  let modalMostrado = false;

  // Valor de cursor de CSS -> cursor del esquema
  const DE_CSS = {
    pointer: ['enlace', 'pointer'], text: ['texto', 'text'], 'vertical-text': ['texto', 'text'],
    'not-allowed': ['no_disponible', 'not-allowed'], 'no-drop': ['no_disponible', 'not-allowed'],
    grab: ['agarrar', 'grab'], grabbing: ['agarrar', 'grabbing'], move: ['mover', 'move'], 'all-scroll': ['mover', 'move'],
    'ns-resize': ['vertical', 'ns-resize'], 'row-resize': ['vertical', 'row-resize'], 'n-resize': ['vertical', 'ns-resize'], 's-resize': ['vertical', 'ns-resize'],
    'ew-resize': ['horizontal', 'ew-resize'], 'col-resize': ['horizontal', 'col-resize'], 'e-resize': ['horizontal', 'ew-resize'], 'w-resize': ['horizontal', 'ew-resize'],
    'nwse-resize': ['diagonal_1', 'nwse-resize'], 'nw-resize': ['diagonal_1', 'nwse-resize'], 'se-resize': ['diagonal_1', 'nwse-resize'],
    'nesw-resize': ['diagonal_2', 'nesw-resize'], 'ne-resize': ['diagonal_2', 'nesw-resize'], 'sw-resize': ['diagonal_2', 'nesw-resize'],
    wait: ['ocupado', 'wait'], progress: ['segundo_plano', 'progress'], help: ['ayuda', 'help'], crosshair: ['precision', 'crosshair'],
    default: ['normal', 'default'], auto: ['normal', 'default'],
  };

  // Selectores base (por si una regla no declara cursor): enlaces y botones, campos de texto, arrastrables, redimensionables, desactivados.
  const BASE_CSS = [
    ['html, body', 'normal', 'default'],
    ['a[href], button, summary, select, label[for], input[type=checkbox], input[type=radio], input[type=range], input[type=button], input[type=submit], [role=button], [role=tab], [role=menuitem], [tabindex="0"]', 'enlace', 'pointer'],
    ['input:not([type]), input[type=text], input[type=search], input[type=password], input[type=email], input[type=url], input[type=number], textarea, [contenteditable=true], [contenteditable=""]', 'texto', 'text'],
    ['[draggable=true]', 'agarrar', 'grab'],
    ['[class*="resiz"], [class*="redim"], textarea', 'diagonal_1', 'nwse-resize'],
    ['button:disabled, input:disabled, select:disabled, textarea:disabled, [aria-disabled=true], .des, .desactivado, [disabled]', 'no_disponible', 'not-allowed'],
  ];

  const ruta = (ent, t) => BASE + ent.base + '_' + t + '.png';
  const esquema = (id) => cat && cat.esquemas.find((e) => e.id === id);
  const especial = (id) => cat && cat.especiales.find((e) => e.id === id);

  function url(nombre, respaldo) {
    const t = String(actual.tamano);
    let ent = null;
    if (nombre === 'normal' && actual.especial) ent = especial(actual.especial);
    if (!ent) { const e = esquema(actual.esquema) || cat.esquemas[0]; ent = e && e.cursores[nombre]; }
    if (!ent || !ent[t]) return respaldo;
    return `url("${ruta(ent, t)}") ${ent[t].x} ${ent[t].y}, ${respaldo}`;
  }

  // Reglas de las hojas de estilo del launcher que declaran cursor: se les pone el cursor antiguo equivalente.
  function recoger(reglas, salida) {
    for (const r of Array.from(reglas)) {
      if (r.cssRules && !r.selectorText) { recoger(r.cssRules, salida); continue; }
      if (!r.selectorText || !r.style) continue;
      const v = r.style.getPropertyValue('cursor').trim().toLowerCase();
      if (v && DE_CSS[v]) salida.push([r.selectorText, DE_CSS[v][0], DE_CSS[v][1]]);
    }
  }

  function construirCSS() {
    const reglas = [];
    for (const h of Array.from(document.styleSheets)) {
      if (h.ownerNode && h.ownerNode.id === 'cursores-css') continue;
      try { recoger(h.cssRules, reglas); } catch (e) { /* hoja de otro origen */ }
    }
    // el orden importa: primero lo base, luego lo que declara el CSS del launcher, al final las desactivadas
    const todas = BASE_CSS.slice(0, 5).concat(reglas, BASE_CSS.slice(5));
    return todas.map(([sel, nombre, resp]) => `${sel} { cursor: ${url(nombre, resp)} !important; }`).join('\n');
  }

  function aplicar(c) {
    if (!cat) return;
    actual = { esquema: (c && c.esquema) || 'laton', especial: (c && c.especial) || '', tamano: Number(c && c.tamano) || 32 };
    if (!estilo) { estilo = document.createElement('style'); estilo.id = 'cursores-css'; document.head.appendChild(estilo); }
    estilo.textContent = construirCSS();
  }

  // ------------------------------------------------------------ selector visual
  const MUESTRA = [['normal', 'Normal'], ['enlace', 'Enlace'], ['ayuda', 'Ayuda'], ['texto', 'Texto'], ['precision', 'Precisión'], ['mover', 'Mover'], ['agarrar', 'Agarrar'], ['ocupado', 'Ocupado'], ['no_disponible', 'No disponible'], ['horizontal', 'Ancho'], ['diagonal_1', 'Diagonal']];

  function imgDe(ent, t) { return `<img src="${esc(ruta(ent, t))}" alt="" draggable="false">`; }

  // Dibuja el selector en `cont`. v = {esquema, especial, tamano}; alCambiar(v) se llama al momento con cada cambio.
  function selector(cont, v, alCambiar) {
    const est = { esquema: v.esquema, especial: v.especial || '', tamano: v.tamano || 32 };
    const pintar = () => {
      const esq = esquema(est.esquema) || cat.esquemas[0];
      cont.innerHTML = `<div class="cur-sel">
        <div class="cur-tit">Esquema</div>
        <div class="cur-esq">${cat.esquemas.map((e) => `<button type="button" class="cur-op cur-esq-op ${e.id === est.esquema ? 'sel' : ''}" data-esq="${esc(e.id)}" title="${esc(e.nombre)}">
          <span class="cur-trio">${['normal', 'enlace', 'ayuda'].map((n) => imgDe(e.cursores[n], 40)).join('')}</span><span class="cur-nom">${esc(e.nombre)}</span></button>`).join('')}</div>
        <div class="cur-tit">Cursor especial <small>(sustituye al normal; el resto sigue el esquema)</small></div>
        <div class="cur-esp">
          <button type="button" class="cur-op cur-ninguno ${est.especial === '' ? 'sel' : ''}" data-esp="" title="El normal del esquema">${imgDe(esq.cursores.normal, 40)}<span class="cur-nom">Del esquema</span></button>
          ${cat.especiales.map((e) => `<button type="button" class="cur-op ${e.id === est.especial ? 'sel' : ''}" data-esp="${esc(e.id)}" title="${esc(e.nombre)}">${imgDe(e, 40)}</button>`).join('')}
        </div>
        <div class="cur-fila"><span class="cur-tit">Tamaño</span><div class="seg">${cat.tamanos.map((t) => `<button type="button" class="seg-b ${t === est.tamano ? 'act' : ''}" data-tam="${t}">${t} px</button>`).join('')}</div></div>
        <div class="cur-vista" aria-label="Vista previa">${MUESTRA.map(([n, nom]) => {
          const ent = n === 'normal' && est.especial ? especial(est.especial) : esq.cursores[n];
          return `<span class="cur-muestra" title="${nom}">${imgDe(ent, est.tamano)}<small>${nom}</small></span>`;
        }).join('')}</div>
      </div>`;
      cont.querySelectorAll('[data-esq]').forEach((b) => b.addEventListener('click', () => cambiar({ esquema: b.dataset.esq })));
      cont.querySelectorAll('[data-esp]').forEach((b) => b.addEventListener('click', () => cambiar({ especial: b.dataset.esp })));
      cont.querySelectorAll('[data-tam]').forEach((b) => b.addEventListener('click', () => cambiar({ tamano: Number(b.dataset.tam) })));
    };
    const cambiar = (p) => {
      Object.assign(est, p);
      aplicar(est);
      TAB.sonar('boton');
      pintar();
      if (alCambiar) alCambiar(Object.assign({}, est));
    };
    pintar();
    return { valor: () => Object.assign({}, est) };
  }

  // ------------------------------------------------------------ modal de la primera vez
  async function guardar(v) {
    const a = await window.tab.ajustes.guardar({ launcher: { cursor: v, cursor_elegido: true } });
    TAB.aplicarAjustes(a);
  }

  function modalPrimeraVez() {
    if (modalMostrado || !cat) return;
    modalMostrado = true;
    const cont = document.createElement('div');
    cont.className = 'cur-modal';
    cont.innerHTML = '<p class="dlg-texto">Pasa el ratón por las opciones y escoge el cursor que más te guste. Lo puedes cambiar luego en Ajustes, sección Launcher. También se verá en el juego.</p><div class="cur-hueco"></div>';
    const antes = Object.assign({}, actual);
    const sel = selector(cont.querySelector('.cur-hueco'), antes, () => {});
    TAB.modal({
      titulo: 'Elige tu cursor', ancho: 760, fijo: true, clase: 'cur-dialogo', cuerpo: cont,
      botones: [{ txt: 'Así me gusta', clase: 'btn-rojo', accion: async () => { await guardar(sel.valor()); } }],
    });
  }

  function vigilar(a) {
    if (!cat) return;
    const c = a.launcher.cursor;
    if (c.esquema !== actual.esquema || c.especial !== actual.especial || c.tamano !== actual.tamano || !estilo) aplicar(c);
    if (!a.launcher.cursor_elegido && !modalMostrado) {
      // se espera a que el usuario haya entrado: el modal sale encima de la pantalla de inicio
      const intento = () => { if (modalMostrado) return; if (TAB.est && TAB.est.yo) modalPrimeraVez(); else setTimeout(intento, 700); };
      intento();
    }
  }

  TAB.cursores = {
    aplicar, selector, modalPrimeraVez,
    listo: fetch(BASE + 'cursores.json').then((r) => r.json()).then((c) => {
      cat = c;
      TAB.cursores.catalogo = c;
      if (TAB.cfg) vigilar(TAB.cfg);
    }).catch(() => { /* sin catálogo: cursores del sistema */ }),
  };
  TAB.gancho.cursores = vigilar;
})();
