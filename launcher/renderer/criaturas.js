'use strict';
// Creador de criaturas (enemigos) de D&D 2024: formulario completo, validación con las reglas, vista previa 3D (GLB)
// o imagen 2D, y guardado en Supabase (tabla tab_criaturas + modelo e imagen en el bucket tab_imagenes, criaturas/<uid>/).
(function () {
  const TAB = window.TAB;
  const { sb, est, $, esc } = TAB;
  const R = TAB.reglas5e;
  const MAX_GLB = 25 * 1024 * 1024;
  const PREFIJO = 'sb://tab_imagenes/';
  const uuid = () => (window.crypto && crypto.randomUUID ? crypto.randomUUID() : 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => { const r = (Math.random() * 16) | 0; return (c === 'x' ? r : (r & 3) | 8).toString(16); }));
  const GRUPOS = [['rasgos', 'Rasgos', false], ['acciones', 'Acciones', true], ['acciones_adicionales', 'Acciones adicionales', true], ['reacciones', 'Reacciones', true], ['acciones_legendarias', 'Acciones legendarias', true]];

  let c = null;            // criatura en edición (formato del editor)
  let ficheros = { modelo: null, imagen: null };
  let visor = null, prehechas = null, lista = [], campanas = [], iniciado = false;
  let previa = null;       // enemigo ya hecho que se está mirando (no se edita hasta duplicarlo)
  let cargaVisor = 0;      // evita que una carga lenta pise a otra más nueva
  const MP = () => TAB.modelosPaquete;

  function nueva() {
    return {
      id: uuid(), nombre: '', tamano: 'Mediano', tipo_clave: 'humanoid', alineamiento: 'Sin alineamiento', ca: 12, pg: 11, dados_pg: '2d8 + 2',
      vel: { caminar: 30, trepar: 0, nadar: 0, volar: 0, excavar: 0 }, car: { fue: 10, des: 10, con: 12, int: 10, sab: 10, car: 10 },
      salvaciones: {}, habilidades: {}, resistencias: [], vulnerabilidades: [], inmunidades: [], inmunidades_estado: [],
      sentidos_extra: '', idiomas: 'Común', vd: '1/4', px: 50, bon_comp: 2, rasgos: [], acciones: [], acciones_adicionales: [], reacciones: [], acciones_legendarias: [],
      usos_legendarias: 3, campana: '', modelo: '', modelo_paq: '', imagen: '', escala: 1.0,
    };
  }
  const sel = (id, ops, val) => `<select id="${id}">${ops.map((o) => { const [v, n] = Array.isArray(o) ? o : [o, o]; return `<option value="${esc(v)}" ${String(v) === String(val) ? 'selected' : ''}>${esc(n)}</option>`; }).join('')}</select>`;
  const chips = (id, ops, marcados) => `<div class="cr-chips" id="${id}">${ops.map((o) => `<label class="cr-chip"><input type="checkbox" value="${esc(o)}" ${marcados.includes(o) ? 'checked' : ''}><span>${esc(o)}</span></label>`).join('')}</div>`;

  // ------------------------------------------------------------ conversión editor <-> formato del bestiario del juego
  function aBestiario(x) {
    const inf = R.info(x.vd) || { vd_num: 0, px: 0, bon_comp: 2 };
    const pasiva = 10 + (x.habilidades['Percepción'] !== undefined ? Number(x.habilidades['Percepción']) : R.mod(x.car.sab));
    const sentidos = [x.sentidos_extra, `Percepción pasiva ${pasiva}`].filter((s) => String(s || '').trim()).join(', ');
    const lista = (g) => (x[g] || []).map((i) => {
      const extra = i.ataque && i.ataque.activo ? R.ataqueTexto(i.ataque) : '';
      const o = { nombre: i.nombre, desc: [extra, i.desc].filter(Boolean).join(' ') };
      if (i.ataque && i.ataque.activo) o.ataque = { tipo: i.ataque.tipo, bonif: Number(i.ataque.bonif) || 0, alcance: i.ataque.alcance, danos: (i.ataque.danos || []).map((d) => ({ dados: d.dados, tipo: d.tipo })) };
      return o;
    });
    const salv = {};
    Object.keys(x.salvaciones).forEach((k) => { salv[k] = Number(x.salvaciones[k]); });
    return {
      id: x.id, nombre: x.nombre, nombre_en: x.nombre, es: true, tamano: x.tamano, tipo: (R.TIPOS.find((t) => t[0] === x.tipo_clave) || ['', ''])[1], tipo_clave: x.tipo_clave,
      alineamiento: x.alineamiento, ca: Number(x.ca), pg: Number(x.pg), dados_pg: x.dados_pg, velocidad: R.velocidadTexto(x.vel), vel: x.vel,
      car: Object.fromEntries(Object.entries(x.car).map(([k, v]) => [k, Number(v)])), salvaciones: salv,
      habilidades: Object.fromEntries(Object.entries(x.habilidades).map(([k, v]) => [k, Number(v)])),
      resistencias: x.resistencias, vulnerabilidades: x.vulnerabilidades, inmunidades: x.inmunidades, inmunidades_estado: x.inmunidades_estado,
      sentidos, idiomas: x.idiomas, vd: String(x.vd), vd_num: inf.vd_num, px: inf.px, bon_comp: inf.bon_comp, px_guarida: inf.px,
      rasgos: lista('rasgos'), acciones: lista('acciones'), acciones_adicionales: lista('acciones_adicionales'), reacciones: lista('reacciones'),
      acciones_legendarias: lista('acciones_legendarias'), usos_legendarias: Number(x.usos_legendarias) || 0, escala: Number(x.escala) || 1,
      // datos.modelo: {tipo:'paquete', id:'trasgo_v1'} si es una criatura del paquete; si no, la referencia del GLB subido (o '')
      modelo: x.modelo_paq ? { tipo: 'paquete', id: x.modelo_paq } : x.modelo || '', imagen: x.imagen || '', origen: 'creador',
    };
  }
  function desdeBestiario(b) {
    const x = nueva();
    Object.assign(x, { id: uuid(), nombre: b.nombre, tamano: b.tamano, tipo_clave: b.tipo_clave, alineamiento: b.alineamiento, ca: b.ca, pg: b.pg, dados_pg: b.dados_pg || x.dados_pg,
      car: { ...b.car }, idiomas: b.idiomas || '', vd: String(b.vd), px: b.px, bon_comp: b.bon_comp, usos_legendarias: b.usos_legendarias || 3 });
    x.vel = { caminar: 0, trepar: 0, nadar: 0, volar: 0, excavar: 0 };
    String(b.velocidad || '').split(',').forEach((p) => { const m = /^\s*(?:(trepar|nadar|volar|excavar|burrow|climb|swim|fly)\s+)?(\d+)/i.exec(p); if (m) { const k = { burrow: 'excavar', climb: 'trepar', swim: 'nadar', fly: 'volar' }[(m[1] || '').toLowerCase()] || (m[1] || 'caminar').toLowerCase(); x.vel[k] = +m[2]; } });
    x.salvaciones = { ...b.salvaciones }; x.habilidades = { ...b.habilidades };
    ['resistencias', 'vulnerabilidades', 'inmunidades', 'inmunidades_estado'].forEach((k) => { x[k] = [...(b[k] || [])]; });
    x.sentidos_extra = String(b.sentidos || '').replace(/,?\s*Percepción pasiva \d+/i, '').trim();
    ['rasgos', 'acciones', 'acciones_adicionales', 'reacciones', 'acciones_legendarias'].forEach((g) => { x[g] = (b[g] || []).map((i) => ({ nombre: i.nombre, desc: i.desc, ataque: i.ataque || null })); });
    return x;
  }
  const deDatos = (d) => {
    const x = nueva();
    Object.assign(x, d);
    if (d.modelo && typeof d.modelo === 'object') { x.modelo_paq = d.modelo.tipo === 'paquete' ? String(d.modelo.id || '') : ''; x.modelo = ''; }
    ['rasgos', 'acciones', 'acciones_adicionales', 'reacciones', 'acciones_legendarias'].forEach((g) => { x[g] = (d[g] || []).map((i) => ({ nombre: i.nombre, desc: i.desc, ataque: i.ataque ? { activo: true, ...i.ataque } : null })); });
    return x;
  };

  // ------------------------------------------------------------ interfaz
  function esqueleto(cont) {
    cont.innerHTML = `
      <div class="criaturas">
        <aside class="cr-lista pergamino">
          <div class="cr-botones"><button class="btn-rojo" id="cr-nueva" data-mudo="1">Nueva criatura</button></div>
          <div class="cr-pestanas" role="tablist"><button class="sel" id="cr-tab-mias" role="tab">Mis criaturas</button><button id="cr-tab-pre" role="tab">Ya hechas</button></div>
          <div id="cr-items" class="cr-items"></div>
          <div id="cr-pre" class="cr-items cr-pre oculto"></div>
        </aside>
        <section class="cr-editor pergamino" id="cr-editor"></section>
        <aside class="cr-lateral">
          <div class="pergamino bloque"><div class="etiqueta">Modelo o imagen</div>
            <div id="cr-previa" class="cr-previa oculto"></div>
            <div id="cr-visor" class="cr-visor"><div class="cr-visor-vacio">Sin modelo. Elige uno existente, sube un GLB o una imagen 2D.</div></div>
            <div id="cr-anims" class="cr-anims"></div>
            <div class="cr-botones"><button class="btn-rojo" id="cr-elegir">Elegir un modelo existente</button><button class="btn-claro" id="cr-glb">Subir modelo 3D (GLB)</button><button class="btn-claro" id="cr-img">Subir imagen 2D</button><button class="btn-claro" id="cr-quitar">Quitar</button></div>
            <div class="ayuda-blanco" id="cr-medios"></div>
          </div>
          <div class="pergamino bloque"><div class="etiqueta">Revisión de las reglas</div><div id="cr-valida" class="cr-valida"></div></div>
          <div class="cr-botones"><button class="btn-rojo grande" id="cr-guardar">Guardar criatura</button><button class="btn-claro" id="cr-borrar">Borrar</button></div>
          <div id="cr-estado" class="cont-estado"></div>
        </aside>
      </div>`;
  }

  function pintarEditor() {
    const ed = $('cr-editor');
    const inf = R.info(c.vd) || { px: 0, bon_comp: 2 };
    const modTxt = (k) => R.txtMod(R.mod(c.car[k]));
    const lineaAtaque = (g, i, a) => {
      const at = a.ataque && a.ataque.activo ? a.ataque : null;
      return `<div class="cr-item" data-g="${g}" data-i="${i}">
        <div class="cr-fila"><input class="cr-nom" placeholder="Nombre" value="${esc(a.nombre || '')}"><button class="btn-claro cr-del" title="Quitar">Quitar</button></div>
        <textarea class="cr-desc" rows="2" placeholder="Descripción (lo que hace, salvaciones, recarga...)">${esc(a.desc || '')}</textarea>
        ${GRUPOS.find((x) => x[0] === g)[2] ? `<label class="cr-chip"><input type="checkbox" class="cr-at-on" ${at ? 'checked' : ''}><span>Es una tirada de ataque con daño</span></label>` : ''}
        ${at ? `<div class="cr-ataque">
          <label>Tipo ${sel('', [['cuerpo', 'Cuerpo a cuerpo'], ['distancia', 'A distancia'], ['conjuro', 'Conjuro']], at.tipo).replace('<select id=""', '<select class="cr-at-tipo"')}</label>
          <label>Bonificador <input type="number" class="cr-at-bon" value="${Number(at.bonif) || 0}"></label>
          <button class="btn-claro cr-at-auto" title="Modificador de característica + competencia">Auto</button>
          <label>Alcance (pies) <input class="cr-at-alc" value="${esc(at.alcance || (at.tipo === 'distancia' ? '80/320' : 5))}"></label>
          <div class="cr-danos">${(at.danos || []).map((d, j) => `<div class="cr-dano" data-j="${j}"><input class="cr-d-dados" placeholder="2d6 + 3" value="${esc(d.dados || '')}">${sel('', R.DANOS, d.tipo).replace('<select id=""', '<select class="cr-d-tipo"')}<button class="btn-claro cr-d-del">x</button></div>`).join('')}
            <button class="btn-claro cr-d-add">Añadir daño</button></div>
          <div class="cr-previo">${esc(R.ataqueTexto(at))}</div></div>` : ''}
      </div>`;
    };
    ed.innerHTML = `
      <details open><summary>Identidad</summary><div class="cr-rejilla">
        <label class="campo"><span class="etiqueta">Nombre</span><input id="cr-nombre" value="${esc(c.nombre)}" maxlength="60"></label>
        <label class="campo"><span class="etiqueta">Tipo</span>${sel('cr-tipo', R.TIPOS, c.tipo_clave)}</label>
        <label class="campo"><span class="etiqueta">Tamaño</span>${sel('cr-tamano', R.TAMANOS, c.tamano)}</label>
        <label class="campo"><span class="etiqueta">Alineamiento</span>${sel('cr-alin', R.ALINEAMIENTOS, c.alineamiento)}</label>
        <label class="campo"><span class="etiqueta">Campaña (opcional)</span>${sel('cr-campana', [['', 'Solo para mí']].concat(campanas.map((k) => [k.id, k.nombre])), c.campana)}</label>
        <label class="campo"><span class="etiqueta">Escala del modelo</span><input id="cr-escala" type="number" step="0.1" min="0.1" max="20" value="${c.escala}"></label>
      </div></details>
      <details open><summary>Valor de desafío</summary><div class="cr-rejilla">
        <label class="campo"><span class="etiqueta">VD</span>${sel('cr-vd', R.VD.map((v) => v[0]), c.vd)}</label>
        <div class="cr-dato">PX <b id="cr-px">${inf.px}</b></div><div class="cr-dato">Bonificador de competencia <b id="cr-bc">+${inf.bon_comp}</b></div>
      </div></details>
      <details open><summary>Defensas y movimiento</summary><div class="cr-rejilla">
        <label class="campo"><span class="etiqueta">Clase de armadura</span><input id="cr-ca" type="number" min="1" max="30" value="${c.ca}"></label>
        <label class="campo"><span class="etiqueta">Fórmula de PG</span><input id="cr-dpg" value="${esc(c.dados_pg)}"></label>
        <label class="campo"><span class="etiqueta">PG (media)</span><input id="cr-pg" type="number" min="1" value="${c.pg}"></label>
        <div class="cr-dato"><button class="btn-claro" id="cr-pg-auto">Calcular PG del tamaño y Constitución</button> <input id="cr-pg-n" type="number" min="1" max="40" value="${(R.parsearPG(c.dados_pg) || { n: 2 }).n}" title="Cantidad de dados de golpe"></div>
        ${R.VELOCIDADES.map(([k, n]) => `<label class="campo"><span class="etiqueta">${n} (pies)</span><input class="cr-vel" data-k="${k}" type="number" min="0" step="5" value="${c.vel[k] || 0}"></label>`).join('')}
      </div></details>
      <details open><summary>Características y salvaciones</summary><div class="cr-cars">
        ${R.CARS.map(([k, n]) => `<div class="cr-car"><span class="etiqueta">${n}</span><input class="cr-carv" data-k="${k}" type="number" min="1" max="30" value="${c.car[k]}"><b>${modTxt(k)}</b>
          <label class="cr-chip"><input type="checkbox" class="cr-salv" data-k="${k}" ${c.salvaciones[k] !== undefined ? 'checked' : ''}><span>Salvación ${c.salvaciones[k] !== undefined ? R.txtMod(Number(c.salvaciones[k])) : R.txtMod(R.mod(c.car[k]) + inf.bon_comp)}</span></label></div>`).join('')}
      </div></details>
      <details><summary>Habilidades</summary><div class="cr-habs">
        ${R.HABILIDADES.map(([n, k]) => { const v = c.habilidades[n]; const base = R.mod(c.car[k]); const nivel = v === undefined ? 0 : ((c.hab_nivel && c.hab_nivel[n]) || (Number(v) >= base + inf.bon_comp * 2 ? 2 : 1));
          return `<div class="cr-hab"><span>${esc(n)} <small>(${k.toUpperCase()})</small></span>${sel('', [[0, 'Sin competencia ' + R.txtMod(base)], [1, 'Competente ' + R.txtMod(base + inf.bon_comp)], [2, 'Pericia ' + R.txtMod(base + inf.bon_comp * 2)]], nivel).replace('<select id=""', `<select class="cr-habn" data-n="${esc(n)}"`)}</div>`; }).join('')}
      </div></details>
      <details><summary>Resistencias, vulnerabilidades e inmunidades</summary>
        <div class="etiqueta">Resistencias</div>${chips('cr-res', R.DANOS, c.resistencias)}
        <div class="etiqueta">Vulnerabilidades</div>${chips('cr-vul', R.DANOS, c.vulnerabilidades)}
        <div class="etiqueta">Inmunidades al daño</div>${chips('cr-inm', R.DANOS, c.inmunidades)}
        <div class="etiqueta">Inmunidades a estados</div>${chips('cr-ime', R.ESTADOS, c.inmunidades_estado)}
      </details>
      <details><summary>Sentidos e idiomas</summary><div class="cr-rejilla">
        <label class="campo"><span class="etiqueta">Sentidos (visión en la oscuridad 60 pies...)</span><input id="cr-sent" value="${esc(c.sentidos_extra)}"></label>
        <div class="cr-dato">Percepción pasiva <b>${10 + (c.habilidades['Percepción'] !== undefined ? Number(c.habilidades['Percepción']) : R.mod(c.car.sab))}</b></div>
        <label class="campo"><span class="etiqueta">Idiomas</span><input id="cr-idi" value="${esc(c.idiomas)}"></label>
      </div></details>
      ${GRUPOS.map(([g, n]) => `<details ${(c[g] || []).length ? 'open' : ''}><summary>${n} (${(c[g] || []).length})</summary>
        ${g === 'acciones_legendarias' ? `<label class="campo"><span class="etiqueta">Usos por turno</span><input id="cr-leg-usos" type="number" min="0" max="6" value="${c.usos_legendarias}"></label>` : ''}
        <div class="cr-grupo" data-g="${g}">${(c[g] || []).map((a, i) => lineaAtaque(g, i, a)).join('')}</div>
        <button class="btn-claro cr-add" data-g="${g}">Añadir</button></details>`).join('')}
    `;
    enlazar(ed);
    revisar();
  }

  function enlazar(ed) {
    const v = (id) => ed.querySelector('#' + id);
    const sobre = (id, f, ev) => { const e = v(id); if (e) e.addEventListener(ev || 'input', () => { f(e); revisar(); }); };
    sobre('cr-nombre', (e) => { c.nombre = e.value; });
    sobre('cr-tipo', (e) => { c.tipo_clave = e.value; }, 'change');
    sobre('cr-tamano', (e) => { c.tamano = e.value; }, 'change');
    sobre('cr-alin', (e) => { c.alineamiento = e.value; }, 'change');
    sobre('cr-campana', (e) => { c.campana = e.value; }, 'change');
    sobre('cr-escala', (e) => { c.escala = Number(e.value) || 1; });
    sobre('cr-ca', (e) => { c.ca = Number(e.value); });
    sobre('cr-dpg', (e) => { c.dados_pg = e.value; const p = R.parsearPG(e.value); if (p) { c.pg = p.media; v('cr-pg').value = p.media; } });
    sobre('cr-pg', (e) => { c.pg = Number(e.value); });
    sobre('cr-leg-usos', (e) => { c.usos_legendarias = Number(e.value); });
    sobre('cr-sent', (e) => { c.sentidos_extra = e.value; });
    sobre('cr-idi', (e) => { c.idiomas = e.value; });
    v('cr-vd').addEventListener('change', (e) => { fijarNiveles(); const i = R.info(e.target.value); c.vd = i.vd; c.px = i.px; c.bon_comp = i.bon_comp; reponerSalvHab(); pintarEditor(); });
    v('cr-pg-auto').addEventListener('click', () => { const n = Math.max(1, Number(v('cr-pg-n').value) || 1); const s = R.pgSugeridos(c.tamano, n, c.car.con); c.dados_pg = s.formula; c.pg = s.media; pintarEditor(); });
    ed.querySelectorAll('.cr-vel').forEach((e) => e.addEventListener('input', () => { c.vel[e.dataset.k] = Number(e.value) || 0; revisar(); }));
    ed.querySelectorAll('.cr-carv').forEach((e) => e.addEventListener('change', () => { fijarNiveles(); c.car[e.dataset.k] = Number(e.value); reponerSalvHab(); pintarEditor(); }));
    ed.querySelectorAll('.cr-salv').forEach((e) => e.addEventListener('change', () => { const k = e.dataset.k; if (e.checked) c.salvaciones[k] = R.mod(c.car[k]) + R.bonComp(R.info(c.vd).vd_num); else delete c.salvaciones[k]; pintarEditor(); }));
    ed.querySelectorAll('.cr-habn').forEach((e) => e.addEventListener('change', () => {
      const n = e.dataset.n; const k = R.HABILIDADES.find((h) => h[0] === n)[1]; const bc = R.info(c.vd).bon_comp; const lv = Number(e.value);
      c.hab_nivel = c.hab_nivel || {}; c.hab_nivel[n] = lv; if (!lv) delete c.habilidades[n]; else c.habilidades[n] = R.mod(c.car[k]) + bc * lv; pintarEditor();
    }));
    [['cr-res', 'resistencias'], ['cr-vul', 'vulnerabilidades'], ['cr-inm', 'inmunidades'], ['cr-ime', 'inmunidades_estado']].forEach(([id, k]) => {
      v(id).addEventListener('change', () => { c[k] = [...v(id).querySelectorAll('input:checked')].map((i) => i.value); revisar(); });
    });
    ed.querySelectorAll('.cr-add').forEach((b) => b.addEventListener('click', () => { const g = b.dataset.g; c[g].push({ nombre: '', desc: '', ataque: null }); pintarEditor(); }));
    ed.querySelectorAll('.cr-item').forEach((it) => {
      const a = c[it.dataset.g][+it.dataset.i];
      const refrescarPrevio = () => { const p = it.querySelector('.cr-previo'); if (p) p.textContent = R.ataqueTexto(a.ataque); };
      it.querySelector('.cr-nom').addEventListener('input', (e) => { a.nombre = e.target.value; revisar(); });
      it.querySelector('.cr-desc').addEventListener('input', (e) => { a.desc = e.target.value; });
      it.querySelector('.cr-del').addEventListener('click', () => { c[it.dataset.g].splice(+it.dataset.i, 1); pintarEditor(); });
      const on = it.querySelector('.cr-at-on');
      if (on) on.addEventListener('change', () => { a.ataque = on.checked ? { activo: true, tipo: 'cuerpo', bonif: autoBonif('cuerpo'), alcance: 5, danos: [{ dados: '1d6 + ' + Math.max(0, R.mod(c.car.fue)), tipo: 'Contundente' }] } : null; pintarEditor(); });
      if (a.ataque && a.ataque.activo) {
        it.querySelector('.cr-at-tipo').addEventListener('change', (e) => { a.ataque.tipo = e.target.value; a.ataque.alcance = e.target.value === 'distancia' ? '80/320' : 5; a.ataque.bonif = autoBonif(e.target.value); pintarEditor(); });
        it.querySelector('.cr-at-bon').addEventListener('input', (e) => { a.ataque.bonif = Number(e.target.value); refrescarPrevio(); revisar(); });
        it.querySelector('.cr-at-auto').addEventListener('click', () => { a.ataque.bonif = autoBonif(a.ataque.tipo); pintarEditor(); });
        it.querySelector('.cr-at-alc').addEventListener('input', (e) => { a.ataque.alcance = e.target.value; refrescarPrevio(); });
        it.querySelectorAll('.cr-dano').forEach((d) => {
          const dano = a.ataque.danos[+d.dataset.j];
          d.querySelector('.cr-d-dados').addEventListener('input', (e) => { dano.dados = e.target.value; refrescarPrevio(); revisar(); });
          d.querySelector('.cr-d-tipo').addEventListener('change', (e) => { dano.tipo = e.target.value; refrescarPrevio(); revisar(); });
          d.querySelector('.cr-d-del').addEventListener('click', () => { a.ataque.danos.splice(+d.dataset.j, 1); pintarEditor(); });
        });
        it.querySelector('.cr-d-add').addEventListener('click', () => { a.ataque.danos.push({ dados: '1d6', tipo: 'Contundente' }); pintarEditor(); });
      }
    });
  }
  function autoBonif(tipo) {
    const claves = tipo === 'cuerpo' ? ['fue', 'des'] : tipo === 'distancia' ? ['des'] : ['int', 'sab', 'car'];
    return claves.reduce((m, k) => Math.max(m, R.mod(c.car[k])), -99) + R.info(c.vd).bon_comp;
  }
  // Al cambiar VD o características, las salvaciones y habilidades con competencia se recalculan.
  function fijarNiveles() {
    c.hab_nivel = c.hab_nivel || {};
    const bc = R.info(c.vd).bon_comp;
    Object.keys(c.habilidades).forEach((n) => { if (!c.hab_nivel[n]) { const k = R.HABILIDADES.find((h) => h[0] === n)[1]; c.hab_nivel[n] = Number(c.habilidades[n]) >= R.mod(c.car[k]) + bc * 2 ? 2 : 1; } });
  }
  function reponerSalvHab() {
    const inf = R.info(c.vd);
    Object.keys(c.salvaciones).forEach((k) => { c.salvaciones[k] = R.mod(c.car[k]) + inf.bon_comp; });
    Object.keys(c.habilidades).forEach((n) => { const k = R.HABILIDADES.find((h) => h[0] === n)[1]; c.habilidades[n] = R.mod(c.car[k]) + inf.bon_comp * (c.hab_nivel[n] || 1); });
  }

  function revisar() {
    const r = R.validar(aBestiario(c));
    $('cr-valida').innerHTML = r.length ? r.map((x) => `<div class="cr-v ${x.nivel}">${x.nivel === 'error' ? 'Error: ' : 'Aviso: '}${esc(x.texto)}</div>`).join('') : '<div class="cr-v ok">Todo cuadra con las reglas de D&D 2024.</div>';
    return r;
  }

  // ------------------------------------------------------------ modelo e imagen
  const ANIMS = [['reposo', 'Reposo', false], ['andar', 'Andar', false], ['atacar', 'Atacar', true], ['recibir_golpe', 'Recibir golpe', true], ['morir', 'Morir', true]];
  function ponerAnimacionesPaquete(an, clips) {
    const botones = ANIMS.filter((a) => clips.includes(a[0]));
    if (!botones.length) { an.innerHTML = '<small>El modelo no trae animaciones.</small>'; return; }
    an.innerHTML = '<span class="etiqueta">Animaciones</span> ' + botones.map((a) => `<button class="btn-claro pequeno" data-n="${a[0]}">${a[1]}</button>`).join('');
    const reposo = clips.indexOf('reposo');
    const tocar = (n, una) => { const k = clips.indexOf(n); if (k >= 0) visor.reproducir(k, una); an.querySelectorAll('button').forEach((b) => b.classList.toggle('activa', b.dataset.n === n)); };
    visor.alTerminar((n) => { if (n !== 'morir' && reposo >= 0) tocar('reposo', false); });
    an.querySelectorAll('button').forEach((b) => b.addEventListener('click', () => tocar(b.dataset.n, ANIMS.find((a) => a[0] === b.dataset.n)[2])));
    if (reposo >= 0) tocar('reposo', false);
  }
  // Modelo del paquete: se baja bajo demanda (proceso principal, con caché); sin conexión se enseña la miniatura.
  async function visorPaquete(id, miToken) {
    const cv = $('cr-visor'), an = $('cr-anims');
    const inf = await MP().info(id);
    const nom = inf ? `${inf.nombre}, variante ${inf.variante}` : id;
    cv.innerHTML = `<img class="cr-img cr-img-carga" src="${esc(MP().miniatura(id))}" alt=""><div class="cr-cargando">Cargando el modelo 3D de ${esc(nom)}...</div>`;
    $('cr-medios').textContent = `Modelo del paquete: ${nom}.`;
    try {
      const buf = await MP().glb(id);
      if (miToken !== cargaVisor) return;
      if (!window.TabThree) throw new Error('El visor 3D no está disponible.');
      cv.innerHTML = '';
      visor = window.TabThree.crearVisor(cv);
      const r = await visor.cargar(buf);
      if (miToken !== cargaVisor) return;
      $('cr-medios').textContent = `Modelo del paquete: ${nom}, ${r.triangulos} triángulos. Girar con el ratón, zoom con la rueda.`;
      ponerAnimacionesPaquete(an, r.clips);
    } catch (e) {
      if (miToken !== cargaVisor) return;
      if (visor) { visor.destruir(); visor = null; }
      cv.innerHTML = `<img class="cr-img" src="${esc(MP().miniatura(id))}" alt=""><div class="cr-cargando">${esc(e.message || 'No se puede mostrar el modelo 3D.')} Se muestra la miniatura.</div>`;
      an.innerHTML = '';
    }
  }
  async function ponerVisor() {
    const cv = $('cr-visor'), an = $('cr-anims');
    const miToken = ++cargaVisor;
    if (visor) { visor.destruir(); visor = null; }
    an.innerHTML = '';
    $('cr-medios').textContent = '';
    if (previa) { if (previa.modelo_paquete) return visorPaquete(previa.modelo_paquete, miToken); cv.innerHTML = '<div class="cr-visor-vacio">Este enemigo aún no tiene modelo 3D.</div>'; return; }
    const glb = ficheros.modelo ? await ficheros.modelo.arrayBuffer() : null;
    if (miToken !== cargaVisor) return;
    let urlImg = ficheros.imagen ? URL.createObjectURL(ficheros.imagen) : '';
    if (glb && window.TabThree) {
      cv.innerHTML = '';
      visor = window.TabThree.crearVisor(cv);
      try {
        const r = await visor.cargar(glb);
        $('cr-medios').textContent = `Modelo: ${Math.round(ficheros.modelo.size / 1024)} KB, ${r.triangulos} triángulos. Girar con el ratón, zoom con la rueda.${r.triangulos > 30000 ? ' Pesa mucho para un PC modesto: conviene bajar de 30 000 triángulos.' : ''}`;
        if (r.clips.length) {
          an.innerHTML = '<span class="etiqueta">Animaciones</span> ' + r.clips.map((n, i) => `<button class="btn-claro" data-i="${i}">${esc(n)}</button>`).join('') + '<button class="btn-claro" data-i="-1">Parar</button>';
          an.querySelectorAll('button').forEach((b) => b.addEventListener('click', () => (+b.dataset.i < 0 ? visor.parar() : visor.reproducir(+b.dataset.i))));
        } else an.innerHTML = '<small>El modelo no trae animaciones.</small>';
      } catch (e) { cv.innerHTML = '<div class="cr-visor-vacio">No se puede leer ese GLB.</div>'; ficheros.modelo = null; }
    } else if (c.modelo_paq && !ficheros.modelo) {
      return visorPaquete(c.modelo_paq, miToken);
    } else if (urlImg) {
      cv.innerHTML = `<img class="cr-img" src="${esc(urlImg)}" alt="">`;
    } else if (c.modelo || c.imagen) {
      cv.innerHTML = `<div class="cr-visor-vacio">${c.modelo ? 'Modelo guardado en la nube.' : ''} ${c.imagen ? 'Imagen guardada en la nube.' : ''}<br>Sube otro archivo para cambiarlo.</div>`;
      const ref = c.imagen;
      if (ref) TAB.urlImagen(ref).then((u) => { if (u && miToken === cargaVisor) cv.innerHTML = `<img class="cr-img" src="${esc(u)}" alt="">`; });
    } else cv.innerHTML = '<div class="cr-visor-vacio">Sin modelo. Elige uno existente, sube un GLB o una imagen 2D.</div>';
  }
  function elegirArchivo(accept) {
    return new Promise((res) => {
      const i = document.createElement('input'); i.type = 'file'; i.accept = accept; i.style.display = 'none'; document.body.appendChild(i);
      i.addEventListener('change', () => { const f = i.files && i.files[0]; i.remove(); res(f || null); });
      i.addEventListener('cancel', () => { i.remove(); res(null); });
      i.click();
    });
  }

  // ------------------------------------------------------------ guardar y listar
  async function uid() { const { data } = await sb.auth.getSession(); return data && data.session ? data.session.user.id : null; }
  async function guardar() {
    const errores = revisar().filter((x) => x.nivel === 'error');
    if (errores.length) { TAB.aviso('Corrige los errores antes de guardar.', 'error'); return; }
    const u = await uid();
    if (!u) { TAB.aviso('Entra con Discord para guardar.', 'error'); return; }
    $('cr-guardar').disabled = true;
    $('cr-estado').textContent = 'Guardando...';
    try {
      const carpeta = `criaturas/${u}`;
      if (ficheros.modelo) {
        if (ficheros.modelo.size > MAX_GLB) throw new Error('El modelo pesa más de 25 MB.');
        const ruta = `${carpeta}/${c.id}.glb`;
        const { error } = await sb.storage.from('tab_imagenes').upload(ruta, ficheros.modelo, { contentType: 'model/gltf-binary', upsert: true });
        if (error) throw new Error(/bucket|mime|size/i.test(error.message) ? 'Falta aplicar la migración 006 (criaturas).' : error.message);
        c.modelo = `${PREFIJO}${ruta}?v=${Date.now()}`;
        ficheros.modelo = null;
      }
      if (ficheros.imagen) {
        c.imagen = await TAB.subirImagen(ficheros.imagen, carpeta, c.id);
        ficheros.imagen = null;
      }
      const datos = aBestiario(c);
      const archivos = [c.modelo, c.imagen].filter(Boolean).map((r) => r.slice(PREFIJO.length).split('?')[0]);
      const fila = { id: c.id, autor: u, campana: c.campana || null, nombre: c.nombre.trim(), datos, version: 1, modelo: c.modelo || '', imagen: c.imagen || '', archivos };
      const { error } = await sb.from('tab_criaturas').upsert(fila);
      if (error) throw new Error(/tab_criaturas/i.test(error.message) ? 'Falta aplicar la migración 006 (criaturas).' : error.message);
      $('cr-estado').textContent = 'Guardada.';
      TAB.aviso('Criatura guardada.', 'ok');
      await cargarLista();
    } catch (e) { $('cr-estado').textContent = ''; TAB.aviso(e.message || 'No se ha podido guardar.', 'error'); }
    $('cr-guardar').disabled = false;
  }
  async function cargarLista() {
    try {
      const { data, error } = await sb.from('tab_criaturas').select('id,nombre,campana,datos,modelo,imagen,updated_at').order('updated_at', { ascending: false });
      lista = error ? [] : data || [];
    } catch (e) { lista = []; }
    $('cr-items').innerHTML = lista.length ? lista.map((f) => `<button class="fila-dlg ${f.id === c.id ? 'sel' : ''}" data-id="${esc(f.id)}">${f.datos && f.datos.modelo && f.datos.modelo.tipo === 'paquete' ? `<img class="cr-mini" src="${esc(MP().miniatura(f.datos.modelo.id))}" alt="" width="40" height="40">` : ''}<div class="fila-dlg-nom">${esc(f.nombre)}<small>VD ${esc(String(f.datos.vd))}, ${esc(f.datos.tipo)}${f.campana ? ', de campaña' : ''}</small></div></button>`).join('') : '<div class="vacio">Aún no has guardado criaturas.</div>';
    $('cr-items').querySelectorAll('.fila-dlg').forEach((b) => b.addEventListener('click', () => { const f = lista.find((x) => x.id === b.dataset.id); abrir(deDatos({ ...f.datos, id: f.id, campana: f.campana || '', modelo: f.modelo || (f.datos && f.datos.modelo && typeof f.datos.modelo === 'object' ? f.datos.modelo : ''), imagen: f.imagen })); }));
  }
  function abrir(x) { c = x; previa = null; ficheros = { modelo: null, imagen: null }; pintarEditor(); ponerVisor(); pintarPrevia(); marcarPre(); }

  // ------------------------------------------------------------ enemigos ya hechos (30, con miniatura y modelo 3D animado)
  function pintarPre() {
    $('cr-pre').innerHTML = (prehechas || []).map((p) => `<button class="fila-dlg cr-fila-pre" data-id="${esc(p.id)}">
      ${p.modelo_paquete ? `<img class="cr-mini" src="${esc(MP().miniatura(p.modelo_paquete))}" alt="" width="40" height="40">` : '<span class="cr-mini vacia"></span>'}
      <div class="fila-dlg-nom">${esc(p.nombre)}<small>VD ${esc(String(p.vd))}, ${esc(p.tipo)}</small></div></button>`).join('') || '<div class="vacio">No se han podido leer los enemigos.</div>';
    $('cr-pre').querySelectorAll('.cr-fila-pre').forEach((b) => b.addEventListener('click', () => { previa = prehechas.find((x) => x.id === b.dataset.id) || null; pintarPrevia(); marcarPre(); ponerVisor(); }));
  }
  const marcarPre = () => document.querySelectorAll('#cr-pre .cr-fila-pre').forEach((b) => b.classList.toggle('sel', !!previa && b.dataset.id === previa.id));
  function pintarPrevia() {
    const el = $('cr-previa');
    el.classList.toggle('oculto', !previa);
    if (!previa) { el.innerHTML = ''; return; }
    el.innerHTML = `<div class="cr-previa-tit"><b>${esc(previa.nombre)}</b><small>VD ${esc(String(previa.vd))}, ${esc(previa.tamano)}, CA ${esc(String(previa.ca))}, PG ${esc(String(previa.pg))}</small></div>
      <div class="cr-botones"><button class="btn-rojo" id="cr-duplicar">Duplicar para editar</button><button class="btn-claro" id="cr-cerrar-previa">Volver a mi criatura</button></div>`;
    $('cr-duplicar').addEventListener('click', () => duplicarPrehecha(previa));
    $('cr-cerrar-previa').addEventListener('click', () => { previa = null; pintarPrevia(); marcarPre(); ponerVisor(); });
  }
  function duplicarPrehecha(p) {
    const x = desdeBestiario(p);
    x.nombre = `${p.nombre} (copia)`;
    x.modelo_paq = p.modelo_paquete || '';
    x.escala = Number(p.escala) || 1;
    abrir(x);
    TAB.aviso('Copia creada: ya puedes editarla y guardarla como tuya.', 'ok');
  }
  function pestana(cual) {
    const pre = cual === 'pre';
    $('cr-tab-pre').classList.toggle('sel', pre); $('cr-tab-mias').classList.toggle('sel', !pre);
    $('cr-pre').classList.toggle('oculto', !pre); $('cr-items').classList.toggle('oculto', pre);
  }

  async function iniciar() {
    if (iniciado) return;
    iniciado = true;
    esqueleto($('vista-criaturas'));
    try { const r = await fetch('datos/enemigos_prehechos.json'); prehechas = (await r.json()).enemigos; } catch (e) { prehechas = []; }
    pintarPre();
    $('cr-tab-mias').addEventListener('click', () => pestana('mias'));
    $('cr-tab-pre').addEventListener('click', () => pestana('pre'));
    $('cr-elegir').addEventListener('click', () => MP().elegir({
      actual: previa ? '' : c.modelo_paq,
      alElegir: (id) => {
        if (previa) { previa = null; pintarPrevia(); marcarPre(); }
        c.modelo_paq = id; c.modelo = ''; ficheros.modelo = null;
        ponerVisor(); revisar();
      },
    }));
    $('cr-nueva').addEventListener('click', () => abrir(nueva()));
    $('cr-guardar').addEventListener('click', guardar);
    $('cr-borrar').addEventListener('click', async () => {
      if (!lista.some((f) => f.id === c.id)) { abrir(nueva()); return; }
      if (!confirm('Se borrará esta criatura y sus archivos. No se puede deshacer.')) return;
      const { error } = await sb.from('tab_criaturas').delete().eq('id', c.id);
      if (error) { TAB.aviso(error.message, 'error'); return; }
      const rutas = [c.modelo, c.imagen].filter(Boolean).map((r) => r.slice(PREFIJO.length).split('?')[0]);
      if (rutas.length) await sb.storage.from('tab_imagenes').remove(rutas);
      await cargarLista(); abrir(nueva());
    });
    $('cr-glb').addEventListener('click', async () => {
      const f = await elegirArchivo('.glb,model/gltf-binary'); if (!f) return;
      if (f.size > MAX_GLB) { TAB.aviso('El modelo pesa más de 25 MB.', 'error'); return; }
      if (previa) { previa = null; pintarPrevia(); marcarPre(); }
      ficheros.modelo = f; c.modelo_paq = ''; await ponerVisor(); revisar();
    });
    $('cr-img').addEventListener('click', async () => { const f = await TAB.elegirImagen(); if (!f) return; if (previa) { previa = null; pintarPrevia(); marcarPre(); } ficheros.imagen = f; if (!ficheros.modelo) await ponerVisor(); });
    $('cr-quitar').addEventListener('click', () => { if (previa) { previa = null; pintarPrevia(); marcarPre(); } ficheros = { modelo: null, imagen: null }; c.modelo = ''; c.modelo_paq = ''; c.imagen = ''; ponerVisor(); });
    try { const { data } = await sb.from('tab_campanas').select('id,nombre'); campanas = data || []; } catch (e) { campanas = []; }
    c = nueva();
    pintarEditor();
    ponerVisor();
    cargarLista();
  }
  TAB.criaturas = { iniciar, aBestiario, desdeBestiario, nueva, ver: () => c, abrir, previa: () => previa, ponerPrevia: (id) => { previa = (prehechas || []).find((x) => x.id === id) || null; pintarPrevia(); marcarPre(); return ponerVisor(); }, pestana };
  document.addEventListener('click', (e) => { if (e.target.closest && e.target.closest('[data-vista="criaturas"]')) iniciar(); });
})();
