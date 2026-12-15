"""Genera juego/datos/bestiario.json a partir de los monstruos del SRD 5.2 (CC BY 4.0) del repo
5e-bits/5e-database (src/2024/en/5e-SRD-Monsters.json).

Uso:  git clone --depth 1 https://github.com/5e-bits/5e-database /tmp/5e-database
      python3 -I herramientas/bestiario/generar.py /tmp/5e-database juego/datos/bestiario.json

Los nombres, tipos, tamaños, alineamientos, nombres de acciones y rasgos y los términos de reglas se
traducen para las 341 criaturas. Las descripciones largas se traducen para las criaturas de LISTA_ES
(las más comunes) y llevan "es": true; el resto conserva la descripción en inglés con "es": false.
"""
import importlib.util
import json
import os
import re
import sys

AQUI = os.path.dirname(os.path.abspath(__file__))


def cargar(nombre):
    spec = importlib.util.spec_from_file_location(nombre, os.path.join(AQUI, nombre + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


motor = cargar("motor")
dic = cargar("diccionario")
frases = cargar("frases")
conj = cargar("conjuros")
FRASES = dict(frases.FRASES)
FRASES.update(frases.ATQ)

LISTA_ES = """goblin-warrior goblin-minion goblin-boss hobgoblin-warrior hobgoblin-captain kobold-warrior bandit
bandit-captain guard guard-captain commoner noble cultist cultist-fanatic scout spy tough tough-boss knight mage
archmage priest priest-acolyte warrior-veteran warrior-infantry gladiator assassin berserker druid pirate
pirate-captain skeleton zombie ogre-zombie ghoul ghast wight wraith specter shadow ghost vampire-spawn mummy ogre
troll gnoll-warrior bugbear-warrior bugbear-stalker owlbear giant-spider wolf dire-wolf worg brown-bear black-bear
boar giant-rat rat lion tiger crocodile giant-eagle mimic gelatinous-cube minotaur-skeleton warhorse-skeleton
harpy basilisk imp quasit dretch lemure hell-hound young-red-dragon young-blue-dragon young-green-dragon
young-black-dragon young-white-dragon wyvern manticore gargoyle ape bat panther""".split()

SECCIONES = [("special_abilities", "rasgos"), ("actions", "acciones"), ("bonus_actions", "acciones_adicionales"),
             ("reactions", "reacciones"), ("legendary_actions", "acciones_legendarias")]

NUMEROS = {"one": "uno", "two": "dos", "three": "tres", "four": "cuatro", "five": "cinco", "six": "seis"}
FORMAS = {"boar": "jabalí", "wolf": "lobo", "bear": "oso", "rat": "rata", "tiger": "tigre"}


EQUIPO = {"Battleaxe": "Hacha de batalla", "Breastplate": "Coraza", "Chain Mail": "Cota de mallas", "Chain Shirt": "Camisa de mallas",
          "Club": "Garrote", "Component Pouch": "Bolsa de componentes", "Daggers": "Dagas", "Greataxe": "Hacha grande",
          "Greatclub": "Gran garrote", "Greatsword": "Mandoble", "Half Plate Armor": "Semiplacas", "Hand Crossbow": "Ballesta de mano",
          "Handaxes": "Hachas de mano", "Heavy Crossbow": "Ballesta pesada", "Hide Armor": "Armadura de pieles",
          "Holy Symbol": "Símbolo sagrado", "Javelins": "Jabalinas", "Leather Armor": "Armadura de cuero",
          "Light Crossbow": "Ballesta ligera", "Light Hammers": "Martillos ligeros", "Longbow": "Arco largo", "Longsword": "Espada larga",
          "Mace": "Maza", "Morningstar": "Lucero del alba", "Pike": "Pica", "Pistol": "Pistola", "Plate Armor": "Armadura de placas",
          "Rapier": "Estoque", "Scimitar": "Cimitarra", "Shield": "Escudo", "Shortbow": "Arco corto", "Shortsword": "Espada corta",
          "Sickle": "Hoz", "Spear": "Lanza", "Spears": "Lanzas", "Splint Armor": "Armadura de bandas",
          "Studded Leather Armor": "Armadura de cuero tachonado", "Thieves' Tools": "Herramientas de ladrón", "Wand": "Varita",
          "Warhammer": "Martillo de guerra"}


def equipo(t):
    return ", ".join(re.sub(r"^(.*?)( \(\d+\))?$", lambda m: EQUIPO.get(m.group(1), m.group(1)) + (m.group(2) or ""), x)
                     for x in t.split(", "))


def vd_texto(v):
    return {0.125: "1/8", 0.25: "1/4", 0.5: "1/2"}.get(v, str(int(v)) if float(v).is_integer() else str(v))


def lista_danos(lst):
    res = []
    for x in lst:
        k = str(x).lower()
        if k in dic.DANOS:
            res.append(dic.DANOS[k])
        elif k.startswith("damage type chosen"):
            res.append("el tipo de daño elegido en el rasgo Origen dracónico")
        elif k.startswith("piercing damage from weapons"):
            res.append("daño perforante de armas empuñadas por criaturas bajo el efecto del conjuro Bendición")
        else:
            res.append(str(x))
    return res


def lista_estados(lst):
    res = []
    for x in lst:
        n = dic.ESTADOS.get(x["index"], x["name"].lower())
        nota = x.get("note")
        if nota:
            nota = nota.replace("with Mind Blank", "con Mente en blanco").replace(
                "except from its vampire master", "excepto de su amo vampiro")
            n += " (%s)" % nota
        res.append(n)
    return res


def velocidad(sp):
    partes = []
    for k, pref in dic.VELOCIDADES.items():
        if k in sp:
            v = str(sp[k]).replace(" ft.", " pies").replace("ft.", "pies")
            if k == "fly" and sp.get("hover"):
                v += " (flota)"
            partes.append(pref + v)
    return ", ".join(partes)


def sentidos(se):
    partes = []
    for k, n in dic.SENTIDOS.items():
        if k in se:
            partes.append("%s %s" % (n, str(se[k]).replace(" ft.", " pies")))
    partes.append("Percepción pasiva %d" % se.get("passive_perception", 10))
    return ", ".join(partes)


def idiomas(t):
    if t == "None":
        return "Ninguno"
    if t == "All":
        return "Todos"
    s = t
    s = re.sub(r"\(can’t speak in (\w+) form\)", lambda m: "(no puede hablar en forma de %s)" % FORMAS.get(m.group(1), m.group(1)), s)
    s = s.replace("(doesn’t allow the receiving creature to respond telepathically)",
                  "(no permite que la criatura receptora responda telepáticamente)")
    s = s.replace("(works only with creatures that understand Abyssal)", "(solo funciona con criaturas que entienden el abisal)")
    s = s.replace("Understands commands given in any language but can’t speak", "Entiende las órdenes dadas en cualquier idioma, pero no puede hablar")
    s = s.replace("but can’t speak them", "pero no puede hablarlos").replace("but can’t speak", "pero no puede hablar")
    s = s.replace("Understands", "Entiende").replace("telepathy", "telepatía").replace(" ft.", " pies")
    s = re.sub(r"plus (\w+) other languages?", lambda m: "más %s %s adicional%s" % (
        NUMEROS.get(m.group(1), m.group(1)), "idioma" if m.group(1) == "one" else "idiomas", "" if m.group(1) == "one" else "es"), s)
    s = s.replace("idioma adicional", "idioma adicional")
    for en in sorted(dic.IDIOMAS, key=len, reverse=True):
        s = s.replace(en, dic.IDIOMAS[en])
    s = re.sub(r"\band\b", "y", s)
    return s


def uso_texto(u):
    if not u:
        return ""
    t = u.get("type")
    if t == "per day":
        n = u.get("times", 1)
        if u.get("times_in_lair"):
            return "%d/día, o %d/día en guarida" % (n, u["times_in_lair"])
        return "%d/día" % n
    if t == "recharge on roll":
        m = u.get("min_value", 5)
        return "Recarga %s" % ("6" if m == 6 else "%d-6" % m)
    if t == "recharge after rest":
        return "Recarga tras un descanso corto o largo"
    return ""


def nombre_entrada(en, usage, es):
    m = re.match(r"^(.*?)\s*\((.*)\)\s*$", en)
    base, par = (m.group(1), m.group(2)) if m else (en, "")
    n = dic.ACCIONES.get(base, base)
    extras = []
    if par:
        extras.append(dic.PARENTESIS.get(par, par))
    u = uso_texto(usage)
    if u:
        extras.append(u)
    if extras:
        n += " (%s)" % "; ".join(extras)
    return n


def lista_conjuros(sp, es):
    grupos = {}
    for s in sp.get("spells", []):
        u = s.get("usage") or {}
        if u.get("type") == "at will":
            clave = "A voluntad"
        elif u.get("type") == "per day":
            clave = "%d/día cada uno" % u.get("times", 1)
        else:
            clave = "Conjuros"
        nombre = conj.CONJUROS.get(s["name"], s["name"]) if es else s["name"]
        if s.get("notes"):
            nombre += " (%s)" % (conj.NOTAS.get(s["notes"], s["notes"]) if es else s["notes"])
        grupos.setdefault(clave, []).append(nombre)
    orden = ["A voluntad", "Conjuros"] + sorted((k for k in grupos if "/día" in k), reverse=True)
    return "\n".join("%s: %s." % (k, ", ".join(grupos[k])) for k in orden if k in grupos)


def entrada(e, es, faltan):
    desc = e.get("desc", "")
    if es:
        desc = motor.traducir(desc, FRASES, faltan)
    sp = e.get("spellcasting")
    if sp and any((s.get("usage") or {}).get("type") for s in sp.get("spells", [])):
        desc += "\n" + lista_conjuros(sp, es)
    return {"nombre": nombre_entrada(e["name"], e.get("usage"), es), "desc": desc}


def criatura(m, faltan):
    es = m["index"] in LISTA_ES
    nombre = dic.nombre_criatura(m["name"])
    sal = {}
    habil = {}
    for p in m.get("proficiencies", []):
        n = p["proficiency"]["name"]
        if n.startswith("Saving Throw: "):
            sal[dic.CARS_CLAVE[n.split(": ")[1]]] = p["value"]
        elif n.startswith("Skill: "):
            habil[dic.HABILIDADES.get(n[7:], n[7:])] = p["value"]
    r = {
        "id": m["index"], "nombre": nombre, "nombre_en": m["name"], "es": es,
        "tamano": dic.TAMANOS[m["size"]], "tipo": dic.TIPOS[m["type"]], "tipo_clave": m["type"],
        "alineamiento": dic.ALINEAMIENTOS[m["alignment"]],
        "ca": m["armor_class"][0]["value"], "pg": m["hit_points"], "dados_pg": m.get("hit_points_roll", m.get("hit_dice", "")),
        "velocidad": velocidad(m["speed"]),
        "car": {"fue": m["strength"], "des": m["dexterity"], "con": m["constitution"],
                "int": m["intelligence"], "sab": m["wisdom"], "car": m["charisma"]},
        "salvaciones": sal, "habilidades": habil,
        "resistencias": lista_danos(m["damage_resistances"]), "vulnerabilidades": lista_danos(m["damage_vulnerabilities"]),
        "inmunidades": lista_danos(m["damage_immunities"]), "inmunidades_estado": lista_estados(m["condition_immunities"]),
        "sentidos": sentidos(m["senses"]), "idiomas": idiomas(m["languages"]),
        "vd": vd_texto(m["challenge_rating"]), "vd_num": m["challenge_rating"], "px": m["xp"],
        "bon_comp": m.get("proficiency_bonus", 2),
    }
    if m.get("xp_in_lair"):
        r["px_guarida"] = m["xp_in_lair"]
    if m.get("gear"):
        r["equipo"] = equipo(m["gear"])
    for src, dst in SECCIONES:
        r[dst] = [entrada(e, es, faltan) for e in m.get(src, [])]
    if r["acciones_legendarias"]:
        r["usos_legendarias"] = 3
    return r


def main():
    base = sys.argv[1] if len(sys.argv) > 1 else "/tmp/5e-database"
    salida = sys.argv[2] if len(sys.argv) > 2 else "juego/datos/bestiario.json"
    ruta = os.path.join(base, "src", "2024", "en", "5e-SRD-Monsters.json")
    with open(ruta, encoding="utf-8") as f:
        datos = json.load(f)
    faltan = {}
    res = [criatura(m, faltan) for m in datos]
    ids = {c["id"] for c in res}
    sin = [i for i in LISTA_ES if i not in ids]
    if sin:
        print("AVISO: ids de LISTA_ES que no existen:", sin)
    if faltan:
        print("AVISO: frases sin traducir:")
        for k, v in sorted(faltan.items()):
            print("  ", v, "|", k)
    res.sort(key=lambda c: c["nombre"].lower())
    doc = {"version": 1, "fuente": "SRD 5.2 (CC BY 4.0), traducido por Tabernia", "criaturas": res}
    with open(salida, "w", encoding="utf-8") as f:
        json.dump(doc, f, ensure_ascii=False, separators=(",", ":"))
    print("%d criaturas, %d con descripciones en español -> %s" % (len(res), sum(c["es"] for c in res), salida))


if __name__ == "__main__":
    main()
