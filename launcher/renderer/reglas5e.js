'use strict';
// Reglas de D&D 2024 (SRD 5.2.1) que usa el creador de criaturas: valor de desafío, PX, bonificador de competencia,
// dados de golpe por tamaño y validaciones. Sin dependencias; también se puede cargar desde node (pruebas).
(function (raiz) {
  const VD = [['0', 0, 10], ['1/8', 0.125, 25], ['1/4', 0.25, 50], ['1/2', 0.5, 100], ['1', 1, 200], ['2', 2, 450], ['3', 3, 700], ['4', 4, 1100],
    ['5', 5, 1800], ['6', 6, 2300], ['7', 7, 2900], ['8', 8, 3900], ['9', 9, 5000], ['10', 10, 5900], ['11', 11, 7200], ['12', 12, 8400],
    ['13', 13, 10000], ['14', 14, 11500], ['15', 15, 13000], ['16', 16, 15000], ['17', 17, 18000], ['18', 18, 20000], ['19', 19, 22000],
    ['20', 20, 25000], ['21', 21, 33000], ['22', 22, 41000], ['23', 23, 50000], ['24', 24, 62000], ['25', 25, 75000], ['26', 26, 90000],
    ['27', 27, 105000], ['28', 28, 120000], ['29', 29, 135000], ['30', 30, 155000]];
  const TAMANOS = ['Menudo', 'Pequeño', 'Mediano', 'Grande', 'Enorme', 'Gargantuesco'];
  const DADO_TAMANO = { Menudo: 4, 'Pequeño': 6, Mediano: 8, Grande: 10, Enorme: 12, Gargantuesco: 20 };
  const TIPOS = [['aberration', 'Aberración'], ['beast', 'Bestia'], ['celestial', 'Celestial'], ['construct', 'Constructo'], ['dragon', 'Dragón'],
    ['elemental', 'Elemental'], ['fey', 'Feérico'], ['fiend', 'Infernal'], ['giant', 'Gigante'], ['humanoid', 'Humanoide'],
    ['monstrosity', 'Monstruosidad'], ['ooze', 'Cieno'], ['plant', 'Planta'], ['undead', 'No muerto']];
  const ALINEAMIENTOS = ['Sin alineamiento', 'Legal bueno', 'Neutral bueno', 'Caótico bueno', 'Legal neutral', 'Neutral', 'Caótico neutral', 'Legal malvado', 'Neutral malvado', 'Caótico malvado', 'Cualquier alineamiento'];
  const CARS = [['fue', 'Fuerza'], ['des', 'Destreza'], ['con', 'Constitución'], ['int', 'Inteligencia'], ['sab', 'Sabiduría'], ['car', 'Carisma']];
  const HABILIDADES = [['Acrobacias', 'des'], ['Trato con animales', 'sab'], ['Arcanos', 'int'], ['Atletismo', 'fue'], ['Engaño', 'car'], ['Historia', 'int'],
    ['Perspicacia', 'sab'], ['Intimidación', 'car'], ['Investigación', 'int'], ['Medicina', 'sab'], ['Naturaleza', 'int'], ['Percepción', 'sab'],
    ['Interpretación', 'car'], ['Persuasión', 'car'], ['Religión', 'int'], ['Juego de manos', 'des'], ['Sigilo', 'des'], ['Supervivencia', 'sab']];
  const DANOS = ['Ácido', 'Contundente', 'Cortante', 'Eléctrico', 'Energía', 'Frío', 'Fuego', 'Necrótico', 'Perforante', 'Psíquico', 'Radiante', 'Trueno', 'Veneno'];
  const ESTADOS = ['Agarrado', 'Asustado', 'Aturdido', 'Cegado', 'Derribado', 'Ensordecido', 'Envenenado', 'Hechizado', 'Incapacitado', 'Inconsciente', 'Invisible', 'Paralizado', 'Petrificado', 'Restringido', 'Agotamiento'];
  const VELOCIDADES = [['caminar', 'Caminar'], ['trepar', 'Trepar'], ['nadar', 'Nadar'], ['volar', 'Volar'], ['excavar', 'Excavar']];

  const mod = (v) => Math.floor((Number(v) - 10) / 2);
  const txtMod = (m) => (m >= 0 ? '+' + m : String(m));
  const info = (vd) => { const f = VD.find((x) => x[0] === String(vd)); return f ? { vd: f[0], vd_num: f[1], px: f[2], bon_comp: bonComp(f[1]) } : null; };
  const bonComp = (num) => (num < 5 ? 2 : num < 9 ? 3 : num < 13 ? 4 : num < 17 ? 5 : num < 21 ? 6 : num < 25 ? 7 : num < 29 ? 8 : 9);

  // "4d8 + 8", "2d6+2", "3d10-3" -> {n, d, k, media} o null
  function parsearPG(f) {
    const m = /^\s*(\d+)\s*d\s*(\d+)\s*(?:([+-])\s*(\d+))?\s*$/i.exec(String(f || ''));
    if (!m) return null;
    const n = +m[1], d = +m[2], k = m[3] ? (m[3] === '-' ? -1 : 1) * +m[4] : 0;
    return { n, d, k, media: Math.max(1, Math.floor(n * (d + 1) / 2 + k)) };
  }
  // PG medios con dados de golpe del tamaño y el modificador de Constitución.
  function pgSugeridos(tamano, n, con) {
    const d = DADO_TAMANO[tamano] || 8;
    const k = n * mod(con);
    const f = `${n}d${d}${k ? (k > 0 ? ' + ' + k : ' - ' + (-k)) : ''}`;
    return { formula: f, media: parsearPG(f).media };
  }
  function velocidadTexto(v) {
    const p = [];
    if (v.caminar !== undefined && v.caminar !== '') p.push(`${v.caminar} pies`);
    ['trepar', 'nadar', 'volar', 'excavar'].forEach((k) => { if (Number(v[k]) > 0) p.push(`${k} ${v[k]} pies`); });
    return p.join(', ') || '0 pies';
  }
  function danoTexto(lista) {
    return (lista || []).filter((d) => parsearPG(d.dados) || /^\d+$/.test(String(d.dados))).map((d) => {
      const p = parsearPG(d.dados);
      const media = p ? p.media : +d.dados;
      return `${media} (${String(d.dados).replace(/\s+/g, ' ').replace(/([+-])/, ' $1 ').replace(/\s+/g, ' ').trim()}) daño ${String(d.tipo || '').toLowerCase()}`;
    }).join(' más ');
  }
  // Texto de un ataque como en el bestiario: tirada, alcance, impacto.
  function ataqueTexto(a) {
    if (!a || !a.activo) return '';
    const tipo = a.tipo === 'distancia' ? 'a distancia' : a.tipo === 'conjuro' ? 'de conjuro' : 'cuerpo a cuerpo';
    const alc = a.tipo === 'distancia' ? `alcance ${a.alcance || '80/320'} pies` : `alcance ${a.alcance || 5} pies`;
    return `Tirada de ataque ${tipo}: ${txtMod(Number(a.bonif) || 0)}, ${alc}. Impacto: ${danoTexto(a.danos)}.`;
  }
  const caracteristicaMayor = (car, claves) => claves.reduce((m, k) => Math.max(m, mod(car[k])), -99);

  // Valida una criatura (formato del editor). Devuelve [{nivel:'error'|'aviso', texto}].
  function validar(c) {
    const r = [];
    const e = (t) => r.push({ nivel: 'error', texto: t });
    const a = (t) => r.push({ nivel: 'aviso', texto: t });
    if (!String(c.nombre || '').trim()) e('Falta el nombre.');
    if (!TAMANOS.includes(c.tamano)) e('Elige un tamaño.');
    if (!TIPOS.some((t) => t[0] === c.tipo_clave)) e('Elige un tipo de criatura.');
    const inf = info(c.vd);
    if (!inf) e('Elige un valor de desafío (VD).');
    CARS.forEach(([k, n]) => { const v = Number(c.car && c.car[k]); if (!(v >= 1 && v <= 30)) e(`${n} debe estar entre 1 y 30.`); });
    if (!(Number(c.ca) >= 1 && Number(c.ca) <= 30)) e('La clase de armadura va de 1 a 30.');
    const pg = parsearPG(c.dados_pg);
    if (!pg) e('Los PG se escriben como fórmula de dados, por ejemplo 4d8 + 8.');
    else {
      if (pg.d !== (DADO_TAMANO[c.tamano] || pg.d)) a(`Un ser ${String(c.tamano).toLowerCase()} usa dados de golpe d${DADO_TAMANO[c.tamano]} (la fórmula usa d${pg.d}).`);
      const esperado = pg.n * mod(c.car && c.car.con);
      if (pg.k !== esperado) a(`El modificador de Constitución (${txtMod(mod(c.car.con))}) da ${esperado >= 0 ? '+' : ''}${esperado} a los PG con ${pg.n} dados; la fórmula suma ${pg.k}.`);
      if (Number(c.pg) !== pg.media) a(`Los PG (${c.pg}) no coinciden con la media de la fórmula (${pg.media}).`);
    }
    if (inf) {
      if (Number(c.bon_comp) !== inf.bon_comp) e(`Con VD ${inf.vd} el bonificador de competencia es +${inf.bon_comp}, no +${c.bon_comp}.`);
      if (Number(c.px) !== inf.px) e(`Con VD ${inf.vd} los PX son ${inf.px}.`);
      const bc = inf.bon_comp;
      Object.entries(c.salvaciones || {}).forEach(([k, v]) => {
        const esp = mod(c.car[k]) + bc;
        if (Number(v) < mod(c.car[k]) + bc - 0 && Number(v) !== esp) a(`La salvación de ${k.toUpperCase()} (${txtMod(+v)}) debería ser modificador + competencia (${txtMod(esp)}).`);
      });
      const grupos = [['acciones', 'Acción'], ['acciones_adicionales', 'Acción adicional'], ['reacciones', 'Reacción'], ['acciones_legendarias', 'Acción legendaria']];
      grupos.forEach(([g, nombreG]) => (c[g] || []).forEach((x) => {
        if (!String(x.nombre || '').trim()) e(`Una ${nombreG.toLowerCase()} no tiene nombre.`);
        const at = x.ataque;
        if (at && at.activo) {
          const claves = at.tipo === 'cuerpo' ? ['fue', 'des'] : at.tipo === 'distancia' ? ['des'] : ['int', 'sab', 'car'];
          const m = caracteristicaMayor(c.car, claves);
          const bon = Number(at.bonif);
          if (bon < m + bc - 1 || bon > m + bc + 3) a(`${x.nombre}: la tirada de ataque ${txtMod(bon)} se aleja de modificador + competencia (${txtMod(m + bc)}).`);
          if (!(at.danos || []).length) a(`${x.nombre}: es un ataque sin daño.`);
          (at.danos || []).forEach((d) => { if (!parsearPG(d.dados) && !/^\d+$/.test(String(d.dados))) e(`${x.nombre}: el daño "${d.dados}" no es una fórmula válida (2d6 + 3).`); if (!DANOS.includes(d.tipo)) a(`${x.nombre}: elige el tipo de daño.`); });
        }
      }));
      if ((c.acciones_legendarias || []).length && inf.vd_num < 3) a('Las acciones legendarias son raras por debajo de VD 3.');
      if ((c.acciones_legendarias || []).length && !(Number(c.usos_legendarias) >= 1)) a('Indica cuántos usos de acción legendaria tiene por turno (normalmente 3).');
      if (!(c.acciones || []).length) a('No tiene acciones: no podrá hacer nada en su turno.');
      const m = Number(c.ca);
      const ref = inf.vd_num < 1 ? 13 : 13 + Math.floor(inf.vd_num / 3);
      if (m < ref - 3 || m > ref + 4) a(`La CA ${m} es poco habitual para VD ${inf.vd} (lo normal ronda ${ref}).`);
    }
    return r;
  }

  const api = { VD, TAMANOS, DADO_TAMANO, TIPOS, ALINEAMIENTOS, CARS, HABILIDADES, DANOS, ESTADOS, VELOCIDADES, mod, txtMod, info, bonComp, parsearPG, pgSugeridos, velocidadTexto, danoTexto, ataqueTexto, validar };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else { raiz.TAB = raiz.TAB || {}; raiz.TAB.reglas5e = api; }
})(typeof window !== 'undefined' ? window : globalThis);
