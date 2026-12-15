'use strict';
// Menús de clic derecho con el estilo de la taberna y las acciones que cuelgan de ellos.
(function () {
  const TAB = window.TAB;
  const { $, esc, sb, est } = TAB;
  const ENLACE = 'https://luckicla.github.io/Tabernia/invitar.html';

  TAB.enlaceInvitacion = function (codigo) {
    const usuario = est.perfil && est.perfil.usuario ? est.perfil.usuario : '';
    return `${ENLACE}?de=${encodeURIComponent(usuario)}${codigo ? '&c=' + encodeURIComponent(codigo) : ''}`;
  };

  // ------------------------------------------------------------ el menú en sí
  const menu = $('menu-ctx');
  let items = [];
  let foco = -1;

  function cerrar() {
    if (menu.classList.contains('oculto')) return;
    menu.classList.add('oculto');
    menu.innerHTML = '';
    items = [];
    foco = -1;
  }

  function mostrar(x, y, lista, titulo) {
    items = lista.filter(Boolean);
    menu.innerHTML = (titulo ? `<div class="menu-tit">${esc(titulo)}</div>` : '') + items.map((it, i) => {
      if (it.sep) return '<div class="menu-sep"></div>';
      return `<button class="menu-item ${it.peligro ? 'peligro' : ''}" data-i="${i}" ${it.off ? 'disabled' : ''} role="menuitem">${it.ico ? TAB.ico(it.ico, 22) : '<i class="ico-vacio"></i>'}<span class="menu-txt">${esc(it.txt)}${it.off && it.motivo ? `<small>${esc(it.motivo)}</small>` : ''}</span></button>`;
    }).join('');
    menu.classList.remove('oculto');
    // colocar dentro de la ventana
    const w = menu.offsetWidth, h = menu.offsetHeight;
    const zoom = (TAB.cfg ? TAB.cfg.graficos.escala_ui : 100) / 100;
    const vw = window.innerWidth, vh = window.innerHeight;
    let px = x, py = y;
    if (px + w > vw - 6) px = Math.max(6, vw - w - 6);
    if (py + h > vh - 6) py = Math.max(6, vh - h - 6);
    menu.style.left = px + 'px';
    menu.style.top = py + 'px';
    menu.style.transformOrigin = `${x - px}px ${y - py}px`;
    void zoom;
    menu.classList.remove('entra'); void menu.offsetWidth; menu.classList.add('entra');
    TAB.sonar('perg', 0.5);
    menu.querySelectorAll('.menu-item').forEach((b) => b.addEventListener('click', () => {
      const it = items[Number(b.dataset.i)];
      cerrar();
      if (it && it.accion) it.accion();
    }));
  }

  document.addEventListener('mousedown', (e) => { if (!menu.contains(e.target)) cerrar(); }, true);
  window.addEventListener('blur', cerrar);
  window.addEventListener('resize', cerrar);
  document.addEventListener('scroll', cerrar, true);
  document.addEventListener('keydown', (e) => {
    if (menu.classList.contains('oculto')) return;
    const act = [...menu.querySelectorAll('.menu-item:not([disabled])')];
    if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); cerrar(); return; }
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      e.preventDefault();
      foco = (foco + (e.key === 'ArrowDown' ? 1 : -1) + act.length) % act.length;
      act.forEach((b, i) => b.classList.toggle('foco', i === foco));
    } else if (e.key === 'Enter' && act[foco]) { e.preventDefault(); act[foco].click(); }
  }, true);

  // ------------------------------------------------------------ acciones
  const perfilDe = (id) => est.perfiles[id] || {};

  async function verPerfil(uid) {
    await TAB.acc.perfilesDe([uid]);
    const p = perfilDe(uid);
    const yoMismo = uid === est.yo.id;
    const c = est.conectados[uid];
    const estado = c ? (c.estado === 'jugando' ? `En la mesa${c.campana_nombre ? ': ' + c.campana_nombre : ''}` : 'En la taberna') : 'Desconectado';
    const esAmigo = est.amigos.includes(uid);
    const botones = [];
    if (!yoMismo && esAmigo) botones.push({ txt: 'Invitar a partida', clase: 'btn-laton', cerrar: false, accion: () => { invitarAPartida(uid); } });
    if (!yoMismo && !esAmigo) botones.push({ txt: 'Añadir amigo', clase: 'btn-laton', cerrar: false, accion: async (m) => { await TAB.acc.anadirAmigo(p.usuario); m.cerrar(); } });
    if (yoMismo) botones.push({ txt: 'Cambiar retrato', clase: 'btn-claro', cerrar: false, accion: async (m) => { if (await TAB.acc.cambiarRetrato()) pintarRetrato(m.el.querySelector('#perfil-retrato'), uid); } });
    botones.push({ txt: 'Copiar usuario', clase: 'btn-claro', cerrar: false, accion: () => TAB.copiar(p.usuario, 'Usuario copiado.') });
    botones.push({ txt: 'Cerrar', clase: 'btn-claro' });
    const m = TAB.modal({
      titulo: yoMismo ? 'Tu perfil' : 'Perfil', ancho: 440, clase: 'perfil',
      cuerpo: `<div class="perfil-cab">${TAB.avatarImg(p, 'grande')}<div class="perfil-retrato oculto" id="perfil-retrato"></div><div><div class="perfil-nom">${esc(p.nombre || '')}</div><div class="perfil-usu">@${esc(p.usuario || '')}</div><div class="perfil-est ${c ? 'on' : ''}">${esc(estado)}</div></div></div>
        <div class="etiqueta">${yoMismo ? 'Tus campañas' : 'Campañas en común'}</div><div class="perfil-camp" id="perfil-camp"><span class="vacio">Mirando...</span></div>`,
      botones,
    });
    pintarRetrato(m.el.querySelector('#perfil-retrato'), uid);
    let comunes = [];
    if (yoMismo) comunes = est.campanas;
    else {
      const { data } = await sb.from('tab_miembros').select('campana').eq('usuario', uid);
      const ids = new Set((data || []).map((x) => x.campana));
      comunes = est.campanas.filter((x) => ids.has(x.id));
    }
    const zona = m.el.querySelector('#perfil-camp');
    if (zona) zona.innerHTML = comunes.length ? comunes.map((x) => `<div class="perfil-c">${esc(x.nombre)}</div>`).join('') : '<span class="vacio">Ninguna todavía.</span>';
  }

  // El retrato (columna "retrato" de tab_perfiles, migración 005). Si la columna no existe, no se muestra.
  async function pintarRetrato(el, uid) {
    if (!el) return;
    const { data, error } = await sb.from('tab_perfiles').select('retrato').eq('id', uid);
    const ref = !error && data && data[0] && data[0].retrato;
    if (!ref) { el.classList.add('oculto'); return; }
    const url = await TAB.urlImagen(ref);
    if (!url || !el.isConnected) return;
    el.innerHTML = `<img src="${esc(url)}" alt="Retrato">`;
    el.classList.remove('oculto');
  }

  // Elegir en cuál de mis campañas invitar a un amigo.
  async function invitarAPartida(uid) {
    const p = perfilDe(uid);
    if (!est.campanas.length) return TAB.aviso('Todavía no tienes campañas a las que invitar.', 'info');
    const ids = est.campanas.map((c) => c.id);
    const { data } = await sb.from('tab_miembros').select('campana').eq('usuario', uid).in('campana', ids);
    const dentro = new Set((data || []).map((x) => x.campana));
    const cuerpo = document.createElement('div');
    cuerpo.className = 'lista-dlg';
    cuerpo.innerHTML = est.campanas.map((c) => `<div class="fila-dlg"><div class="fila-dlg-nom">${esc(c.nombre)}</div>${dentro.has(c.id) ? '<span class="sub">Ya está dentro</span>' : `<button class="btn-claro pequeno" data-c="${esc(c.id)}">Invitar</button>`}</div>`).join('');
    TAB.modal({ titulo: `Invitar a ${p.nombre || p.usuario || 'tu amigo'}`, cuerpo, ancho: 440, botones: [{ txt: 'Cerrar', clase: 'btn-claro' }] });
    cuerpo.querySelectorAll('button[data-c]').forEach((b) => b.addEventListener('click', async () => {
      b.disabled = true;
      const { error } = await sb.rpc('tab_invitar', { p_campana: b.dataset.c, p_usuario: uid });
      if (error) { TAB.aviso(TAB.textoError(error), 'error'); b.disabled = false; } else { b.textContent = 'Invitado'; TAB.aviso('Invitación enviada.', 'ok'); }
    }));
  }

  // Elegir a cuáles de mis amigos invitar a una campaña, o copiar el enlace para Discord.
  async function invitarACampana(cid) {
    const c = est.campanas.find((x) => x.id === cid);
    if (!c) return;
    const { data } = await sb.from('tab_miembros').select('usuario').eq('campana', cid);
    const dentro = new Set((data || []).map((x) => x.usuario));
    const libres = est.amigos.filter((u) => !dentro.has(u));
    const cuerpo = document.createElement('div');
    cuerpo.className = 'lista-dlg';
    cuerpo.innerHTML = (libres.length ? libres.map((u) => `<div class="fila-dlg">${TAB.avatarImg(perfilDe(u))}<div class="fila-dlg-nom">${esc(perfilDe(u).nombre || '')}</div><button class="btn-claro pequeno" data-u="${esc(u)}">Invitar</button></div>`).join('') : '<div class="vacio">Todos tus amigos están ya dentro, o aún no tienes amigos añadidos.</div>');
    TAB.modal({
      titulo: `Invitar a ${c.nombre}`, cuerpo, ancho: 460,
      botones: [{ txt: 'Copiar enlace para Discord', clase: 'btn-laton', cerrar: false, accion: () => TAB.copiar(TAB.enlaceInvitacion(c.codigo), 'Enlace copiado. Pégalo en Discord.') }, { txt: 'Cerrar', clase: 'btn-claro' }],
    });
    cuerpo.querySelectorAll('button[data-u]').forEach((b) => b.addEventListener('click', async () => {
      b.disabled = true;
      const { error } = await sb.rpc('tab_invitar', { p_campana: cid, p_usuario: b.dataset.u });
      if (error) { TAB.aviso(TAB.textoError(error), 'error'); b.disabled = false; } else { b.textContent = 'Invitado'; TAB.aviso('Invitación enviada.', 'ok'); }
    }));
  }

  async function renombrar(cid) {
    const c = est.campanas.find((x) => x.id === cid);
    if (!c) return;
    const nombre = await TAB.pedirTexto('Renombrar campaña', 'Guardar', c.nombre);
    if (!nombre || nombre === c.nombre) return;
    const { data, error } = await sb.from('tab_campanas').update({ nombre: nombre.slice(0, 80) }).eq('id', cid).select('id');
    if (error || !(data || []).length) return TAB.aviso(error ? TAB.textoError(error) : 'Solo el master puede renombrar la campaña.', 'error');
    TAB.aviso('Campaña renombrada.', 'ok');
    await TAB.acc.recargar();
  }

  async function salirDeCampana(cid) {
    const c = est.campanas.find((x) => x.id === cid);
    if (!c) return;
    if (!(await TAB.confirmar('Salir de la campaña', `Dejarás de ver "${c.nombre}". Para volver a entrar necesitarás una invitación o el código (${c.codigo}).`, 'Salir', true))) return;
    const { error } = await sb.from('tab_miembros').delete().eq('campana', cid).eq('usuario', est.yo.id);
    if (error) return TAB.aviso(TAB.textoError(error), 'error');
    if (est.sel && est.sel.id === cid) { est.sel = null; $('detalle').classList.add('oculto'); }
    TAB.aviso('Has salido de la campaña.', 'ok');
    await TAB.acc.recargar();
  }

  async function borrarCampana(cid) {
    const c = est.campanas.find((x) => x.id === cid);
    if (!c) return;
    if (!(await TAB.confirmar('Borrar campaña', `Se borra "${c.nombre}" para todos: escenas, personajes y notas. No se puede deshacer.`, 'Borrar para siempre', true))) return;
    const { data, error } = await sb.from('tab_campanas').delete().eq('id', cid).select('id');
    if (error || !(data || []).length) return TAB.aviso(error ? TAB.textoError(error) : 'No se ha podido borrar.', 'error');
    if (est.sel && est.sel.id === cid) { est.sel = null; $('detalle').classList.add('oculto'); }
    TAB.aviso('Campaña borrada.', 'ok');
    await TAB.acc.recargar();
  }

  async function quitarAmigo(uid) {
    const p = perfilDe(uid);
    if (!(await TAB.confirmar('Quitar amigo', `${p.nombre || p.usuario} dejará de estar en tu lista de amigos.`, 'Quitar', true))) return;
    const me = est.yo.id;
    const { error } = await sb.from('tab_amistades').delete().or(`and(de.eq.${me},para.eq.${uid}),and(de.eq.${uid},para.eq.${me})`);
    if (error) return TAB.aviso(TAB.textoError(error), 'error');
    TAB.aviso('Amigo quitado.', 'ok');
    await TAB.acc.recargar();
  }

  // ------------------------------------------------------------ qué menú sale según dónde se pulse
  function deCampana(id, x, y) {
    const c = est.campanas.find((k) => k.id === id);
    if (!c) return;
    const master = c.rol === 'master';
    mostrar(x, y, [
      { txt: 'Abrir', ico: 'campanas', accion: () => { TAB.ir('campanas'); TAB.acc.abrirCampana(id); } },
      { txt: 'Copiar código', ico: 'llave', accion: () => TAB.copiar(c.codigo, 'Código copiado: ' + c.codigo) },
      { txt: 'Invitar', ico: 'invitar', accion: () => invitarACampana(id) },
      { sep: true },
      { txt: 'Editar campaña', ico: 'libreta', off: !master, motivo: 'Solo el master', accion: () => TAB.acc.editarCampana(id) },
      { txt: 'Preparar mapas', ico: 'mapa', off: !master, motivo: 'Solo el master', accion: () => TAB.acc.prepararMapas(id) },
      { txt: 'Renombrar', ico: 'libreta', off: !master, motivo: 'Solo el master', accion: () => renombrar(id) },
      { txt: 'Salir de la campaña', ico: 'salir', off: master, motivo: 'Eres el master: bórrala', accion: () => salirDeCampana(id) },
      master ? { sep: true } : null,
      master ? { txt: 'Borrar campaña', ico: 'a_atacar', peligro: true, accion: () => borrarCampana(id) } : null,
    ], c.nombre);
  }

  function deAmigo(uid, x, y) {
    const p = perfilDe(uid);
    const amigo = est.amigos.includes(uid);
    mostrar(x, y, [
      amigo ? { txt: 'Invitar a partida', ico: 'invitar', accion: () => invitarAPartida(uid) } : null,
      { txt: 'Ver perfil', ico: 'grupo', accion: () => verPerfil(uid) },
      { txt: 'Copiar usuario', ico: 'llave', accion: () => TAB.copiar(p.usuario || '', 'Usuario copiado.') },
      amigo ? { sep: true } : null,
      amigo ? { txt: 'Quitar amigo', ico: 'salir', peligro: true, accion: () => quitarAmigo(uid) } : null,
    ], p.nombre || p.usuario);
  }

  function deMiPerfil(x, y) {
    mostrar(x, y, [
      { txt: 'Ver mi perfil', ico: 'grupo', accion: () => verPerfil(est.yo.id) },
      { txt: 'Copiar mi usuario', ico: 'llave', accion: () => TAB.copiar(est.perfil.usuario, 'Usuario copiado.') },
      { txt: 'Ajustes', ico: 'ajustes', accion: () => TAB.ajustes.abrir() },
      { sep: true },
      { txt: 'Cerrar sesión', ico: 'salir', peligro: true, accion: () => TAB.acc.salir() },
    ], est.perfil && est.perfil.nombre);
  }

  document.addEventListener('contextmenu', (e) => {
    if (!est.yo) return;
    const camp = e.target.closest('[data-ctx-camp]');
    const ami = e.target.closest('[data-ctx-amigo]');
    const yo = e.target.closest('#yo');
    if (!camp && !ami && !yo) { cerrar(); if (!e.target.closest('input, textarea')) e.preventDefault(); return; }
    e.preventDefault();
    if (camp) deCampana(camp.dataset.ctxCamp, e.clientX, e.clientY);
    else if (ami) deAmigo(ami.dataset.ctxAmigo, e.clientX, e.clientY);
    else deMiPerfil(e.clientX, e.clientY);
  });

  Object.assign(TAB.acc, { verPerfil, invitarAPartida, invitarACampana, renombrar, salirDeCampana, borrarCampana, quitarAmigo });
  TAB.menu = { mostrar, cerrar, deCampana, deAmigo, deMiPerfil };
})();
