"""Prepara los cursores de Tabernia: esquemas en 32/40/48 px, 32 especiales y catalogo comun.
Uso: python3 -I herramientas/cursores/preparar.py   (desde la raiz del repo)"""
import json, os, shutil
from PIL import Image
import numpy as np

RAIZ = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
ORIGEN = os.path.join(RAIZ, "arte", "generado", "cursores")
DESTINOS = [os.path.join(RAIZ, "launcher", "renderer", "cursores"), os.path.join(RAIZ, "juego", "arte", "cursores")]
TAMANOS = [32, 40, 48]
ESQUEMAS = [("01_laton", "laton", "Latón"), ("02_hierro", "hierro", "Hierro"), ("03_madera", "madera", "Madera"), ("04_oro_elfico", "oro_elfico", "Oro élfico")]
NOMBRES = ["normal", "ayuda", "segundo_plano", "ocupado", "precision", "texto", "escritura", "no_disponible",
           "vertical", "horizontal", "diagonal_1", "diagonal_2", "mover", "alternativa", "enlace", "agarrar"]

# (id, nombre, hoja, casilla 1-16, hotspot: tl | tr | bl | c | (fx, fy))
ESPECIALES = [
    ("flecha_laton", "Flecha de latón", "m", 1, "tl"), ("flecha_hierro", "Flecha de hierro", "m", 2, "tl"),
    ("flecha_pluma", "Flecha de pluma", "m", 3, "tl"), ("flecha_madera", "Flecha de madera", "m", 4, "tl"),
    ("guantelete", "Guantelete de acero", "m", 5, "tl"), ("guante_cuero", "Guante de cuero", "m", 6, "tl"),
    ("mano_noble", "Mano con anillo", "m", 7, "tl"), ("mano_esqueleto", "Mano de esqueleto", "m", 8, "tl"),
    ("mano_garra", "Mano en garra", "m", 9, (0.5, 0.45)), ("mano_puno", "Puño", "m", 10, (0.5, 0.5)),
    ("guantelete_garra", "Guantelete en garra", "m", 11, (0.5, 0.45)), ("guantelete_puno", "Guantelete cerrado", "m", 12, (0.5, 0.5)),
    ("varita", "Varita mágica", "m", 13, "tl"), ("daga", "Daga", "m", 14, "tl"), ("espada", "Espada", "m", 15, "tl"),
    ("pluma_escribir", "Pluma", "m", 16, "tl"),
    ("reloj_arena", "Reloj de arena", "r", 1, "c"), ("lupa", "Lupa", "r", 2, (0.33, 0.33)),
    ("compas", "Compás", "r", 3, "c"), ("pincel", "Pincel", "r", 4, "bl"),
    ("garra", "Garra", "r", 5, "tl"), ("saeta", "Saeta", "r", 6, "tr"),
    ("pergamino", "Pergamino", "r", 7, "c"), ("cruz_flechas", "Cruz de flechas", "r", 8, "c"),
    ("flecha_horizontal", "Flecha doble horizontal", "r", 9, "c"), ("flecha_vertical", "Flecha doble vertical", "r", 10, "c"),
    ("prohibido", "Prohibido", "r", 11, "c"), ("mira", "Mira", "r", 12, "c"),
    ("dado_flecha", "Dado con flecha", "r", 13, "tl"), ("llave", "Llave", "r", 14, "c"),
    ("antorcha", "Antorcha", "r", 15, "c"), ("calavera_flecha", "Calavera con flecha", "r", 16, "tl"),
]
HOJAS = {"m": os.path.join(ORIGEN, "iconos", "cursores_medievales.png"), "r": os.path.join(ORIGEN, "iconos", "iconos_rpg.png")}


def limpiar(im, umbral=48):
    """Quita el ruido de alfa bajo (las rebabas rojas de las hojas)."""
    a = np.array(im)
    a[a[..., 3] < umbral] = 0
    return Image.fromarray(a, "RGBA")


def recortar(im):
    bb = im.getchannel("A").point(lambda v: 255 if v > 0 else 0).getbbox()
    return im.crop(bb)


def hotspot(im, modo):
    w, h = im.size
    if isinstance(modo, tuple):
        return int(w * modo[0]), int(h * modo[1])
    if modo == "c":
        return w // 2, h // 2
    a = np.array(im.getchannel("A")) > 128
    ys, xs = np.nonzero(a)
    if modo == "tl":
        i = np.argmin(xs + ys)
    elif modo == "tr":
        i = np.argmin((w - xs) + ys)
    else:
        i = np.argmin(xs + (h - ys))
    return int(xs[i]), int(ys[i])


def escalar(im, hs, t):
    w, h = im.size
    f = t / max(w, h)
    nw, nh = max(1, round(w * f)), max(1, round(h * f))
    r = im.resize((nw, nh), Image.LANCZOS)
    return r, (min(nw - 1, round(hs[0] * f)), min(nh - 1, round(hs[1] * f)))


def main():
    cat = {"v": 1, "tamanos": TAMANOS, "esquemas": [], "especiales": []}
    for d in DESTINOS:
        shutil.rmtree(d, ignore_errors=True)
        os.makedirs(d)
    origen_j = json.load(open(os.path.join(ORIGEN, "cursores", "cursores.json")))["cursores"]
    por_arch = {c["archivo"]: c["hotspot"] for c in origen_j}
    for carpeta, id_, nombre in ESQUEMAS:
        esq = {"id": id_, "nombre": nombre, "cursores": {}}
        for i, n in enumerate(NOMBRES, 1):
            rel = f"cursores/{carpeta}/{i:02d}_{n}.png"
            im = Image.open(os.path.join(ORIGEN, "cursores", carpeta, f"{i:02d}_{n}.png")).convert("RGBA")
            hs = por_arch[rel]
            hs = (hs["x"], hs["y"])
            ent = {"base": f"{id_}/{n}"}
            for t in TAMANOS:
                r, h2 = escalar(im, hs, t)
                for d in DESTINOS:
                    os.makedirs(os.path.join(d, id_), exist_ok=True)
                    r.save(os.path.join(d, id_, f"{n}_{t}.png"), optimize=True)
                ent[str(t)] = {"w": r.size[0], "h": r.size[1], "x": h2[0], "y": h2[1]}
            esq["cursores"][n] = ent
        cat["esquemas"].append(esq)
    hojas = {k: limpiar(Image.open(p).convert("RGBA")) for k, p in HOJAS.items()}
    for id_, nombre, hoja, casilla, modo in ESPECIALES:
        im = hojas[hoja]
        c = im.width / 4
        f, col = divmod(casilla - 1, 4)
        cel = im.crop((int(col * c), int(f * c), int((col + 1) * c), int((f + 1) * c)))
        cel = recortar(cel)
        cel.thumbnail((128, 128), Image.LANCZOS)
        hs = hotspot(cel, modo)
        ent = {"id": id_, "nombre": nombre, "base": f"especiales/{id_}"}
        for t in TAMANOS:
            r, h2 = escalar(cel, hs, t)
            for d in DESTINOS:
                os.makedirs(os.path.join(d, "especiales"), exist_ok=True)
                r.save(os.path.join(d, "especiales", f"{id_}_{t}.png"), optimize=True)
            ent[str(t)] = {"w": r.size[0], "h": r.size[1], "x": h2[0], "y": h2[1]}
        # miniatura grande para los selectores
        for d in DESTINOS:
            cel.save(os.path.join(d, "especiales", f"{id_}_128.png"), optimize=True)
        cat["especiales"].append(ent)
    for d in DESTINOS:
        json.dump(cat, open(os.path.join(d, "cursores.json"), "w"), ensure_ascii=False, indent=1)
    print("listo:", len(cat["esquemas"]), "esquemas,", len(cat["especiales"]), "especiales")


main()
