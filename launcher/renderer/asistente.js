'use strict';
// Asistente de nueva campaña (datos, mapa inicial, reglas, invitados) y selector de fondos del catálogo.
(function () {
  const TAB = window.TAB;
  const { esc, sb, est } = TAB;

  // ------------------------------------------------------------ catálogo de fondos (miniaturas en img/fondos)
  let catalogoCache = null;
  async function catalogo() {
    if (catalogoCache) return catalogoCache;
    try {
      const r = await fetch('img/fondos/indice.json');
      catalogoCache = await r.json();
    } catch (e) { catalogoCache = []; }
    return catalogoCache;
  }
  const mayus = (s) => (s ? s.charAt(0).toUpperCase() + s.slice(1) : s);
  const nombreVariante = (v) => (v || 'normal').replace(/_/g, ' ');
  TAB.catalogo = catalogo;
  TAB.miniatura = (archivo) => (TAB.esRefImagen(archivo) ? (TAB.urlsImagen[archivo] || '') : /^[A-Za-z0-9_.-]+\.webp$/.test(archivo || '') ? 'img/fondos/' + archivo : '');

  // Rejilla de miniaturas con búsqueda y filtros por grupo, variante y estilo.
  async function selectorFondos(cont, op) {
    const lista = await catalogo();
    const f = { texto: '', grupo: '', variante: '', estilo: '' };
    let valor = op.valor || '';
    const grupos = [...new Set(lista.map((x) => x.grupo))];
    const variantes = [...new Set(lista.map((x) => x.variante))].sort();
    const estilos = [...new Set(lista.map((x) => x.estilo))];
    cont.classList.add('selector-fondos');
    cont.innerHTML = `
      <div class="sf-barra">
        <input class="sf-buscar" placeholder="Buscar: taberna, bosque, cueva..." autocomplete="off">
        <div class="sf-chips">
          <button class="chip act" data-g="">Todos</button>
          ${grupos.map((g) => `<button class="chip" data-g="${esc(g)}">${esc(g)}</button>`).join('')}
        </div>
        <select class="sf-var"><option value="">Cualquier momento</option>${variantes.map((v) => `<option value="${esc(v)}">${esc(mayus(nombreVariante(v)))}</option>`).join('')}</select>
        <select class="sf-est"><option value="">Cualquier estilo</option>${estilos.map((v) => `<option value="${esc(v)}">${esc(mayus(v))}</option>`).join('')}</select>
        <span class="sf-cuenta"></span>
      </div>
      <div class="sf-rejilla" style="${op.altura ? 'max-height:' + op.altura + 'px' : ''}"></div>`;
    const rej = cont.querySelector('.sf-rejilla');
    const cuenta = cont.querySelector('.sf-cuenta');
    function pintar() {
      const t = f.texto.toLowerCase();
      const v = lista.filter((x) => (!t || x.nombre.toLowerCase().includes(t)) && (!f.grupo || x.grupo === f.grupo) && (!f.variante || x.variante === f.variante) && (!f.estilo || x.estilo === f.estilo));
      cuenta.textContent = `${v.length} de ${lista.length}`;
      rej.innerHTML = v.length ? v.map((x) => `<button class="fondo-mini ${x.archivo === valor ? 'sel' : ''}" data-a="${esc(x.archivo)}" title="${esc(x.nombre)}" data-mudo="1"><img loading="lazy" decoding="async" src="${esc(TAB.miniatura(x.archivo))}" alt=""><span class="fm-nom">${esc(mayus(x.tema))}</span><span class="fm-var">${esc(mayus(nombreVariante(x.variante)))}</span></button>`).join('') : '<div class="vacio">Nada con esos filtros.</div>';
    }
    rej.addEventListener('click', (e) => {
      const b = e.target.closest('.fondo-mini');
      if (!b) return;
      TAB.sonar('boton');
      valor = b.dataset.a;
      rej.querySelectorAll('.fondo-mini').forEach((x) => x.classList.toggle('sel', x === b));
      op.alElegir(valor, lista.find((x) => x.archivo === valor));
    });
    cont.querySelector('.sf-buscar').addEventListener('input', (e) => { f.texto = e.target.value; pintar(); });
    cont.querySelector('.sf-var').addEventListener('change', (e) => { f.variante = e.target.value; pintar(); });
    cont.querySelector('.sf-est').addEventListener('change', (e) => { f.estilo = e.target.value; pintar(); });
    cont.querySelectorAll('.chip').forEach((c) => c.addEventListener('click', () => {
      f.grupo = c.dataset.g;
      cont.querySelectorAll('.chip').forEach((x) => x.classList.toggle('act', x === c));
      pintar();
    }));
    pintar();
    return { valor: () => valor };
  }
  TAB.selectorFondos = selectorFondos;

  // ------------------------------------------------------------ el asistente
  const MUNDOS = [['continente', 'Continente'], ['isla', 'Isla'], ['valle', 'Valle'], ['montanoso', 'Montañoso'], ['archipielago', 'Archipiélago']];
  const TAMS = [[128, '128 x 128 casillas (pequeño)'], [256, '256 x 256 casillas'], [512, '512 x 512 casillas (grande)'], [1024, '1024 x 1024 casillas'], [2048, '2048 x 2048 casillas (enorme)']];
  const PASOS = ['Datos', 'Mapa inicial', 'Reglas', 'Invitar'];

  async function abrir() {
    const lista = await catalogo();
    const inicial = lista.find((x) => /taberna/.test(x.tema) && x.variante === 'normal') || lista[0];
    const d = {
      nombre: '', descripcion: '', portada: '',
      mapa: { tipo: lista.length ? 'catalogo' : 'blanco', fondo: inicial ? inicial.archivo : '', ancho: 24, alto: 16, archivo: '', semilla: Math.floor(Math.random() * 900000) + 100000, mundo: 'continente', tam: 256, imagen: null },
      reglas: { modo: 'oficiales', nivel: 1 },
      invitar: new Set(),
    };
    let paso = 0;
    let creando = false;

    const m = TAB.modal({ clase: 'asistente', ancho: 900, fijo: true, cuerpo: '<div class="as-pasos"></div><div class="as-cuerpo"></div>', botones: [] });
    const caja = m.el;
    caja.querySelector('.dlg-botones')?.remove();
    const pie = document.createElement('div');
    pie.className = 'dlg-botones as-pie';
    caja.appendChild(pie);
    const titulo = document.createElement('h2');
    titulo.className = 'gotica';
    titulo.textContent = 'Nueva campaña';
    caja.insertBefore(titulo, caja.firstChild);
    const zonaPasos = caja.querySelector('.as-pasos');
    const cuerpo = caja.querySelector('.as-cuerpo');

    function cabecera() {
      zonaPasos.innerHTML = PASOS.map((p, i) => `<div class="as-paso ${i === paso ? 'act' : ''} ${i < paso ? 'hecho' : ''}"><span class="as-num">${i + 1}</span><span>${p}</span></div>`).join('<div class="as-raya"></div>');
    }
    function botones() {
      pie.innerHTML = '';
      const add = (txt, clase, f, off) => { const b = document.createElement('button'); b.className = clase; b.textContent = txt; b.disabled = !!off || creando; b.addEventListener('click', f); pie.appendChild(b); return b; };
      add('Cancelar', 'btn-claro', () => m.cerrar(null));
      const esp = document.createElement('div'); esp.className = 'relleno'; pie.appendChild(esp);
      if (paso > 0) add('Atrás', 'btn-claro', () => ir(paso - 1));
      if (paso < PASOS.length - 1) add('Siguiente', 'btn-laton', () => { if (validar()) ir(paso + 1); });
      else add(creando ? 'Creando...' : 'Crear campaña', 'btn-rojo', crear);
    }
    function validar() {
      if (paso === 0 && !d.nombre.trim()) { TAB.aviso('Ponle un nombre a la campaña.', 'error'); const i = cuerpo.querySelector('#as-nombre'); if (i) i.focus(); return false; }
      if (paso === 1) {
        if (d.mapa.tipo === 'catalogo' && !d.mapa.fondo) { TAB.aviso('Elige una escena del catálogo.', 'error'); return false; }
        if (d.mapa.tipo === 'creador' && !d.mapa.archivo) { TAB.aviso('Elige uno de tus mapas del creador.', 'error'); return false; }
        if (d.mapa.tipo === 'imagen' && !d.mapa.imagen) { TAB.aviso('Elige una imagen para el mapa.', 'error'); return false; }
        if (d.mapa.tipo === 'blanco' && !(d.mapa.ancho >= 4 && d.mapa.ancho <= 80 && d.mapa.alto >= 4 && d.mapa.alto <= 80)) { TAB.aviso('El ancho y el alto van de 4 a 80 casillas.', 'error'); return false; }
      }
      return true;
    }
    function ir(n) { paso = n; dibujar(true); }

    const pasos = [paso1, paso2, paso3, paso4];
    function dibujar(anima) {
      cabecera();
      cuerpo.innerHTML = '';
      const div = document.createElement('div');
      div.className = 'as-pagina' + (anima ? ' entra' : '');
      cuerpo.appendChild(div);
      pasos[paso](div);
      botones();
    }

    // -- paso 1: datos
    function paso1(el) {
      el.innerHTML = `
        <div class="as-cols">
          <div class="as-col">
            <label class="campo"><span class="etiqueta">Nombre de la campaña</span><input id="as-nombre" maxlength="80" placeholder="La maldición de Valdrath" value="${esc(d.nombre)}"></label>
            <label class="campo"><span class="etiqueta">Descripción</span><textarea id="as-desc" maxlength="600" rows="5" placeholder="Unas líneas para tus jugadores: el tono, el lugar, el gancho.">${esc(d.descripcion)}</textarea></label>
            <div class="campo"><span class="etiqueta">Portada</span>
              <div class="portada-vista" id="as-portada">${d.portada ? `<img src="${esc(TAB.miniatura(d.portada))}" alt="">` : '<span>Elige una imagen de la derecha</span>'}</div>
              <button class="btn-claro pequeno" id="as-sin-portada" ${d.portada ? '' : 'disabled'}>Quitar portada</button>
            </div>
          </div>
          <div class="as-col ancha"><span class="etiqueta">Elige la portada entre los fondos del catálogo</span><div id="as-sel-portada"></div></div>
        </div>`;
      const nom = el.querySelector('#as-nombre');
      nom.addEventListener('input', () => { d.nombre = nom.value; });
      nom.addEventListener('keydown', (e) => { if (e.key === 'Enter' && validar()) ir(1); });
      el.querySelector('#as-desc').addEventListener('input', (e) => { d.descripcion = e.target.value; });
      const vista = el.querySelector('#as-portada');
      const quitar = el.querySelector('#as-sin-portada');
      selectorFondos(el.querySelector('#as-sel-portada'), {
        valor: d.portada, altura: 330,
        alElegir: (a) => { d.portada = a; vista.innerHTML = `<img src="${esc(TAB.miniatura(a))}" alt="">`; quitar.disabled = false; },
      });
      quitar.addEventListener('click', () => { d.portada = ''; vista.innerHTML = '<span>Elige una imagen de la derecha</span>'; quitar.disabled = true; el.querySelectorAll('.fondo-mini.sel').forEach((x) => x.classList.remove('sel')); });
      setTimeout(() => nom.focus(), 60);
    }

    // -- paso 2: mapa inicial
    function paso2(el) {
      el.innerHTML = `
        <div class="as-tipos">
          <button class="opcion ${d.mapa.tipo === 'catalogo' ? 'sel' : ''}" data-t="catalogo" data-mudo="1"><b>Escena del catálogo</b><span>Una de las ${(catalogoCache || []).length} escenas ya pintadas.</span></button>
          <button class="opcion ${d.mapa.tipo === 'blanco' ? 'sel' : ''}" data-t="blanco" data-mudo="1"><b>En blanco</b><span>Cuadrícula vacía del tamaño que digas.</span></button>
          <button class="opcion ${d.mapa.tipo === 'creador' ? 'sel' : ''}" data-t="creador" data-mudo="1"><b>Mapa del creador</b><span>Uno de los mapas que has hecho en el Creador de mapas.</span></button>
          <button class="opcion ${d.mapa.tipo === 'mundo' ? 'sel' : ''}" data-t="mundo" data-mudo="1"><b>Mundo generado</b><span>Terreno, ríos y aldeas con semilla.</span></button>
          <button class="opcion ${d.mapa.tipo === 'imagen' ? 'sel' : ''}" data-t="imagen" data-mudo="1"><b>Imagen propia</b><span>Un mapa pintado que subes tú.</span></button>
        </div>
        <div id="as-mapa-det"></div>`;
      const det = el.querySelector('#as-mapa-det');
      const pintarDet = () => {
        if (d.mapa.tipo === 'catalogo') {
          det.innerHTML = '<div id="as-sel-mapa"></div>';
          selectorFondos(det.querySelector('#as-sel-mapa'), { valor: d.mapa.fondo, altura: 290, alElegir: (a) => { d.mapa.fondo = a; } });
        } else if (d.mapa.tipo === 'creador') {
          pintarCreador(det);
        } else if (d.mapa.tipo === 'mundo') {
          pintarMundo(det);
        } else if (d.mapa.tipo === 'imagen') {
          pintarImagen(det);
        } else {
          det.innerHTML = `
            <div class="en-blanco">
              <label class="campo"><span class="etiqueta">Ancho (casillas)</span><input type="number" id="as-ancho" min="4" max="80" value="${d.mapa.ancho}"></label>
              <label class="campo"><span class="etiqueta">Alto (casillas)</span><input type="number" id="as-alto" min="4" max="80" value="${d.mapa.alto}"></label>
              <div class="cuadricula-vista" id="as-cuad"></div>
              <div class="ayuda-blanco"><b id="as-medida"></b><br>Cada casilla mide 1,5 m. Podrás cambiar el fondo más adelante.</div>
            </div>`;
          const act = () => {
            const a = Math.min(80, Math.max(4, Number(det.querySelector('#as-ancho').value) || 4));
            const h = Math.min(80, Math.max(4, Number(det.querySelector('#as-alto').value) || 4));
            d.mapa.ancho = a; d.mapa.alto = h;
            const cuad = det.querySelector('#as-cuad');
            const k = Math.min(260 / a, 170 / h);
            cuad.style.width = a * k + 'px'; cuad.style.height = h * k + 'px';
            cuad.style.backgroundSize = `${k}px ${k}px`;
            det.querySelector('#as-medida').textContent = `${a} x ${h} casillas, ${(a * 1.5).toFixed(1).replace('.', ',')} x ${(h * 1.5).toFixed(1).replace('.', ',')} m`;
          };
          det.querySelector('#as-ancho').addEventListener('input', act);
          det.querySelector('#as-alto').addEventListener('input', act);
          act();
        }
      };
      el.querySelectorAll('.as-tipos .opcion:not(.off)').forEach((b) => b.addEventListener('click', () => {
        d.mapa.tipo = b.dataset.t;
        el.querySelectorAll('.as-tipos .opcion').forEach((x) => x.classList.toggle('sel', x === b));
        pintarDet();
      }));
      pintarDet();
    }

    function pintarCreador(det) {
      det.innerHTML = '<div class="lista-dlg alta" id="as-mapas"><div class="vacio">Mirando tus mapas...</div></div>';
      const lista = det.querySelector('#as-mapas');
      window.tab.mapas.listar().then((r) => {
        if (!lista.isConnected) return;
        if (!r.mapas.length) { lista.innerHTML = `<div class="vacio">Aún no has guardado mapas en el Creador de mapas. Se buscan en:<br><small>${esc(r.carpeta)}</small></div>`; return; }
        lista.innerHTML = r.mapas.map((m) => `<button class="fila-dlg fila-mapa ${m.archivo === d.mapa.archivo ? 'sel' : ''}" data-a="${esc(m.archivo)}" data-mudo="1"><div class="fila-dlg-nom">${esc(m.nombre)}<small>${m.ancho && m.alto ? m.ancho + ' x ' + m.alto + ' casillas, ' : ''}${esc(new Date(m.modificado).toLocaleDateString('es-ES'))}</small></div></button>`).join('');
        lista.querySelectorAll('.fila-mapa').forEach((b) => b.addEventListener('click', () => {
          TAB.sonar('boton');
          d.mapa.archivo = b.dataset.a;
          lista.querySelectorAll('.fila-mapa').forEach((x) => x.classList.toggle('sel', x === b));
        }));
      }).catch(() => { lista.innerHTML = '<div class="vacio">No se han podido leer los mapas.</div>'; });
    }

    function pintarMundo(det) {
      det.innerHTML = `
        <div class="en-mundo con-vista">
          <div class="mundo-ajustes">
            <label class="campo"><span class="etiqueta">Semilla</span>
              <div class="semilla"><input type="number" id="as-semilla" min="1" max="999999999" value="${d.mapa.semilla}"><button class="btn-claro" id="as-dado" title="Semilla al azar" data-mudo="1">${TAB.ico('dado', 24)}</button></div>
            </label>
            <label class="campo"><span class="etiqueta">Tipo de mundo</span>
              <select id="as-mundo">${MUNDOS.map(([v, n]) => `<option value="${v}" ${v === d.mapa.mundo ? 'selected' : ''}>${n}</option>`).join('')}</select>
            </label>
            <label class="campo"><span class="etiqueta">Tamaño</span>
              <select id="as-tam">${TAMS.map(([v, n]) => `<option value="${v}" ${v === d.mapa.tam ? 'selected' : ''}>${n}</option>`).join('')}</select>
            </label>
            <div class="ayuda-blanco">La misma semilla y el mismo tipo dan siempre el mismo mundo. La vista previa es la misma geografía (costa, cordilleras, ríos, aldeas y caminos) que generará el juego, sin el detalle fino del relieve. Se genera al abrir la campaña por primera vez; en el mapa podrás retocarlo todo.</div>
          </div>
          <div class="mundo-vista"><canvas id="as-vista" width="256" height="256" aria-label="Vista previa del mundo"></canvas><div class="mundo-vista-pie" id="as-vista-pie"></div></div>
        </div>`;
      const sem = det.querySelector('#as-semilla');
      const cv = det.querySelector('#as-vista');
      const pie = det.querySelector('#as-vista-pie');
      let temporizador = 0;
      const regenerar = () => {
        clearTimeout(temporizador);
        temporizador = setTimeout(() => {
          if (!cv.isConnected || !TAB.geografia) return;
          const t0 = performance.now();
          TAB.geografia.vistaPrevia(cv, d.mapa.semilla, { tipo: d.mapa.mundo, ancho: d.mapa.tam }, 256);
          pie.textContent = `Semilla ${d.mapa.semilla} · ${Math.round(performance.now() - t0)} ms`;
        }, 60);
      };
      sem.addEventListener('input', () => { d.mapa.semilla = Math.max(1, Math.min(999999999, Math.floor(Number(sem.value) || 1))); regenerar(); });
      det.querySelector('#as-dado').addEventListener('click', () => { TAB.sonar('boton'); d.mapa.semilla = Math.floor(Math.random() * 900000) + 100000; sem.value = d.mapa.semilla; regenerar(); });
      det.querySelector('#as-mundo').addEventListener('change', (e) => { d.mapa.mundo = e.target.value; regenerar(); });
      det.querySelector('#as-tam').addEventListener('change', (e) => { d.mapa.tam = Number(e.target.value); regenerar(); });
      regenerar();
    }

    function pintarImagen(det) {
      det.innerHTML = `
        <div class="en-imagen">
          <div class="portada-vista grande" id="as-img-vista">${d.mapa.imagen ? '' : '<span>Elige una imagen (png, jpg o webp)</span>'}</div>
          <div><button class="btn-claro" id="as-img-elegir">${d.mapa.imagen ? 'Cambiar imagen' : 'Elegir imagen'}</button></div>
          <div class="ayuda-blanco">Se convierte a WebP (2048 px como máximo) y se sube a la campaña cuando la crees. Podrás calibrar la cuadrícula en el juego.</div>
        </div>`;
      const vista = det.querySelector('#as-img-vista');
      const mostrar = () => { if (d.mapa.imagen) { if (d.mapa.imagenUrl) URL.revokeObjectURL(d.mapa.imagenUrl); d.mapa.imagenUrl = URL.createObjectURL(d.mapa.imagen); vista.innerHTML = `<img src="${esc(d.mapa.imagenUrl)}" alt="">`; } };
      mostrar();
      det.querySelector('#as-img-elegir').addEventListener('click', async () => {
        const f = await TAB.elegirImagen();
        if (!f) return;
        d.mapa.imagen = f;
        mostrar();
        det.querySelector('#as-img-elegir').textContent = 'Cambiar imagen';
      });
    }

    // -- paso 3: reglas
    function paso3(el) {
      el.innerHTML = `
        <div class="as-tipos dos">
          <button class="opcion ${d.reglas.modo === 'oficiales' ? 'sel' : ''}" data-m="oficiales" data-mudo="1"><b>Reglas oficiales</b><span>SRD 5.2.1 (reglas 2024). Las reglas recomiendan y avisan; tú decides qué se aplica solo y qué solo se sugiere.</span></button>
          <button class="opcion ${d.reglas.modo === 'libres' ? 'sel' : ''}" data-m="libres" data-mudo="1"><b>Reglas libres</b><span>Mesa sin reglas automáticas: dados, fichas y libertad total para el master. Podrás activar reglas sueltas luego.</span></button>
        </div>
        <div class="nivel-caja">
          <span class="etiqueta">Nivel inicial de los personajes</span>
          <div class="paso-num"><button class="btn-claro" id="niv-menos" data-mudo="1">-</button><b id="niv-v">${d.reglas.nivel}</b><button class="btn-claro" id="niv-mas" data-mudo="1">+</button></div>
          <input type="range" id="niv-r" min="1" max="20" value="${d.reglas.nivel}">
        </div>`;
      const poner = (n) => { d.reglas.nivel = Math.min(20, Math.max(1, n)); el.querySelector('#niv-v').textContent = d.reglas.nivel; el.querySelector('#niv-r').value = d.reglas.nivel; };
      el.querySelector('#niv-menos').addEventListener('click', () => { TAB.sonar('boton'); poner(d.reglas.nivel - 1); });
      el.querySelector('#niv-mas').addEventListener('click', () => { TAB.sonar('boton'); poner(d.reglas.nivel + 1); });
      el.querySelector('#niv-r').addEventListener('input', (e) => poner(Number(e.target.value)));
      el.querySelectorAll('.opcion').forEach((b) => b.addEventListener('click', () => { d.reglas.modo = b.dataset.m; el.querySelectorAll('.opcion').forEach((x) => x.classList.toggle('sel', x === b)); }));
    }

    // -- paso 4: invitar amigos y resumen
    function paso4(el) {
      const amigos = est.amigos;
      const filas = amigos.length ? amigos.map((u) => {
        const p = est.perfiles[u] || {};
        const c = est.conectados[u];
        return `<label class="fila-dlg amigo-check ${d.invitar.has(u) ? 'sel' : ''}">${TAB.avatarImg(p)}<div class="fila-dlg-nom">${esc(p.nombre || p.usuario || '')}<small>${c ? 'Conectado' : 'Desconectado'}</small></div><input type="checkbox" data-u="${esc(u)}" ${d.invitar.has(u) ? 'checked' : ''}></label>`;
      }).join('') : '<div class="vacio">Aún no tienes amigos añadidos. Cuando crees la campaña tendrás un código para pasárselo a quien quieras.</div>';
      const mapa = {
        catalogo: 'Escena del catálogo', creador: `Mapa del creador: ${d.mapa.archivo.replace(/\.json$/i, '')}`,
        mundo: `Mundo generado (${(MUNDOS.find((x) => x[0] === d.mapa.mundo) || [, ''])[1].toLowerCase()}, semilla ${d.mapa.semilla}, ${d.mapa.tam} casillas)`,
        imagen: `Imagen propia: ${d.mapa.imagen ? d.mapa.imagen.name : ''}`,
      }[d.mapa.tipo] || `En blanco, ${d.mapa.ancho} x ${d.mapa.alto}`;
      el.innerHTML = `
        <div class="as-cols">
          <div class="as-col ancha"><span class="etiqueta">Invita ahora a tus amigos (opcional)</span><div class="lista-dlg alta">${filas}</div></div>
          <div class="as-col resumen">
            <span class="etiqueta">Resumen</span>
            ${d.portada ? `<div class="portada-vista chica"><img src="${esc(TAB.miniatura(d.portada))}" alt=""></div>` : ''}
            <div class="res-nom gotica">${esc(d.nombre)}</div>
            ${d.descripcion ? `<div class="res-desc">${esc(d.descripcion)}</div>` : ''}
            <dl>
              <dt>Mapa inicial</dt><dd>${esc(mapa)}</dd>
              <dt>Reglas</dt><dd>${d.reglas.modo === 'oficiales' ? 'Oficiales (SRD 5.2.1)' : 'Libres'}, nivel ${d.reglas.nivel}</dd>
              <dt>Invitados</dt><dd id="res-inv">${d.invitar.size}</dd>
            </dl>
          </div>
        </div>`;
      el.querySelectorAll('input[data-u]').forEach((i) => i.addEventListener('change', () => {
        if (i.checked) d.invitar.add(i.dataset.u); else d.invitar.delete(i.dataset.u);
        i.closest('.amigo-check').classList.toggle('sel', i.checked);
        el.querySelector('#res-inv').textContent = d.invitar.size;
      }));
    }

    async function crear() {
      if (creando) return;
      creando = true; botones();
      // el mapa de un archivo o de una imagen se prepara antes de crear nada, para no dejar una campaña a medias
      let local = null;
      if (d.mapa.tipo === 'creador') {
        local = await window.tab.mapas.leer(d.mapa.archivo);
        if (!local) { creando = false; botones(); return TAB.aviso('No se ha podido leer ese mapa.', 'error'); }
      }
      const datos = {
        descripcion: d.descripcion.trim(), portada: d.portada,
        reglas: { modo: d.reglas.modo, nivel: d.reglas.nivel },
        mapa: { tipo: d.mapa.tipo === 'catalogo' || d.mapa.tipo === 'mundo' ? d.mapa.tipo : 'blanco', fondo: d.mapa.tipo === 'catalogo' ? d.mapa.fondo : '', ancho: d.mapa.ancho, alto: d.mapa.alto },
      };
      let { data, error } = await sb.rpc('tab_crear_campana_v2', { p_nombre: d.nombre.trim(), p_datos: datos });
      let aviso = '';
      if (error && /tab_crear_campana_v2|PGRST202|42883|schema cache/i.test(String(error.message || '') + String(error.code || ''))) {
        // la base de datos aún no tiene la migración 003: se crea como antes
        ({ data, error } = await sb.rpc('tab_crear_campana', { p_nombre: d.nombre.trim() }));
        aviso = ' La base de datos aún no guarda portada, reglas ni mapa elegido (falta aplicar la migración 003).';
      }
      if (error) { creando = false; botones(); return TAB.aviso(TAB.textoError(error), 'error'); }
      // mapa inicial que la función de la base de datos no sabe hacer: se guarda en la primera escena
      if (['creador', 'mundo', 'imagen'].includes(d.mapa.tipo)) {
        try { await ponerMapaInicial(data.id, local); } catch (e) { aviso += ' No se ha podido guardar el mapa inicial: ' + (e.message || e) + ' Podrás cambiarlo desde "Preparar mapas".'; }
      }
      let fallos = 0;
      for (const u of d.invitar) {
        const r = await sb.rpc('tab_invitar', { p_campana: data.id, p_usuario: u });
        if (r.error) fallos++;
      }
      m.cerrar(data);
      await TAB.acc.recargar();
      TAB.ir('campanas');
      TAB.acc.abrirCampana(data.id);
      TAB.aviso(`Campaña creada. Código para entrar: ${data.codigo}.${d.invitar.size ? ` Invitaciones enviadas: ${d.invitar.size - fallos}.` : ''}${aviso}`, aviso || fallos ? 'info' : 'ok', 7000);
    }

    // Escribe el mapa elegido en la primera escena de la campaña recién creada (tab_guardar_escena).
    async function ponerMapaInicial(campana, local) {
      const { data: esc, error } = await sb.from('tab_escenas').select('id').eq('campana', campana).order('orden', { ascending: true }).limit(1);
      if (error || !esc || !esc.length) throw new Error('no hay escena');
      let escena;
      if (d.mapa.tipo === 'mundo') {
        const n = d.mapa.tam;
        escena = { v: 2, ancho: n, alto: n, casilla_m: 1.5, fichas: {}, generar: { semilla: d.mapa.semilla, tipo: d.mapa.mundo, tam: n } };
      } else if (d.mapa.tipo === 'imagen') {
        const ref = await TAB.subirImagen(d.mapa.imagen, campana);
        escena = { v: 2, ancho: 24, alto: 16, casilla_m: 1.5, fichas: {}, fondo: ref };
      } else {
        escena = local.datos;
        const cambios = {};
        for (const im of local.imagenes) {
          try {
            const bytes = Uint8Array.from(atob(im.b64), (c) => c.charCodeAt(0));
            cambios[im.ruta] = await TAB.subirImagen(new Blob([bytes]), campana);
          } catch (e) { /* esa imagen se queda sin subir */ }
        }
        if (Object.keys(cambios).length) escena = JSON.parse(JSON.stringify(escena), (k, v) => (typeof v === 'string' && cambios[v] ? cambios[v] : v));
      }
      const r = await sb.rpc('tab_guardar_escena', { p_escena: esc[0].id, p_datos: escena });
      if (r.error) throw new Error(TAB.textoError(r.error));
    }

    dibujar(false);
  }

  TAB.asistente = { abrir };
})();
