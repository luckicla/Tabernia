// Comprueba la sintaxis de todos los .js del launcher sin arrancar Electron.
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const raiz = path.join(__dirname, '..');
const archivos = [];
(function recorrer(dir) {
  for (const f of fs.readdirSync(dir)) {
    if (f === 'node_modules' || f === 'dist' || f === 'vendor') continue;
    const p = path.join(dir, f);
    if (fs.statSync(p).isDirectory()) recorrer(p);
    else if (f.endsWith('.js')) archivos.push(p);
  }
})(raiz);
let mal = 0;
for (const f of archivos) {
  try { execFileSync(process.execPath, ['--check', f], { stdio: 'pipe' }); }
  catch (e) { mal++; console.error(String(e.stderr || e.message)); }
}
JSON.parse(fs.readFileSync(path.join(raiz, 'package.json'), 'utf8'));
console.log(mal ? `${mal} archivos con errores` : `${archivos.length} archivos correctos`);
process.exit(mal ? 1 : 0);
