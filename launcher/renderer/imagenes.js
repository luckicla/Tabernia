'use strict';
// Imágenes del launcher en Supabase Storage (bucket privado "tab_imagenes"): elegir archivo, convertir a WebP, subir y
// obtener URL firmada. Referencias guardadas: "sb://tab_imagenes/<ruta>". Rutas: <campana>/<uuid>.webp y perfiles/<uid>/retrato.webp.
(function () {
  const TAB = window.TAB;
  const { sb } = TAB;
  const BUCKET = 'tab_imagenes';
  const PREFIJO = 'sb://tab_imagenes/';
  const MAX_LADO = 2048;
  const MAX_BYTES = 8 * 1024 * 1024;

  const urls = {}; // ref -> URL firmada ya resuelta
  TAB.urlsImagen = urls;
  const esRef = (v) => typeof v === 'string' && v.startsWith(PREFIJO);
  const rutaDe = (ref) => ref.slice(PREFIJO.length).split('?')[0];
  TAB.esRefImagen = esRef;

  function uuid() {
    if (window.crypto && crypto.randomUUID) return crypto.randomUUID();
    return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => { const r = (Math.random() * 16) | 0; return (c === 'x' ? r : (r & 3) | 8).toString(16); });
  }

  // Abre el selector de archivos del sistema. Devuelve un File o null.
  TAB.elegirImagen = () => new Promise((resolver) => {
    const i = document.createElement('input');
    i.type = 'file';
    i.accept = 'image/png,image/jpeg,image/webp';
    i.style.display = 'none';
    document.body.appendChild(i);
    i.addEventListener('change', () => { const f = i.files && i.files[0]; i.remove(); resolver(f || null); });
    i.addEventListener('cancel', () => { i.remove(); resolver(null); });
    i.click();
  });

  // Convierte cualquier imagen (File o Blob) a WebP calidad 85 con 2048 px como máximo.
  TAB.aWebp = async function (archivo) {
    const bmp = await createImageBitmap(archivo);
    const k = Math.min(1, MAX_LADO / Math.max(bmp.width, bmp.height));
    const c = document.createElement('canvas');
    c.width = Math.max(1, Math.round(bmp.width * k));
    c.height = Math.max(1, Math.round(bmp.height * k));
    c.getContext('2d').drawImage(bmp, 0, 0, c.width, c.height);
    if (bmp.close) bmp.close();
    return new Promise((res, rej) => c.toBlob((b) => (b ? res(b) : rej(new Error('webp'))), 'image/webp', 0.85));
  };

  // Sube una imagen a <carpeta>/<uuid>.webp (o <carpeta>/<nombre>.webp si hay nombre fijo, que sobrescribe).
  // Devuelve la referencia "sb://tab_imagenes/..." o lanza un error con mensaje legible.
  TAB.subirImagen = async function (archivo, carpeta, nombre) {
    let blob;
    try { blob = await TAB.aWebp(archivo); } catch (e) { throw new Error('No se puede leer esa imagen.'); }
    if (blob.size > MAX_BYTES) throw new Error('La imagen pesa más de 8 MB incluso convertida.');
    const ruta = `${carpeta}/${nombre || uuid()}.webp`;
    const { error } = await sb.storage.from(BUCKET).upload(ruta, blob, { contentType: 'image/webp', upsert: !!nombre, cacheControl: '3600' });
    if (error) {
      const m = String(error.message || '');
      if (/not found|bucket/i.test(m)) throw new Error('Falta aplicar la migración 005 (almacén de imágenes).');
      if (/row-level|policy|unauthorized|403/i.test(m)) throw new Error('No tienes permiso para subir ahí (solo el master sube a la campaña).');
      throw new Error(m || 'No se ha podido subir la imagen.');
    }
    const ref = PREFIJO + ruta + (nombre ? '?v=' + Date.now() : '');
    return ref;
  };

  // URL firmada de una referencia (una hora). Se cachea.
  TAB.urlImagen = async function (ref) {
    if (!esRef(ref)) return '';
    if (urls[ref]) return urls[ref];
    const { data, error } = await sb.storage.from(BUCKET).createSignedUrl(rutaDe(ref), 3600);
    if (error || !data) return '';
    urls[ref] = data.signedUrl;
    setTimeout(() => { delete urls[ref]; }, 50 * 60 * 1000);
    return urls[ref];
  };

  // Resuelve de antemano varias referencias para que TAB.miniatura pueda devolverlas de forma síncrona.
  TAB.precargarImagenes = (lista) => Promise.all([...new Set((lista || []).filter(esRef))].map((r) => TAB.urlImagen(r)));
})();
