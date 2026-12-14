'use strict';
// Lógica de la ventana del launcher: cuenta, campañas, amigos, invitaciones y juego.
(function () {
  const C = window.TAB_CONFIG;
  const sb = window.supabase.createClient(C.SUPABASE_URL, C.SUPABASE_CLAVE, {
    auth: { flowType: 'pkce', persistSession: true, autoRefreshToken: true, detectSessionInUrl: false, storage: window.localStorage },
  });
  const $ = (id) => document.getElementById(id);
  const esc = (s) => String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

  const est = {
    yo: null, perfil: null, campanas: [], sel: null, miembros: [], amigos: [], pendientesDe: [], invitaciones: [],
    perfiles: {}, conectados: {}, canal: null, juego: null, buscado: null, ocupado: false,
  };
  const beta = () => localStorage.getItem('tab_beta') === '1';

  function aviso(txt) {
    const t = $('toast');
    t.textContent = txt;
    t.classList.remove('oculto');
    clearTimeout(aviso.t);
    aviso.t = setTimeout(() => t.classList.add('oculto'), 4000);
  }

  const ERRORES = {
    codigo_no_existe: 'Ese código no es de ninguna campaña.',
    no_existe: 'No encuentro a nadie con ese nombre. Tiene que haber entrado antes en Tabernia.',
    eres_tu: 'Ese eres tú.',
    ya_esta_dentro: 'Ya está en la campaña.',
    no_eres_miembro: 'No estás en esa campaña.',
    sin_sesion: 'Se ha cerrado la sesión. Vuelve a entrar.',
  };
  function textoError(e) {
    const m = String((e && (e.message || e.error_description)) || e || '');
    for (const k of Object.keys(ERRORES)) if (m.includes(k)) return ERRORES[k];
    return 'Algo ha fallado: ' + m;
  }

  function avatarImg(p, clase) {
    const url = p && p.avatar_url;
    return url ? `<img class="avatar ${clase || 'peq'}" src="${esc(url)}" alt="">` : `<div class="avatar ${clase || 'peq'}"></div>`;
  }

  // ------------------------------------------------------------ entrar y salir
  async function entrarDiscord() {
    const btn = $('btn-discord');
    btn.disabled = true;
    $('login-estado').textContent = 'Esperando a Discord...';
    try {
      const { data, error } = await sb.auth.signInWithOAuth({ provider: 'discord', options: { redirectTo: C.REDIRECCION, skipBrowserRedirect: true } });
      if (error) throw error;
      const vuelta = await window.tab.discord(data.url);
      if (!vuelta) { $('login-estado').textContent = 'Has cerrado la ventana de Discord.'; return; }
      const u = new URL(vuelta);
      const code = u.searchParams.get('code');
      if (!code) throw new Error(u.searchParams.get('error_description') || 'Discord no ha devuelto el permiso');
      const r = await sb.auth.exchangeCodeForSession(code);
      if (r.error) throw r.error;
      await alEntrar(r.data.session);
    } catch (e) {
      $('login-estado').textContent = textoError(e);
    } finally {
      btn.disabled = false;
    }
  }

  async function alEntrar(sesion) {
    est.yo = sesion.user;
    const { data, error } = await sb.rpc('tab_asegurar_perfil');
    if (error) { $('login-estado').textContent = textoError(error); return; }
    est.perfil = data;
    est.perfiles[data.id] = data;
    $('yo-nombre').textContent = data.nombre;
    $('yo-avatar').src = data.avatar_url || '';
    $('pantalla-login').classList.add('oculto');
    $('pantalla-inicio').classList.remove('oculto');
    conectarPresencia();
    await recargar();
    comprobarJuego();
  }

  async function salir() {
    if (est.canal) { try { await sb.removeChannel(est.canal); } catch (e) { /* nada */ } est.canal = null; }
    await sb.auth.signOut();
    est.yo = null;
    $('pantalla-inicio').classList.add('oculto');
    $('pantalla-login').classList.remove('oculto');
    $('login-estado').textContent = '';
  }

  // ------------------------------------------------------------ datos
  async function perfilesDe(ids) {
    const faltan = [...new Set(ids)].filter((id) => id && !est.perfiles[id]);
    if (faltan.length) {
      const { data } = await sb.from('tab_perfiles').select('id,usuario,nombre,avatar_url').in('id', faltan);
      (data || []).forEach((p) => { est.perfiles[p.id] = p; });
    }
  }

  async function recargar() {
    if (!est.yo) return;
    const uid = est.yo.id;
    const [m, a, inv] = await Promise.all([
      sb.from('tab_miembros').select('rol, campana').eq('usuario', uid),
      sb.from('tab_amistades').select('de,para,estado').or(`de.eq.${uid},para.eq.${uid}`),
      sb.from('tab_invitaciones').select('id,campana,de,campana_nombre').eq('para', uid).eq('estado', 'pendiente'),
    ]);
    const ids = (m.data || []).map((x) => x.campana);
    let camp = [];
    if (ids.length) {
      const r = await sb.from('tab_campanas').select('id,nombre,codigo,master,jugada').in('id', ids).order('jugada', { ascending: false });
      camp = r.data || [];
    }
    const rol = {};
    (m.data || []).forEach((x) => { rol[x.campana] = x.rol; });
    est.campanas = camp.map((c) => Object.assign({}, c, { rol: rol[c.id] }));
    const am = a.data || [];
    est.amigos = am.filter((x) => x.estado === 'aceptada').map((x) => (x.de === uid ? x.para : x.de));
    est.pendientesDe = am.filter((x) => x.estado === 'pendiente' && x.para === uid).map((x) => x.de);
    est.invitaciones = inv.data || [];
    await perfilesDe(est.amigos.concat(est.pendientesDe, est.invitaciones.map((i) => i.de)));
    pintarCampanas();
    pintarAmigos();
    pintarInvitaciones();
    if (est.sel) await abrirCampana(est.sel.id, true);
  }

  // ------------------------------------------------------------ campañas
  function pintarCampanas() {
    const l = $('lista-campanas');
    if (!est.campanas.length) {
      l.innerHTML = '<div class="vacio">Aún no tienes campañas. Crea una o entra con el código que te pase tu master.</div>';
      return;
    }
    l.innerHTML = est.campanas.map((c) => `
      <div class="camp ${est.sel && est.sel.id === c.id ? 'sel' : ''}" data-id="${esc(c.id)}">
        <div class="camp-nombre">${esc(c.nombre)}</div>
        <div class="camp-rol">${c.rol === 'master' ? 'Diriges tú' : 'Juegas'}</div>
        <button class="btn-claro pequeno">Abrir</button>
      </div>`).join('');
    l.querySelectorAll('.camp').forEach((el) => el.addEventListener('click', () => abrirCampana(el.dataset.id)));
  }

  async function abrirCampana(id, silencioso) {
    const c = est.campanas.find((x) => x.id === id);
    if (!c) { est.sel = null; $('detalle').classList.add('oculto'); return; }
    est.sel = c;
    if (!silencioso) pintarCampanas();
    $('detalle').classList.remove('oculto');
    $('det-rol').textContent = c.rol === 'master' ? 'Diriges tú' : 'Juegas en esta campaña';
    $('det-nombre').textContent = c.nombre;
    $('det-codigo').textContent = c.codigo;
    const { data } = await sb.from('tab_miembros').select('usuario,rol').eq('campana', id);
    est.miembros = data || [];
    await perfilesDe(est.miembros.map((x) => x.usuario));
    $('det-miembros').innerHTML = est.miembros.map((x) => {
      const p = est.perfiles[x.usuario] || {};
      return `<div class="persona">${avatarImg(p)}<div><div class="nom">${esc(p.nombre || '...')}</div><div class="sub">${x.rol === 'master' ? 'Master' : 'Jugador'}</div></div></div>`;
    }).join('');
    const dentro = new Set(est.miembros.map((x) => x.usuario));
    const libres = est.amigos.filter((u) => !dentro.has(u));
    $('det-invitar').innerHTML = libres.length
      ? libres.map((u) => {
        const p = est.perfiles[u] || {};
        return `<div class="persona">${avatarImg(p)}<div class="nom">${esc(p.nombre)}</div><button class="btn-claro pequeno" data-u="${esc(u)}" style="margin-left:auto">Invitar</button></div>`;
      }).join('')
      : '<div class="vacio">Todos tus amigos están ya dentro, o aún no tienes amigos añadidos. También pueden entrar con el código.</div>';
    $('det-invitar').querySelectorAll('button[data-u]').forEach((b) => b.addEventListener('click', async () => {
      b.disabled = true;
      const { error } = await sb.rpc('tab_invitar', { p_campana: id, p_usuario: b.dataset.u });
      if (error) { aviso(textoError(error)); b.disabled = false; } else { b.textContent = 'Invitado'; }
    }));
    pintarJuego();
  }

  function pedirTexto(titulo, boton) {
    return new Promise((res) => {
      $('dlg-titulo').textContent = titulo;
      $('dlg-ok').textContent = boton;
      $('dlg-input').value = '';
      $('dialogo').classList.remove('oculto');
      $('dlg-input').focus();
      const cerrar = (v) => { $('dialogo').classList.add('oculto'); $('dlg-ok').onclick = null; $('dlg-no').onclick = null; $('dlg-input').onkeydown = null; res(v); };
      $('dlg-ok').onclick = () => cerrar($('dlg-input').value.trim());
      $('dlg-no').onclick = () => cerrar(null);
      $('dlg-input').onkeydown = (e) => { if (e.key === 'Enter') cerrar($('dlg-input').value.trim()); if (e.key === 'Escape') cerrar(null); };
    });
  }

  async function nuevaCampana() {
    const nombre = await pedirTexto('Nueva campaña', 'Crear');
    if (!nombre) return;
    const { data, error } = await sb.rpc('tab_crear_campana', { p_nombre: nombre });
    if (error) return aviso(textoError(error));
    await recargar();
    abrirCampana(data.id);
  }

  async function unirme() {
    const codigo = $('codigo').value.trim();
    if (!codigo) return;
    const { data, error } = await sb.rpc('tab_unirse_con_codigo', { p_codigo: codigo });
    if (error) return aviso(textoError(error));
    $('codigo').value = '';
    await recargar();
    abrirCampana(data);
  }

  // ------------------------------------------------------------ amigos e invitaciones
  function pintarAmigos() {
    const fila = (u, extra) => {
      const p = est.perfiles[u] || {};
      const c = est.conectados[u];
      const sub = c ? (c.estado === 'jugando' ? `<div class="sub ambar">En la mesa${c.campana_nombre ? ': ' + esc(c.campana_nombre) : ''}</div>` : '<div class="sub verde">En la taberna</div>') : '<div class="sub">Desconectado</div>';
      return `<div class="amigo ${c ? '' : 'desconectado'}">${avatarImg(p)}<div><div class="nom">${esc(p.nombre || p.usuario || '...')}</div>${sub}</div>${extra || ''}</div>`;
    };
    let h = '';
    if (est.pendientesDe.length) {
      h += '<div class="grupo-tit">Quieren ser tus amigos</div>';
      h += est.pendientesDe.map((u) => fila(u, `<button class="btn-osc pequeno" data-ok="${esc(u)}">Aceptar</button><button class="btn-osc pequeno" data-no="${esc(u)}">No</button>`)).join('');
    }
    const on = est.amigos.filter((u) => est.conectados[u]);
    const off = est.amigos.filter((u) => !est.conectados[u]);
    if (on.length) h += `<div class="grupo-tit">Conectados</div>` + on.map((u) => fila(u)).join('');
    if (off.length) h += `<div class="grupo-tit">Desconectados</div>` + off.map((u) => fila(u)).join('');
    if (!h) h = '<div class="sub" style="color:var(--gris)">Añade a tus amigos con su nombre de usuario de Discord. Tienen que haber entrado una vez en Tabernia.</div>';
    $('lista-amigos').innerHTML = h;
    $('lista-amigos').querySelectorAll('button[data-ok],button[data-no]').forEach((b) => b.addEventListener('click', async () => {
      const acepta = !!b.dataset.ok;
      const { error } = await sb.rpc('tab_responder_amistad', { p_de: b.dataset.ok || b.dataset.no, p_aceptar: acepta });
      if (error) aviso(textoError(error));
      recargar();
    }));
  }

  async function anadirAmigo() {
    const n = $('amigo-nombre').value.trim();
    if (!n) return;
    const { error } = await sb.rpc('tab_pedir_amistad', { p_nombre: n });
    if (error) return aviso(textoError(error));
    $('amigo-nombre').value = '';
    aviso('Solicitud enviada.');
    recargar();
  }

  function pintarInvitaciones() {
    $('invitaciones').innerHTML = est.invitaciones.map((i) => {
      const p = est.perfiles[i.de] || {};
      const ini = esc((p.nombre || '?').slice(0, 1).toUpperCase());
      return `<div class="pergamino carta"><div class="sello">${ini}</div><div class="etiqueta">Te han invitado</div>
        <div class="texto">${esc(p.nombre || 'Alguien')} te espera en <i>${esc(i.campana_nombre || 'una campaña')}</i>. Trae tu personaje.</div>
        <div class="botones"><button class="btn-rojo" data-si="${esc(i.id)}">Aceptar</button><button class="btn-claro" data-no="${esc(i.id)}">Ahora no</button></div></div>`;
    }).join('');
    $('invitaciones').querySelectorAll('button').forEach((b) => b.addEventListener('click', async () => {
      const si = !!b.dataset.si;
      const { data, error } = await sb.rpc('tab_responder_invitacion', { p_id: b.dataset.si || b.dataset.no, p_aceptar: si });
      if (error) return aviso(textoError(error));
      await recargar();
      if (si && data) abrirCampana(data);
    }));
  }

  // ------------------------------------------------------------ presencia (quién está conectado)
  function conectarPresencia(estado, campana) {
    if (!est.yo) return;
    const info = { estado: estado || 'taberna', campana_nombre: campana || '' };
    if (est.canal) { est.canal.track(info); return; }
    const canal = sb.channel('tabernia-presencia', { config: { presence: { key: est.yo.id } } });
    canal.on('presence', { event: 'sync' }, () => {
      const st = canal.presenceState();
      est.conectados = {};
      Object.keys(st).forEach((k) => { est.conectados[k] = st[k][0] || {}; });
      pintarAmigos();
    });
    canal.subscribe((s) => { if (s === 'SUBSCRIBED') canal.track(info); });
    est.canal = canal;
  }

  // ------------------------------------------------------------ juego
  async function comprobarJuego() {
    est.juego = await window.tab.juego.estado();
    est.buscado = await window.tab.juego.buscar(beta());
    pintarJuego();
  }

  function pintarJuego(progreso) {
    const d = $('det-juego');
    if (!d) return;
    const inst = est.juego && est.juego.instalado;
    const b = est.buscado;
    let txt = '';
    if (typeof progreso === 'number') {
      txt = `Descargando el juego... ${Math.round(progreso * 100)}%<div class="barra-prog"><div style="width:${Math.round(progreso * 100)}%"></div></div>`;
    } else if (b && b.error === 'sin_versiones' && !inst) {
      txt = 'El juego todavía no tiene ninguna versión publicada.';
    } else if (b && b.error && !inst) {
      txt = 'No he podido mirar si hay versión del juego (sin conexión con GitHub).';
    } else if (inst && b && b.version && window.TAB_comparar(b.version, inst.version) > 0) {
      txt = `Hay una versión nueva del juego (${esc(b.version)}). Se instalará al entrar a la mesa.`;
    } else if (inst) {
      txt = `Juego ${esc(inst.version)} instalado.`;
    } else if (b && b.version) {
      txt = `Al entrar se descargará el juego (${esc(b.version)}, ${Math.round((b.tam || 0) / 1048576)} MB).`;
    }
    d.innerHTML = txt;
  }

  window.TAB_comparar = function (a, b) {
    const p = (v) => String(v).split(/[.-]/).map((n) => (isNaN(+n) ? 0 : +n));
    const x = p(a), y = p(b);
    for (let i = 0; i < Math.max(x.length, y.length); i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) > (y[i] || 0) ? 1 : -1;
    return 0;
  };

  async function jugar() {
    if (!est.sel || est.ocupado) return;
    est.ocupado = true;
    $('btn-jugar').disabled = true;
    try {
      if (!est.buscado || est.buscado.error) est.buscado = await window.tab.juego.buscar(beta());
      const inst = est.juego && est.juego.instalado;
      const b = est.buscado;
      if (!inst || (b && b.version && window.TAB_comparar(b.version, inst.version) > 0)) {
        if (!b || !b.version) { aviso('El juego todavía no está disponible para descargar.'); return; }
        const r = await window.tab.juego.instalar(b);
        if (!r.ok) { aviso('No se ha podido instalar el juego: ' + r.error); return; }
        est.juego = await window.tab.juego.estado();
      }
      const { data } = await sb.auth.getSession();
      const s = data.session;
      if (!s) { aviso('Se ha cerrado la sesión. Vuelve a entrar.'); return salir(); }
      const r = await window.tab.juego.jugar({
        url: C.SUPABASE_URL,
        clave: C.SUPABASE_CLAVE,
        access_token: s.access_token,
        refresh_token: s.refresh_token,
        expira: s.expires_at,
        usuario: { id: est.perfil.id, nombre: est.perfil.nombre, avatar_url: est.perfil.avatar_url },
        campana: { id: est.sel.id, nombre: est.sel.nombre, rol: est.sel.rol },
      });
      if (!r.ok) { aviso('No se ha podido abrir el juego: ' + r.error); return; }
      conectarPresencia('jugando', est.sel.nombre);
    } finally {
      est.ocupado = false;
      $('btn-jugar').disabled = false;
      pintarJuego();
    }
  }

  // ------------------------------------------------------------ arranque
  window.tab.juego.alProgreso((p) => pintarJuego(p));
  window.tab.juego.alCerrar(() => { conectarPresencia('taberna'); recargar(); });
  window.tab.act.alEstado((s) => {
    const a = $('aviso-act');
    if (s.estado === 'lista') {
      a.innerHTML = `Versión ${esc(s.version)} del launcher lista <button class="btn-osc pequeno" id="btn-act">Reiniciar ahora</button>`;
      a.classList.remove('oculto');
      $('btn-act').onclick = () => window.tab.act.instalar();
    } else if (s.estado === 'descargando') {
      a.textContent = 'Descargando actualización del launcher...';
      a.classList.remove('oculto');
    }
  });

  $('btn-discord').addEventListener('click', entrarDiscord);
  $('btn-salir').addEventListener('click', salir);
  $('btn-nueva').addEventListener('click', nuevaCampana);
  $('btn-unirme').addEventListener('click', unirme);
  $('codigo').addEventListener('keydown', (e) => { if (e.key === 'Enter') unirme(); });
  $('btn-amigo').addEventListener('click', anadirAmigo);
  $('amigo-nombre').addEventListener('keydown', (e) => { if (e.key === 'Enter') anadirAmigo(); });
  $('btn-jugar').addEventListener('click', jugar);
  window.addEventListener('focus', () => recargar());
  setInterval(() => recargar(), 20000);

  window.tab.app().then((a) => { document.querySelectorAll('.v-launcher').forEach((e) => { e.textContent = a.version; }); });
  sb.auth.getSession().then(({ data }) => { if (data.session) alEntrar(data.session); });
})();
