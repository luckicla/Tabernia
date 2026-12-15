'use strict';
// Panel lateral de amigos: se abre y se cierra con la Mayúscula derecha (o el botón de la barra).
(function () {
  const TAB = window.TAB;
  const { $, esc, sb, est } = TAB;
  let abierto = false;
  let escalonar = false;

  const panel = $('panel-amigos');
  const velo = $('velo-amigos');

  function estadoDe(u) {
    const c = est.conectados[u];
    if (!c) return '<div class="sub">Desconectado</div>';
    if (c.estado === 'jugando') return `<div class="sub ambar">En la mesa${c.campana_nombre ? ': ' + esc(c.campana_nombre) : ''}</div>`;
    return '<div class="sub verde">En la taberna</div>';
  }

  function fila(u, extra, i) {
    const p = est.perfiles[u] || {};
    const c = est.conectados[u];
    return `<div class="amigo ${c ? 'conectado' : 'desconectado'}" data-ctx-amigo="${esc(u)}" style="--i:${i}">
      <div class="av-caja">${TAB.avatarImg(p)}<span class="punto ${c ? (c.estado === 'jugando' ? 'ambar' : 'verde') : ''}"></span></div>
      <div class="amigo-datos"><div class="nom">${esc(p.nombre || p.usuario || '...')}</div>${estadoDe(u)}</div>${extra || ''}</div>`;
  }

  function pintar() {
    const lista = $('lista-amigos');
    if (!lista) return;
    const q = $('amigo-nombre').value.trim().toLowerCase();
    const coincide = (u) => { const p = est.perfiles[u] || {}; return !q || (p.nombre || '').toLowerCase().includes(q) || (p.usuario || '').toLowerCase().includes(q); };
    let i = 0;
    let h = '';
    const pend = est.pendientesDe.filter(coincide);
    if (pend.length) {
      h += `<div class="grupo-tit">Solicitudes (${pend.length})</div>`;
      h += pend.map((u) => fila(u, `<div class="amigo-bt"><button class="btn-laton pequeno" data-ok="${esc(u)}">Aceptar</button><button class="btn-osc pequeno" data-no="${esc(u)}">No</button></div>`, i++)).join('');
    }
    const on = est.amigos.filter((u) => est.conectados[u] && coincide(u));
    const off = est.amigos.filter((u) => !est.conectados[u] && coincide(u));
    const inv = (u) => `<div class="amigo-bt"><button class="btn-osc pequeno" data-inv="${esc(u)}">Invitar</button></div>`;
    if (on.length) h += `<div class="grupo-tit">Conectados (${on.length})</div>` + on.map((u) => fila(u, inv(u), i++)).join('');
    if (off.length) h += `<div class="grupo-tit">Desconectados (${off.length})</div>` + off.map((u) => fila(u, inv(u), i++)).join('');
    const env = (est.enviadas || []).filter(coincide);
    if (env.length) h += `<div class="grupo-tit">Esperando respuesta</div>` + env.map((u) => fila(u, '<div class="amigo-bt"><span class="sub">Enviada</span></div>', i++)).join('');
    if (!h) {
      h = q
        ? `<div class="pa-vacio">Nadie en tu lista se llama así.<br>Pulsa <b>Añadir</b> para pedir amistad a <b>${esc($('amigo-nombre').value.trim())}</b>.</div>`
        : '<div class="pa-vacio">Añade a tus amigos con su nombre de usuario de Discord. Tienen que haber entrado una vez en Tabernia. También puedes pasarles el enlace de abajo.</div>';
    }
    lista.innerHTML = h;
    lista.classList.toggle('escalona', escalonar && TAB.animar());
    escalonar = false;
    lista.querySelectorAll('button[data-ok],button[data-no]').forEach((b) => b.addEventListener('click', async () => {
      b.disabled = true;
      const acepta = !!b.dataset.ok;
      const { error } = await sb.rpc('tab_responder_amistad', { p_de: b.dataset.ok || b.dataset.no, p_aceptar: acepta });
      if (error) TAB.aviso(TAB.textoError(error), 'error'); else TAB.aviso(acepta ? 'Ya sois amigos.' : 'Solicitud rechazada.', 'ok');
      TAB.acc.recargar();
    }));
    lista.querySelectorAll('button[data-inv]').forEach((b) => b.addEventListener('click', () => TAB.acc.invitarAPartida(b.dataset.inv)));
    insignia();
  }

  function insignia() {
    const n = $('amigos-n');
    const solic = est.pendientesDe.length;
    const conectados = est.amigos.filter((u) => est.conectados[u]).length;
    const v = solic || conectados;
    n.textContent = v;
    n.classList.toggle('oculto', !v);
    n.classList.toggle('alerta', !!solic);
    n.title = solic ? 'Solicitudes de amistad' : 'Amigos conectados';
  }

  function opcionesCampana() {
    const s = $('inv-campana');
    const antes = s.value;
    s.innerHTML = '<option value="">Solo como amigo</option>' + est.campanas.map((c) => `<option value="${esc(c.id)}">Con el código de: ${esc(c.nombre)}</option>`).join('');
    const quiere = antes || (est.sel ? est.sel.id : '');
    if ([...s.options].some((o) => o.value === quiere)) s.value = quiere;
  }

  function abrir(enfocar) {
    if (!est.yo) return;
    abierto = true;
    escalonar = true;
    opcionesCampana();
    pintar();
    panel.classList.add('abierto');
    velo.classList.add('abierto');
    panel.setAttribute('aria-hidden', 'false');
    TAB.sonar('perg', 0.6);
    $('btn-amigos').classList.add('act');
    if (enfocar) setTimeout(() => $('amigo-nombre').focus(), 60);
    $('pa-atajo').textContent = TAB.cfg ? TAB.etiquetaCombo(TAB.cfg.controles.amigos) : '';
  }
  function cerrar() {
    if (!abierto) return;
    abierto = false;
    panel.classList.remove('abierto');
    velo.classList.remove('abierto');
    panel.setAttribute('aria-hidden', 'true');
    $('btn-amigos').classList.remove('act');
    if (document.activeElement && panel.contains(document.activeElement)) document.activeElement.blur();
    TAB.sonar('perg', 0.4);
  }

  async function anadir(nombre) {
    const n = (nombre != null ? nombre : $('amigo-nombre').value).trim();
    if (!n) return;
    const { error } = await sb.rpc('tab_pedir_amistad', { p_nombre: n });
    if (error) return TAB.aviso(TAB.textoError(error), 'error');
    $('amigo-nombre').value = '';
    TAB.aviso('Solicitud enviada.', 'ok');
    await TAB.acc.recargar();
  }

  function init() {
    $('btn-amigos').addEventListener('click', () => (abierto ? cerrar() : abrir()));
    $('pa-cerrar').addEventListener('click', cerrar);
    velo.addEventListener('mousedown', cerrar);
    $('btn-amigo').addEventListener('click', () => anadir());
    $('amigo-nombre').addEventListener('input', pintar);
    $('amigo-nombre').addEventListener('keydown', (e) => {
      if (e.key === 'Enter') { const q = $('amigo-nombre').value.trim().toLowerCase(); const hay = est.amigos.concat(est.pendientesDe).some((u) => { const p = est.perfiles[u] || {}; return (p.usuario || '').toLowerCase() === q; }); if (!hay) anadir(); }
    });
    $('btn-inv-discord').addEventListener('click', () => {
      const cid = $('inv-campana').value;
      const c = est.campanas.find((x) => x.id === cid);
      TAB.copiar(TAB.enlaceInvitacion(c ? c.codigo : ''), c ? `Enlace copiado, con el código de "${c.nombre}". Pégalo en Discord.` : 'Enlace copiado. Pégalo en Discord.');
    });
  }

  TAB.acc.anadirAmigo = anadir;
  TAB.amigos = { init, abrir, cerrar, pintar, opcionesCampana, estaAbierto: () => abierto, alternar: () => (abierto ? cerrar() : abrir()) };
})();
