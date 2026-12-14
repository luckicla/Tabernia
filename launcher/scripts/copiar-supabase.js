// Copia el cliente de Supabase (versión para navegador) a renderer/vendor tras instalar dependencias.
const fs = require('fs');
const path = require('path');

const origen = path.join(__dirname, '..', 'node_modules', '@supabase', 'supabase-js', 'dist', 'umd', 'supabase.js');
const destino = path.join(__dirname, '..', 'renderer', 'vendor', 'supabase.js');
if (!fs.existsSync(origen)) {
  console.error('No encuentro ' + origen + '. ¿Ha fallado npm install?');
  process.exit(1);
}
fs.mkdirSync(path.dirname(destino), { recursive: true });
fs.copyFileSync(origen, destino);
console.log('Cliente de Supabase copiado a renderer/vendor/supabase.js');
