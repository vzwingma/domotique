"""Cartographie lisible du réseau Zigbee (deCONZ), regroupée par pièce, avec libellés Domoticz.

Option --format fragment : seul <sortie>.html, fragment pour une page Custom Domoticz.
Sorties (aucune clé API, aucun identifiant Zigbee) :
  - <sortie>.mmd  : diagramme Mermaid (lisible dans GitHub)
  - <sortie>.html : page autonome (aucun CDN), thème sombre, responsive, filtre « problèmes seulement »

Mode hors ligne (exports JSON de /sensors et /lights) :
  python3 zigbee_map.py --sensors sensors.json --lights lights.json [--inventaire global_data.lua] [--sortie zigbee-map]
Mode en ligne (lecture seule, GET) : variables DECONZ_HOST (ex. http://192.168.1.10), DECONZ_PORT (9102),
  DECONZ_KEY ; mêmes options, sans --sensors/--lights.

L'inventaire (libellé et pièce par uniqueid) est lu dans global_data.lua : ZIGBEE_DEVICES et
ZIGBEE_LUMIERES_MURALES. Les règles d'état reprennent celles de Zigbee_health.lua (mêmes seuils).
La topologie (liens, LQI) n'est pas exposée par deCONZ : la carte est regroupée par pièce.
"""
import argparse
import html
import json
import os
import re
import sys
import time
import urllib.request
from datetime import datetime, timezone

SEUIL_BATTERIE = 20
SEUIL_MUET_PERIODIQUE = 24 * 60
SEUIL_MUET_EVENEMENT = 7 * 24 * 60
SEUIL_LUMIERE_COUPEE = 24 * 60
PERIODIQUES = {"ZHATemperature", "ZHAHumidity", "ZHAPressure"}
IGNORES = {"Daylight", "CLIPDaylightOffset", "Configuration tool"}
SANS_PIECE = "Non classé"
SEUIL_LQI_FAIBLE = 100          # un lien dont le meilleur sens est sous ce seuil est « faible » (warning)
OUI_DRESDEN = "00:21:2e"       # préfixe IEEE des ConBee/RaspBee : identifie le coordinateur

# Ordre de gravité (le pire état d'un appareil physique l'emporte)
GRAVITE = {"ok": 0, "inconnu": 1, "warn": 2, "bad": 3}
LIBELLE_ETAT = {"ok": "OK", "warn": "Attention", "bad": "Problème", "inconnu": "Coupée au mur"}


# ---------------------------------------------------------------- entrées
def lire_inventaire(chemin):
    """(inventaire {uniqueid: {label, room, ignore}}, murales {uniqueid}) lu dans global_data.lua."""
    inventaire, murales = {}, set()
    if not chemin or not os.path.exists(chemin):
        return inventaire, murales
    with open(chemin, encoding="utf-8") as f:
        texte = f.read()
    for uid, corps in re.findall(r'\["([^"]+)"\]\s*=\s*\{([^}]*)\}', texte):
        label = re.search(r'label\s*=\s*"([^"]*)"', corps)
        room = re.search(r'room\s*=\s*"([^"]*)"', corps)
        if label:
            inventaire[uid] = {"label": label.group(1), "room": room.group(1) if room else "",
                               "ignore": "ignore" in corps and "true" in corps}
    bloc = re.search(r"ZIGBEE_LUMIERES_MURALES\s*=\s*\{(.*?)\n\s*\}", texte, re.S)
    if bloc:
        murales = set(re.findall(r'\["([^"]+)"\]\s*=\s*true', bloc.group(1)))
    return inventaire, murales


def appeler(ressource):
    hote = os.environ.get("DECONZ_HOST")
    cle = os.environ.get("DECONZ_KEY")
    if not hote or not cle:
        sys.exit("DECONZ_HOST et DECONZ_KEY requis en mode en ligne (ou --sensors/--lights)")
    port = os.environ.get("DECONZ_PORT", "9102")
    with urllib.request.urlopen(f"{hote.rstrip('/')}:{port}/api/{cle}/{ressource}", timeout=15) as rep:
        return json.load(rep)


def eui_de(uniqueid):
    """Adresse IEEE d'un uniqueid deCONZ (« 00:17:88:01:09:ad:6a:62-0b » -> « 00:17:88:01:09:ad:6a:62 »)."""
    return uniqueid.split("-")[0].lower()


def lire_json(chemin):
    with open(chemin, encoding="utf-8") as f:
        return json.load(f)


def minutes_depuis(lastseen, maintenant):
    """Minutes écoulées depuis un horodatage deCONZ UTC (« 2026-12-11T14:43Z »), ou None."""
    if not isinstance(lastseen, str):
        return None
    m = re.match(r"^(\d+)-(\d+)-(\d+)T(\d+):(\d+)", lastseen)
    if not m:
        return None
    vu = datetime(*(int(x) for x in m.groups()), tzinfo=timezone.utc)
    return int((maintenant - vu).total_seconds() // 60)


def duree(minutes):
    if minutes < 120:
        return f"{minutes} min"
    if minutes < 48 * 60:
        return f"{minutes // 60} h"
    return f"{minutes // 1440} j"


# ---------------------------------------------------------------- modèle
def evaluer(entry, est_lumiere, murale, maintenant):
    """(état, [anomalies], batterie|None, minutes|None) d'une entrée deCONZ."""
    etat_src = entry.get("state", {}) if est_lumiere else entry.get("config", {})
    minutes = minutes_depuis(entry.get("lastseen"), maintenant)
    anomalies, etat = [], "ok"
    if etat_src.get("reachable") is False:
        if murale:
            etat = "inconnu"
        elif est_lumiere:
            if minutes is not None and minutes > SEUIL_LUMIERE_COUPEE:
                anomalies.append(f"hors réseau depuis {duree(minutes)}")
        else:
            anomalies.append("injoignable" + (f" (vu il y a {duree(minutes)})" if minutes is not None else ""))
    elif not est_lumiere and minutes is not None:
        seuil = SEUIL_MUET_PERIODIQUE if entry.get("type") in PERIODIQUES else SEUIL_MUET_EVENEMENT
        if minutes > seuil:
            anomalies.append(f"muet depuis {duree(minutes)}")
    batterie = entry.get("config", {}).get("battery")
    batterie = batterie if isinstance(batterie, (int, float)) else None
    if batterie is not None and batterie < SEUIL_BATTERIE:
        anomalies.append(f"batterie {batterie} %")
    if anomalies:
        etat = "bad" if any(not a.startswith("batterie") for a in anomalies) else "warn"
    return etat, anomalies, batterie, minutes


def construire(sensors, lights, inventaire, murales, maintenant):
    """Liste de pièces [{nom, appareils:[{label, role, etat, anomalies, batterie, vu}]}] triée."""
    appareils = {}
    for est_lumiere, source in ((False, sensors), (True, lights)):
        for entry in source.values():
            if not isinstance(entry, dict) or entry.get("type") in IGNORES:
                continue
            uid = entry.get("uniqueid", "")
            connu = inventaire.get(uid)
            if connu and connu.get("ignore"):
                continue
            label = connu["label"] if connu else f"{entry.get('name', '?')} (hors inventaire)"
            piece = (connu or {}).get("room") or SANS_PIECE
            etat, anomalies, batterie, minutes = evaluer(entry, est_lumiere, uid in murales, maintenant)
            a = appareils.setdefault(label, {"label": label, "piece": piece, "etat": "ok", "anomalies": [],
                                             "batterie": None, "vu": None, "role": "capteur",
                                             "euis": set()})
            a["euis"].add(eui_de(uid))
            if est_lumiere:
                a["role"] = "routeur"
            elif batterie is None and a["role"] == "capteur" and entry.get("type", "").startswith("ZHAOpen"):
                a["role"] = "contact"
            if GRAVITE[etat] > GRAVITE[a["etat"]]:
                a["etat"] = etat
            for texte in anomalies:
                if texte not in a["anomalies"]:
                    a["anomalies"].append(texte)
            if batterie is not None:
                a["batterie"] = batterie if a["batterie"] is None else min(a["batterie"], batterie)
            if minutes is not None:
                a["vu"] = minutes if a["vu"] is None else min(a["vu"], minutes)
    pieces = {}
    for a in appareils.values():
        pieces.setdefault(a["piece"], []).append(a)
    resultat = []
    for nom in sorted(pieces, key=lambda n: (n == SANS_PIECE, n)):
        resultat.append({"nom": nom, "appareils": sorted(pieces[nom], key=lambda x: x["label"])})
    return resultat


def etiquette(a):
    """Texte court (signal non coloré) : « batterie 78 % », « muet depuis 3 j », « vu il y a 2 min »."""
    if a["anomalies"]:
        return " · ".join(a["anomalies"])
    if a["etat"] == "inconnu":
        return "hors réseau, normal (interrupteur mural)"
    parts = []
    if a["batterie"] is not None:
        parts.append(f"batterie {a['batterie']} %")
    if a["vu"] is not None:
        parts.append(f"vu il y a {duree(a['vu'])}")
    return " · ".join(parts) or "OK"


# ---------------------------------------------------------------- Mermaid
def vers_mermaid(pieces, horodatage):
    def esc(t):
        return t.replace('"', "'")
    lignes = [
        f"%% Réseau Zigbee par pièce, généré le {horodatage}",
        "flowchart TB",
        "  classDef ok fill:#1b5e20,stroke:#66bb6a,color:#fff",
        "  classDef warn fill:#e65100,stroke:#ffb74d,color:#fff",
        "  classDef bad fill:#b71c1c,stroke:#ef9a9a,color:#fff",
        "  classDef inconnu fill:#424242,stroke:#bdbdbd,color:#fff",
        "  classDef coord fill:#0d47a1,stroke:#90caf9,color:#fff",
        '  C{{"ConBee III<br/>coordinateur"}}:::coord',
    ]
    n = 0
    for i, piece in enumerate(pieces):
        lignes.append(f'  subgraph P{i}["{esc(piece["nom"])}"]')
        for a in piece["appareils"]:
            n += 1
            texte = f'"{esc(a["label"])}<br/>{esc(etiquette(a))}"'
            if a["role"] == "routeur":
                forme = f"{{{{{texte}}}}}"
            else:
                forme = f"([{texte}])" if a["role"] == "capteur" else f"[{texte}]"
            lignes.append(f"    N{n}{forme}:::{a['etat']}")
        lignes.append("  end")
        lignes.append(f"  C --- P{i}")
    return "\n".join(lignes) + "\n"


# ---------------------------------------------------------------- HTML
CSS = """
.zmap{color:#e0e0e0;font:15px/1.4 system-ui,sans-serif;padding:12px}.zmap *{box-sizing:border-box}
.zmap h1{font-size:1.2rem;margin:0 0 4px;color:#e0e0e0}.zmap .meta{color:#9e9e9e;font-size:.8rem;margin-bottom:10px}
.zmap .barre{display:flex;flex-wrap:wrap;gap:8px 14px;align-items:center;margin-bottom:12px}
.zmap .leg{display:flex;align-items:center;gap:6px;font-size:.85rem}
.zmap .pt{width:12px;height:12px;border-radius:50%;display:inline-block}
.zmap .ok{--c:#66bb6a}.zmap .warn{--c:#ffb74d}.zmap .bad{--c:#ef5350}.zmap .inconnu{--c:#9e9e9e}
.zmap .pt{background:var(--c)}
.zmap button{background:#2a2a2a;color:#e0e0e0;border:1px solid #555;border-radius:6px;padding:6px 10px;font:inherit;cursor:pointer}
.zmap button[aria-pressed=true]{border-color:#ffb74d;color:#ffb74d}
.zmap .coord{background:#0d47a1;border-radius:8px;padding:8px 12px;margin-bottom:12px;display:inline-block}
.zmap .grille{display:grid;grid-template-columns:repeat(auto-fill,minmax(260px,1fr));gap:12px}
.zmap .piece{background:#1e1e1e;border-radius:8px;padding:10px}
.zmap .piece h2{font-size:1rem;margin:0 0 8px;color:#e0e0e0}
.zmap .app{border-left:5px solid var(--c);background:#262626;border-radius:4px;padding:6px 8px;margin-bottom:6px}
.zmap .app b{display:block}.zmap .app span{font-size:.85rem;color:#bdbdbd}
.zmap .routeur{border-radius:4px 14px 4px 14px}.zmap .capteur{border-radius:14px}
.zmap .cache{display:none}
"""
CSS_PAGE = "html{color-scheme:dark}body{margin:0;background:#121212}"

JS = """
(function(){
var r=document.querySelector('.zmap');
var b=r.querySelector('#zfiltre');
b.addEventListener('click',function(){
  var on=b.getAttribute('aria-pressed')!=='true';
  b.setAttribute('aria-pressed',on);
  r.querySelectorAll('.app.ok,.app.inconnu').forEach(function(e){e.classList.toggle('cache',on)});
  r.querySelectorAll('.piece').forEach(function(p){
    p.classList.toggle('cache',on&&!p.querySelector('.app:not(.cache)'))});
});
var m=r.querySelector('#zmaj');
if(m){m.addEventListener('click',function(){
  m.disabled=true;m.textContent='Mise à jour…';
  fetch('json.htm?type=command&param=customevent&event=Zigbee%20Map%20Refresh',{credentials:'same-origin'})
    .then(function(){setTimeout(function(){location.reload()},8000)})
    .catch(function(){m.textContent='Échec';m.disabled=false});
});}
})();
"""


def vers_html(pieces, horodatage, fragment=False):
    """Page autonome (fragment=False) ou fragment pour une page Custom Domoticz (fragment=True :
    pas de document, styles préfixés .zmap, bouton « Actualiser » via l'API customevent)."""
    e = html.escape
    tous = [a for p in pieces for a in p["appareils"]]
    nb_pb = sum(1 for a in tous if a["etat"] in ("warn", "bad"))
    corps = []
    for p in pieces:
        cartes = "".join(
            f'<div class="app {a["etat"]} {a["role"]}"><b>{e(a["label"])}</b>'
            f'<span>{e(LIBELLE_ETAT[a["etat"]])} · {e(etiquette(a))}</span></div>' for a in p["appareils"])
        corps.append(f'<section class="piece"><h2>{e(p["nom"])}</h2>{cartes}</section>')
    legende = "".join(f'<span class="leg {k}"><i class="pt"></i>{e(v)}</span>' for k, v in LIBELLE_ETAT.items())
    maj = '<button id="zmaj">Actualiser</button>' if fragment else ""
    contenu = (
        '<div class="zmap"><h1>Réseau Zigbee</h1>'
        f'<div class="meta">Généré le {e(horodatage)} · {len(tous)} appareils · {nb_pb} à vérifier</div>'
        f'<div class="barre">{legende}<span class="leg">forme : angles droits = routeur (alimenté), bords arrondis = capteur sur batterie</span><button id="zfiltre" aria-pressed="false">Problèmes seulement</button>{maj}</div>'
        '<div class="coord">ConBee III · coordinateur</div>'
        f'<div class="grille">{"".join(corps)}</div></div>'
        f"<style>{CSS}</style><script>{JS}</script>"
    )
    if fragment:
        return contenu + "\n"
    return (
        '<!DOCTYPE html><html lang="fr"><head><meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width,initial-scale=1">'
        f"<title>Réseau Zigbee</title><style>{CSS_PAGE}</style></head><body>{contenu}</body></html>\n"
    )



# ---------------------------------------------------------------- topologie (GET /topology)
def liens_depuis(json_topologie):
    """Liste de liens {source, target, lqi, relation} valides, adresses en minuscules."""
    liens = []
    for l in (json_topologie or {}).get("links", []):
        try:
            liens.append({"source": l["source"].lower(), "target": l["target"].lower(),
                          "lqi": int(l["lqi"]), "relation": l.get("relation", "sibling")})
        except (KeyError, ValueError, TypeError, AttributeError):
            continue
    return liens


def construire_graphe(pieces, liens):
    """Noeuds et arêtes du maillage, sans adresse IEEE.

    Noeud = appareil physique (libellé Domoticz) ; le coordinateur est reconnu par le préfixe IEEE dresden.
    Une arête = une paire de noeuds ; lqi = meilleur sens connu (lqi_ab / lqi_ba gardent les deux sens),
    parent -> enfant pour les liens `child`, `faible` si le meilleur sens est sous SEUIL_LQI_FAIBLE.
    """
    noeuds, par_eui = {}, {}
    for p in pieces:
        for a in p["appareils"]:
            noeuds[a["label"]] = {"id": a["label"], "label": a["label"], "piece": p["nom"], "etat": a["etat"],
                                  "role": a["role"], "texte": etiquette(a), "observe": False}
            for e in a["euis"]:
                par_eui[e] = a["label"]
    coordinateur = None
    inconnus = 0

    def noeud_de(eui):
        nonlocal coordinateur, inconnus
        if eui in par_eui:
            return par_eui[eui]
        if eui.startswith(OUI_DRESDEN) and coordinateur is None:
            coordinateur = "ConBee III"
            noeuds[coordinateur] = {"id": coordinateur, "label": "ConBee III", "piece": None, "etat": "ok",
                                    "role": "coordinateur", "texte": "coordinateur", "observe": True}
            par_eui[eui] = coordinateur
            return coordinateur
        inconnus += 1
        nom = f"Appareil inconnu {inconnus}"
        noeuds[nom] = {"id": nom, "label": nom, "piece": SANS_PIECE, "etat": "inconnu", "role": "capteur",
                       "texte": "hors inventaire", "observe": True}
        par_eui[eui] = nom
        return nom

    paires = {}
    for l in liens:
        a, b = noeud_de(l["source"]), noeud_de(l["target"])
        if a == b:
            continue
        noeuds[a]["observe"] = noeuds[b]["observe"] = True
        cle = tuple(sorted((a, b)))
        p = paires.setdefault(cle, {"a": cle[0], "b": cle[1], "lqi_ab": None, "lqi_ba": None, "parent": None})
        sens = "lqi_ab" if a == cle[0] else "lqi_ba"
        p[sens] = max(p[sens] or 0, l["lqi"])
        if l["relation"] == "child":
            p["parent"] = a
    aretes = []
    for p in paires.values():
        connus = [v for v in (p["lqi_ab"], p["lqi_ba"]) if v is not None]
        p["lqi"] = max(connus)
        p["faible"] = p["lqi"] < SEUIL_LQI_FAIBLE
        aretes.append(p)
    aretes.sort(key=lambda x: (x["a"], x["b"]))
    return noeuds, aretes


def meilleur_lien(noeuds, aretes):
    """{noeud: meilleur LQI} sur les noeuds observés (base du warning « noeud mal connecté »)."""
    meilleur = {}
    for ar in aretes:
        for n in (ar["a"], ar["b"]):
            meilleur[n] = max(meilleur.get(n, 0), ar["lqi"])
    return meilleur


COULEUR_ETAT = {"ok": "#66bb6a", "warn": "#ffb74d", "bad": "#ef5350", "inconnu": "#9e9e9e"}
LARGEUR_NOEUD, HAUTEUR_NOEUD, COLONNES = 270, 44, 4


def disposer(noeuds):
    """Positions {noeud: (cx, cy)}, cadres de pièces [(nom, x, y, l, h)], dimensions (L, H)."""
    marge, ecart, haut_titre = 16, 16, 30
    larg_piece = LARGEUR_NOEUD + 2 * 12
    largeur = COLONNES * larg_piece + (COLONNES + 1) * ecart
    positions, cadres = {}, []
    y0 = marge
    if "ConBee III" in noeuds:
        positions["ConBee III"] = (largeur / 2, y0 + HAUTEUR_NOEUD / 2)
        y0 += HAUTEUR_NOEUD + 2 * ecart
    par_piece = {}
    for n in noeuds.values():
        if n["piece"] is not None:
            par_piece.setdefault(n["piece"], []).append(n["id"])
    # plus grosses pièces d'abord : elles occupent la première rangée, les petites comblent dessous
    ordre = sorted(par_piece, key=lambda p: (p == SANS_PIECE, -len(par_piece[p]), p))
    hauteurs = [y0] * COLONNES
    for nom in ordre:
        # observés d'abord (routeurs avant capteurs), non observés en bas : moins de liens qui traversent la pièce
        ids = sorted(par_piece[nom], key=lambda i: (not noeuds[i]["observe"], noeuds[i]["role"] != "routeur", i))
        col = min(range(COLONNES), key=lambda c: hauteurs[c])
        x = ecart + col * (larg_piece + ecart)
        y = hauteurs[col]
        h = haut_titre + len(ids) * (HAUTEUR_NOEUD + 8) + 8
        for i, nid in enumerate(ids):
            positions[nid] = (x + larg_piece / 2, y + haut_titre + i * (HAUTEUR_NOEUD + 8) + HAUTEUR_NOEUD / 2)
        cadres.append((nom, x, y, larg_piece, h))
        hauteurs[col] = y + h + ecart
    return positions, cadres, (largeur, max(hauteurs) + marge)


def css_surbrillance(indices, aretes):
    """CSS pur (sans script) : toucher un appareil (focus) surligne ses liens et ses voisins, estompe le reste."""
    voisins = {i: {i} for i in indices.values()}
    for ar in aretes:
        ia, ib = indices[ar["a"]], indices[ar["b"]]
        voisins[ia].add(ib)
        voisins[ib].add(ia)
    regles = [
        ".zmaillage .n{cursor:pointer;outline:none}",
        ".zmaillage .n:focus rect{stroke-width:4}",
        ".zmaillage .lb:not(.faible){opacity:0}",
        ".zmaillage:has(.n:focus) .l{stroke-opacity:.06}",
        ".zmaillage:has(.n:focus) .n{opacity:.3}",
        ".zmaillage:has(.n:focus) .lb.faible{opacity:.15}",
    ]
    for i, vois in sorted(voisins.items()):
        f = f".zmaillage:has(#zn{i}:focus)"
        regles.append(f"{f} .e{i}{{stroke-opacity:1}}")
        regles.append(f"{f} .lb.e{i}{{opacity:1}}")
        regles.append(f"{f} :is({','.join(f'#zn{j}' for j in sorted(vois))}){{opacity:1}}")
    return "".join(regles)


def vers_svg(noeuds, aretes, horodatage):
    """SVG sans script : pièces en pointillé, liens épais = LQI élevé, orange = lien faible ;
    toucher un appareil surligne ses liens (CSS :focus / :has)."""
    e = html.escape
    positions, cadres, (largeur, hauteur) = disposer(noeuds)
    indices = {nid: i for i, nid in enumerate(sorted(positions))}
    out = [f'<svg class="zmaillage" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {largeur:.0f} {hauteur:.0f}" '
           f'width="100%" style="display:block;max-width:1300px;max-height:85vh;margin:0 auto" '
           f'role="img" aria-label="Maillage Zigbee"><style>{css_surbrillance(indices, aretes)}</style>']
    for nom, x, y, l, h in cadres:
        out.append(f'<rect x="{x:.0f}" y="{y:.0f}" width="{l:.0f}" height="{h:.0f}" rx="10" fill="none" '
                   f'stroke="#757575" stroke-width="1.5" stroke-dasharray="6 5"/>'
                   f'<text x="{x + 12:.0f}" y="{y + 20:.0f}" fill="#e0e0e0" font-size="14" font-weight="bold">{e(nom)}</text>')
    etiquettes = []
    for i, ar in enumerate(aretes):
        (x1, y1), (x2, y2) = positions[ar["a"]], positions[ar["b"]]
        classes = f'e{indices[ar["a"]]} e{indices[ar["b"]]}'
        couleur = "#ffb74d" if ar["faible"] else "#64b5f6"
        # hiérarchie visuelle : parent -> enfant (arbre) en trait épais ; voisins (maillage) en trait fin,
        # l'épaisseur suit le LQI dans chaque catégorie
        if ar["parent"]:
            epaisseur, opacite = 3 + ar["lqi"] / 255 * 2, 0.9
        else:
            epaisseur, opacite = 0.8 + ar["lqi"] / 255 * 1.7, 0.45
        if ar["faible"]:
            opacite = 1
        titre = f'{ar["a"]} / {ar["b"]} : LQI {ar["lqi_ab"] if ar["lqi_ab"] is not None else "?"} / ' \
                f'{ar["lqi_ba"] if ar["lqi_ba"] is not None else "?"}' + (" (parent → enfant)" if ar["parent"] else "")
        # courbe décalée (alternée) pour éviter que les liens se superposent
        mx, my = (x1 + x2) / 2, (y1 + y2) / 2
        dx, dy = x2 - x1, y2 - y1
        decal = 0.14 * (1 if i % 2 else -1)
        cx, cy = mx - dy * decal, my + dx * decal
        out.append(f'<path class="l {classes}" d="M{x1:.0f},{y1:.0f} Q{cx:.0f},{cy:.0f} {x2:.0f},{y2:.0f}" fill="none" '
                   f'stroke="{couleur}" stroke-width="{epaisseur:.1f}" stroke-opacity="{opacite}" stroke-linecap="round">'
                   f'<title>{e(titre)}</title></path>')
        # étiquette LQI au milieu de la courbe : toujours visible si lien faible, sinon à la sélection
        lx, ly = (x1 + 2 * cx + x2) / 4, (y1 + 2 * cy + y2) / 4
        etiquettes.append(f'<text class="lb {classes}{" faible" if ar["faible"] else ""}" x="{lx:.0f}" y="{ly - 5:.0f}" '
                          f'fill="{couleur}" font-size="12" text-anchor="middle" font-weight="bold" stroke="#121212" '
                          f'stroke-width="3" paint-order="stroke">LQI {ar["lqi"]}</text>')
    for nid, n in noeuds.items():
        if nid not in positions:
            continue
        cx, cy = positions[nid]
        x, y = cx - LARGEUR_NOEUD / 2, cy - HAUTEUR_NOEUD / 2
        couleur = "#90caf9" if n["role"] == "coordinateur" else COULEUR_ETAT[n["etat"]]
        trait = ' stroke-dasharray="3 3"' if not n["observe"] else ""
        fond = "#0d47a1" if n["role"] == "coordinateur" else "#262626"
        rx = 18 if n["role"] == "capteur" else 6
        sous = n["texte"] if n["observe"] or n["role"] == "coordinateur" else "non observé dans le maillage"
        out.append(f'<g class="n" id="zn{indices[nid]}" tabindex="0">'
                   f'<rect x="{x:.0f}" y="{y:.0f}" width="{LARGEUR_NOEUD}" height="{HAUTEUR_NOEUD}" rx="{rx}" '
                   f'fill="{fond}" stroke="{couleur}" stroke-width="2"{trait}/>'
                   f'<text x="{x + 12:.0f}" y="{y + 18:.0f}" fill="#fff" font-size="13" font-weight="bold">{e(n["label"])}</text>'
                   f'<text x="{x + 12:.0f}" y="{y + 35:.0f}" fill="#bdbdbd" font-size="11">{e(sous[:52])}</text></g>')
    out.extend(etiquettes)   # au-dessus des noeuds, lisibles
    out.append("</svg>")
    return "".join(out)


def vers_html_technique(noeuds, aretes, horodatage, fragment=False):
    e = html.escape
    meilleur = meilleur_lien(noeuds, aretes)
    faibles = [a for a in aretes if a["faible"]]
    mal_connectes = sorted(n for n, v in meilleur.items() if v < SEUIL_LQI_FAIBLE and n != "ConBee III")
    items = "".join(f'<li>{e(a["a"])} ↔ {e(a["b"])} : LQI {a["lqi"]}</li>' for a in faibles) or "<li>aucun</li>"
    resume = (f'<div class="meta">Généré le {e(horodatage)} · {len(noeuds)} appareils · {len(aretes)} liens · '
              f'{len(faibles)} liens faibles (LQI &lt; {SEUIL_LQI_FAIBLE}) · '
              f'{len(mal_connectes)} appareil(s) sans bon lien</div>')
    legende = ('<div class="barre"><span class="leg"><i class="pt" style="background:#64b5f6"></i>lien (épaisseur = LQI)</span>'
               '<span class="leg"><i class="pt" style="background:#ffb74d"></i>lien faible</span>'
               '<span class="leg">trait épais = parent → enfant, trait fin = voisins · cadre pointillé = pièce · appareil en pointillé = non observé</span><span class="leg">forme : angles droits = routeur (alimenté, relaie le réseau) · bords arrondis = capteur sur batterie</span>'
               '<span class="leg"><b>Touchez un appareil</b> pour surligner ses liens et ses voisins (touchez ailleurs pour réinitialiser)</span></div>')
    contenu = ('<div class="zmap"><h1>Maillage Zigbee</h1>' + resume + legende + vers_svg(noeuds, aretes, horodatage)
               + f'<h2>Liens faibles</h2><ul>{items}</ul></div><style>{CSS}</style>')
    if fragment:
        return contenu + "\n"
    return ('<!DOCTYPE html><html lang="fr"><head><meta charset="utf-8">'
            '<meta name="viewport" content="width=device-width,initial-scale=1">'
            f"<title>Maillage Zigbee</title><style>{CSS_PAGE}</style></head><body>{contenu}</body></html>\n")


def aretes_mermaid(noeuds, aretes):
    """Lignes Mermaid des liens (ajoutées au diagramme par pièce)."""
    ids = {nom: f"M{i}" for i, nom in enumerate(sorted(noeuds))}
    lignes = []
    for nom, mid in ids.items():
        lignes.append(f'  {mid}["{nom.replace(chr(34), chr(39))}"]')
    for ar in aretes:
        lien = "-.->" if ar["faible"] else "-->"
        lignes.append(f'  {ids[ar["a"]]} {lien}|"LQI {ar["lqi"]}"| {ids[ar["b"]]}')
    return "\n".join(lignes) + "\n"


# ---------------------------------------------------------------- main
def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--sensors")
    ap.add_argument("--lights")
    ap.add_argument("--inventaire", default=os.path.join(os.path.dirname(__file__), "..", "..", "domoticz",
                                                         "scripts", "dzVents", "global_data.lua"))
    ap.add_argument("--topologie", help="export JSON de GET /topology (sinon appel en ligne si --en-ligne)")
    ap.add_argument("--sortie", default="zigbee-map", help="préfixe des fichiers de sortie")
    ap.add_argument("--format", choices=("complet", "fragment"), default="complet",
                    help="fragment : seul <sortie>.html, sans document, pour une page Custom Domoticz")
    args = ap.parse_args(argv)
    sensors = lire_json(args.sensors) if args.sensors else appeler("sensors")
    lights = lire_json(args.lights) if args.lights else appeler("lights")
    inventaire, murales = lire_inventaire(args.inventaire)
    maintenant = datetime.now(timezone.utc)
    horodatage = time.strftime("%Y-%m-%d %H:%M")
    pieces = construire(sensors, lights, inventaire, murales, maintenant)
    if args.format == "complet":
        with open(args.sortie + ".mmd", "w", encoding="utf-8") as f:
            f.write(vers_mermaid(pieces, horodatage))
    with open(args.sortie + ".html", "w", encoding="utf-8") as f:
        f.write(vers_html(pieces, horodatage, fragment=args.format == "fragment"))
    if args.topologie:
        noeuds, aretes = construire_graphe(pieces, liens_depuis(lire_json(args.topologie)))
        fragment = args.format == "fragment"
        suffixe = "Technique" if fragment else "-technique"
        with open(args.sortie + suffixe + ".html", "w", encoding="utf-8") as f:
            f.write(vers_html_technique(noeuds, aretes, horodatage, fragment=fragment))
        if not fragment:
            with open(args.sortie + "-liens.mmd", "w", encoding="utf-8") as f:
                f.write("flowchart LR\n" + aretes_mermaid(noeuds, aretes))
    print(f"{sum(len(p['appareils']) for p in pieces)} appareils, {len(pieces)} pièces -> {args.sortie}.mmd/.html")


if __name__ == "__main__":
    main()
