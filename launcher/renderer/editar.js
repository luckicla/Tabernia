'use strict';
// Editar campaña (nombre, descripción, portada y reglas), preparar mapas y retrato del jugador.
(function () {
  const TAB = window.TAB;
  const { esc, sb, est } = TAB;

  const campanaPorId = (id) => est.campanas.find((x) => x.id === id);

  // ------------------------------------------------------------ editar campaña
  async function editarCampana(cid) {
    const c = campanaPorId(cid);
    if (!c) return;
    if (c.rol !== 'master') return TAB.aviso('Solo el master puede editar la campaña.', 'info');
    const aj = c.ajustes || {};
    const d = {
      nombre: c.nombre, descripcion: aj.descripcion || '', portada: aj.portada || '',
      reglas: { modo: (aj.reglas && aj.reglas.modo) || 'oficiales', nivel: (aj.reglas && aj.reglas.nivel) || 1 },
    };
    await TAB.precargarImagenes([d.portada]);
    const cuerpo = document.createElement('div');
    cuerpo.className = 'editar-camp';
    cuerpo.innerHTML = `
      <div class="as-cols">
        <div class="as-col">
          <label class="campo"><span class="etiqueta">Nombre</span><input id="ed-nombre" maxlength="80" value="${esc(d.nombre)}"></label>
          <label class="campo"><span class="etiqueta">Descripción</span><textarea id="ed-desc" maxlength="600" rows="4">${esc(d.descripcion)}</textarea></label>
          <div class="campo"><span class="etiqueta">Portada</span>
            <div class="portada-vista" id="ed-portada"></div>
            <div class="ed-fila"><button class="btn-claro pequeno" id="ed-subir">Subir imagen</button><button class="btn-claro pequeno" id="ed-quitar">Quitar portada</button></div>
          </div>
          <div class="campo"><span class="etiqueta">Reglas</span>
            <div class="ed-fila">
              <select id="ed-modo"><option value="oficiales">Oficiales (SRD 5.2.1)</option><option value="libres">Libres</option></select>
              <span class="etiqueta">Nivel</span><input type="number" id="ed-nivel" min="1" max="20" value="${d.reglas.nivel}" style="width:70px">
            </div>
          </div>
        </div>
        <div class="as-col ancha"><span class="etiqueta">O elige una portada del catálogo</span><div id="ed-sel"></div></div>
      </div>`;
    const m = TAB.modal({
      titulo: 'Editar campaña', ancho: 900, clase: 'asistente', cuerpo, fijo: true,
      botones: [
        { txt: 'Cancelar', clase: 'btn-claro' },
        { txt: 'Preparar mapas', clase: 'btn-claro', cerrar: false, accion: async (mm) => { if (await guardar(true)) { mm.cerrar(); prepararMapas(cid); } else return false; } },
        { txt: 'Guardar', clase: 'btn-laton', cerrar: false, accion: async (mm) => { if (await guardar()) mm.cerrar(); else return false; } },
      ],
    });
    const el = (id) => cuerpo.querySelector(id);
    el('#ed-modo').value = d.reglas.modo;
    const vista = el('#ed-portada');
    const pintarPortada = () => {
      const u = TAB.miniatura(d.portada);
      vista.innerHTML = u ? `<img src="${esc(u)}" alt="">` : '<span>Sin portada</span>';
      el('#ed-quitar').disabled = !d.portada;
    };
    pintarPortada();
    TAB.selectorFondos(el('#ed-sel'), { valor: TAB.esRefImagen(d.portada) ? '' : d.portada, altura: 300, alElegir: (a) => { d.portada = a; pintarPortada(); } });
    el('#ed-quitar').addEventListener('click', () => { d.portada = ''; pintarPortada(); cuerpo.querySelectorAll('.fondo-mini.sel').forEach((x) => x.classList.remove('sel')); });
    el('#ed-subir').addEventListener('click', async (e) => {
      const f = await TAB.elegirImagen();
      if (!f) return;
      const b = e.currentTarget;
      b.disabled = true; b.textContent = 'Subiendo...';
      try {
        d.portada = await TAB.subirImagen(f, cid);
        await TAB.precargarImagenes([d.portada]);
        cuerpo.querySelectorAll('.fondo-mini.sel').forEach((x) => x.classList.remove('sel'));
        pintarPortada();
      } catch (er) { TAB.aviso(er.message || String(er), 'error'); }
      b.disabled = false; b.textContent = 'Subir imagen';
    });

    async function guardar(silencio) {
      d.nombre = el('#ed-nombre').value.trim();
      d.descripcion = el('#ed-desc').value.trim();
      d.reglas = { modo: el('#ed-modo').value, nivel: Math.min(20, Math.max(1, Math.floor(Number(el('#ed-nivel').value) || 1))) };
      if (!d.nombre) { TAB.aviso('Ponle un nombre a la campaña.', 'error'); return false; }
      const ajustes = Object.assign({}, c.ajustes, { descripcion: d.descripcion.slice(0, 600), portada: d.portada, reglas: d.reglas });
      const { data, error } = await sb.from('tab_campanas').update({ nombre: d.nombre.slice(0, 80), ajustes }).eq('id', cid).select('id');
      if (error || !(data || []).length) { TAB.aviso(error ? TAB.textoError(error) : 'Solo el master puede editar la campaña.', 'error'); return false; }
      if (!silencio) TAB.aviso('Campaña guardada.', 'ok');
      await TAB.acc.recargar();
      return true;
    }
  }

  // ------------------------------------------------------------ preparar mapas: el juego con sesión y --creador
  function prepararMapas(cid) {
    const c = campanaPorId(cid);
    if (!c) return;
    if (c.rol !== 'master') return TAB.aviso('Solo el master prepara los mapas de la campaña.', 'info');
    return TAB.acc.jugar(c, ['--creador']);
  }

  // ------------------------------------------------------------ retrato del jugador (perfiles/<uid>/retrato.webp)
  async function cambiarRetrato() {
    const f = await TAB.elegirImagen();
    if (!f) return false;
    try {
      const ref = await TAB.subirImagen(f, 'perfiles/' + est.yo.id, 'retrato');
      const { error } = await sb.from('tab_perfiles').update({ retrato: ref }).eq('id', est.yo.id);
      if (error) throw new Error(/retrato/i.test(String(error.message)) ? 'Falta aplicar la migración 005 (columna retrato).' : TAB.textoError(error));
      est.perfil.retrato = ref;
      TAB.aviso('Retrato guardado.', 'ok');
      return true;
    } catch (e) { TAB.aviso(e.message || String(e), 'error'); return false; }
  }

  Object.assign(TAB.acc, { editarCampana, prepararMapas, cambiarRetrato });
})();
