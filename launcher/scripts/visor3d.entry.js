// Fuente del visor 3D del launcher (three.js r160 + GLTFLoader + OrbitControls). Se empaqueta en un solo archivo para
// que no haga falta CDN ni importmap (la política de seguridad solo admite scripts propios):
//   cd /tmp && mkdir tb && cd tb && npm init -y && npm i three@0.160.1 esbuild
//   cp <repo>/launcher/scripts/visor3d.entry.js . && npx esbuild visor3d.entry.js --bundle --minify --format=iife --outfile=<repo>/launcher/renderer/vendor/three-visor.js
// Expone window.TabThree.crearVisor(contenedor).
import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import { OrbitControls } from 'three/examples/jsm/controls/OrbitControls.js';

function crearVisor(cont) {
  const renderer = new THREE.WebGLRenderer({ antialias: false, alpha: false, powerPreference: 'low-power' });
  renderer.setPixelRatio(1);
  renderer.setClearColor(0x1a110a, 1);
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  cont.appendChild(renderer.domElement);
  renderer.domElement.style.display = 'block';
  const escena = new THREE.Scene();
  const camara = new THREE.PerspectiveCamera(40, 1, 0.01, 2000);
  camara.position.set(2.2, 1.6, 3.2);
  escena.add(new THREE.HemisphereLight(0xfff1d6, 0x3a2a1a, 1.5));
  const sol = new THREE.DirectionalLight(0xffe7bf, 2.2);
  sol.position.set(3, 6, 4);
  escena.add(sol);
  const suelo = new THREE.Mesh(new THREE.CircleGeometry(1.6, 40), new THREE.MeshBasicMaterial({ color: 0x2b1b0e }));
  suelo.rotation.x = -Math.PI / 2;
  escena.add(suelo);
  const ctl = new OrbitControls(camara, renderer.domElement);
  ctl.enableDamping = true;
  ctl.dampingFactor = 0.12;
  ctl.enablePan = false;
  const reloj = new THREE.Clock();
  let modelo = null, mixer = null, clips = [], accion = null, vivo = true, ultimo = 0, alFinal = null;
  const api = { clips: [], info: '' };

  function tam() {
    const w = Math.max(64, cont.clientWidth), h = Math.max(64, cont.clientHeight);
    renderer.setSize(w, h, false);
    renderer.domElement.style.width = w + 'px';
    renderer.domElement.style.height = h + 'px';
    camara.aspect = w / h;
    camara.updateProjectionMatrix();
  }
  const ro = new ResizeObserver(tam);
  ro.observe(cont);
  tam();

  function limpiar() {
    if (!modelo) return;
    escena.remove(modelo);
    modelo.traverse((o) => {
      if (o.geometry) o.geometry.dispose();
      if (o.material) (Array.isArray(o.material) ? o.material : [o.material]).forEach((m) => { Object.values(m).forEach((v) => { if (v && v.isTexture) v.dispose(); }); m.dispose(); });
    });
    modelo = null; mixer = null; accion = null; clips = []; api.clips = [];
  }

  // Carga un GLB desde un ArrayBuffer o una URL. Devuelve {clips:[nombres], triangulos, tam:[x,y,z]}.
  api.cargar = (origen) => new Promise((ok, mal) => {
    const cargador = new GLTFLoader();
    const alTerminar = (gltf) => {
      limpiar();
      modelo = gltf.scene;
      let tris = 0;
      modelo.traverse((o) => { if (o.isSkinnedMesh) o.frustumCulled = false; if (o.isMesh && o.geometry) { const g = o.geometry; tris += (g.index ? g.index.count : g.attributes.position.count) / 3; } });
      clips = gltf.animations || [];
      mixer = clips.length ? new THREE.AnimationMixer(modelo) : null;
      // medidas con el esqueleto en su primera postura (reposo): la malla sin animar puede salir a otra escala
      let caja;
      if (mixer) {
        const k0 = clips.find((c) => c.name === 'reposo') || clips[0];
        const a0 = mixer.clipAction(k0);
        a0.play(); mixer.update(0); modelo.updateMatrixWorld(true);
        caja = new THREE.Box3().setFromObject(modelo, true);
        a0.stop();
      } else caja = new THREE.Box3().setFromObject(modelo);
      const t = caja.getSize(new THREE.Vector3());
      const centro = caja.getCenter(new THREE.Vector3());
      const k = 1.6 / Math.max(t.x, t.y, t.z, 0.0001);
      modelo.scale.setScalar(k);
      modelo.position.set(-centro.x * k, -caja.min.y * k, -centro.z * k);
      escena.add(modelo);
      const alto = t.y * k;
      ctl.target.set(0, alto * 0.5, 0);
      camara.position.set(2.4, alto * 0.5 + 1.0, 3.4);
      ctl.update();
      api.clips = clips.map((c) => c.name || 'animacion');
      if (mixer) mixer.addEventListener('finished', (e) => { if (alFinal) alFinal(e.action.getClip().name); });
      ok({ clips: api.clips, triangulos: Math.round(tris), tam: [t.x, t.y, t.z] });
    };
    if (origen instanceof ArrayBuffer) cargador.parse(origen, '', alTerminar, mal);
    else cargador.load(origen, alTerminar, undefined, mal);
  });
  // reproducir(i) en bucle; reproducir(i, true) una sola vez (se queda en el último fotograma y avisa a alTerminar).
  api.reproducir = (i, una_vez) => {
    if (!mixer || !clips[i]) return;
    if (accion) accion.stop();
    accion = mixer.clipAction(clips[i]);
    accion.reset();
    accion.setLoop(una_vez ? THREE.LoopOnce : THREE.LoopRepeat, una_vez ? 1 : Infinity);
    accion.clampWhenFinished = !!una_vez;
    accion.play();
  };
  api.alTerminar = (fn) => { alFinal = fn; };
  api.parar = () => { if (accion) { accion.stop(); accion = null; } };
  api.vaciar = limpiar;

  // 30 fotogramas por segundo como máximo y nada si el visor no se ve (PC modesto).
  function bucle(t) {
    if (!vivo) return;
    requestAnimationFrame(bucle);
    if (t - ultimo < 33 || cont.offsetParent === null) return;
    ultimo = t;
    const dt = reloj.getDelta();
    if (mixer) mixer.update(dt);
    ctl.update();
    renderer.render(escena, camara);
  }
  requestAnimationFrame(bucle);
  api.destruir = () => { vivo = false; ro.disconnect(); limpiar(); renderer.dispose(); renderer.domElement.remove(); };
  return api;
}
window.TabThree = { crearVisor, VERSION: THREE.REVISION };
