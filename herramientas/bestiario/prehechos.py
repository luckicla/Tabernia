#!/usr/bin/env python3
"""Genera juego/datos/enemigos_prehechos.json (y su copia para el launcher) con ~30 enemigos listos del bestiario.
Uso: python3 -I herramientas/bestiario/prehechos.py
Cada enemigo es una criatura del bestiario (mismo formato que Bestiario.criatura()) más: modelo (res:// o ""),
modelo_paquete (id real de su criatura 3D en el paquete de ChatGPT, p. ej. trasgo_v1; sale de juego/datos/criaturas_modelos.json), modelo_exacto, imagen ("" hasta que Armen genere una) y escala."""
import json, os
raiz = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..')
bes = json.load(open(os.path.join(raiz, 'juego/datos/bestiario.json'), encoding='utf-8'))
por_id = {c['id']: c for c in bes['criaturas']}
ids = ['kobold-warrior', 'goblin-warrior', 'goblin-boss', 'rat', 'giant-rat', 'skeleton', 'zombie', 'wolf', 'bandit', 'cultist', 'guard',
       'hobgoblin-warrior', 'bugbear-warrior', 'gnoll-warrior', 'dire-wolf', 'giant-spider', 'ghoul', 'bandit-captain', 'brown-bear', 'mimic',
       'ogre', 'owlbear', 'wight', 'gelatinous-cube', 'mage', 'harpy', 'troll', 'wyvern', 'vampire-spawn', 'young-red-dragon']
ESC = {'Menudo': 0.5, 'Pequeño': 0.8, 'Mediano': 1.0, 'Grande': 1.6, 'Enorme': 2.6, 'Gargantuesco': 4.0}
MODELOS = {}
rel = json.load(open(os.path.join(raiz, 'juego/datos/criaturas_modelos.json'), encoding='utf-8'))['criaturas']
sal = []
for i in ids:
    c = dict(por_id[i])
    c['modelo'] = MODELOS.get(i, '')
    m = rel.get(i)
    c['modelo_paquete'] = '%s_v%d' % (m['modelo'], m['variante']) if m else ''
    c['modelo_exacto'] = bool(m and m.get('exacto'))
    c['imagen'] = ''
    c['escala'] = ESC.get(c['tamano'], 1.0)
    c['origen'] = 'prehecho'
    sal.append(c)
doc = {'version': 1, 'fuente': bes['fuente'], 'nota': 'Modelo: modelo_paquete es el id del modelo animado (Recursos.tiene_modelo); sin él, ficha con imagen o standee.', 'enemigos': sal}
for ruta in ['juego/datos/enemigos_prehechos.json', 'launcher/renderer/datos/enemigos_prehechos.json']:
    with open(os.path.join(raiz, ruta), 'w', encoding='utf-8') as f:
        json.dump(doc, f, ensure_ascii=False, indent=1)
print(len(sal), 'enemigos')
