#!/usr/bin/env python3
"""Prepara para el launcher el catalogo de las 46 criaturas del paquete (launcher/renderer/datos/criaturas_paquete.json) y sus
miniaturas de 128 px (launcher/renderer/img/criaturas/criaturas_<id>_v<n>.webp). Los GLB NO se copian: el launcher los baja bajo demanda.
Uso: python3 -I herramientas/bestiario/criaturas_launcher.py"""
import json, os, shutil
raiz = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..')
cat = json.load(open(os.path.join(raiz, 'juego/recursos/catalogo.json'), encoding='utf-8'))['criaturas']
prev = os.path.join(raiz, 'arte/generado/chatgpt/modelos/previews')
dest = os.path.join(raiz, 'launcher/renderer/img/criaturas')
os.makedirs(dest, exist_ok=True)
sal = []
for c in sorted(cat, key=lambda x: x['nombre']):
    vs = {k: v for k, v in c['variantes'].items() if os.path.exists(os.path.join(prev, 'criaturas_%s.webp' % v))}
    for v in vs.values():
        shutil.copyfile(os.path.join(prev, 'criaturas_%s.webp' % v), os.path.join(dest, 'criaturas_%s.webp' % v))
    sal.append({'id': c['id'], 'nombre': c['nombre'], 'tamano': c['tamano_dnd'], 'variantes': vs, 'animaciones': c['animaciones'], 'voladora': bool(c.get('voladora'))})
with open(os.path.join(raiz, 'launcher/renderer/datos/criaturas_paquete.json'), 'w', encoding='utf-8') as f:
    json.dump({'version': 1, 'nota': 'Criaturas 3D del paquete (GLB en el repo, se bajan bajo demanda).', 'criaturas': sal}, f, ensure_ascii=False, indent=1)
print(len(sal), 'criaturas')
