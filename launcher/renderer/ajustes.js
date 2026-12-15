'use strict';
// Pantalla de ajustes: gráficos, sonido, controles, cuenta, juego y launcher. Se guarda y se aplica al momento.
(function () {
  const { $, esc } = window.TAB;
  const TAB = window.TAB;
  let seccion = 'graficos';
  let capturando = null;

  const NOMBRES_ATAJO = {
    amigos: 'Abrir o cerrar el panel de amigos',
    buscar_amigo: 'Buscar o añadir un amigo',
    inicio: 'Ir a Inicio',
    campanas: 'Ir a Campañas',
    ajustes: 'Abrir los ajustes',
    nueva: 'Nueva campaña',
    jugar: 'Continuar la última partida',
  };
  const ATAJOS_DEFECTO = { amigos: 'ShiftRight', inicio: 'Ctrl+Digit1', campanas: 'Ctrl+Digit2', ajustes: 'Ctrl+Comma', nueva: 'Ctrl+KeyN', jugar: 'Ctrl+Enter', buscar_amigo: 'Ctrl+KeyF' };

  const SECCIONES = [
    { id: 'graficos', nombre: 'Gráficos', ico: 'a_magia' },
    { id: 'sonido', nombre: 'Sonido', ico: 'a_influir' },
    { id: 'controles', nombre: 'Controles', ico: 'dado' },
    { id: 'cuenta', nombre: 'Cuenta', ico: 'grupo' },
    { id: 'juego', nombre: 'Juego', ico: 'encuentro' },
    { id: 'launcher', nombre: 'Launcher', ico: 'inicio' },
  ];

  const guardar = async (parcial) => {
    try {
      const a = await window.tab.ajustes.guardar(parcial);
      TAB.aplicarAjustes(a);
      return a;
    } catch (e) { TAB.aviso('No se han podido guardar los ajustes.', 'error'); return TAB.cfg; }
  };

  // ------------------------------------------------------------ piezas
  const fila = (etq, ayuda, control) => `<div class="aj-fila"><div class="aj-etq"><div class="aj-nom">${esc(etq)}</div>${ayuda ? `<div class="aj-ayuda">${esc(ayuda)}</div>` : ''}</div><div class="aj-ctrl">${control}</div></div>`;
  const interruptor = (sec, clave, v, desactivado) => `<label class="sw ${desactivado ? 'des' : ''}"><input type="checkbox" data-s="${sec}" data-k="${clave}" ${v ? 'checked' : ''} ${desactivado ? 'disabled' : ''}><span class="sw-pista"></span></label>`;
  const rango = (sec, clave, v, min, max, paso, suf) => `<div class="rango"><input type="range" data-s="${sec}" data-k="${clave}" min="${min}" max="${max}" step="${paso}" value="${v}"><b class="rango-v" data-v="${clave}">${v}${suf}</b></div>`;
  const seleccion = (sec, clave, v, ops, desactivado) => `<select data-s="${sec}" data-k="${clave}" ${desactivado ? 'disabled' : ''}>${ops.map((o) => `<option value="${esc(o[0])}" ${String(o[0]) === String(v) ? 'selected' : ''}>${esc(o[1])}</option>`).join('')}</select>`;
  const segmento = (sec, clave, v, ops) => `<div class="seg">${ops.map((o) => `<button class="seg-b ${o[0] === v ? 'act' : ''}" data-s="${sec}" data-k="${clave}" data-v="${o[0]}">${o[1]}</button>`).join('')}</div>`;
  const titulo = (t, sub) => `<div class="aj-tit"><h2 class="gotica">${esc(t)}</h2>${sub ? `<p>${esc(sub)}</p>` : ''}</div>`;
  const pie = (sec) => `<div class="aj-pie"><button class="btn-claro pequeno" data-restablecer="${sec}">Restablecer esta sección</button></div>`;

  function menu() {
    $('aj-menu').innerHTML = SECCIONES.map((s) => `<button class="aj-item ${s.id === seccion ? 'act' : ''}" data-sec="${s.id}">${TAB.ico(s.ico, 30)}<span>${s.nombre}</span></button>`).join('');
    $('aj-menu').querySelectorAll('.aj-item').forEach((b) => b.addEventListener('click', () => { seccion = b.dataset.sec; pintar(); }));
  }

  // ------------------------------------------------------------ secciones
  const vistas = {
    graficos(a) {
      const g = a.graficos;
      return titulo('Gráficos', 'La escala de interfaz cambia el launcher al momento. El resto lo lee el juego al abrirse.')
        + fila('Calidad', 'En PCs modestos, baja o media.', segmento('graficos', 'calidad', g.calidad, [['baja', 'Baja'], ['media', 'Media'], ['alta', 'Alta']]))
        + fila('Resolución del juego', 'Automática usa la de la ventana.', seleccion('graficos', 'resolucion', g.resolucion, [['auto', 'Automática'], ['1280x720', '1280 x 720'], ['1366x768', '1366 x 768'], ['1600x900', '1600 x 900'], ['1920x1080', '1920 x 1080'], ['2560x1440', '2560 x 1440']]))
        + fila('Pantalla completa', '', interruptor('graficos', 'pantalla_completa', g.pantalla_completa))
        + fila('Sincronización vertical (VSync)', 'Evita cortes en la imagen; puede añadir algo de retardo.', interruptor('graficos', 'vsync', g.vsync))
        + fila('Límite de FPS', '', seleccion('graficos', 'limite_fps', g.limite_fps, [[0, 'Sin límite'], [30, '30'], [60, '60'], [90, '90'], [120, '120'], [144, '144']]))
        + fila('Escala de la interfaz', 'Tamaño de textos y botones.', rango('graficos', 'escala_ui', g.escala_ui, 80, 150, 10, '%'))
        + pie('graficos');
    },
    sonido(a) {
      const s = a.sonido;
      return titulo('Sonido', 'Los clics de madera del launcher usan general y efectos. Música y ambiente los usa el juego.')
        + fila('Volumen general', '', rango('sonido', 'general', s.general, 0, 100, 5, '%'))
        + fila('Efectos', 'Clics, dados, fichas.', rango('sonido', 'efectos', s.efectos, 0, 100, 5, '%'))
        + fila('Música', 'Música de ambiente de los mapas.', rango('sonido', 'musica', s.musica, 0, 100, 5, '%'))
        + fila('Ambiente', 'Sonido de fondo de la taberna y las escenas.', rango('sonido', 'ambiente', s.ambiente, 0, 100, 5, '%'))
        + pie('sonido');
    },
    controles(a) {
      const filas = Object.keys(NOMBRES_ATAJO).map((k) => {
        const v = a.controles[k];
        const cambiado = v !== ATAJOS_DEFECTO[k];
        return fila(NOMBRES_ATAJO[k], '', `<div class="tecla-fila"><span class="tecla-chip" data-k="${k}">${esc(TAB.etiquetaCombo(v))}</span><button class="btn-claro pequeno" data-cambiar="${k}">Cambiar</button><button class="btn-claro pequeno" data-vacio="${k}" ${cambiado ? '' : 'disabled'}>Por defecto</button></div>`);
      }).join('');
      return titulo('Controles', 'Atajos del launcher. Pulsa Cambiar y luego la combinación que quieras. Esc cierra ventanas y paneles y no se puede reasignar.')
        + filas + pie('controles');
    },
    cuenta() {
      const p = TAB.est.perfil || {};
      return titulo('Cuenta')
        + `<div class="cuenta-card">${TAB.avatarImg(p, 'grande')}<div><div class="cuenta-nom">${esc(p.nombre || '')}</div><div class="cuenta-usu">@${esc(p.usuario || '')} · cuenta de Discord</div></div></div>`
        + fila('Perfil de Discord', 'Tu nombre y tu foto salen de Discord cada vez que entras.', '<button class="btn-claro" id="aj-perfil">Ver perfil</button>')
        + fila('Mi usuario', 'Lo que tus amigos escriben para añadirte.', '<button class="btn-claro" id="aj-copiar-usuario">Copiar usuario</button>')
        + fila('Cerrar sesión', 'Volverás a la pantalla de entrada.', '<button class="btn-rojo" id="aj-salir">Cerrar sesión</button>');
    },
    juego(a, ex) {
      const e = ex || {};
      const inst = e.instalado;
      return titulo('Juego', 'Dónde se instala el juego y cómo cuidarlo.')
        + fila('Actualizar el juego', 'Descarga ahora la última versión del juego sin tocar el launcher.', '<button class="btn-claro" id="aj-act-juego">Actualizar juego</button>')
        + fila('Versión instalada', inst ? 'Juego ' + inst.version : 'Aún no hay juego instalado: se descarga al entrar a una mesa.', '')
        + fila('Carpeta de instalación', e.carpeta || '', '<button class="btn-claro" id="aj-carpeta">Cambiar</button><button class="btn-claro" id="aj-abrir-carpeta">Abrir</button>')
        + fila('Reinstalar el juego', 'Borra lo instalado y descarga la última versión.', '<button class="btn-claro" id="aj-reinstalar">Reinstalar</button>')
        + fila('Borrar caché', e.cache ? `Descargas a medias y archivos temporales (${Math.max(0.1, e.cache / 1048576).toFixed(1)} MB).` : 'Descargas a medias y archivos temporales del launcher.', '<button class="btn-claro" id="aj-cache">Borrar caché</button>')
        + fila('Material de los dados', 'Cómo se ven los dados 3D de tus tiradas.', segmento('juego', 'material_dados', a.juego.material_dados, [['hueso', 'Hueso'], ['resina', 'Resina'], ['laton', 'Latón'], ['madera', 'Madera']]))
        + fila('Dado de 100 de una pieza', 'Un solo dado de 100 caras en vez de decenas y unidades.', interruptor('juego', 'd100_una_pieza', a.juego.d100_una_pieza))
        + fila('Dados de 6 con puntos', 'Los d6 llevan puntos en vez de números.', interruptor('juego', 'd6_puntos', a.juego.d6_puntos))
        + fila('Canal beta', 'Recibe antes las versiones de prueba del juego (las que llevan guion). Pueden fallar.', interruptor('juego', 'canal_beta', a.juego.canal_beta));
    },
    launcher(a) {
      const l = a.launcher;
      const linux = TAB.est.app.plataforma === 'linux';
      return titulo('Launcher')
        + fila('Actualizar el launcher', 'Versión ' + TAB.est.app.version + '. Se actualiza solo, pero puedes comprobarlo ahora.', '<button class="btn-claro" id="aj-buscar-act">Buscar actualización</button>')
        + fila('Arrancar con Windows', linux ? 'Solo está disponible en Windows.' : 'Abre el launcher al encender el PC.', interruptor('launcher', 'arrancar_con_windows', l.arrancar_con_windows, linux))
        + fila('Minimizar a la bandeja', 'Al minimizar, el launcher se queda junto al reloj.', interruptor('launcher', 'minimizar_a_bandeja', l.minimizar_a_bandeja))
        + fila('Cerrar el launcher al jugar', 'Libera memoria en PCs modestos. Tus amigos te verán desconectado.', interruptor('launcher', 'cerrar_al_jugar', l.cerrar_al_jugar))
        + `<div class="aj-fila aj-fila-cursor"><div class="aj-etq"><div class="aj-nom">Cursor</div><div class="aj-ayuda">Se aplica al momento en el launcher y en el juego.</div></div><div id="aj-cursor" class="aj-cursor"></div></div>`
        + fila('Animaciones', 'Transiciones, cartas y brillos. Apágalas si el PC va justo.', interruptor('launcher', 'animaciones', l.animaciones))
        + fila('Idioma', 'Solo español de momento.', seleccion('launcher', 'idioma', 'es', [['es', 'Español']], true))
        + `<div class="aj-pie"><span class="aj-version">Launcher ${esc(TAB.est.app.version)}</span><button class="btn-claro pequeno" id="aj-ruta">Ver dónde se guardan</button><button class="btn-claro pequeno" data-restablecer="launcher">Restablecer esta sección</button></div>`;
    },
  };

  // ------------------------------------------------------------ pintar y enlazar
  async function pintar() {
    if (!TAB.cfg) return;
    menu();
    let ex = null;
    if (seccion === 'juego') ex = await window.tab.juego.estado();
    const cuerpo = $('aj-cuerpo');
    cuerpo.innerHTML = vistas[seccion](TAB.cfg, ex);
    cuerpo.classList.remove('entra'); void cuerpo.offsetWidth; cuerpo.classList.add('entra');
    enlazar(cuerpo);
  }

  function enlazar(cuerpo) {
    const bj = cuerpo.querySelector('#aj-act-juego');
    if (bj) bj.addEventListener('click', async () => {
      bj.disabled = true; bj.textContent = 'Buscando...';
      const r = await window.tab.act.buscar();
      const inst = (await window.tab.juego.estado()).instalado;
      if (r.juego && r.juego.version && (!inst || inst.version !== r.juego.version)) {
        bj.textContent = 'Descargando...';
        if (TAB.acc.instalarJuego) await TAB.acc.instalarJuego(true);
        pintar();
      } else {
        TAB.aviso('El juego ya está en la última versión' + (inst ? ' (' + inst.version + ').' : '.'), 'ok');
        bj.disabled = false; bj.textContent = 'Actualizar juego';
      }
    });
    const ba = cuerpo.querySelector('#aj-buscar-act');
    if (ba) ba.addEventListener('click', async () => {
      ba.disabled = true; ba.textContent = 'Buscando...';
      const r = await window.tab.act.buscar();
      ba.disabled = false; ba.textContent = 'Buscar actualización';
      if (r.launcher) TAB.aviso('Hay un launcher nuevo (' + r.launcher + '). Se está descargando y se instalará al cerrar.', 'ok');
      else TAB.aviso(r.error ? 'No he podido comprobarlo. Mira tu conexión.' : 'El launcher está al día (' + r.actual + ').', r.error ? 'error' : 'ok');
    });
    cuerpo.querySelectorAll('input[type=checkbox][data-s]').forEach((i) => i.addEventListener('change', async () => {
      await guardar({ [i.dataset.s]: { [i.dataset.k]: i.checked } });
      if (i.dataset.k === 'canal_beta' && TAB.acc.recomprobarJuego) TAB.acc.recomprobarJuego();
    }));
    cuerpo.querySelectorAll('input[type=range][data-s]').forEach((i) => {
      const lab = cuerpo.querySelector(`[data-v="${i.dataset.k}"]`);
      i.addEventListener('input', () => { lab.textContent = i.value + '%'; });
      i.addEventListener('change', async () => {
        await guardar({ [i.dataset.s]: { [i.dataset.k]: Number(i.value) } });
        if (i.dataset.s === 'sonido') TAB.sonar('boton');
      });
    });
    cuerpo.querySelectorAll('select[data-s]').forEach((i) => i.addEventListener('change', () => guardar({ [i.dataset.s]: { [i.dataset.k]: i.dataset.k === 'limite_fps' ? Number(i.value) : i.value } })));
    cuerpo.querySelectorAll('.seg-b').forEach((b) => b.addEventListener('click', async () => {
      b.parentNode.querySelectorAll('.seg-b').forEach((x) => x.classList.toggle('act', x === b));
      await guardar({ [b.dataset.s]: { [b.dataset.k]: b.dataset.v } });
    }));
    cuerpo.querySelectorAll('[data-restablecer]').forEach((b) => b.addEventListener('click', async () => {
      const sec = b.dataset.restablecer;
      if (!(await TAB.confirmar('Restablecer', `Se vuelve a los valores de fábrica de la sección ${SECCIONES.find((s) => s.id === sec).nombre}.`, 'Restablecer', false))) return;
      const a = await window.tab.ajustes.restablecer(sec);
      TAB.aplicarAjustes(a);
      TAB.aviso('Sección restablecida.', 'ok');
      pintar();
    }));
    cuerpo.querySelectorAll('[data-cambiar]').forEach((b) => b.addEventListener('click', () => capturar(b.dataset.cambiar, cuerpo.querySelector(`.tecla-chip[data-k="${b.dataset.cambiar}"]`))));
    cuerpo.querySelectorAll('[data-vacio]').forEach((b) => b.addEventListener('click', async () => {
      await guardar({ controles: { [b.dataset.vacio]: ATAJOS_DEFECTO[b.dataset.vacio] } });
      pintar();
    }));
    const hueco = cuerpo.querySelector('#aj-cursor');
    if (hueco && TAB.cursores) TAB.cursores.listo.then(() => {
      if (!TAB.cursores.catalogo || !hueco.isConnected) return;
      const c = TAB.cfg.launcher.cursor;
      TAB.cursores.selector(hueco, c, (v) => guardar({ launcher: { cursor: v, cursor_elegido: true } }));
    });
    const on = (id, f) => { const e = $(id); if (e) e.addEventListener('click', f); };
    on('aj-perfil', () => TAB.acc.verPerfil(TAB.est.yo.id));
    on('aj-copiar-usuario', () => TAB.copiar(TAB.est.perfil.usuario, 'Usuario copiado.'));
    on('aj-salir', () => TAB.acc.salir());
    on('aj-abrir-carpeta', () => window.tab.juego.abrirCarpeta());
    on('aj-ruta', async () => { const r = await window.tab.ajustes.ruta(); TAB.modal({ titulo: 'Ajustes guardados en', cuerpo: `<p class="dlg-texto ruta">${esc(r)}</p><p class="dlg-texto">El juego lee este mismo archivo al abrirse.</p>`, botones: [{ txt: 'Cerrar', clase: 'btn-claro' }] }); });
    on('aj-carpeta', async () => {
      const r = await window.tab.juego.elegirCarpeta();
      if (!r) return;
      if (r.error) return TAB.aviso('No puedo escribir en esa carpeta.', 'error');
      TAB.aviso('Carpeta cambiada. El juego se descargará ahí la próxima vez.', 'ok');
      if (TAB.acc.recomprobarJuego) TAB.acc.recomprobarJuego();
      pintar();
    });
    on('aj-reinstalar', async () => {
      if (!(await TAB.confirmar('Reinstalar el juego', 'Se borra el juego instalado y se vuelve a descargar la última versión. Tus campañas no se tocan.', 'Reinstalar', true))) return;
      const r = await window.tab.juego.reinstalar();
      if (!r.ok) return TAB.aviso(r.error === 'ya_jugando' ? 'Cierra el juego antes de reinstalar.' : 'No se ha podido borrar: ' + r.error, 'error');
      TAB.aviso('Juego borrado. Descargando la última versión...', 'info');
      if (TAB.acc.instalarJuego) await TAB.acc.instalarJuego(true);
      pintar();
    });
    on('aj-cache', async () => {
      const n = await window.tab.juego.borrarCache();
      TAB.aviso(`Caché borrada (${(n / 1048576).toFixed(1)} MB liberados).`, 'ok');
      pintar();
    });
  }

  // ------------------------------------------------------------ reasignar atajos
  function capturar(clave, chip) {
    if (capturando) return;
    capturando = { clave };
    TAB.capturando = true;
    chip.textContent = 'Pulsa la combinación...';
    chip.classList.add('esperando');
    let otra = false;
    const fin = () => { window.removeEventListener('keydown', abajo, true); window.removeEventListener('keyup', arriba, true); capturando = null; TAB.capturando = false; };
    const asignar = async (combo) => {
      fin();
      const choque = Object.keys(TAB.cfg.controles).find((k) => k !== clave && TAB.cfg.controles[k] === combo);
      if (choque) { TAB.aviso(`Esa combinación ya la usa "${NOMBRES_ATAJO[choque]}".`, 'error'); return pintar(); }
      await guardar({ controles: { [clave]: combo } });
      TAB.aviso('Atajo cambiado a ' + TAB.etiquetaCombo(combo) + '.', 'ok');
      pintar();
    };
    const abajo = (e) => {
      e.preventDefault(); e.stopPropagation();
      if (e.key === 'Escape') { fin(); return pintar(); }
      if (TAB.esModificador(e.code)) { otra = false; return; }
      otra = true;
      asignar(TAB.comboDe(e));
    };
    const arriba = (e) => {
      e.preventDefault(); e.stopPropagation();
      // una tecla modificadora sola (por ejemplo Mayús derecha) se acepta al soltarla
      if (TAB.esModificador(e.code) && !otra && capturando) asignar(e.code);
    };
    window.addEventListener('keydown', abajo, true);
    window.addEventListener('keyup', arriba, true);
  }

  TAB.ajustes = {
    pintar,
    init() {
      TAB.gancho.ajustes = () => { if (TAB.est.vista === 'ajustes' && !capturando) { /* los controles ya reflejan lo guardado */ } };
    },
    abrir(sec) { if (sec) seccion = sec; TAB.ir('ajustes'); },
  };
})();
