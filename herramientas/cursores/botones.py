"""Corta botones_ventana.png en piezas limpias para el juego.
Uso: python3 -I herramientas/cursores/botones.py   (desde la raiz del repo)"""
import os, shutil
from PIL import Image
import numpy as np

RAIZ = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
HOJA = os.path.join(RAIZ, "arte", "generado", "cursores", "interfaz", "botones_ventana.png")
SALIDA = os.path.join(RAIZ, "juego", "arte", "ui")
PIEZAS = {1: "cerrar", 2: "cerrar_hl", 3: "minimizar", 4: "minimizar_hl", 5: "maximizar", 6: "maximizar_hl",
          7: "restaurar", 8: "candado", 9: "candado_abierto", 10: "asa", 11: "abajo", 12: "arriba",
          13: "casilla_vacia", 14: "casilla_marcada", 15: "gema", 16: "ayuda"}


def limpiar(im, umbral=64):
    a = np.array(im)
    a[a[..., 3] < umbral] = 0
    return Image.fromarray(a, "RGBA")


def iluminar(im, f=1.28):
    a = np.array(im).astype(np.float32)
    a[..., :3] = np.clip(a[..., :3] * f + 8, 0, 255)
    return Image.fromarray(a.astype(np.uint8), "RGBA")


def cuadrada(im, lado):
    bb = im.getchannel("A").getbbox()
    im = im.crop(bb)
    f = lado / max(im.size)
    im = im.resize((max(1, round(im.width * f)), max(1, round(im.height * f))), Image.LANCZOS)
    lienzo = Image.new("RGBA", (lado, lado), (0, 0, 0, 0))
    lienzo.alpha_composite(im, ((lado - im.width) // 2, (lado - im.height) // 2))
    return lienzo


def main():
    hoja = limpiar(Image.open(HOJA).convert("RGBA"))
    c = hoja.width / 4
    cel = {}
    for n, nombre in PIEZAS.items():
        f, col = divmod(n - 1, 4)
        cel[nombre] = hoja.crop((int(col * c), int(f * c), int((col + 1) * c), int((f + 1) * c)))
    # variantes iluminadas que la hoja no trae
    for nombre in ["restaurar", "candado", "candado_abierto", "asa", "gema", "ayuda", "abajo", "arriba"]:
        cel[nombre + "_hl"] = iluminar(cel[nombre])
    shutil.copy(HOJA, os.path.join(SALIDA, "botones_ventana.png"))
    destino = os.path.join(SALIDA, "botones")
    shutil.rmtree(destino, ignore_errors=True)
    os.makedirs(destino)
    for nombre, im in cel.items():
        cuadrada(im, 48).save(os.path.join(destino, nombre + ".png"), optimize=True)
    # tamano natural para el Theme (casillas, gema del deslizador, flecha de los desplegables)
    for nombre, lado in [("casilla_vacia", 22), ("casilla_marcada", 22), ("gema", 20), ("gema_hl", 20), ("abajo", 16)]:
        cuadrada(cel[nombre], lado).save(os.path.join(destino, f"{nombre}_{lado}.png"), optimize=True)
    print("piezas:", len(os.listdir(destino)))


main()
