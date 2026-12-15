'use strict';
// Núcleo compartido de la ventana: cliente de Supabase, estado, avisos, sonidos, diálogos y utilidades.
(function () {
  const C = window.TAB_CONFIG;
  const sb = window.supabase.createClient(C.SUPABASE_URL, C.SUPABASE_CLAVE, {
    auth: { flowType: 'pkce', persistSession: true, autoRefreshToken: true, detectSessionInUrl: false, storage: window.localStorage },
  });
  const $ = (id) => document.getElementById(id);
  const esc = (s) => String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

  const TAB = window.TAB = {
    C, sb, $, esc,
    est: {
      yo: null, perfil: null, campanas: [], sel: null, miembros: [], amigos: [], pendientesDe: [], invitaciones: [],
      perfiles: {}, conectados: {}, canal: null, juego: null, buscado: null, ocupado: false, vista: 'inicio',
      servidor: { estado: 'comprobando', ms: 0 }, app: { version: '', plataforma: '' },
    },
    cfg: null,
    gancho: {},
    acc: {},
  };

  // ------------------------------------------------------------ iconos recortados de las hojas de arte (cuadrícula 4x4)
  const ICONOS = {
    inicio: [0, 0], campanas: [1, 0], amigos: [2, 0], ajustes: [3, 0], invitar: [0, 1], llave: [1, 1], espera: [2, 1], salir: [3, 1],
    chat: [0, 2], dado: [1, 2], libreta: [2, 2], reglas: [3, 2], grupo: [0, 3], encuentro: [1, 3], mapa: [2, 3], cofre: [3, 3],
    // hoja de acciones
    a_buscar: [1, 2, 'a'], a_estudiar: [2, 2, 'a'], a_ayudar: [0, 1, 'a'], a_magia: [3, 1, 'a'], a_influir: [2, 1, 'a'],
    a_botas: [2, 3, 'a'], a_desbloquear: [2, 0, 'a'], a_atacar: [0, 0, 'a'], a_objeto: [0, 2, 'a'], a_reaccion: [1, 3, 'a'],
  };
  TAB.ico = function (nombre, tam) {
    const i = ICONOS[nombre] || ICONOS.inicio;
    return `<i class="ico${i[2] === 'a' ? ' a' : ''}" style="--c:${i[0]};--f:${i[1]};${tam ? '--s:' + tam + 'px' : ''}"></i>`;
  };

  // ------------------------------------------------------------ ajustes (los guarda el proceso principal)
  TAB.animar = () => !TAB.cfg || TAB.cfg.launcher.animaciones;
  TAB.aplicarAjustes = function (a) {
    TAB.cfg = a;
    document.body.dataset.anim = a.launcher.animaciones ? 'on' : 'off';
    Object.values(TAB.gancho).forEach((f) => { try { f(a); } catch (e) { /* nada */ } });
  };

  // ------------------------------------------------------------ sonido de madera y pergamino
  // Web Audio: sonidos ya decodificados, sin retardo ni distorsión. Un solo sonido cada 90 ms como mucho.
  const SONIDOS = { boton: ['boton_0', 'boton_1', 'boton_2'], perg: ['perg_0'], abrir: ['abrir_0'] };
  const FUERZA = { boton: 0.6, perg: 0.5, abrir: 0.35 };
  let ctx = null;
  const bufs = {};
  let ultimo = 0;
  function prepararAudio() {
    if (ctx) return;
    ctx = new (window.AudioContext || window.webkitAudioContext)();
    Object.keys(SONIDOS).forEach((t) => {
      bufs[t] = [];
      SONIDOS[t].forEach((n) => fetch(`sonidos/${n}.ogg`).then((r) => r.arrayBuffer()).then((ab) => ctx.decodeAudioData(ab)).then((b) => bufs[t].push(b)).catch(() => {}));
    });
  }
  document.addEventListener('pointerdown', () => prepararAudio(), { once: true, capture: true });
  TAB.sonar = function (tipo, fuerza) {
    if (!TAB.cfg) return;
    prepararAudio();
    const ahora = performance.now();
    if (ahora - ultimo < 90) return;
    const vol = (TAB.cfg.sonido.general / 100) * (TAB.cfg.sonido.efectos / 100) * (FUERZA[tipo || 'boton'] || 0.5) * (fuerza == null ? 1 : fuerza);
    const lista = bufs[tipo || 'boton'];
    if (vol <= 0 || !lista || !lista.length) return;
    ultimo = ahora;
    if (ctx.state === 'suspended') ctx.resume();
    const src = ctx.createBufferSource();
    src.buffer = lista[Math.floor(Math.random() * lista.length)];
    src.playbackRate.value = 0.97 + Math.random() * 0.06;
    const g = ctx.createGain();
    g.gain.value = Math.min(1, vol);
    src.connect(g).connect(ctx.destination);
    src.start();
  };
  document.addEventListener('click', (e) => {
    const b = e.target.closest('button, .camp, .opcion, .fondo-mini, .aj-item, .tecla-chip, .menu-item');
    if (!b || b.disabled || b.dataset.mudo) return;
    TAB.sonar('boton');
  }, true);

  // ------------------------------------------------------------ avisos (toasts)
  TAB.aviso = function (txt, tipo, ms) {
    const cont = $('toasts');
    const t = document.createElement('div');
    t.className = 'toast ' + (tipo || 'info');
    t.setAttribute('role', 'status');
    t.textContent = txt;
    cont.appendChild(t);
    while (cont.children.length > 4) cont.removeChild(cont.firstChild);
    const quitar = () => {
      if (!t.parentNode) return;
      if (!TAB.animar()) return t.remove();
      t.classList.add('sale');
      setTimeout(() => t.remove(), 220);
    };
    t.addEventListener('click', quitar);
    setTimeout(quitar, ms || (tipo === 'error' ? 6000 : 4000));
  };

  // ------------------------------------------------------------ textos de error
  const ERRORES = {
    codigo_no_existe: 'Ese código no es de ninguna campaña.',
    no_existe: 'No encuentro a nadie con ese nombre. Tiene que haber entrado antes en Tabernia.',
    eres_tu: 'Ese eres tú.',
    ya_esta_dentro: 'Ya está en la campaña.',
    no_eres_miembro: 'No estás en esa campaña.',
    sin_sesion: 'Se ha cerrado la sesión. Vuelve a entrar.',
    nombre_vacio: 'Ponle un nombre a la campaña.',
  };
  TAB.textoError = function (e) {
    const m = String((e && (e.message || e.error_description)) || e || '');
    for (const k of Object.keys(ERRORES)) if (m.includes(k)) return ERRORES[k];
    return 'Algo ha fallado: ' + m;
  };

  TAB.avatarImg = function (p, clase) {
    const url = p && p.avatar_url;
    return url ? `<img class="avatar ${clase || 'peq'}" src="${esc(url)}" alt="">` : `<div class="avatar ${clase || 'peq'}"></div>`;
  };

  TAB.copiar = async function (texto, mensaje) {
    await window.tab.copiar(texto);
    if (mensaje) TAB.aviso(mensaje, 'ok');
  };

  // Texto tipo Markdown de GitHub, muy reducido y siempre escapado.
  TAB.md = function (txt) {
    const lineas = String(txt || '').replace(/\r/g, '').split('\n');
    let h = '', lista = false;
    const en = (s) => esc(s).replace(/\*\*([^*]+)\*\*/g, '<b>$1</b>').replace(/`([^`]+)`/g, '<code>$1</code>');
    for (const l0 of lineas) {
      const l = l0.trim();
      const li = /^[-*]\s+(.*)/.exec(l);
      if (li) { if (!lista) { h += '<ul>'; lista = true; } h += `<li>${en(li[1])}</li>`; continue; }
      if (lista) { h += '</ul>'; lista = false; }
      const t = /^#{1,6}\s+(.*)/.exec(l);
      if (t) h += `<h4>${en(t[1])}</h4>`;
      else if (l) h += `<p>${en(l)}</p>`;
    }
    if (lista) h += '</ul>';
    return h;
  };

  // ------------------------------------------------------------ diálogos
  const pila = [];
  TAB.modal = function (op) {
    const fondo = document.createElement('div');
    fondo.className = 'fondo-dialogo';
    const caja = document.createElement('div');
    caja.className = 'pergamino caja-dialogo ' + (op.clase || '');
    if (op.ancho) caja.style.width = op.ancho + 'px';
    caja.setAttribute('role', 'dialog');
    caja.setAttribute('aria-modal', 'true');
    caja.innerHTML = (op.titulo ? `<h2 class="gotica">${esc(op.titulo)}</h2>` : '') + '<div class="dlg-cuerpo"></div>' + '<div class="dlg-botones"></div>';
    const cuerpo = caja.querySelector('.dlg-cuerpo');
    if (typeof op.cuerpo === 'string') cuerpo.innerHTML = op.cuerpo; else if (op.cuerpo) cuerpo.appendChild(op.cuerpo);
    fondo.appendChild(caja);
    $('modales').appendChild(fondo);
    let cerrado = false;
    const m = {
      el: caja, cuerpo, fijo: !!op.fijo,
      cerrar(valor) {
        if (cerrado) return;
        cerrado = true;
        const i = pila.indexOf(m);
        if (i >= 0) pila.splice(i, 1);
        const fin = () => { fondo.remove(); if (op.alCerrar) op.alCerrar(valor); };
        if (TAB.animar()) { fondo.classList.add('sale'); setTimeout(fin, 160); } else fin();
      },
    };
    const zona = caja.querySelector('.dlg-botones');
    (op.botones || []).forEach((b) => {
      const el = document.createElement('button');
      el.className = b.clase || 'btn-claro';
      el.textContent = b.txt;
      el.addEventListener('click', async () => {
        if (b.accion) {
          el.disabled = true;
          const r = await b.accion(m);
          el.disabled = false;
          if (r === false) return;
        }
        if (b.cerrar !== false) m.cerrar(b.valor);
      });
      zona.appendChild(el);
    });
    if (!(op.botones || []).length) zona.remove();
    fondo.addEventListener('mousedown', (e) => { if (e.target === fondo && !op.fijo) m.cerrar(null); });
    pila.push(m);
    TAB.sonar('perg', 0.7);
    const foco = caja.querySelector('[autofocus], input, textarea');
    if (foco) setTimeout(() => foco.focus(), 30);
    return m;
  };
  TAB.hayModal = () => pila.length > 0;
  TAB.cerrarModalSuperior = function () { if (!pila.length) return false; pila[pila.length - 1].cerrar(null); return true; };

  TAB.confirmar = (titulo, texto, boton, peligro) => new Promise((res) => {
    TAB.modal({
      titulo, cuerpo: `<p class="dlg-texto">${esc(texto)}</p>`,
      botones: [{ txt: boton || 'Aceptar', clase: peligro ? 'btn-rojo' : 'btn-laton', valor: true }, { txt: 'Cancelar', clase: 'btn-claro', valor: false }],
      alCerrar: (v) => res(!!v),
    });
  });

  TAB.pedirTexto = (titulo, boton, inicial, placeholder) => new Promise((res) => {
    let m;
    const ok = () => { const v = m.el.querySelector('input').value.trim(); if (v) m.cerrar(v); };
    m = TAB.modal({
      titulo, cuerpo: `<input class="dlg-input" maxlength="80" placeholder="${esc(placeholder || '')}" value="${esc(inicial || '')}">`,
      botones: [{ txt: boton || 'Aceptar', clase: 'btn-rojo', cerrar: false, accion: ok }, { txt: 'Cancelar', clase: 'btn-claro', valor: null }],
      alCerrar: (v) => res(v || null),
    });
    m.el.querySelector('input').addEventListener('keydown', (e) => { if (e.key === 'Enter') ok(); });
  });

  // ------------------------------------------------------------ atajos: combinación a texto
  const NOMBRES_TECLA = {
    ShiftRight: 'Mayús derecha', ShiftLeft: 'Mayús izquierda', ControlRight: 'Ctrl derecho', ControlLeft: 'Ctrl izquierdo', AltRight: 'Alt Gr', AltLeft: 'Alt izquierdo',
    Comma: ',', Period: '.', Slash: '/', Backslash: '\\', Semicolon: ';', Quote: "'", Minus: '-', Equal: '=', BracketLeft: '[', BracketRight: ']',
    Enter: 'Intro', Space: 'Espacio', Tab: 'Tab', Backspace: 'Retroceso', ArrowUp: 'Flecha arriba', ArrowDown: 'Flecha abajo', ArrowLeft: 'Flecha izquierda', ArrowRight: 'Flecha derecha',
    Backquote: '`', Escape: 'Esc',
  };
  TAB.etiquetaCombo = function (combo) {
    return String(combo || '').split('+').map((p) => {
      if (p === 'Ctrl') return 'Ctrl';
      if (p === 'Alt') return 'Alt';
      if (p === 'Shift') return 'Mayús';
      if (NOMBRES_TECLA[p]) return NOMBRES_TECLA[p];
      let m = /^Key([A-Z])$/.exec(p); if (m) return m[1];
      m = /^Digit(\d)$/.exec(p); if (m) return m[1];
      m = /^Numpad(\d)$/.exec(p); if (m) return 'Num ' + m[1];
      return p;
    }).join(' + ');
  };
  const SOLO_MODIFICADOR = ['ShiftLeft', 'ShiftRight', 'ControlLeft', 'ControlRight', 'AltLeft', 'AltRight', 'MetaLeft', 'MetaRight'];
  TAB.esModificador = (code) => SOLO_MODIFICADOR.includes(code);
  // Combinación de un evento: 'Ctrl+Alt+Shift+<code>'. Con una tecla modificadora sola devuelve su code.
  TAB.comboDe = function (e) {
    if (TAB.esModificador(e.code)) return e.code;
    const p = [];
    if (e.ctrlKey || e.metaKey) p.push('Ctrl');
    if (e.altKey) p.push('Alt');
    if (e.shiftKey) p.push('Shift');
    p.push(e.code);
    return p.join('+');
  };

  TAB.ir = function (vista) { if (TAB.gancho.ir) TAB.gancho.ir(vista); };
})();
