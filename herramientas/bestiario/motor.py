"""Motor de traducción de reglas del bestiario (inglés SRD 5.2 -> español).

Divide cada descripción en frases, extrae daños y números a marcadores, traduce las etiquetas
formulaicas ("Melee Attack Roll", "Hit:", "Failure:"...) con expresiones regulares y busca el
resto de la frase en el diccionario de frases (frases.py) por su clave normalizada.
"""
import re

CARS = {"Strength": "Fuerza", "Dexterity": "Destreza", "Constitution": "Constitución",
        "Intelligence": "Inteligencia", "Wisdom": "Sabiduría", "Charisma": "Carisma"}

DANOS = {"Acid": "de ácido", "Bludgeoning": "contundente", "Cold": "de frío", "Fire": "de fuego", "Force": "de fuerza",
         "Lightning": "de relámpago", "Necrotic": "necrótico", "Piercing": "perforante", "Poison": "de veneno",
         "Psychic": "psíquico", "Radiant": "radiante", "Slashing": "cortante", "Thunder": "de trueno"}

RE_DANO = re.compile(r"(\d+)(?: \(([^)]+)\))? (" + "|".join(DANOS) + r") damage")
RE_NUM = re.compile(r"(?<![A-Za-z\d])(?:\d+d\d+(?: ?[+-] ?\d+)?|\d+(?:/\d+)?)")


def _pies(s):
    return s


def normalizar(frase):
    """Devuelve (clave, items). Los daños y los números se sustituyen por {1}, {2}... en orden."""
    items = []

    def dano(m):
        dados = " (%s)" % m.group(2) if m.group(2) else ""
        items.append("%s%s de daño %s" % (m.group(1), dados, DANOS[m.group(3)]))
        return "{%d}" % len(items)

    t = RE_DANO.sub(dano, frase)

    def num(m):
        items.append(m.group(0))
        return "{%d}" % len(items)

    # No sustituir lo que ya es marcador.
    partes = re.split(r"(\{\d+\})", t)
    for i, p in enumerate(partes):
        if not re.fullmatch(r"\{\d+\}", p):
            partes[i] = RE_NUM.sub(num, p)
    # Reordenar la numeración para que siga el orden de aparición en la clave.
    t = "".join(partes)
    orden = re.findall(r"\{(\d+)\}", t)
    mapa = {}
    for o in orden:
        if o not in mapa:
            mapa[o] = len(mapa) + 1
    nuevos = [None] * len(items)
    for viejo, nuevo in mapa.items():
        nuevos[nuevo - 1] = items[int(viejo) - 1]
    t = re.sub(r"\{(\d+)\}", lambda m: "{%d}" % mapa[m.group(1)], t)
    return t, nuevos


def rellenar(plantilla, items):
    return re.sub(r"\{(\d+)\}", lambda m: items[int(m.group(1)) - 1], plantilla)


# Etiquetas formulaicas al principio de la frase (ya normalizada: números como marcadores).
ETIQUETAS = [
    (re.compile(r"^(Melee or Ranged|Melee|Ranged) Attack Roll: \+?(\{\d+\}), (.*?)( Hit:| Hit or Miss:|$)"), None),
]


def _tipo_ataque(t):
    return {"Melee": "Ataque cuerpo a cuerpo", "Ranged": "Ataque a distancia",
            "Melee or Ranged": "Ataque cuerpo a cuerpo o a distancia"}[t]


def _alcance(txt):
    txt = txt.strip().rstrip(".")
    txt = re.sub(r"reach (\{\d+\}) ft\.?", r"alcance \1 pies", txt)
    txt = re.sub(r"range (\{\d+\}) ft\.?", r"distancia \1 pies", txt)
    txt = txt.replace(" or ", " o ")
    return txt


RE_ATAQUE = re.compile(r"^(Melee or Ranged|Melee|Ranged) Attack Roll: ([+-]\{\d+\})(?: \(([^)]*)\))?, (.*?)(?= Hit|$)")
RE_SALV = re.compile(r"^(Strength|Dexterity|Constitution|Intelligence|Wisdom|Charisma) Saving Throw: DC (\{\d+\})(?:, |\.|$)")


def _clausulas(t, dic, faltan):
    t = t.strip().rstrip(".")
    t = re.sub(r"reach (\{\d+\}) (?:ft|feet)\.?", r"alcance \1 pies", t)
    t = re.sub(r"range (\{\d+\}) ft\.?", r"distancia \1 pies", t)
    t = t.replace(" or ", " o ")
    return t


ETQ_SIMPLES = [("Hit or Miss:", "Impacto o fallo:"), ("Hit:", "Impacto:"), ("Miss:", "Fallo:"),
               ("Failure or Success:", "Fallo o éxito:"), ("Failure:", "Fallo:"), ("Success:", "Éxito:")]


def separar_prefijo(clave, dic, faltan):
    """Quita la etiqueta inicial de la clave y devuelve (prefijo_es, resto)."""
    m = RE_ATAQUE.match(clave)
    if m:
        par = ""
        if m.group(3):
            k = "ATQ:" + m.group(3)
            if k in dic:
                par = " (" + dic[k] + ")"
            else:
                faltan[k] = faltan.get(k, 0) + 1
                par = " (" + m.group(3) + ")"
        pref = "%s: %s%s, %s." % (_tipo_ataque(m.group(1)), m.group(2), par, _clausulas(m.group(4), dic, faltan))
        return pref, clave[m.end():].strip()
    m = RE_SALV.match(clave)
    if m:
        pref = "Salvación de %s: CD %s" % (CARS[m.group(1)], m.group(2))
        continua = clave[m.end() - 2:m.end()] == ", "
        return pref + ("," if continua else "."), clave[m.end():].strip()
    for en, es in ETQ_SIMPLES:
        if clave.startswith(en):
            return es, clave[len(en):].strip()
    return "", clave


def frases(texto):
    """Divide en frases conservando las etiquetas con su contenido."""
    # Marca "Hit:" etc. como principio de frase.
    t = re.sub(r"\s+", " ", texto.strip())
    partes = re.split(r"(?<=[.!?])\s+(?=[A-Z\"“{(])", t)
    return partes


def traducir(texto, dic, faltan):
    salida = []
    for fr in frases(texto):
        clave, items = normalizar(fr)
        pref, resto = separar_prefijo(clave, dic, faltan)
        if resto == "":
            es = pref
        elif resto in dic:
            es = (pref + " " if pref else "") + dic[resto]
        elif clave in dic:
            es = dic[clave]
        else:
            faltan[resto] = faltan.get(resto, 0) + 1
            es = (pref + " " if pref else "") + resto
        salida.append(rellenar(es, items))
    return " ".join(salida)
