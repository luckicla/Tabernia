// node herramientas/mundo/comparar.js <volcado.json> <semilla> <tipo> <ancho>
// Compara la geografía de geografia.gd (volcada con geo_test.gd --volcar) con la de launcher/renderer/geografia.js.
const fs = require('fs');
const G = require('../../launcher/renderer/geografia.js');
const [, , ruta, semilla, tipo, ancho] = process.argv;
const gd = JSON.parse(fs.readFileSync(ruta, 'utf8'));
const g = new G.Geografia(Number(semilla), { tipo, ancho: Number(ancho) });
const t0 = Date.now();
g.calcular(true);
const ms = Date.now() - t0;
let maxd = 0;
for (let k = 0; k < g.y.length; k++) maxd = Math.max(maxd, Math.abs(g.y[k] - gd.y[k]));
const lug = g.lugares.map((p) => [p.tipo, +p.x.toFixed(3), +p.z.toFixed(3)]);
let lugOk = lug.length === gd.lugares.length;
if (lugOk) for (let i = 0; i < lug.length; i++) if (lug[i][0] !== gd.lugares[i][0] || Math.abs(lug[i][1] - gd.lugares[i][1]) > 0.01 || Math.abs(lug[i][2] - gd.lugares[i][2]) > 0.01) { lugOk = false; break; }
const rios = g.rutas.map((r) => r.c);
const riosOk = JSON.stringify(rios) === JSON.stringify(gd.rios);
const viasOk = g.vias.length === gd.vias.length && g.vias.every((v, i) => v.pts.length === gd.vias[i].length);
console.log(`js ${ms} ms | max |dy| = ${maxd.toExponential(2)} | lugares ${lug.length}/${gd.lugares.length} ${lugOk ? 'IGUALES' : 'DISTINTOS'} | rios ${rios.length}/${gd.rios.length} ${riosOk ? 'IGUALES' : 'DISTINTOS'} | vias ${g.vias.length}/${gd.vias.length} ${viasOk ? 'IGUALES' : 'DISTINTAS'} | umbral bosque ${Math.abs(g.umbral_bosque - gd.umbral_bosque).toExponential(1)}`);
process.exit(maxd < 1e-6 && lugOk && riosOk && viasOk ? 0 : 1);
