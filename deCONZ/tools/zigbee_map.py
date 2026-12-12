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
                                             "batterie": None, "vu": None, "role": "capteur"})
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
        f'<div class="barre">{legende}<button id="zfiltre" aria-pressed="false">Problèmes seulement</button>{maj}</div>'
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


# ---------------------------------------------------------------- main
def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--sensors")
    ap.add_argument("--lights")
    ap.add_argument("--inventaire", default=os.path.join(os.path.dirname(__file__), "..", "..", "domoticz",
                                                         "scripts", "dzVents", "global_data.lua"))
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
    print(f"{sum(len(p['appareils']) for p in pieces)} appareils, {len(pieces)} pièces -> {args.sortie}.mmd/.html")


if __name__ == "__main__":
    main()
