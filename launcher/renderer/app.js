'use strict';
// Lógica principal de la ventana: cuenta, inicio, campañas, invitaciones y juego.
(function () {
  const TAB = window.TAB;
  const { C, sb, est, $, esc } = TAB;
  const VISTAS = ['inicio', 'campanas', 'creador', 'criaturas', 'ajustes'];

  const beta = () => !!(TAB.cfg && TAB.cfg.juego.canal_beta);
  const comparar = (a, b) => {
    const p = (v) => String(v).split(/[.-]/).map((n) => (isNaN(+n) ? 0 : +n));
    const x = p(a), y = p(b);
    for (let i = 0; i < Math.max(x.length, y.length); i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) > (y[i] || 0) ? 1 : -1;
    return 0;
  };
  // Hace que una lista aparezca escalonada solo un momento (para que los repintados no la repitan).
  function escalonar(el, ms) {
    if (!el || !TAB.animar()) return;
    el.classList.add('escalona');
    clearTimeout(el._esc);
    el._esc = setTimeout(() => el.classList.remove('escalona'), ms || 900);
  }

  // ------------------------------------------------------------ vistas
  function ir(vista) {
    if (!VISTAS.includes(vista)) return;
    est.vista = vista;
    VISTAS.forEach((v) => {
      const el = $('vista-' + v);
      const activa = v === vista;
      el.classList.toggle('oculto', !activa);
      if (activa) { el.classList.remove('entra'); void el.offsetWidth; el.classList.add('entra'); }
    });
    document.querySelectorAll('.nav-btn').forEach((b) => b.classList.toggle('act', b.dataset.vista === vista));
    if (vista === 'ajustes') TAB.ajustes.pintar();
    if (vista === 'campanas') { pintarCampanas(); escalonar($('lista-campanas')); }
    if (vista === 'inicio') { pintarInicio(); escalonar($('vista-inicio'), 1200); }
    if (TAB.amigos.estaAbierto()) TAB.amigos.cerrar();
  }
  TAB.gancho.ir = ir;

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
      $('login-estado').textContent = TAB.textoError(e);
    } finally {
      btn.disabled = false;
    }
  }

  async function alEntrar(sesion) {
    est.yo = sesion.user;
    const { data, error } = await sb.rpc('tab_asegurar_perfil');
    if (error) { $('login-estado').textContent = TAB.textoError(error); return; }
    est.perfil = data;
    est.perfiles[data.id] = data;
    $('yo-nombre').textContent = data.nombre;
    $('yo-avatar').src = data.avatar_url || '';
    $('pantalla-login').classList.add('oculto');
    const app = $('pantalla-app');
    app.classList.remove('oculto', 'entra'); void app.offsetWidth; app.classList.add('entra');
    TAB.amigos.opcionesCampana();
    conectarPresencia();
    ir('inicio');
    await recargar();
    comprobarJuego();
    comprobarServidor();
    if (est.invitacionPendiente) { const i = est.invitacionPendiente; est.invitacionPendiente = null; mostrarInvitacionEnlace(i); }
  }

  async function salir() {
    if (est.canal) { try { await sb.removeChannel(est.canal); } catch (e) { /* nada */ } est.canal = null; }
    await sb.auth.signOut();
    est.yo = null; est.sel = null; est.campanas = []; est.amigos = []; est.conectados = {};
    TAB.amigos.cerrar();
    $('detalle').classList.add('oculto');
    $('pantalla-app').classList.add('oculto');
    const l = $('pantalla-login');
    l.classList.remove('oculto', 'entra'); void l.offsetWidth; l.classList.add('entra');
    $('login-estado').textContent = '';
  }
  TAB.acc.salir = salir;

  // ------------------------------------------------------------ datos
  async function perfilesDe(ids) {
    const faltan = [...new Set(ids)].filter((id) => id && !est.perfiles[id]);
    if (faltan.length) {
      const { data } = await sb.from('tab_perfiles').select('id,usuario,nombre,avatar_url').in('id', faltan);
      (data || []).forEach((p) => { est.perfiles[p.id] = p; });
    }
  }
  TAB.acc.perfilesDe = perfilesDe;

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
      // "ajustes" existe desde la migración 003; si aún no está aplicada se pide sin esa columna
      let r = await sb.from('tab_campanas').select('id,nombre,codigo,master,jugada,ajustes').in('id', ids).order('jugada', { ascending: false });
      if (r.error) r = await sb.from('tab_campanas').select('id,nombre,codigo,master,jugada').in('id', ids).order('jugada', { ascending: false });
      camp = r.data || [];
    }
    const rol = {};
    (m.data || []).forEach((x) => { rol[x.campana] = x.rol; });
    est.campanas = camp.map((c) => Object.assign({ ajustes: {} }, c, { rol: rol[c.id] }));
    await TAB.precargarImagenes(est.campanas.map((c) => c.ajustes && c.ajustes.portada));
    const am = a.data || [];
    est.amigos = am.filter((x) => x.estado === 'aceptada').map((x) => (x.de === uid ? x.para : x.de));
    est.pendientesDe = am.filter((x) => x.estado === 'pendiente' && x.para === uid).map((x) => x.de);
    est.enviadas = am.filter((x) => x.estado === 'pendiente' && x.de === uid).map((x) => x.para);
    est.invitaciones = inv.data || [];
    await perfilesDe(est.amigos.concat(est.pendientesDe, est.enviadas, est.invitaciones.map((i) => i.de)));
    pintarCampanas();
    pintarAmigos();
    pintarInvitaciones();
    pintarInicio();
    TAB.amigos.opcionesCampana();
    if (est.sel) await abrirCampana(est.sel.id, true);
  }
  TAB.acc.recargar = recargar;

  // ------------------------------------------------------------ campañas
  const portadaDe = (c) => TAB.miniatura(c && c.ajustes && c.ajustes.portada);

  function pintarCampanas() {
    const l = $('lista-campanas');
    if (!est.campanas.length) {
      l.innerHTML = '<div class="vacio">Aún no tienes campañas. Crea una o entra con el código que te pase tu master.</div>';
      return;
    }
    l.innerHTML = est.campanas.map((c, i) => {
      const por = portadaDe(c);
      return `<div class="camp ${est.sel && est.sel.id === c.id ? 'sel' : ''}" data-id="${esc(c.id)}" data-ctx-camp="${esc(c.id)}" style="--i:${i}">
        <div class="camp-portada">${por ? `<img src="${esc(por)}" alt="">` : TAB.ico('campanas', 40)}</div>
        <div class="camp-nombre">${esc(c.nombre)}</div>
        <div class="camp-rol">${c.rol === 'master' ? 'Diriges tú' : 'Juegas'}</div>
        <div class="camp-botones"><button class="btn-claro pequeno">Abrir</button>${c.rol === 'master' ? '<button class="btn-claro pequeno camp-editar" title="Editar nombre, descripción, portada y reglas">Editar</button><button class="btn-claro pequeno camp-mapas" title="Preparar los mapas de esta campaña en el creador">Mapas</button>' : ''}</div>
      </div>`;
    }).join('');
    l.querySelectorAll('.camp').forEach((el) => el.addEventListener('click', () => abrirCampana(el.dataset.id)));
    l.querySelectorAll('.camp-editar').forEach((b) => b.addEventListener('click', (ev) => { ev.stopPropagation(); TAB.acc.editarCampana(b.closest('.camp').dataset.id); }));
    l.querySelectorAll('.camp-mapas').forEach((b) => b.addEventListener('click', (ev) => { ev.stopPropagation(); TAB.acc.prepararMapas(b.closest('.camp').dataset.id); }));
  }

  async function abrirCampana(id, silencioso) {
    const c = est.campanas.find((x) => x.id === id);
    if (!c) { est.sel = null; $('detalle').classList.add('oculto'); return; }
    const cambia = !est.sel || est.sel.id !== id;
    est.sel = c;
    if (!silencioso) pintarCampanas();
    const det = $('detalle');
    det.classList.remove('oculto');
    if (cambia && TAB.animar()) { det.classList.remove('entra'); void det.offsetWidth; det.classList.add('entra'); }
    $('det-rol').textContent = c.rol === 'master' ? 'Diriges tú' : 'Juegas en esta campaña';
    $('det-nombre').textContent = c.nombre;
    $('det-master').classList.toggle('oculto', c.rol !== 'master');
    $('det-codigo').textContent = c.codigo;
    const desc = c.ajustes && c.ajustes.descripcion;
    $('det-desc').textContent = desc || '';
    $('det-desc').classList.toggle('oculto', !desc);
    const { data } = await sb.from('tab_miembros').select('usuario,rol').eq('campana', id);
    est.miembros = data || [];
    await perfilesDe(est.miembros.map((x) => x.usuario));
    $('det-miembros').innerHTML = est.miembros.map((x) => {
      const p = est.perfiles[x.usuario] || {};
      return `<div class="persona" data-ctx-amigo="${x.usuario === est.yo.id ? '' : esc(x.usuario)}">${TAB.avatarImg(p)}<div><div class="nom">${esc(p.nombre || '...')}</div><div class="sub">${x.rol === 'master' ? 'Master' : 'Jugador'}</div></div></div>`;
    }).join('');
    const dentro = new Set(est.miembros.map((x) => x.usuario));
    const libres = est.amigos.filter((u) => !dentro.has(u));
    $('det-invitar').innerHTML = libres.length
      ? libres.map((u) => {
        const p = est.perfiles[u] || {};
        return `<div class="persona" data-ctx-amigo="${esc(u)}">${TAB.avatarImg(p)}<div class="nom">${esc(p.nombre)}</div><button class="btn-claro pequeno" data-u="${esc(u)}" style="margin-left:auto">Invitar</button></div>`;
      }).join('')
      : '<div class="vacio">Todos tus amigos están ya dentro, o aún no tienes amigos añadidos. También pueden entrar con el código.</div>';
    $('det-invitar').querySelectorAll('button[data-u]').forEach((b) => b.addEventListener('click', async () => {
      b.disabled = true;
      const { error } = await sb.rpc('tab_invitar', { p_campana: id, p_usuario: b.dataset.u });
      if (error) { TAB.aviso(TAB.textoError(error), 'error'); b.disabled = false; } else { b.textContent = 'Invitado'; TAB.aviso('Invitación enviada.', 'ok'); }
    }));
    pintarJuego();
  }
  TAB.acc.abrirCampana = abrirCampana;

  async function unirme() {
    const codigo = $('codigo').value.trim();
    if (!codigo) return;
    const { data, error } = await sb.rpc('tab_unirse_con_codigo', { p_codigo: codigo });
    if (error) return TAB.aviso(TAB.textoError(error), 'error');
    $('codigo').value = '';
    await recargar();
    abrirCampana(data);
    TAB.aviso('Te has unido a la campaña.', 'ok');
  }

  // ------------------------------------------------------------ amigos e invitaciones
  function pintarAmigos() { TAB.amigos.pintar(); pintarEstado(); pintarContinuar(); }

  const vistasCartas = new Set();
  function pintarInvitaciones() {
    $('invitaciones').innerHTML = est.invitaciones.map((i) => {
      const p = est.perfiles[i.de] || {};
      const ini = esc((p.nombre || '?').slice(0, 1).toUpperCase());
      const nueva = !vistasCartas.has(i.id) && TAB.animar();
      vistasCartas.add(i.id);
      return `<div class="pergamino carta ${nueva ? 'nueva' : ''}"><div class="sello">${ini}</div><div class="etiqueta">Te han invitado</div>
        <div class="texto">${esc(p.nombre || 'Alguien')} te espera en <i>${esc(i.campana_nombre || 'una campaña')}</i>. Trae tu personaje.</div>
        <div class="botones"><button class="btn-rojo" data-si="${esc(i.id)}">Aceptar</button><button class="btn-claro" data-no="${esc(i.id)}">Ahora no</button></div></div>`;
    }).join('');
    $('invitaciones').querySelectorAll('button').forEach((b) => b.addEventListener('click', async () => {
      const si = !!b.dataset.si;
      const { data, error } = await sb.rpc('tab_responder_invitacion', { p_id: b.dataset.si || b.dataset.no, p_aceptar: si });
      if (error) return TAB.aviso(TAB.textoError(error), 'error');
      await recargar();
      if (si && data) { ir('campanas'); abrirCampana(data); }
    }));
  }

  // Enlace tabernia://invitar?de=<usuario>&c=<código>: carta de "X te invita".
  async function mostrarInvitacionEnlace(inv) {
    if (!est.yo) { est.invitacionPendiente = inv; return; }
    let p = null;
    try {
      const patron = inv.de.replace(/[\\%_]/g, (c) => '\\' + c);
      const { data } = await sb.from('tab_perfiles').select('id,usuario,nombre,avatar_url').ilike('usuario', patron).limit(1);
      p = (data || [])[0] || null;
    } catch (e) { /* se enseña con el nombre del enlace */ }
    if (p && p.id === est.yo.id) return TAB.aviso('Ese enlace es el tuyo: pásaselo a un amigo.', 'info');
    if (p) est.perfiles[p.id] = p;
    const nombre = p ? p.nombre : inv.de;
    const ya = p && est.amigos.includes(p.id);
    const cuerpo = `<div class="carta-enlace">${p ? TAB.avatarImg(p, 'grande') : `<div class="sello">${esc(nombre.slice(0, 1).toUpperCase())}</div>`}
      <div class="texto"><b>${esc(nombre)}</b> ${inv.c ? 'te invita a su campaña en Tabernia.' : 'quiere ser tu amigo en Tabernia.'}</div>
      ${inv.c ? `<div class="texto chico">Entrarás con el código <b>${esc(inv.c)}</b>${ya ? '' : ' y os haréis amigos'}.</div>` : ''}
      ${ya && !inv.c ? '<div class="texto chico">Ya sois amigos.</div>' : ''}</div>`;
    TAB.modal({
      titulo: `${nombre} te invita`, cuerpo, ancho: 440, clase: 'carta-modal',
      botones: [
        {
          txt: 'Aceptar', clase: 'btn-rojo', cerrar: false,
          accion: async (m) => {
            let cid = null;
            if (!ya) {
              const r = await sb.rpc('tab_pedir_amistad', { p_nombre: inv.de });
              if (r.error && !/eres_tu/.test(r.error.message || '')) { TAB.aviso(TAB.textoError(r.error), 'error'); return false; }
            }
            if (inv.c) {
              const r = await sb.rpc('tab_unirse_con_codigo', { p_codigo: inv.c });
              if (r.error) { TAB.aviso(TAB.textoError(r.error), 'error'); } else cid = r.data;
            }
            m.cerrar();
            await recargar();
            TAB.aviso(cid ? 'Te has unido a la campaña.' : 'Solicitud de amistad enviada.', 'ok');
            if (cid) { ir('campanas'); abrirCampana(cid); }
          },
        },
        { txt: 'Ahora no', clase: 'btn-claro', valor: null },
      ],
    });
    TAB.sonar('perg');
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
    pintarNovedades();
    pintarEstado();
  }
  TAB.acc.recomprobarJuego = comprobarJuego;

  function textoJuego(progreso) {
    const inst = est.juego && est.juego.instalado;
    const b = est.buscado;
    if (progreso && progreso.fase === 'recursos') { const q = Math.round((progreso.progreso || 0) * 100); return `Descargando mapas, muebles y texturas 3D (solo la primera vez)... ${q}%<div class="barra-prog"><div style="width:${q}%"></div></div>`; }
    if (typeof progreso === 'number') return `Descargando el juego... ${Math.round(progreso * 100)}%<div class="barra-prog"><div style="width:${Math.round(progreso * 100)}%"></div></div>`;
    if (b && b.error === 'sin_versiones' && !inst) return 'El juego todavía no tiene ninguna versión publicada.';
    if (b && b.error && !inst) return 'No he podido mirar si hay versión del juego (sin conexión con GitHub).';
    if (inst && b && b.version && comparar(b.version, inst.version) > 0) return `Hay una versión nueva del juego (${esc(b.version)}). Se instalará al entrar a la mesa.`;
    if (inst) return `Juego ${esc(inst.version)} instalado.`;
    if (b && b.version) return `Al entrar se descargará el juego (${esc(b.version)}, ${Math.round((b.tam || 0) / 1048576)} MB).`;
    return '';
  }
  function pintarJuego(progreso) {
    const h = textoJuego(progreso);
    const d = $('det-juego'); if (d) d.innerHTML = h;
    const c = $('cont-estado'); if (c) c.innerHTML = h;
    ['creador-estado', 'libre-estado'].forEach((id) => { const e = $(id); if (e) e.innerHTML = est.ocupado ? h : ''; });
  }

  async function instalarJuego(forzar) {
    if (!est.buscado || est.buscado.error || forzar) est.buscado = await window.tab.juego.buscar(beta());
    const b = est.buscado;
    if (!b || !b.version) { TAB.aviso('El juego todavía no está disponible para descargar.', 'error'); return false; }
    const r = await window.tab.juego.instalar(b);
    if (!r.ok) { TAB.aviso('No se ha podido instalar el juego: ' + r.error, 'error'); return false; }
    est.juego = await window.tab.juego.estado();
    pintarJuego(); pintarEstado();
    TAB.aviso(`Juego ${b.version} instalado.`, 'ok');
    return true;
  }
  TAB.acc.instalarJuego = instalarJuego;

  async function jugar(camp, extra) {
    if (!camp || est.ocupado) return;
    est.ocupado = true;
    document.querySelectorAll('.btn-jugar-ya').forEach((b) => { b.disabled = true; });
    try {
      if (!est.buscado || est.buscado.error) est.buscado = await window.tab.juego.buscar(beta());
      const inst = est.juego && est.juego.instalado;
      const b = est.buscado;
      if (!inst || (b && b.version && comparar(b.version, inst.version) > 0)) {
        if (!b || !b.version) { TAB.aviso('El juego todavía no está disponible para descargar.', 'error'); return; }
        const r = await window.tab.juego.instalar(b);
        if (!r.ok) { TAB.aviso('No se ha podido instalar el juego: ' + r.error, 'error'); return; }
        est.juego = await window.tab.juego.estado();
      }
      await asegurarRecursos();
      const { data } = await sb.auth.getSession();
      const s = data.session;
      if (!s) { TAB.aviso('Se ha cerrado la sesión. Vuelve a entrar.', 'error'); return salir(); }
      const r = await window.tab.juego.jugar({
        url: C.SUPABASE_URL,
        clave: C.SUPABASE_CLAVE,
        access_token: s.access_token,
        refresh_token: s.refresh_token,
        expira: s.expires_at,
        usuario: { id: est.perfil.id, nombre: est.perfil.nombre, avatar_url: est.perfil.avatar_url },
        campana: { id: camp.id, nombre: camp.nombre, rol: camp.rol },
      }, extra || []);
      if (!r.ok) { TAB.aviso('No se ha podido abrir el juego: ' + r.error, 'error'); return; }
      localStorage.setItem('tab_ultima', camp.id);
      conectarPresencia('jugando', camp.nombre);
    } finally {
      est.ocupado = false;
      document.querySelectorAll('.btn-jugar-ya').forEach((b) => { b.disabled = false; });
      pintarJuego();
    }
  }

  TAB.acc.jugar = jugar;

  // ------------------------------------------------------------ inicio: continuar, novedades y estado
  function ultimaCampana() {
    const id = localStorage.getItem('tab_ultima');
    return est.campanas.find((c) => c.id === id) || est.campanas[0] || null;
  }

  function pintarContinuar() {
    const el = $('continuar');
    if (!el || !est.yo) return;
    const c = ultimaCampana();
    if (!c) {
      el.className = 'continuar vacia pergamino';
      el.innerHTML = `<div class="etiqueta">Empezar</div><h2 class="gotica">La taberna está vacía</h2><p>Aún no tienes campañas. Monta una mesa con el asistente o entra con el código que te pase tu master.</p>
        <div class="cont-botones"><button class="btn-rojo grande brillo" id="ini-nueva">Nueva campaña</button><button class="btn-claro" id="ini-codigo">Tengo un código</button></div>`;
      $('ini-nueva').addEventListener('click', () => TAB.asistente.abrir());
      $('ini-codigo').addEventListener('click', () => { ir('campanas'); setTimeout(() => $('codigo').focus(), 50); });
      return;
    }
    const por = portadaDe(c);
    const desc = c.ajustes && c.ajustes.descripcion;
    const miAmigos = est.amigos.filter((u) => est.conectados[u]).length;
    el.className = 'continuar ' + (por ? 'con-portada' : '');
    el.style.backgroundImage = por ? `linear-gradient(90deg, rgba(20,12,6,.94) 0%, rgba(20,12,6,.78) 45%, rgba(20,12,6,.25) 100%), url('${por}')` : '';
    el.dataset.ctxCamp = c.id;
    el.setAttribute('data-ctx-camp', c.id);
    el.innerHTML = `<div class="cont-txt"><div class="etiqueta claro">Continuar la última partida</div><h2 class="gotica">${esc(c.nombre)}</h2>
      <div class="cont-sub">${c.rol === 'master' ? 'Diriges tú' : 'Juegas'} · código ${esc(c.codigo)}${miAmigos ? ` · ${miAmigos} amigo${miAmigos === 1 ? '' : 's'} en la taberna` : ''}</div>
      ${desc ? `<p class="cont-desc">${esc(desc)}</p>` : ''}
      <div class="cont-botones"><button class="btn-rojo grande brillo btn-jugar-ya" id="btn-continuar">Entrar a la mesa</button><button class="btn-osc" id="btn-ver-camp">Ver campaña</button></div>
      <div id="cont-estado" class="cont-estado">${textoJuego()}</div></div>`;
    $('btn-continuar').addEventListener('click', () => jugar(c));
    $('btn-ver-camp').addEventListener('click', () => { ir('campanas'); abrirCampana(c.id); });
    if (est.ocupado) $('btn-continuar').disabled = true;
  }

  async function asegurarRecursos() {
    const r = await window.tab.recursos.asegurar();
    pintarJuego();
    if (!r.ok) {
      const motivo = { cierra_el_juego: 'cierra el juego y vuelve a intentarlo', recursos_corruptos: 'el archivo llegó dañado, se volverá a bajar', descarga_incompleta: 'la descarga se cortó, se seguirá donde se quedó' }[r.error] || ('error: ' + r.error);
      TAB.aviso('No se han podido bajar los recursos 3D (' + motivo + '). El juego abrirá con objetos simples hasta que se descarguen.', 'error');
    }
    else if (r.nueva) TAB.aviso('Recursos 3D listos.', 'ok');
  }

  // Abre el juego sin campaña (mesa libre, o el creador de mapas más adelante). Antes lo instala o actualiza.
  async function jugarLibre(extra) {
    if (est.ocupado) return;
    est.ocupado = true;
    const quien = extra.includes('--creador') ? 'el creador de mapas' : 'la mesa libre';
    TAB.aviso('Abriendo ' + quien + '... La primera vez descarga los recursos 3D y tarda unos minutos.', 'ok');
    document.querySelectorAll('#btn-creador, #btn-libre').forEach((b) => { b.disabled = true; });
    try {
      est.buscado = await window.tab.juego.buscar(beta());
      const inst = est.juego && est.juego.instalado;
      const b = est.buscado;
      if (!inst || (b && b.version && comparar(b.version, inst.version) > 0)) {
        if (!(await instalarJuego(false))) return;
      }
      await asegurarRecursos();
      const r = await window.tab.juego.jugar(null, extra);
      if (!r.ok) TAB.aviso('No se ha podido abrir el juego: ' + r.error, 'error');
    } finally {
      est.ocupado = false;
      document.querySelectorAll('#btn-creador, #btn-libre').forEach((b) => { b.disabled = false; });
      pintarJuego();
    }
  }
  TAB.acc.jugarLibre = jugarLibre;

  function pintarNovedades() {
    const el = $('nov-cuerpo');
    if (!el) return;
    const b = est.buscado;
    if (!b) { el.innerHTML = '<div class="vacio">Mirando las novedades...</div>'; return; }
    if (b.error) { el.innerHTML = `<div class="vacio">${b.error === 'sin_versiones' ? 'El juego aún no tiene versiones publicadas.' : 'No he podido leer las novedades (sin conexión con GitHub).'}</div>`; return; }
    const notas = TAB.md(b.notas);
    el.innerHTML = `<h3 class="gotica nov-tit">Juego ${esc(b.version)}</h3>${notas || '<div class="vacio">Esta versión no trae notas.</div>'}`;
  }

  async function comprobarServidor() {
    if (!est.yo) return;
    const t0 = performance.now();
    try {
      const r = await sb.from('tab_perfiles').select('id', { head: true, count: 'estimated' }).limit(1);
      est.servidor = r.error ? { estado: 'error', ms: 0 } : { estado: 'ok', ms: Math.round(performance.now() - t0) };
    } catch (e) { est.servidor = { estado: 'error', ms: 0 }; }
    pintarEstado();
  }

  function pintarEstado() {
    const el = $('estado-lista');
    if (!el) return;
    const s = est.servidor;
    const inst = est.juego && est.juego.instalado;
    const b = est.buscado;
    const nueva = inst && b && b.version && comparar(b.version, inst.version) > 0;
    const on = est.amigos.filter((u) => est.conectados[u]).length;
    const fila = (cls, nom, val) => `<div class="est-fila"><span class="punto ${cls}"></span><span class="est-nom">${nom}</span><span class="est-val">${val}</span></div>`;
    el.innerHTML = [
      s.estado === 'ok' ? fila('verde', 'Servidor', `En línea · ${s.ms} ms`) : s.estado === 'error' ? fila('rojo', 'Servidor', 'Sin respuesta') : fila('', 'Servidor', 'Comprobando...'),
      inst ? fila(nueva ? 'ambar' : 'verde', 'Juego', nueva ? `${esc(inst.version)} (hay ${esc(b.version)})` : `${esc(inst.version)} al día`) : fila('ambar', 'Juego', b && b.version ? 'Sin instalar' : 'Sin versión publicada'),
      fila('verde', 'Launcher', esc(est.app.version)),
      fila(on ? 'verde' : '', 'Amigos', on ? `${on} conectado${on === 1 ? '' : 's'}` : 'Ninguno conectado'),
    ].join('');
  }

  function pintarAtajos() {
    const el = $('atajos-lista');
    if (!el || !TAB.cfg) return;
    const k = TAB.cfg.controles;
    const f = (t, c) => `<div class="atajo-f"><span>${t}</span><span class="tecla-chip fija">${esc(TAB.etiquetaCombo(c))}</span></div>`;
    el.innerHTML = f('Panel de amigos', k.amigos) + f('Continuar partida', k.jugar) + f('Nueva campaña', k.nueva) + f('Ajustes', k.ajustes) + '<button class="btn-claro pequeno" id="ver-atajos">Cambiar atajos</button>';
    $('ver-atajos').addEventListener('click', () => { TAB.ajustes.abrir('controles'); });
  }

  function pintarInicio() { pintarContinuar(); pintarNovedades(); pintarEstado(); pintarAtajos(); }

  // ------------------------------------------------------------ atajos de teclado
  let modSolo = null;
  const acciones = {
    amigos: () => TAB.amigos.alternar(),
    buscar_amigo: () => { if (!TAB.amigos.estaAbierto()) TAB.amigos.abrir(true); else $('amigo-nombre').focus(); },
    inicio: () => ir('inicio'),
    campanas: () => ir('campanas'),
    ajustes: () => ir('ajustes'),
    nueva: () => TAB.asistente.abrir(),
    jugar: () => { const c = ultimaCampana(); if (c) jugar(c); else TAB.aviso('Aún no tienes ninguna campaña.', 'info'); },
  };
  function ejecutar(combo) {
    const k = TAB.cfg && Object.keys(TAB.cfg.controles).find((n) => TAB.cfg.controles[n] === combo);
    if (!k || !acciones[k]) return false;
    acciones[k]();
    return true;
  }
  document.addEventListener('keydown', (e) => {
    if (TAB.capturando || !est.yo || $('pantalla-app').classList.contains('oculto')) return;
    if (e.key === 'Escape') {
      if (TAB.hayModal()) { TAB.cerrarModalSuperior(); e.preventDefault(); } else if (TAB.amigos.estaAbierto()) { TAB.amigos.cerrar(); e.preventDefault(); }
      return;
    }
    if (TAB.esModificador(e.code)) { modSolo = e.repeat ? null : e.code; return; }
    modSolo = null;
    if (TAB.hayModal()) return;
    const combo = TAB.comboDe(e);
    // las combinaciones sin Ctrl ni Alt no se roban mientras se escribe
    if (!/^(Ctrl|Alt)\+/.test(combo) && e.target.closest && e.target.closest('input, textarea, select')) return;
    if (ejecutar(combo)) e.preventDefault();
  });
  document.addEventListener('keyup', (e) => {
    if (TAB.capturando || !est.yo) return;
    if (modSolo && e.code === modSolo) {
      const c = modSolo; modSolo = null;
      if (TAB.hayModal()) return;
      ejecutar(c);
    }
  });

  // ------------------------------------------------------------ arranque
  async function arrancar() {
    const [a, info] = await Promise.all([window.tab.ajustes.leer(), window.tab.app()]);
    est.app = info;
    TAB.aplicarAjustes(a);
    TAB.ajustes.init();
    $('btn-libre').addEventListener('click', () => jugarLibre(['--demo']));
    $('btn-creador').addEventListener('click', () => jugarLibre(['--creador']));
    TAB.amigos.init();
    document.querySelectorAll('.v-launcher').forEach((e) => { e.textContent = info.version; });
    window.tab.ajustes.alCambiar((n) => { TAB.aplicarAjustes(n); pintarAtajos(); if (TAB.amigos.estaAbierto()) $('pa-atajo').textContent = TAB.etiquetaCombo(n.controles.amigos); });

    window.tab.juego.alProgreso((p) => pintarJuego(p));
    window.tab.juego.alCerrar(() => { conectarPresencia('taberna'); recargar(); });
    window.tab.act.alEstado((s) => {
      const el = $('aviso-act');
      if (s.estado === 'lista') {
        el.innerHTML = `Versión ${esc(s.version)} del launcher lista <button class="btn-osc pequeno" id="btn-act">Reiniciar ahora</button>`;
        el.classList.remove('oculto');
        $('btn-act').onclick = () => window.tab.act.instalar();
        TAB.aviso(`Launcher ${s.version} descargado. Reinicia cuando quieras.`, 'ok');
      } else if (s.estado === 'descargando') {
        el.textContent = 'Descargando actualización del launcher...';
        el.classList.remove('oculto');
      }
    });
    window.tab.invitaciones.alLlegar((inv) => mostrarInvitacionEnlace(inv));
    const pendiente = await window.tab.invitaciones.pendiente();
    if (pendiente) est.invitacionPendiente = pendiente;

    $('btn-discord').addEventListener('click', entrarDiscord);
    $('btn-nueva').addEventListener('click', () => TAB.asistente.abrir());
    $('btn-unirme').addEventListener('click', unirme);
    $('codigo').addEventListener('keydown', (e) => { if (e.key === 'Enter') unirme(); });
    $('btn-jugar').addEventListener('click', () => jugar(est.sel));
    $('btn-editar-camp').addEventListener('click', () => TAB.acc.editarCampana(est.sel.id));
    $('btn-preparar').addEventListener('click', () => TAB.acc.prepararMapas(est.sel.id));
    $('btn-jugar').classList.add('btn-jugar-ya');
    $('btn-copiar-codigo').addEventListener('click', () => { if (est.sel) TAB.copiar(est.sel.codigo, 'Código copiado: ' + est.sel.codigo); });
    document.querySelectorAll('.nav-btn').forEach((b) => b.addEventListener('click', () => ir(b.dataset.vista)));
    $('yo').addEventListener('click', (e) => TAB.menu.deMiPerfil(e.clientX, e.clientY + 8));
    window.addEventListener('focus', () => { recargar(); comprobarServidor(); });
    setInterval(() => recargar(), 20000);
    setInterval(() => comprobarServidor(), 60000);

    const { data } = await sb.auth.getSession();
    if (data.session) alEntrar(data.session);
  }
  arrancar();
})();
