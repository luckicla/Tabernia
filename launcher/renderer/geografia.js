'use strict';
// Geografía portable de Tabernia en JavaScript: es el MISMO algoritmo que juego/scripts/mundo/geografia.gd
// (ruido de valor con hash entero, PRNG mulberry32, doble precisión y las mismas pasadas en el mismo orden),
// así que la vista previa del asistente muestra la misma costa, cordilleras, ríos, aldeas y caminos que genera el juego.
// Si se cambia uno, hay que cambiar el otro y repasar con herramientas/mundo/comparar.js.
(function (raiz) {
  const MACRO = 128;
  const FACTOR = { continente: 0.15, isla: 0.13, valle: 0.17, montanoso: 0.22, archipielago: 0.07 };
  const TIERRA = { continente: 0.58, isla: 0.36, valle: 0.87, montanoso: 0.92, archipielago: 0.34 };
  const MONTANAS = { continente: 0.5, isla: 0.5, valle: 0.6, montanoso: 1.0, archipielago: 0.55 };
  const CORDILLERAS = { continente: 2, isla: 1, valle: 0, montanoso: 4, archipielago: 2 };
  const TIPOS = ['continente', 'isla', 'valle', 'montanoso', 'archipielago'];
  const TAU = Math.PI * 2;

  const clamp = (x, a, b) => (x < a ? a : x > b ? b : x);
  const smoothstep = (a, b, x) => { if (Math.abs(a - b) < 1e-9) return 0; const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
  const lerp = (a, b, t) => a + (b - a) * t;

  function Rnd(s) {
    let a = s | 0;
    this.next = function () {
      a = (a + 0x6D2B79F5) | 0;
      let t = Math.imul(a ^ (a >>> 15), 1 | a);
      t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  function Monton() {
    this.k = new Float64Array(64); this.v = new Int32Array(64); this.n = 0; this.ultima = 0;
  }
  Monton.prototype.vacio = function () { return this.n === 0; };
  Monton.prototype.meter = function (clave, id) {
    if (this.n >= this.k.length) {
      const k2 = new Float64Array(this.n * 2); k2.set(this.k); this.k = k2;
      const v2 = new Int32Array(this.n * 2); v2.set(this.v); this.v = v2;
    }
    let i = this.n; this.n++;
    while (i > 0) {
      const p = (i - 1) >> 1;
      if (this.k[p] <= clave) break;
      this.k[i] = this.k[p]; this.v[i] = this.v[p]; i = p;
    }
    this.k[i] = clave; this.v[i] = id;
  };
  Monton.prototype.sacar = function () {
    const arriba = this.v[0];
    this.ultima = this.k[0];
    this.n--;
    if (this.n > 0) {
      const clave = this.k[this.n], id = this.v[this.n];
      let i = 0;
      for (;;) {
        let c = 2 * i + 1;
        if (c >= this.n) break;
        if (c + 1 < this.n && this.k[c + 1] < this.k[c]) c++;
        if (this.k[c] >= clave) break;
        this.k[i] = this.k[c]; this.v[i] = this.v[c]; i = c;
      }
      this.k[i] = clave; this.v[i] = id;
    }
    return arriba;
  };

  function hs(ix, iz, s) {
    let h = (Math.imul(ix, 374761393) + Math.imul(iz, 668265263) + Math.imul(s, 1274126177)) >>> 0;
    h = Math.imul(h ^ (h >>> 13), 1103515245) >>> 0;
    h = (h ^ (h >>> 16)) >>> 0;
    return h / 4294967296;
  }
  function vn(x, z, s) {
    const ix = Math.floor(x), iz = Math.floor(z);
    const fx = x - ix, fz = z - iz;
    const u = fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0);
    const v = fz * fz * fz * (fz * (fz * 6.0 - 15.0) + 10.0);
    const a = hs(ix, iz, s), b = hs(ix + 1, iz, s), c = hs(ix, iz + 1, s), d = hs(ix + 1, iz + 1, s);
    return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
  }
  function fbm(x, z, s, oct) {
    let suma = 0, amp = 1, tot = 0, fr = 1;
    for (let o = 0; o < oct; o++) {
      suma += amp * vn(x * fr + o * 17.31, z * fr + o * 9.17, s + o * 131);
      tot += amp; amp *= 0.5; fr *= 2.03;
    }
    return suma / tot;
  }
  const semillaReducida = (s) => ((s % 1073741789) + 1073741789) % 1073741789;
  function normalizarTipo(t) {
    t = String(t || '').toLowerCase().replace(/ñ/g, 'n').replace(/á/g, 'a').replace(/í/g, 'i');
    return TIPOS.includes(t) ? t : 'continente';
  }
  function humedad(si, ancho, alto, x, z) {
    const mn = Math.min(ancho, alto);
    const ax = (x + 0.5) / (ancho + 1) * ancho / mn;
    const az = (z + 0.5) / (alto + 1) * alto / mn;
    return fbm(ax * 2.2 + 7.0, az * 2.2 + 7.0, si + 99, 4);
  }

  class Geografia {
    constructor(semilla, op) {
      op = op || {};
      this.op = op;
      this.si = semillaReducida(semilla);
      const sn = (v) => Math.floor(v / 8 + 0.5) * 8;
      this.W = clamp(sn(Math.trunc(op.ancho || 128)), 32, 2048);
      this.H = clamp(sn(Math.trunc(op.alto || this.W)), 32, 2048);
      this.tipo = normalizarTipo(op.tipo);
      const altura = op.altura === undefined ? 1.0 : op.altura;
      this.alt_max = Math.max(this.W, this.H) * FACTOR[this.tipo] * altura;
      if (Math.max(this.W, this.H) > 320) this.alt_max = Math.min(this.alt_max, 100.0 * altura);
      if (this.W >= this.H) { this.nxm = MACRO; this.nzm = Math.max(16, Math.round(MACRO * this.H / this.W)); }
      else { this.nzm = MACRO; this.nxm = Math.max(16, Math.round(MACRO * this.W / this.H)); }
      this.celda = { x: (this.W + 1) / this.nxm, y: (this.H + 1) / this.nzm };
      this.umbral_bosque = 0.5; this.umbral_rio = 100;
      this.rutas = []; this.lugares = []; this.vias = []; this.cordilleras = [];
    }
    aMundo(cx, cz) { return { x: (cx + 0.5) * this.celda.x - 0.5, y: (cz + 0.5) * this.celda.y - 0.5 }; }
    anchoMundo() { return Math.pow(Math.max(1.0, Math.max(this.W, this.H) / 128.0), 0.4); }
    calcular(conVias) {
      const op = this.op;
      this._relieve();
      this._hidrologia();
      this._rios(clamp(op.rios === undefined ? 0.5 : op.rios, 0, 1));
      this._lugares(clamp(op.aldeas === undefined ? 0.5 : op.aldeas, 0, 1), clamp(op.aventuras === undefined ? 0.5 : op.aventuras, 0, 1));
      if (conVias !== false) this._vias();
      this._bosqueUmbral(clamp(op.bosque === undefined ? 0.5 : op.bosque, 0, 1));
    }

    _crearBlobs(rnd, ex, ez) {
      const blobs = [];
      const r0 = 0.18 + rnd.next() * 0.04;
      const c0x = (rnd.next() - 0.5) * 0.06;
      const c0z = (rnd.next() - 0.5) * 0.06;
      const rx0 = r0 * (1.0 + rnd.next() * 0.15);
      blobs.push([c0x, c0z, rx0, r0, rnd.next() * Math.PI]);
      const n = 3 + Math.trunc(rnd.next() * 4.0);
      const a0 = rnd.next() * TAU;
      let grandes = 0;
      const semix = 0.5 * ex, semiz = 0.5 * ez;
      for (let i = 0; i < n; i++) {
        const ang = a0 + (i + 0.5 + (rnd.next() - 0.5) * 0.6) * TAU / n;
        let r = 0.075 + rnd.next() * 0.045;
        if (r > 0.105) { grandes++; if (grandes > 2) r = 0.085; }
        const dx = Math.cos(ang), dz = Math.sin(ang);
        let d = r0 + r + 0.055 + rnd.next() * 0.045;
        const tope = Math.min(semix / Math.max(Math.abs(dx), 0.001), semiz / Math.max(Math.abs(dz), 0.001)) - r * 1.35 - 0.03;
        d = Math.min(d, tope);
        if (d < r0 + r * 0.9) r = Math.max(0.05, (d - r0) / 1.1);
        const fx = 1.0 + rnd.next() * 0.3;
        blobs.push([c0x + dx * d, c0z + dz * d, r * fx, r, rnd.next() * Math.PI]);
      }
      return blobs;
    }
    static _mascaraBlobs(blobs, px, pz) {
      let m = -2.0;
      for (const b of blobs) {
        const dx = px - b[0], dz = pz - b[1];
        const cr = Math.cos(b[4]), sr = Math.sin(b[4]);
        const ux = (dx * cr + dz * sr) / b[2];
        const uz = (-dx * sr + dz * cr) / b[3];
        m = Math.max(m, 1.0 - Math.sqrt(ux * ux + uz * uz));
      }
      return m;
    }

    _relieve() {
      const { nxm, nzm, W, H, tipo, op } = this;
      const n = nxm * nzm;
      const mn = Math.min(W, H);
      const ex = W / mn, ez = H / mn;
      const s = this.si;
      const rnd = new Rnd(this.si + 12345);
      let blobs = [];
      if (tipo === 'archipielago') blobs = this._crearBlobs(rnd, ex, ez);
      const ele = new Float64Array(n), wxs = new Float64Array(n), wzs = new Float64Array(n), baseA = new Float64Array(n);
      for (let j = 0; j < nzm; j++) {
        const nz = (j + 0.5) / nzm, az = nz * ez;
        for (let i = 0; i < nxm; i++) {
          const nx = (i + 0.5) / nxm, ax = nx * ex;
          const wa = fbm(ax * 1.4, az * 1.4, s + 1, 2) - 0.5;
          const wb = fbm(ax * 1.4 + 31.7, az * 1.4 + 11.3, s + 2, 2) - 0.5;
          const wx = ax + 0.45 * wa, wz = az + 0.45 * wb;
          const base = fbm(wx * 2.0, wz * 2.0, s + 3, 5);
          const dx = (nx - 0.5) * 2.0, dz = (nz - 0.5) * 2.0;
          const d = Math.sqrt(dx * dx + dz * dz);
          let l = 0.0;
          switch (tipo) {
            case 'continente': l = 0.5 * (1.0 - 0.95 * Math.pow(d, 2.3)) + 1.1 * (base - 0.5); break;
            case 'isla': l = 0.6 * (1.0 - 0.85 * Math.pow(d, 1.4)) + (base - 0.5); break;
            case 'valle': l = 0.35 * (base - 0.5) + 0.8 * smoothstep(0.18, 0.85, d); break;
            case 'archipielago': {
              const ms = clamp(Geografia._mascaraBlobs(blobs, wx - 0.5 * ex, wz - 0.5 * ez), -0.35, 1.0);
              const tf = smoothstep(0.0, 0.7, ms);
              l = base * 0.5 * (0.35 + tf) + ms * 0.6 + tf * 0.1; break;
            }
            default: l = 0.9 * (base - 0.5);
          }
          if (tipo === 'continente' || tipo === 'isla' || tipo === 'archipielago') {
            const borde = Math.min(Math.min(nx, nz), Math.min(1.0 - nx, 1.0 - nz));
            if (borde < 0.04) l -= (1.0 - borde / 0.04) * 0.4;
          }
          const k = j * nxm + i;
          ele[k] = l; wxs[k] = wx; wzs[k] = wz; baseA[k] = base;
        }
      }
      const ordenL = Float64Array.from(ele).sort();
      const tierra = op.tierra === undefined ? TIERRA[tipo] : op.tierra;
      this.lmar = ordenL[clamp(Math.trunc((1.0 - tierra) * (n - 1)), 0, n - 1)];
      const lmax = ordenL[n - 1];
      const ut = new Float64Array(n);
      for (let k = 0; k < n; k++) ut[k] = (ele[k] - this.lmar) / Math.max(lmax - this.lmar, 0.0001);
      this.ele = ele; this.wxs = wxs; this.wzs = wzs; this.u_t = ut;
      const cuantas = op.cordilleras === undefined ? CORDILLERAS[tipo] : Math.trunc(op.cordilleras);
      this.cordilleras = this._crearCordilleras(rnd, ex, ez, cuantas);
      const cres = new Float64Array(n);
      this.cres = cres;
      for (const c of this.cordilleras) this._rasterizarCordillera(c, ex, ez);
      const m = clamp(op.montanas === undefined ? MONTANAS[tipo] : op.montanas, 0, 1);
      const fm = (0.45 + m * 0.9) / 0.9;
      const y = new Float64Array(n);
      const altMax = this.alt_max;
      for (let j = 0; j < nzm; j++) {
        const nz = (j + 0.5) / nzm, az = nz * ez;
        for (let i = 0; i < nxm; i++) {
          const k = j * nxm + i;
          const nx = (i + 0.5) / nxm, ax = nx * ex;
          const uu = ut[k];
          if (uu < 0.0) {
            const t = Math.max(ele[k] - this.lmar, -1.0);
            y[k] = -3.2 * (1.0 - Math.exp(5.0 * t));
            continue;
          }
          const wx = wxs[k], wz = wzs[k];
          let cr = cres[k];
          if (tipo === 'valle') {
            const dx = (nx - 0.5) * 2.0, dz = (nz - 0.5) * 2.0;
            cr = Math.max(cr, smoothstep(0.32, 0.78, Math.sqrt(dx * dx + dz * dz)));
          } else if (tipo === 'montanoso') {
            cr = Math.max(cr, 0.55 * smoothstep(0.5, 0.75, baseA[k]));
          }
          cr = Math.min(cr * fm, 1.3);
          const rg = 0.6 + 0.4 * (1.0 - Math.abs(2.0 * fbm(wx * 4.5, wz * 4.5, s + 4, 3) - 1.0));
          const hu = Math.pow(uu, 1.25);
          const colinas = 1.0 - Math.abs(2.0 * fbm(wx * 7.0, wz * 7.0, s + 6, 2) - 1.0);
          let hn = 0.34 * hu + 0.66 * cr * rg * smoothstep(0.03, 0.35, uu) + 0.10 * hu * colinas;
          const pm = smoothstep(0.60, 0.72, fbm(ax * 1.2 + 9.0, az * 1.2 + 4.0, s + 5, 3)) * smoothstep(0.08, 0.2, uu) * (1.0 - smoothstep(0.35, 0.6, cr));
          if (pm > 0.0) {
            const tt = hn / 0.1;
            const fi = Math.floor(tt);
            const fr = tt - fi;
            const ter = (fi + smoothstep(0.55, 0.85, fr)) * 0.1;
            hn = lerp(hn, ter, pm * 0.9);
          }
          y[k] = 1.2 * smoothstep(0.0, 0.045, uu) + altMax * Math.pow(Math.max(hn, 0.0), 1.25);
        }
      }
      const c = Float64Array.from(y);
      for (let j = 1; j < nzm - 1; j++) {
        for (let i = 1; i < nxm - 1; i++) {
          const k = j * nxm + i;
          y[k] = c[k] * 0.5 + (c[k - 1] + c[k + 1] + c[k - nxm] + c[k + nxm]) * 0.125;
        }
      }
      this.y = y;
    }

    _crearCordilleras(rnd, ex, ez, cuantas) {
      const { nxm, nzm, u_t } = this;
      const res = [];
      for (let _c = 0; _c < cuantas; _c++) {
        let px = 0, pz = 0, ok = false;
        for (let _t = 0; _t < 80; _t++) {
          const i = Math.trunc(rnd.next() * nxm);
          const j = Math.trunc(rnd.next() * nzm);
          if (u_t[j * nxm + i] > 0.4) { px = (i + 0.5) / nxm * ex; pz = (j + 0.5) / nzm * ez; ok = true; break; }
        }
        const ang = rnd.next() * TAU;
        const paso = 0.06 + rnd.next() * 0.04;
        const nn = 5 + Math.trunc(rnd.next() * 4.0);
        const sigma = 0.05 + rnd.next() * 0.025;
        const fuerza = 0.75 + rnd.next() * 0.25;
        if (!ok) continue;
        const mitades = [];
        for (let sentido = 0; sentido < 2; sentido++) {
          let a = ang + sentido * Math.PI;
          let qx = px, qz = pz;
          const pts = [];
          for (let _k = 0; _k < nn; _k++) {
            a += (rnd.next() - 0.5) * 0.9;
            qx += Math.cos(a) * paso;
            qz += Math.sin(a) * paso;
            if (qx < 0.03 || qz < 0.03 || qx > ex - 0.03 || qz > ez - 0.03) break;
            const ii = clamp(Math.trunc(qx / ex * nxm), 0, nxm - 1);
            const jj = clamp(Math.trunc(qz / ez * nzm), 0, nzm - 1);
            if (u_t[jj * nxm + ii] < 0.1) break;
            pts.push([qx, qz]);
          }
          mitades.push(pts);
        }
        const linea = [];
        const atras = mitades[1];
        for (let q = atras.length - 1; q >= 0; q--) linea.push(atras[q]);
        linea.push([px, pz]);
        for (const p of mitades[0]) linea.push(p);
        if (linea.length >= 4) res.push({ pts: linea, sigma, f: fuerza });
      }
      return res;
    }

    _rasterizarCordillera(c, ex, ez) {
      const { nxm, nzm, wxs, wzs, cres } = this;
      const pts = c.pts, sigma = c.sigma, fuerza = c.f;
      const nseg = pts.length - 1;
      const alcance = sigma * 2.6 * 1.9 + 0.12;
      for (let sgi = 0; sgi < nseg; sgi++) {
        const ax = pts[sgi][0], az = pts[sgi][1], bx = pts[sgi + 1][0], bz = pts[sgi + 1][1];
        const i0 = Math.max(0, Math.trunc((Math.min(ax, bx) - alcance) / ex * nxm));
        const i1 = Math.min(nxm - 1, Math.trunc((Math.max(ax, bx) + alcance) / ex * nxm) + 1);
        const j0 = Math.max(0, Math.trunc((Math.min(az, bz) - alcance) / ez * nzm));
        const j1 = Math.min(nzm - 1, Math.trunc((Math.max(az, bz) + alcance) / ez * nzm) + 1);
        const vx = bx - ax, vz = bz - az;
        const l2 = vx * vx + vz * vz;
        for (let j = j0; j <= j1; j++) {
          for (let i = i0; i <= i1; i++) {
            const k = j * nxm + i;
            const px = wxs[k], pz = wzs[k];
            let t = 0.0;
            if (l2 > 0.000001) t = clamp(((px - ax) * vx + (pz - az) * vz) / l2, 0.0, 1.0);
            const dx = px - (ax + vx * t), dz = pz - (az + vz * t);
            const d2 = dx * dx + dz * dz;
            const s2 = sigma * sigma;
            const tp = (sgi + t) / nseg;
            const taper = smoothstep(0.0, 0.18, tp) * smoothstep(1.0, 0.82, tp);
            const v = fuerza * (0.4 + 0.6 * taper) * (Math.exp(-d2 / s2) + 0.38 * Math.exp(-d2 / (6.76 * s2)));
            if (v > cres[k]) cres[k] = v;
          }
        }
      }
    }

    altEn(x, z) {
      const { nxm, nzm, y } = this;
      x = clamp(x, 0, nxm - 1); z = clamp(z, 0, nzm - 1);
      const ix = Math.min(Math.trunc(x), nxm - 2), iz = Math.min(Math.trunc(z), nzm - 2);
      const fx = x - ix, fz = z - iz;
      const k = iz * nxm + ix;
      return lerp(lerp(y[k], y[k + 1], fx), lerp(y[k + nxm], y[k + nxm + 1], fx), fz);
    }
    pendEn(x, z) {
      const gx = (this.altEn(x + 1, z) - this.altEn(x - 1, z)) / (2.0 * this.celda.x);
      const gz = (this.altEn(x, z + 1) - this.altEn(x, z - 1)) / (2.0 * this.celda.y);
      return Math.sqrt(gx * gx + gz * gz);
    }

    _hidrologia() {
      const { nxm, nzm, y } = this;
      const n = nxm * nzm;
      const filled = Float64Array.from(y);
      const dirs = new Int32Array(n).fill(-1);
      const orden = [];
      const vis = new Uint8Array(n);
      const mh = new Monton();
      for (let j = 0; j < nzm; j++) {
        for (let i = 0; i < nxm; i++) {
          const k = j * nxm + i;
          if (i === 0 || j === 0 || i === nxm - 1 || j === nzm - 1 || y[k] <= 0.0) { vis[k] = 1; mh.meter(y[k], k); }
        }
      }
      while (!mh.vacio()) {
        const k = mh.sacar();
        orden.push(k);
        const ix = k % nxm, iz = Math.trunc(k / nxm);
        for (let dz = -1; dz < 2; dz++) {
          for (let dx = -1; dx < 2; dx++) {
            const nx = ix + dx, nz = iz + dz;
            if (nx < 0 || nx >= nxm || nz < 0 || nz >= nzm) continue;
            const q = nz * nxm + nx;
            if (vis[q] === 1) continue;
            vis[q] = 1;
            filled[q] = Math.max(y[q], filled[k] + 0.002);
            dirs[q] = k;
            mh.meter(filled[q], q);
          }
        }
      }
      const acc = new Float64Array(n).fill(1.0);
      for (let t = orden.length - 1; t >= 0; t--) {
        const k = orden[t];
        if (dirs[k] >= 0) acc[dirs[k]] += acc[k];
      }
      this.filled = filled; this.dirs = dirs; this.acc = acc;
    }

    _rios(cantidad) {
      const { nxm, nzm, y, dirs, acc } = this;
      const n = nxm * nzm;
      this.rio_m = new Uint8Array(n);
      this.rutas = [];
      if (cantidad <= 0.0) return;
      let tierraN = 0;
      for (let k = 0; k < n; k++) if (y[k] > 0.4) tierraN++;
      const nCeldas = tierraN / 0.58;
      this.umbral_rio = Math.max(10.0, nCeldas * 0.011 / (0.3 + cantidad * 1.4));
      const umbral = this.umbral_rio;
      const enRio = new Uint8Array(n), tieneArriba = new Uint8Array(n);
      for (let k = 0; k < n; k++) if (acc[k] >= umbral && y[k] > 0.4) enRio[k] = 1;
      for (let k = 0; k < n; k++) if (enRio[k] === 1 && dirs[k] >= 0) tieneArriba[dirs[k]] = 1;
      const cabezas = [];
      for (let k = 0; k < n; k++) if (enRio[k] === 1 && tieneArriba[k] === 0) cabezas.push(k);
      const arribaDe = [];
      for (const cab of cabezas) {
        const tramo = [];
        let c = cab;
        for (;;) {
          let mejor = -1, mejorAcc = 0.0;
          const ix = c % nxm, iz = Math.trunc(c / nxm);
          for (let dz = -1; dz < 2; dz++) {
            for (let dx = -1; dx < 2; dx++) {
              if (dx === 0 && dz === 0) continue;
              const nx = ix + dx, nz = iz + dz;
              if (nx < 0 || nx >= nxm || nz < 0 || nz >= nzm) continue;
              const q = nz * nxm + nx;
              if (dirs[q] === c && acc[q] > mejorAcc) { mejorAcc = acc[q]; mejor = q; }
            }
          }
          if (mejor < 0) break;
          tramo.push(mejor);
          c = mejor;
        }
        arribaDe.push(tramo);
      }
      const rutasTodas = [];
      const visitado = new Uint8Array(n);
      for (let ci = 0; ci < cabezas.length; ci++) {
        const cab = cabezas[ci];
        const ruta = [];
        const tramo = arribaDe[ci];
        for (let q = tramo.length - 1; q >= 0; q--) ruta.push(tramo[q]);
        ruta.push(cab);
        let c = cab;
        visitado[c] = 1;
        for (;;) {
          const nx = dirs[c];
          if (nx < 0) break;
          ruta.push(nx);
          if (visitado[nx] === 1 || y[nx] <= 0.0) break;
          visitado[nx] = 1;
          c = nx;
        }
        if (ruta.length >= 6) rutasTodas.push(ruta);
      }
      let elegidas = [];
      for (const frac of [0.2, 0.08, 0.0]) {
        elegidas = [];
        for (const ruta of rutasTodas) if (y[ruta[0]] >= this.alt_max * frac) elegidas.push(ruta);
        if (elegidas.length) break;
      }
      for (const ruta of elegidas) {
        const ws = [];
        for (const k of ruta) { ws.push(Math.min(4.2, 1.0 + Math.sqrt(acc[k] / umbral) * 0.55)); this.rio_m[k] = 1; }
        this.rutas.push({ c: ruta, ws });
      }
    }

    _cercaAgua(x, z) {
      for (let a = 0; a < 8; a++) {
        const ang = a * TAU / 8.0;
        for (const r of [1.5, 3.0]) {
          const px = x + Math.cos(ang) * r, pz = z + Math.sin(ang) * r;
          if (this.altEn(px, pz) <= 0.0) return true;
          const ix = clamp(Math.round(px), 0, this.nxm - 1), iz = clamp(Math.round(pz), 0, this.nzm - 1);
          if (this.rio_m[iz * this.nxm + ix] === 1) return true;
        }
      }
      return false;
    }

    _puntoLugar(t, rnd) {
      const { nxm, nzm, alt_max } = this;
      const dminB = { city: 0.11, town: 0.055, castle: 0.08 }[t];
      const dmin = (dminB === undefined ? 0.03 : dminB) * Math.max(nxm, nzm);
      let mejor = null, mejorP = -9.0;
      const mont = alt_max * 0.55;
      for (let _i = 0; _i < 70; _i++) {
        const x = 3.0 + rnd.next() * (nxm - 6.0);
        const z = 3.0 + rnd.next() * (nzm - 6.0);
        const azar = rnd.next() * 0.5;
        const e = this.altEn(x, z);
        if (e < 0.9) continue;
        let cerca = false;
        for (const p of this.lugares) {
          const ddx = p.cx - x, ddz = p.cz - z;
          if (Math.sqrt(ddx * ddx + ddz * ddz) < dmin) { cerca = true; break; }
        }
        if (cerca) continue;
        if (this.rio_m[Math.round(z) * nxm + Math.round(x)] === 1) continue;
        const pend = this.pendEn(x, z);
        const monta = e > mont;
        const wm = this.aMundo(x, z);
        const bosque = humedad(this.si, this.W, this.H, wm.x, wm.y) > 0.62;
        let p = azar;
        switch (t) {
          case 'city': case 'town':
            if (pend > 0.16 || e > alt_max * 0.38 || e < 1.3) continue;
            p += (this._cercaAgua(x, z) ? 1.2 : 0.0) + (1.0 - pend / 0.16) * 0.8 + (e < alt_max * 0.2 ? 0.4 : 0.0) + (bosque ? -0.5 : 0.0);
            break;
          case 'dragon': p += monta ? 2.0 : (e > mont * 0.6 ? 1.0 : 0.0); break;
          case 'ruin': case 'dungeon': p += (monta || bosque) ? 1.0 : 0.0; break;
          case 'castle':
            if (pend > 0.22 || e < 1.3) continue;
            p += e > 4.0 ? 0.6 : 0.0;
            p += (1.0 - pend / 0.22) * 0.5;
            break;
          default: break;
        }
        if (p > mejorP) { mejorP = p; mejor = [x, z]; }
      }
      return mejor;
    }

    _lugares(aldeas, aventuras) {
      this.lugares = [];
      const rnd = new Rnd(this.si + 777);
      const escala = Math.pow(Math.min((this.W * this.H) / (128.0 * 128.0), 49.0), 0.35);
      const civ = Math.round((2.0 + aldeas * 8.0) * Math.sqrt(escala));
      const adv = Math.round((2.0 + aventuras * 8.0) * Math.sqrt(escala));
      const espec = [['city', Math.round(civ * 0.35)], ['town', civ * 2], ['castle', Math.round(civ * 0.3)],
        ['ruin', adv], ['dungeon', Math.round(adv * 0.6)], ['dragon', Math.round(adv * 0.3)],
        ['treasure', adv], ['landmark', Math.round(adv * 0.5)]];
      if (aldeas <= 0.0) { espec[0][1] = 0; espec[1][1] = 0; espec[2][1] = 0; }
      for (const e of espec) {
        for (let _i = 0; _i < e[1]; _i++) {
          const pt = this._puntoLugar(e[0], rnd);
          if (pt === null) continue;
          const wm = this.aMundo(pt[0], pt[1]);
          this.lugares.push({ id: 'p' + (this.lugares.length + 1), tipo: e[0], cx: pt[0], cz: pt[1], x: wm.x, z: wm.y });
        }
      }
    }

    _bosqueUmbral(densidad) {
      this.umbral_bosque = 0.5;
      if (densidad <= 0.0) return;
      const hums = [];
      for (let k = 0; k < this.nxm * this.nzm; k += 3) {
        if (this.y[k] > 0.9) {
          const wm = this.aMundo(k % this.nxm, Math.trunc(k / this.nxm));
          hums.push(humedad(this.si, this.W, this.H, wm.x, wm.y));
        }
      }
      if (!hums.length) return;
      const h = Float64Array.from(hums).sort();
      this.umbral_bosque = h[clamp(Math.trunc((1.0 - densidad * 0.75) * (h.length - 1)), 0, h.length - 1)];
    }

    _prepararVias() {
      const { nxm, nzm, y, rio_m } = this;
      const nv = (nxm + 1) >> 1, mv = (nzm + 1) >> 1;
      const n = nv * mv;
      this._nv = nv; this._mv = mv;
      this._vh = new Float64Array(n); this._vrio = new Uint8Array(n); this._vagua = new Uint8Array(n);
      this._vcam = new Uint8Array(n);
      for (let J = 0; J < mv; J++) {
        for (let I = 0; I < nv; I++) {
          let s = 0, c = 0, rio = 0, agua = 0;
          for (let dj = 0; dj < 2; dj++) {
            for (let di = 0; di < 2; di++) {
              const i = Math.min(2 * I + di, nxm - 1), j = Math.min(2 * J + dj, nzm - 1);
              const k = j * nxm + i;
              s += y[k]; c++;
              if (rio_m[k] === 1) rio = 1;
              if (y[k] < 0.5) agua++;
            }
          }
          this._vh[J * nv + I] = s / c;
          this._vrio[J * nv + I] = rio;
          this._vagua[J * nv + I] = (agua >= 2 || s / c < 0.6) ? 1 : 0;
        }
      }
      this._vcomp = new Int32Array(n).fill(-1);
      let etiqueta = 0;
      for (let sk = 0; sk < n; sk++) {
        if (this._vcomp[sk] !== -1 || this._vagua[sk] === 1) continue;
        this._vcomp[sk] = etiqueta;
        const pila = [sk];
        while (pila.length) {
          const k = pila.pop();
          const ix = k % nv, iz = Math.trunc(k / nv);
          for (let dz = -1; dz < 2; dz++) {
            for (let dx = -1; dx < 2; dx++) {
              const nx = ix + dx, nz = iz + dz;
              if (nx < 0 || nx >= nv || nz < 0 || nz >= mv) continue;
              const q = nz * nv + nx;
              if (this._vcomp[q] === -1 && this._vagua[q] === 0) { this._vcomp[q] = etiqueta; pila.push(q); }
            }
          }
        }
        etiqueta++;
      }
    }

    _astar(a, b) {
      const nv = this._nv, mv = this._mv;
      const n = nv * mv;
      const g = new Float64Array(n).fill(1e20);
      const vino = new Int32Array(n).fill(-1);
      const mh = new Monton();
      const bx = b % nv, bz = Math.trunc(b / nv);
      const cw = this.celda.x * 2.0, ch = this.celda.y * 2.0;
      g[a] = 0.0;
      mh.meter(0.0, a);
      let hecho = false;
      while (!mh.vacio()) {
        const k = mh.sacar();
        if (k === b) { hecho = true; break; }
        const ix = k % nv, iz = Math.trunc(k / nv);
        const gk = g[k];
        if (mh.ultima > gk + 0.5 * Math.sqrt((ix - bx) * (ix - bx) + (iz - bz) * (iz - bz)) + 0.01) continue;
        for (let dz = -1; dz < 2; dz++) {
          for (let dx = -1; dx < 2; dx++) {
            if (dx === 0 && dz === 0) continue;
            const nx = ix + dx, nz = iz + dz;
            if (nx < 0 || nx >= nv || nz < 0 || nz >= mv) continue;
            const q = nz * nv + nx;
            if (this._vagua[q] === 1 && q !== b) continue;
            const paso = (dx !== 0 && dz !== 0) ? 1.4142 : 1.0;
            const distM = Math.sqrt((dx * cw) * (dx * cw) + (dz * ch) * (dz * ch));
            const pend = Math.abs(this._vh[q] - this._vh[k]) / distM;
            let coste = paso * (1.0 + 40.0 * pend * pend + 200.0 * Math.max(0.0, pend - 0.3));
            if (this._vrio[q] === 1) coste += 6.0;
            if (this._vh[q] < 1.5) coste += 0.5 * paso;
            if (this._vcam[q] === 1) coste *= 0.4;
            const ng = gk + coste;
            if (ng < g[q]) {
              g[q] = ng; vino[q] = k;
              mh.meter(ng + 0.5 * Math.sqrt((nx - bx) * (nx - bx) + (nz - bz) * (nz - bz)), q);
            }
          }
        }
      }
      const ruta = [];
      if (!hecho) return ruta;
      let c = b;
      while (c !== -1) { ruta.push(c); c = vino[c]; }
      ruta.reverse();
      return ruta;
    }

    _vias() {
      this.vias = [];
      this._prepararVias();
      const nv = this._nv, mv = this._mv;
      const asent = this.lugares.filter((p) => p.tipo === 'city' || p.tipo === 'town' || p.tipo === 'castle');
      const maxd = Math.max(this.nxm, this.nzm) * 0.5;
      const hechos = new Set();
      for (let i = 0; i < asent.length; i++) {
        const a = asent[i];
        const previos = asent.slice(0, i);
        previos.sort((p, q) => {
          const d1 = (p.cx - a.cx) * (p.cx - a.cx) + (p.cz - a.cz) * (p.cz - a.cz);
          const d2 = (q.cx - a.cx) * (q.cx - a.cx) + (q.cz - a.cz) * (q.cz - a.cz);
          if (d1 === d2) return String(p.id) < String(q.id) ? -1 : 1;
          return d1 < d2 ? -1 : 1;
        });
        let n = 0;
        const tope = a.tipo === 'city' ? 2 : 1;
        for (const b of previos) {
          const dist = Math.sqrt((a.cx - b.cx) * (a.cx - b.cx) + (a.cz - b.cz) * (a.cz - b.cz));
          if (n >= tope || dist > maxd) break;
          const clave = a.id + '-' + b.id;
          if (hechos.has(clave)) continue;
          const ia = Math.min(Math.trunc(a.cz) >> 1, mv - 1) * nv + Math.min(Math.trunc(a.cx) >> 1, nv - 1);
          const ib = Math.min(Math.trunc(b.cz) >> 1, mv - 1) * nv + Math.min(Math.trunc(b.cx) >> 1, nv - 1);
          if (this._vcomp[ia] < 0 || this._vcomp[ia] !== this._vcomp[ib]) continue;
          const ruta = this._astar(ia, ib);
          if (ruta.length < 2 || ruta.length > dist * 0.5 * 2.6 + 4.0) continue;
          hechos.add(clave);
          n++;
          const pts = [{ x: a.x, y: a.z }];
          for (let t = 1; t < ruta.length - 1; t++) {
            const k = ruta[t];
            pts.push(this.aMundo((k % nv) * 2.0 + 0.5, Math.trunc(k / nv) * 2.0 + 0.5));
            this._vcam[k] = 1;
          }
          pts.push({ x: b.x, y: b.z });
          this._vcam[ruta[0]] = 1;
          this._vcam[ruta[ruta.length - 1]] = 1;
          this.vias.push({ desde: a.id, hasta: b.id, pts, ciudad: a.tipo === 'city' || b.tipo === 'city' });
        }
      }
    }
  }

  // ------------------------------------------------------------ vista previa 2D (misma lógica de color que generador.gd)
  function chaikin(p, veces) {
    for (let v = 0; v < veces; v++) {
      if (p.length < 3) break;
      const r = [p[0]];
      for (let j = 0; j < p.length - 1; j++) {
        r.push({ x: p[j].x * 0.75 + p[j + 1].x * 0.25, y: p[j].y * 0.75 + p[j + 1].y * 0.25, w: (p[j].w || 0) * 0.75 + (p[j + 1].w || 0) * 0.25 });
        r.push({ x: p[j].x * 0.25 + p[j + 1].x * 0.75, y: p[j].y * 0.25 + p[j + 1].y * 0.75, w: (p[j].w || 0) * 0.25 + (p[j + 1].w || 0) * 0.75 });
      }
      r.push(p[p.length - 1]);
      p = r;
    }
    return p;
  }
  const mezcla = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];

  // Dibuja en "canvas" el mapa del mundo (semilla, {ancho, tipo, ...}) con el lado largo a tamPx píxeles.
  function vistaPrevia(canvas, semilla, op, tamPx) {
    const g = new Geografia(semilla, op);
    g.calcular(true);
    const nx = g.nxm, nz = g.nzm;
    let ymax = 1.0;
    for (let k = 0; k < g.y.length; k++) ymax = Math.max(ymax, g.y[k]);
    const nieve = ymax * 0.74;
    const lineaArb = g.alt_max * 0.62;
    const umbral = g.umbral_bosque;
    const hw = (nx >> 1) + 1;
    const hume = new Float64Array(hw * ((nz >> 1) + 1));
    for (let j = 0; j < nz; j += 2) for (let i = 0; i < nx; i += 2) {
      const wm = g.aMundo(i, j);
      hume[(j >> 1) * hw + (i >> 1)] = humedad(g.si, g.W, g.H, wm.x, wm.y);
    }
    const base = document.createElement('canvas');
    base.width = nx; base.height = nz;
    const bctx = base.getContext('2d');
    const im = bctx.createImageData(nx, nz);
    for (let j = 0; j < nz; j++) {
      for (let i = 0; i < nx; i++) {
        const k = j * nx + i;
        const e = g.y[k];
        let col;
        if (e <= 0.0) {
          col = mezcla([0.30, 0.62, 0.68], [0.07, 0.20, 0.38], clamp(-e / 3.0, 0, 1));
        } else {
          const gx = (g.y[Math.min(i + 1, nx - 1) + j * nx] - g.y[Math.max(i - 1, 0) + j * nx]) / (2.0 * g.celda.x);
          const gz = (g.y[i + Math.min(j + 1, nz - 1) * nx] - g.y[i + Math.max(j - 1, 0) * nx]) / (2.0 * g.celda.y);
          const pend = Math.sqrt(gx * gx + gz * gz);
          col = [0.84, 0.77, 0.54];
          col = mezcla(col, mezcla([0.42, 0.58, 0.27], [0.55, 0.55, 0.32], clamp(e / Math.max(g.alt_max * 0.4, 1.0), 0, 1)), smoothstep(1.0, 2.0, e));
          let bosque = smoothstep(umbral - 0.04, umbral + 0.1, hume[(j >> 1) * hw + (i >> 1)]);
          bosque *= (1.0 - smoothstep(0.3, 0.5, pend)) * smoothstep(1.4, 2.4, e) * (1.0 - smoothstep(lineaArb * 0.6, lineaArb, e));
          col = mezcla(col, [0.16, 0.38, 0.19], bosque * 0.85);
          col = mezcla(col, [0.52, 0.49, 0.46], clamp(smoothstep(0.35, 0.7, pend) + smoothstep(g.alt_max * 0.5, g.alt_max * 0.75, e) * 0.5, 0, 1));
          col = mezcla(col, [0.95, 0.97, 1.0], smoothstep(nieve - 2.0, nieve + 2.0, e) * (1.0 - smoothstep(0.5, 0.9, pend)));
          const luz = clamp(0.5 - (gx * 0.7 + gz * 0.7) * 3.2, 0, 1);
          col = luz < 0.64 ? mezcla(col, [0, 0, 0], clamp(0.32 - luz * 0.5, 0, 0.4)) : mezcla(col, [1, 1, 1], clamp((luz - 0.64) * 0.7, 0, 0.25));
        }
        const o = k * 4;
        im.data[o] = Math.round(clamp(col[0], 0, 1) * 255); im.data[o + 1] = Math.round(clamp(col[1], 0, 1) * 255);
        im.data[o + 2] = Math.round(clamp(col[2], 0, 1) * 255); im.data[o + 3] = 255;
      }
    }
    bctx.putImageData(im, 0, 0);
    let tx = tamPx, tz = Math.max(16, Math.round(tamPx * g.H / g.W));
    if (g.H > g.W) { tz = tamPx; tx = Math.max(16, Math.round(tamPx * g.W / g.H)); }
    canvas.width = tx; canvas.height = tz;
    const ctx = canvas.getContext('2d');
    ctx.imageSmoothingEnabled = true; ctx.imageSmoothingQuality = 'high';
    ctx.drawImage(base, 0, 0, tx, tz);
    const sx = tx / (g.W + 1), sz = tz / (g.H + 1);
    const kr = tamPx / 256;
    ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    for (const r of g.rutas) {
      let pts = r.c.map((c, i) => { const q = g.aMundo(c % nx, Math.trunc(c / nx)); return { x: (q.x + 0.5) * sx, y: (q.y + 0.5) * sz, w: r.ws[i] }; });
      pts = chaikin(pts, 2);
      ctx.strokeStyle = 'rgba(41,107,199,0.95)';
      for (let i = 0; i < pts.length - 1; i++) {
        ctx.lineWidth = 2 * (0.45 + pts[i].w * 0.18) * kr;
        ctx.beginPath(); ctx.moveTo(pts[i].x, pts[i].y); ctx.lineTo(pts[i + 1].x, pts[i + 1].y); ctx.stroke();
      }
    }
    ctx.strokeStyle = 'rgba(115,77,41,0.9)'; ctx.lineWidth = Math.max(1, kr);
    for (const v of g.vias) {
      const pts = chaikin(v.pts.map((q) => ({ x: (q.x + 0.5) * sx, y: (q.y + 0.5) * sz })), 2);
      ctx.beginPath();
      pts.forEach((p, i) => (i ? ctx.lineTo(p.x, p.y) : ctx.moveTo(p.x, p.y)));
      ctx.stroke();
    }
    const punto = (x, y, r, c) => { ctx.fillStyle = c; ctx.beginPath(); ctx.arc(x, y, r, 0, TAU); ctx.fill(); };
    for (const p of g.lugares) {
      const x = (p.x + 0.5) * sx, y = (p.z + 0.5) * sz;
      if (p.tipo === 'city') { punto(x, y, 3.6 * kr, '#fff'); punto(x, y, 2.6 * kr, '#9e1f24'); }
      else if (p.tipo === 'town') { punto(x, y, 2.8 * kr, '#fff'); punto(x, y, 1.9 * kr, '#bf3329'); }
      else if (p.tipo === 'castle') { punto(x, y, 3.0 * kr, '#fff'); punto(x, y, 2.1 * kr, '#403350'); }
      else if (p.tipo === 'dragon' || p.tipo === 'dungeon' || p.tipo === 'ruin') punto(x, y, 1.3 * kr, 'rgba(26,13,13,0.9)');
      else punto(x, y, 1.0 * kr, 'rgba(242,204,51,0.9)');
    }
    return g;
  }

  const api = { Geografia, vistaPrevia, hs, vn, fbm, humedad, Rnd, semillaReducida };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else { raiz.TAB = raiz.TAB || {}; raiz.TAB.geografia = api; }
})(typeof window !== 'undefined' ? window : globalThis);
