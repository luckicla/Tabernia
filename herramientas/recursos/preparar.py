#!/usr/bin/env python3
"""Prepara los recursos 3D realistas de Tabernia (modelos, materiales PBR y cielos CC0).

Lee seleccion.json, descarga lo elegido de los espejos github.com/zuujis-cc0/<repo> (con cache),
reduce las texturas, empaqueta los mapas y escribe juego/recursos/ listo para que Godot lo importe
y lo exporte como recursos.pck (ver .github/workflows/recursos.yml).

Uso:
  python3 preparar.py                 # todo
  python3 preparar.py --dev 2         # solo 2 de cada categoria (pruebas)
  python3 preparar.py --solo-catalogo # solo catalogo.json y LICENCIAS.md (sin descargar imagenes ni modelos)
  python3 preparar.py --solo-locales  # solo los GLB propios de arte/generado/modelos (objetos, peana, bandeja y dados);
                                      # sin red y sin borrar lo ya preparado: los mezcla en el catalogo existente

Dependencias: Python 3 y Pillow. Nada mas (usa urllib).
"""
import argparse
import concurrent.futures as cf
import datetime
import hashlib
import io
import json
import re
import shutil
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

from PIL import Image

AQUI = Path(__file__).resolve().parent
RAIZ = AQUI.parent.parent
BASE = "https://raw.githubusercontent.com/zuujis-cc0/{repo}/main/{ruta}"

# Lado maximo de las texturas de los modelos por categoria (lo pequeno no necesita 1024 en una mesa de rol).
LADO_MODELO = {
    "muebles": 1024, "arquitectura": 1024, "contenedores": 1024,
    "luces": 512, "cocina": 512, "decoracion": 512, "armas": 512, "herramientas": 512, "naturaleza": 512,
}
# Materiales: tamano de la baldosa en metros y uso de triplanar de mundo por categoria.
MAT_CATEGORIA = {
    "suelo": {"tam_m": 2.0, "triplanar": True},
    "camino": {"tam_m": 2.0, "triplanar": True},
    "terreno": {"tam_m": 4.0, "triplanar": True},
    "muro": {"tam_m": 2.0, "triplanar": False},
    "tejado": {"tam_m": 2.0, "triplanar": False},
}
ORDEN_CAT_MODELOS = ["muebles", "taberna", "contenedores", "luces", "cocina", "decoracion", "armas", "herramientas", "naturaleza", "arquitectura", "exterior"]
ORDEN_CAT_MATERIALES = ["suelo", "muro", "tejado", "camino", "terreno"]
LADO_MINIATURA = 128


def log(*a):
    print(*a, flush=True)


# ---------------------------------------------------------------- descargas con cache
class Cache:
    def __init__(self, carpeta: Path, hilos: int):
        self.dir = carpeta
        self.hilos = hilos
        self._manifest = {}
        self._readme = {}

    def _descargar(self, repo, ruta, destino: Path, sha=None):
        if destino.exists() and destino.stat().st_size > 0:
            return destino
        destino.parent.mkdir(parents=True, exist_ok=True)
        url = BASE.format(repo=repo, ruta=urllib.parse.quote(ruta))
        ultimo = None
        for intento in range(5):
            try:
                req = urllib.request.Request(url, headers={"User-Agent": "tabernia-recursos"})
                with urllib.request.urlopen(req, timeout=120) as r:
                    datos = r.read()
                if sha and hashlib.sha256(datos).hexdigest() != sha:
                    raise IOError("sha256 distinto")
                tmp = destino.with_suffix(destino.suffix + ".part")
                tmp.write_bytes(datos)
                tmp.replace(destino)
                return destino
            except Exception as e:  # noqa: BLE001
                ultimo = e
                time.sleep(1.5 * (intento + 1))
        raise RuntimeError(f"No se pudo descargar {url}: {ultimo}")

    def archivo(self, repo, ruta, sha=None) -> Path:
        return self._descargar(repo, ruta, self.dir / repo / ruta, sha)

    def varios(self, pedidos):
        """pedidos: lista de (repo, ruta, sha). Devuelve lista de Path en el mismo orden."""
        with cf.ThreadPoolExecutor(self.hilos) as ex:
            return list(ex.map(lambda p: self.archivo(*p), pedidos))

    def manifest(self, repo):
        """{ruta: (bytes, sha256)} de MANIFEST.tsv."""
        if repo not in self._manifest:
            p = self.archivo(repo, "MANIFEST.tsv")
            d = {}
            for i, linea in enumerate(p.read_text(encoding="utf-8").split("\n")):
                c = linea.split("\t")
                if i == 0 or len(c) < 3:
                    continue
                d[c[0]] = (int(c[1]), c[2])
            self._manifest[repo] = d
        return self._manifest[repo]

    def readme(self, repo):
        """{id: {preview, nombre, autor, fuente}} sacado del README del espejo."""
        if repo not in self._readme:
            t = self.archivo(repo, "README.md").read_text(encoding="utf-8")
            d = {}
            patron = re.compile(
                r'<a href="([^"]+)"><img src="(previews/[^"]+)"[^>]*></a><br><b><a href="[^"]+">([^<]+)</a></b>'
                r'<br><sub>by ([^<·]+?)\s*(?:·\s*<a href="([^"]+)">source</a>)?</sub>')
            for m in patron.finditer(t):
                d[m.group(1)] = {"preview": m.group(2), "nombre": m.group(3), "autor": m.group(4).strip(), "fuente": m.group(5) or ""}
            self._readme[repo] = d
        return self._readme[repo]


def sha_de(cache, repo, ruta):
    m = cache.manifest(repo).get(ruta)
    return m[1] if m else None


# ---------------------------------------------------------------- utilidades de imagen
def abrir(p: Path) -> Image.Image:
    im = Image.open(p)
    im.load()
    return im


def reducir(im: Image.Image, lado: int) -> Image.Image:
    if max(im.size) <= lado:
        return im
    k = lado / max(im.size)
    return im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)


def guardar_jpg(im, destino: Path, q=95):
    destino.parent.mkdir(parents=True, exist_ok=True)
    im.convert("RGB").save(destino, "JPEG", quality=q, subsampling=0)


def guardar_png(im, destino: Path):
    destino.parent.mkdir(parents=True, exist_ok=True)
    im.save(destino, "PNG", optimize=True)


def miniatura(origen: Path, destino: Path):
    im = abrir(origen).convert("RGBA")
    im = im.resize((LADO_MINIATURA, LADO_MINIATURA), Image.LANCZOS)
    destino.parent.mkdir(parents=True, exist_ok=True)
    im.save(destino, "WEBP", quality=82, method=6)


# ---------------------------------------------------------------- importacion en Godot
PLANTILLA_IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://{ruta}"

[params]

compress/mode={modo}
compress/high_quality=false
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/normal_map={normal}
compress/channel_pack=0
mipmaps/generate={mips}
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
"""


def escribir_import(archivo: Path, salida: Path, normal=False, modo=2, mips=True):
    """Pide a Godot textura comprimida en VRAM (mucho menos disco y memoria de video que PNG/JPG sueltos)."""
    ruta = "recursos/" + archivo.relative_to(salida).as_posix()
    Path(str(archivo) + ".import").write_text(
        PLANTILLA_IMPORT.format(ruta=ruta, modo=modo, normal=1 if normal else 0, mips="true" if mips else "false"),
        encoding="utf-8")


# ---------------------------------------------------------------- materiales
def buscar_mapas(cache, repo, carpeta):
    """Devuelve {'color','normal','rough','ao','metal','arm'} -> (ruta, sha) de la carpeta 1K."""
    m = cache.manifest(repo)
    prefijo = re.compile(rf"^{re.escape(carpeta)}/1[kK](-JPG)?/")
    r = {}
    for ruta in m:
        if not prefijo.match(ruta) or not ruta.lower().endswith((".jpg", ".png")):
            continue
        n = ruta.rsplit("/", 1)[1]
        low = n.lower()
        clave = None
        if low.endswith("_color.jpg"):
            clave = "color"
        elif low.endswith("_normalgl.jpg"):
            clave = "normal"
        elif low.endswith("_roughness.jpg"):
            clave = "rough"
        elif low.endswith("_ambientocclusion.jpg"):
            clave = "ao"
        elif low.endswith("_metalness.jpg"):
            clave = "metal"
        elif re.search(r"_diff_1k\.jpg$", low):
            clave = "color"
        elif re.search(r"_nor_gl_1k\.jpg$", low):
            clave = "normal"
        elif re.search(r"_arm_1k\.jpg$", low):
            clave = "arm"
        elif re.search(r"_rough_1k\.jpg$", low):
            clave = "rough"
        elif re.search(r"_ao_1k\.jpg$", low):
            clave = "ao"
        if clave:
            r[clave] = (ruta, m[ruta][1])
    return r


def componer_orm(mapas: dict, lado: int) -> Image.Image:
    """R = oclusion ambiental, G = rugosidad, B = metalico."""
    if "arm" in mapas:
        return reducir(abrir(mapas["arm"]).convert("RGB"), lado)
    base = None
    canales = {}
    for k in ("ao", "rough", "metal"):
        if k in mapas:
            canales[k] = reducir(abrir(mapas[k]).convert("L"), lado)
            base = base or canales[k].size
    base = base or (lado, lado)
    blanco = Image.new("L", base, 255)
    negro = Image.new("L", base, 0)
    r = canales.get("ao", blanco)
    g = canales.get("rough", blanco)
    b = canales.get("metal", negro)
    for c in (r, g, b):
        if c.size != base:
            raise RuntimeError("mapas de tamanos distintos")
    return Image.merge("RGB", (r, g, b))


PLANTILLA_TRES = """[gd_resource type="StandardMaterial3D" load_steps=4 format=3]

[ext_resource type="Texture2D" path="res://recursos/materiales/{id}/{albedo}" id="1"]
[ext_resource type="Texture2D" path="res://recursos/materiales/{id}/{normal}" id="2"]
[ext_resource type="Texture2D" path="res://recursos/materiales/{id}/{orm}" id="3"]

[resource]
resource_name = "{id}"
albedo_texture = ExtResource("1")
metallic = 1.0
metallic_texture = ExtResource("3")
metallic_texture_channel = 2
roughness = 1.0
roughness_texture = ExtResource("3")
roughness_texture_channel = 1
normal_enabled = true
normal_texture = ExtResource("2")
ao_enabled = true
ao_texture = ExtResource("3")
ao_texture_channel = 0
uv1_scale = Vector3({e}, {e}, {e})
uv1_triplanar = {tri}
uv1_world_triplanar = {tri}
texture_filter = 5
"""


def hacer_material(cache, salida: Path, m: dict, info: dict):
    mid = m["id"]
    mapas_rel = buscar_mapas(cache, m["repo"], m["carpeta"])
    if "color" not in mapas_rel or "normal" not in mapas_rel:
        raise RuntimeError(f"{mid}: faltan mapas ({list(mapas_rel)})")
    pedidos = [(m["repo"], ruta, sha) for ruta, sha in mapas_rel.values()]
    paths = cache.varios(pedidos)
    mapas = dict(zip(mapas_rel.keys(), paths))
    d = salida / "materiales" / mid
    if d.exists():
        shutil.rmtree(d)
    d.mkdir(parents=True)
    tam_m = m.get("tam_m", MAT_CATEGORIA[m["categoria"]]["tam_m"])
    tri = m.get("triplanar", MAT_CATEGORIA[m["categoria"]]["triplanar"])
    esc = m.get("escala_uv")
    esc = esc if esc else 1.0 / tam_m
    for lado, suf in ((1024, ""), (512, "_512")):
        a = reducir(abrir(mapas["color"]).convert("RGB"), lado)
        n = reducir(abrir(mapas["normal"]).convert("RGB"), lado)
        o = componer_orm(mapas, lado)
        guardar_jpg(a, d / f"albedo{suf}.jpg", 95)
        guardar_png(n, d / f"normal{suf}.png")
        guardar_png(o, d / f"orm{suf}.png")
        escribir_import(d / f"albedo{suf}.jpg", salida)
        escribir_import(d / f"normal{suf}.png", salida, normal=True)
        escribir_import(d / f"orm{suf}.png", salida)
        (d / f"{mid}{suf}.tres").write_text(PLANTILLA_TRES.format(
            id=mid, albedo=f"albedo{suf}.jpg", normal=f"normal{suf}.png", orm=f"orm{suf}.png",
            e=f"{esc:g}", tri="true" if tri else "false"), encoding="utf-8")
    return {"triplanar": tri, "tam_m": tam_m, "escala_uv": esc}


# ---------------------------------------------------------------- modelos
def hacer_modelo(cache, salida: Path, m: dict, avisos: list):
    mid = m["id"]
    d = salida / "modelos" / mid
    if d.exists():
        shutil.rmtree(d)
    d.mkdir(parents=True)
    repo = m["repo"]
    if "archivo" in m:  # un .glb suelto (Kenney)
        p = cache.archivo(repo, m["archivo"], sha_de(cache, repo, m["archivo"]))
        shutil.copy(p, d / f"{mid}.glb")
        return f"modelos/{mid}/{mid}.glb"
    carpeta = m["carpeta"]
    man = cache.manifest(repo)
    base = f"{carpeta}/1k/"
    gltf_rel = f"{base}{carpeta}_1k.gltf"
    if gltf_rel not in man:
        cand = [r for r in man if r.startswith(base) and r.endswith(".gltf")]
        if not cand:
            raise RuntimeError(f"{mid}: sin gltf 1k")
        gltf_rel = cand[0]
    gltf_p = cache.archivo(repo, gltf_rel, man[gltf_rel][1])
    g = json.loads(gltf_p.read_text(encoding="utf-8"))
    lado = LADO_MODELO.get(m["categoria"], 512)

    # buffers (.bin)
    pedidos = []
    for b in g.get("buffers", []):
        ruta = base + urllib.parse.unquote(b["uri"])
        pedidos.append((repo, ruta, man[ruta][1] if ruta in man else None))
    imgs = g.get("images", [])
    for im in imgs:
        ruta = base + urllib.parse.unquote(im["uri"])
        pedidos.append((repo, ruta, man[ruta][1] if ruta in man else None))
    paths = cache.varios(pedidos)
    nb = len(g.get("buffers", []))
    for b, p in zip(g.get("buffers", []), paths[:nb]):
        nombre = Path(urllib.parse.unquote(b["uri"])).name
        shutil.copy(p, d / nombre)
        b["uri"] = urllib.parse.quote(nombre)
    # imagenes: se reducen y se meten en textures/
    tiene_alfa = set()
    for i, (im, p) in enumerate(zip(imgs, paths[nb:])):
        nombre = Path(urllib.parse.unquote(im["uri"])).name
        destino = d / "textures" / nombre
        destino.parent.mkdir(exist_ok=True)
        src = abrir(p)
        if src.mode in ("RGBA", "LA") or "transparency" in src.info:
            tiene_alfa.add(i)
        if max(src.size) <= lado and p.suffix.lower() == ".jpg":
            shutil.copy(p, destino)
        else:
            red = reducir(src, lado)
            if i in tiene_alfa:
                guardar_png(red, destino.with_suffix(".png"))
                im["uri"] = "textures/" + destino.with_suffix(".png").name
                im["mimeType"] = "image/png"
                destino = destino.with_suffix(".png")
            else:
                guardar_jpg(red, destino, 93)
        im["uri"] = "textures/" + urllib.parse.quote(destino.name)
        # las normales y las demas se importan comprimidas en VRAM
        esnormal = "nor" in nombre.lower()
        escribir_import(destino, salida, normal=esnormal)
    # El espejo trae las texturas de color sin canal alfa: un material recortado (MASK/BLEND) saldria
    # como un cuadrado opaco con el borde estirado. Se avisa y se deja opaco.
    texturas = g.get("textures", [])
    for mat in g.get("materials", []):
        modo = mat.get("alphaMode", "OPAQUE")
        if modo in ("MASK", "BLEND"):
            bc = mat.get("pbrMetallicRoughness", {}).get("baseColorTexture")
            src_i = texturas[bc["index"]].get("source") if bc else None
            if src_i is None or src_i not in tiene_alfa:
                nombre_mat = str(mat.get("name", "")).lower()
                if "glass" in nombre_mat:
                    # cristal: translucido con un tinte, sin las texturas (el espejo las trae mezcladas con el metal)
                    mat.clear()
                    mat.update({"name": nombre_mat, "alphaMode": "BLEND", "doubleSided": True, "pbrMetallicRoughness": {
                        "baseColorFactor": [0.85, 0.92, 1.0, 0.18], "metallicFactor": 0.0, "roughnessFactor": 0.05}})
                elif "flame" in nombre_mat:
                    mat.clear()
                    mat.update({"name": nombre_mat, "alphaMode": "BLEND", "doubleSided": True, "emissiveFactor": [1.0, 0.55, 0.15],
                                "pbrMetallicRoughness": {"baseColorFactor": [1.0, 0.6, 0.2, 0.85], "metallicFactor": 0.0, "roughnessFactor": 1.0}})
                else:
                    avisos.append(f"{mid}: material '{mat.get('name')}' con {modo} sin alfa en la textura; se deja opaco")
                    mat["alphaMode"] = "OPAQUE"
                    mat.pop("alphaCutoff", None)
    (d / f"{mid}.gltf").write_text(json.dumps(g, indent=1), encoding="utf-8")
    return f"modelos/{mid}/{mid}.gltf"



# ---------------------------------------------------------------- modelos propios (ASTRA, arte/generado/modelos)
def miniaturas_catalogo(carpeta: Path):
    """Recorta las miniaturas de Catalogo.jpg (cuadricula de 6 columnas, orden de Medidas.csv)."""
    jpg = carpeta / "Catalogo.jpg"
    csv = carpeta / "Medidas.csv"
    if not jpg.exists() or not csv.exists():
        return {}
    nombres = [l.split(";")[0][:-4] for l in csv.read_text(encoding="utf-8-sig").splitlines()[1:] if l.strip()]
    im = Image.open(jpg).convert("RGB")
    celda = im.width // 6
    out = {}
    for i, n in enumerate(nombres):
        c, f = i % 6, i // 6
        x0 = c * celda + (celda - int(celda * 0.86)) // 2
        out[n] = im.crop((x0, f * celda + int(celda * 0.02), x0 + int(celda * 0.86), f * celda + int(celda * 0.88)))
    return out


def hacer_locales(sel: dict, salida: Path, cat: dict):
    """Copia los GLB propios a recursos/modelos y recursos/dados y los anade al catalogo."""
    loc = sel.get("locales")
    if not loc:
        return
    carpeta = RAIZ / loc["carpeta"]
    autor = loc.get("autor", "")
    minis = miniaturas_catalogo(carpeta)
    ids = {e["id"] for e in loc["modelos"]} | {e["id"] for e in loc.get("sistema", [])}
    cat["modelos"] = [e for e in cat["modelos"] if e["id"] not in ids]
    for grupo, categoria_fija in (("modelos", None), ("sistema", "sistema")):
        for m in loc.get(grupo, []):
            origen = carpeta / m["archivo"]
            if not origen.exists():
                log("AVISO local no encontrado:", origen)
                continue
            d = salida / "modelos" / m["id"]
            if d.exists():
                shutil.rmtree(d)
            d.mkdir(parents=True)
            shutil.copy(origen, d / f"{m['id']}.glb")
            if m["id"] in minis:
                destino = salida / "miniaturas" / f"{m['id']}.webp"
                destino.parent.mkdir(parents=True, exist_ok=True)
                minis[m["id"]].resize((LADO_MINIATURA, LADO_MINIATURA), Image.LANCZOS).save(destino, "WEBP", quality=82, method=6)
            ent = {"id": m["id"], "nombre": m["nombre"], "categoria": categoria_fija or m["categoria"], "autor": autor,
                   "fuente": "arte/generado/modelos", "ruta": f"res://recursos/modelos/{m['id']}/{m['id']}.glb",
                   "miniatura": f"res://recursos/miniaturas/{m['id']}.webp", "local": True}
            if m.get("luz"):
                ent["luz"] = m["luz"]
            cat["modelos"].append(ent)
    dd = loc.get("dados")
    cat["dados"] = []
    if dd:
        destino = salida / "dados"
        shutil.rmtree(destino, ignore_errors=True)
        destino.mkdir(parents=True)
        for tipo in dd["tipos"]:
            for mat in dd["materiales"]:
                origen = carpeta / dd["carpeta"] / f"{tipo}_{mat}.glb"
                if not origen.exists():
                    log("AVISO dado no encontrado:", origen)
                    continue
                shutil.copy(origen, destino / origen.name)
                cat["dados"].append({"id": f"{tipo}_{mat}", "tipo": tipo, "material": mat, "ruta": f"res://recursos/dados/{origen.name}"})


# ---------------------------------------------------------------- cielos
def hacer_cielo(cache, salida: Path, c: dict):
    repo = c["repo"]
    ruta = f"{c['carpeta']}/{c['carpeta']}_1k.hdr"
    sha = sha_de(cache, repo, ruta)
    p = cache.archivo(repo, ruta, sha)
    destino = salida / "cielos" / f"{c['id']}.hdr"
    destino.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy(p, destino)
    # HDR comprimido (BC6H) en VRAM: ocupa una fraccion y sirve de cielo panoramico
    Path(str(destino) + ".import").write_text(
        PLANTILLA_IMPORT.format(ruta=f"recursos/cielos/{c['id']}.hdr", modo=2, normal=0, mips="true"), encoding="utf-8")


# ---------------------------------------------------------------- licencias
def escribir_licencias(salida: Path, cat):
    L = ["# Licencias de los recursos 3D", "",
         "Todo lo que hay en esta carpeta es de dominio publico (CC0 1.0). No hace falta dar credito, pero se agradece.", "",
         "Las copias vienen de los espejos https://github.com/zuujis-cc0 (Poly Haven, ambientCG y Kenney via OpenGameArt). "
         "Los originales, a mas resolucion y en mas formatos, estan en sus paginas:", "",
         "- Poly Haven: https://polyhaven.com (CC0, https://polyhaven.com/license)",
         "- ambientCG: https://ambientcg.com (CC0, https://docs.ambientcg.com/license/)",
         "- Kenney: https://kenney.nl (CC0, https://creativecommons.org/publicdomain/zero/1.0/)", "",
         "Las texturas se han reducido de tamano y empaquetado (ORM) para el juego; los modelos no se han tocado salvo las rutas de las texturas.", ""]
    for titulo, clave in (("Modelos", "modelos"), ("Materiales", "materiales"), ("Cielos", "cielos")):
        L += [f"## {titulo}", "", "| id | nombre | autor | origen |", "|---|---|---|---|"]
        for e in cat[clave]:
            L.append(f"| {e['id']} | {e['nombre']} | {e.get('autor', '')} | {e.get('fuente', '')} |")
        L.append("")
    (salida / "LICENCIAS.md").write_text("\n".join(L), encoding="utf-8")


def fuente_de(repo, carpeta, autor_readme, fuente_readme):
    if fuente_readme:
        return fuente_readme
    if repo.startswith("ambientcg"):
        return f"https://ambientcg.com/view?id={carpeta}"
    if repo.startswith("polyhaven"):
        return f"https://polyhaven.com/a/{carpeta}"
    if "kenney" in repo:
        return "https://kenney.nl/assets/nature-kit"
    return f"https://github.com/zuujis-cc0/{repo}"


# ---------------------------------------------------------------- principal
def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--dev", type=int, default=0, help="solo N elementos de cada categoria")
    ap.add_argument("--trabajo", default=str(AQUI / "trabajo"), help="carpeta de descargas (cache)")
    ap.add_argument("--salida", default=str(RAIZ / "juego" / "recursos"), help="carpeta de salida")
    ap.add_argument("--incluir", default="", help="con --dev: ids extra separados por comas que tambien se preparan")
    ap.add_argument("--hilos", type=int, default=8)
    ap.add_argument("--solo-catalogo", action="store_true", help="solo catalogo.json y LICENCIAS.md")
    ap.add_argument("--solo-locales", action="store_true", help="solo los GLB propios (modelos, peana, bandeja, dados); mezcla con el catalogo existente, sin red")
    ap.add_argument("--version", default="", help="texto de version (por defecto la fecha)")
    a = ap.parse_args()

    sel = json.loads((AQUI / "seleccion.json").read_text(encoding="utf-8"))
    salida = Path(a.salida)
    cache = Cache(Path(a.trabajo) / "cache", a.hilos)

    def recorte(lista, clave_cat):
        if not a.dev:
            return lista
        extra = {x.strip() for x in a.incluir.split(",") if x.strip()}
        cuenta, out = {}, []
        for e in lista:
            c = e.get(clave_cat, "")
            cuenta[c] = cuenta.get(c, 0) + 1
            if cuenta[c] <= a.dev or e["id"] in extra:
                out.append(e)
        return out

    if a.solo_locales:
        salida.mkdir(parents=True, exist_ok=True)
        fcat = salida / "catalogo.json"
        cat = json.loads(fcat.read_text(encoding="utf-8")) if fcat.exists() else {"modelos": [], "materiales": [], "cielos": []}
        hacer_locales(sel, salida, cat)
        cat["categorias_modelos"] = [c for c in ORDEN_CAT_MODELOS if any(e["categoria"] == c for e in cat["modelos"])]
        cat["version"] = a.version or cat.get("version") or datetime.date.today().strftime("%Y%m%d")
        fcat.write_text(json.dumps(cat, ensure_ascii=False, indent=1), encoding="utf-8")
        escribir_licencias(salida, cat)
        log(f"Listo (solo locales): {len(cat['modelos'])} modelos, {len(cat.get('dados', []))} dados -> {salida}")
        return

    modelos = recorte(sel["modelos"], "categoria")
    materiales = recorte(sel["materiales"], "categoria")
    cielos = sel["cielos"][: a.dev] if a.dev else sel["cielos"]
    log(f"Modelos: {len(modelos)}  Materiales: {len(materiales)}  Cielos: {len(cielos)}")

    salida.mkdir(parents=True, exist_ok=True)
    if not a.solo_catalogo:
        for sub in ("modelos", "materiales", "cielos", "miniaturas"):
            shutil.rmtree(salida / sub, ignore_errors=True)

    cat = {"modelos": [], "materiales": [], "cielos": []}
    avisos = []
    fallos = []

    def con_aviso(nombre, f, *args):
        try:
            return f(*args)
        except Exception as e:  # noqa: BLE001
            fallos.append(f"{nombre}: {e}")
            return None

    # --- materiales
    for i, m in enumerate(materiales, 1):
        rd = cache.readme(m["repo"]).get(m["carpeta"], {})
        ent = {"id": m["id"], "nombre": m["nombre"], "categoria": m["categoria"],
               "autor": rd.get("autor", m.get("autor", "")), "fuente": fuente_de(m["repo"], m["carpeta"], "", rd.get("fuente", ""))}
        if not a.solo_catalogo:
            log(f"[{i}/{len(materiales)}] material {m['id']}")
            r = con_aviso(m['id'], hacer_material, cache, salida, m, rd)
            if r is None:
                continue
            ent.update(r)
            if rd.get("preview"):
                miniatura(cache.archivo(m["repo"], rd["preview"]), salida / "miniaturas" / f"{m['id']}.webp")
        else:
            c = MAT_CATEGORIA[m["categoria"]]
            tam = m.get("tam_m", c["tam_m"])
            ent.update({"triplanar": m.get("triplanar", c["triplanar"]), "tam_m": tam, "escala_uv": m.get("escala_uv") or 1.0 / tam})
        ent["ruta"] = f"res://recursos/materiales/{m['id']}/{m['id']}.tres"
        ent["ruta_bajo"] = f"res://recursos/materiales/{m['id']}/{m['id']}_512.tres"
        ent["miniatura"] = f"res://recursos/miniaturas/{m['id']}.webp"
        cat["materiales"].append(ent)

    # --- modelos
    for i, m in enumerate(modelos, 1):
        rd = cache.readme(m["repo"]).get(m["carpeta"], {}) if "archivo" not in m else {}
        ent = {"id": m["id"], "nombre": m["nombre"], "categoria": m["categoria"],
               "autor": m.get("autor") or rd.get("autor", ""), "fuente": fuente_de(m["repo"], m["carpeta"], "", rd.get("fuente", ""))}
        if m.get("estilo"):
            ent["estilo"] = m["estilo"]
        if not a.solo_catalogo:
            log(f"[{i}/{len(modelos)}] modelo {m['id']}")
            ruta = con_aviso(m['id'], hacer_modelo, cache, salida, m, avisos)
            if ruta is None:
                continue
            prev = m.get("preview") or rd.get("preview")
            if prev:
                miniatura(cache.archivo(m["repo"], prev), salida / "miniaturas" / f"{m['id']}.webp")
        else:
            ruta = f"modelos/{m['id']}/{m['id']}.{'glb' if 'archivo' in m else 'gltf'}"
        ent["ruta"] = "res://recursos/" + ruta
        ent["miniatura"] = f"res://recursos/miniaturas/{m['id']}.webp"
        cat["modelos"].append(ent)

    # --- cielos
    for c in cielos:
        rd = cache.readme(c["repo"]).get(c["carpeta"], {})
        ent = {"id": c["id"], "nombre": c["nombre"], "hora": c.get("hora", 12), "autor": rd.get("autor", ""),
               "fuente": fuente_de(c["repo"], c["carpeta"], "", rd.get("fuente", ""))}
        if not a.solo_catalogo:
            log(f"cielo {c['id']}")
            if con_aviso(c['id'], hacer_cielo, cache, salida, c) is None and not (salida / "cielos" / f"{c['id']}.hdr").exists():
                continue
            if rd.get("preview"):
                miniatura(cache.archivo(c["repo"], rd["preview"]), salida / "miniaturas" / f"cielo_{c['id']}.webp")
        ent["ruta"] = f"res://recursos/cielos/{c['id']}.hdr"
        ent["miniatura"] = f"res://recursos/miniaturas/cielo_{c['id']}.webp"
        cat["cielos"].append(ent)

    hacer_locales(sel, salida, cat)
    version = a.version or datetime.date.today().strftime("%Y%m%d")
    catalogo = {
        "version": version,
        "categorias_modelos": [c for c in ORDEN_CAT_MODELOS if any(e["categoria"] == c for e in cat["modelos"])],
        "categorias_materiales": [c for c in ORDEN_CAT_MATERIALES if any(e["categoria"] == c for e in cat["materiales"])],
        "modelos": cat["modelos"], "materiales": cat["materiales"], "cielos": cat["cielos"], "dados": cat.get("dados", []),
    }
    (salida / "catalogo.json").write_text(json.dumps(catalogo, ensure_ascii=False, indent=1), encoding="utf-8")
    escribir_licencias(salida, cat)

    for av in avisos:
        log("AVISO", av)
    if fallos:
        log("FALLOS:")
        for f in fallos:
            log("  ", f)
        sys.exit(1)
    log(f"Listo: {len(cat['modelos'])} modelos, {len(cat['materiales'])} materiales, {len(cat['cielos'])} cielos -> {salida}")


if __name__ == "__main__":
    main()
