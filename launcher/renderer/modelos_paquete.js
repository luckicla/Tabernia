'use strict';
// Criaturas 3D del paquete de Tabernia: catálogo (datos/criaturas_paquete.json), miniaturas (img/criaturas/, van en el instalador) y
// modelos GLB, que NO van en el instalador: los baja el proceso principal bajo demanda (IPC modelos:criatura) y los guarda en
// userData/cache_modelos/. Incluye el selector "Elegir un modelo existente" (rejilla con búsqueda y filtro por tamaño).
(function () {
  const TAB = window.TAB;
  const { esc } = TAB;
  const TAMANOS = ['Pequeño', 'Mediano', 'Grande', 'Enorme', 'Gargantuesco'];
  let cat = null;
  const memoria = new Map(); // id -> Promise<ArrayBuffer> (solo los últimos, el proceso principal ya guarda en disco)

  async function catalogo() {
    if (cat) return cat;
    try { const r = await fetch('datos/criaturas_paquete.json'); cat = (await r.json()).criaturas || []; } catch (e) { cat = []; }
    return cat;
  }
  const miniatura = (id) => `img/criaturas/criaturas_${id}.webp`;
  // "trasgo_v2" -> {base: 'trasgo', variante: 2, criatura: {...}}
  async function info(id) {
    const m = /^(.*)_v(\d+)$/.exec(String(id || ''));
    if (!m) return null;
    const c = (await catalogo()).find((x) => x.id === m[1]);
    return c ? { base: m[1], variante: +m[2], criatura: c, nombre: c.nombre } : null;
  }
  async function glb(id) {
    if (memoria.has(id)) return memoria.get(id);
    const p = (async () => {
      if (!window.tab || !window.tab.modelos) throw new Error('No se puede bajar el modelo 3D.');
      const r = await window.tab.modelos.criatura(id);
      if (!r || !r.ok) throw new Error((r && r.error) || 'No se pudo bajar el modelo 3D.');
      const u = r.datos instanceof Uint8Array ? r.datos : new Uint8Array(r.datos);
      return u.buffer.slice(u.byteOffset, u.byteOffset + u.byteLength);
    })();
    memoria.set(id, p);
    if (memoria.size > 4) memoria.delete(memoria.keys().next().value);
    p.catch(() => memoria.delete(id));
    return p;
  }

  // Selector: rejilla de miniaturas (cada variante es una casilla), búsqueda por nombre y filtro por tamaño.
  async function elegir({ actual, alElegir }) {
    const lista = await catalogo();
    const fondo = document.createElement('div');
    fondo.className = 'fondo-dialogo';
    fondo.innerHTML = `<div class="pergamino caja-dialogo cr-selector" role="dialog" aria-label="Elegir un modelo existente">
      <h2>Elegir un modelo existente</h2>
      <div class="cr-sel-filtros">
        <input id="crs-buscar" type="search" placeholder="Buscar por nombre..." autocomplete="off">
        <select id="crs-tam"><option value="">Todos los tamaños</option>${TAMANOS.map((t) => `<option>${esc(t)}</option>`).join('')}</select>
        <span class="cr-sel-cuenta" id="crs-cuenta"></span>
      </div>
      <div class="cr-sel-rejilla" id="crs-rej"></div>
      <div class="dlg-botones"><button class="btn-claro" id="crs-cerrar">Cerrar</button></div>
    </div>`;
    document.body.appendChild(fondo);
    const q = (s) => fondo.querySelector(s);
    const norm = (t) => String(t || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();
    const cerrar = () => { document.removeEventListener('keydown', tecla, true); fondo.remove(); };
    const tecla = (e) => { if (e.key === 'Escape') { e.stopPropagation(); cerrar(); } };
    document.addEventListener('keydown', tecla, true);
    function pintar() {
      const txt = norm(q('#crs-buscar').value), tam = q('#crs-tam').value;
      const fil = lista.filter((c) => (!tam || c.tamano === tam) && (!txt || norm(c.nombre).includes(txt)));
      let n = 0;
      q('#crs-rej').innerHTML = fil.map((c) => Object.keys(c.variantes).sort().map((v) => {
        n++;
        const id = c.variantes[v];
        return `<button class="cr-sel-item ${id === actual ? 'sel' : ''}" data-id="${esc(id)}" title="${esc(c.nombre)}, variante ${esc(v)}">
          <img src="${esc(miniatura(id))}" alt="" loading="lazy" width="96" height="96"><span class="cr-sel-nom">${esc(c.nombre)}</span>
          <small>${esc(c.tamano)}${Object.keys(c.variantes).length > 1 ? ', variante ' + esc(v) : ''}${c.voladora ? ', vuela' : ''}</small></button>`;
      }).join('')).join('') || '<div class="vacio">No hay ninguna criatura con ese nombre.</div>';
      q('#crs-cuenta').textContent = `${fil.length} criaturas, ${n} modelos`;
    }
    q('#crs-buscar').addEventListener('input', pintar);
    q('#crs-tam').addEventListener('change', pintar);
    q('#crs-cerrar').addEventListener('click', cerrar);
    fondo.addEventListener('mousedown', (e) => { if (e.target === fondo) cerrar(); });
    q('#crs-rej').addEventListener('click', (e) => { const b = e.target.closest('.cr-sel-item'); if (b) { cerrar(); alElegir(b.dataset.id); } });
    pintar();
    q('#crs-buscar').focus();
  }

  TAB.modelosPaquete = { catalogo, miniatura, info, glb, elegir, TAMANOS };
})();
