#!/usr/bin/env python3
"""Relevé en lecture seule de l'API deCONZ (plan 017, tâche T0.1).

Appelle uniquement des requêtes GET, écrit un export JSON anonymisé et un
résumé des champs disponibles par type d'appareil.

Variables d'environnement :
  DECONZ_HOST  hôte ou IP de deCONZ (défaut : localhost)
  DECONZ_PORT  port HTTP (défaut : 9102)
  DECONZ_KEY   clé API (obligatoire, jamais écrite dans les sorties)
  KEEP_IDS     "1" pour conserver les `uniqueid` réels (nécessaire au rapprochement
               avec Domoticz) ; par défaut ils sont remplacés par un hachage

Usage : python3 probe_deconz.py [dossier_de_sortie]
"""
import hashlib
import json
import os
import sys
import urllib.request

ENDPOINTS = ("sensors", "lights", "groups", "config")
# Champs qui nous intéressent pour la santé et la topologie
WATCHED = ("reachable", "lastseen", "battery", "lastannounced", "uniqueid",
           "parent", "neighbors", "lqi", "rssi", "type", "manufacturername", "modelid")


def get(base, key, path):
    # Requête GET uniquement ; la clé n'apparaît que dans l'URL d'appel
    with urllib.request.urlopen(f"{base}/api/{key}/{path}", timeout=15) as r:
        return json.load(r)


def anon_id(value, salt):
    # Identifiant stable mais non réversible
    return hashlib.sha256((salt + str(value)).encode()).hexdigest()[:8]


def scrub(obj, salt, keep_ids=False):
    """Retire clé, adresses MAC et noms d'hôte ; garde les noms d'appareils."""
    if isinstance(obj, dict):
        out = {}
        for k, v in obj.items():
            if k in ("uniqueid", "mac", "ipaddress", "gateway", "apikey", "whitelist", "proxyaddress"):
                out[k] = v if (k == "uniqueid" and keep_ids) else (anon_id(v, salt) if k == "uniqueid" else "<retiré>")
            else:
                out[k] = scrub(v, salt, keep_ids)
        return out
    if isinstance(obj, list):
        return [scrub(v, salt, keep_ids) for v in obj]
    return obj


def summarize(name, data):
    lines = [f"## {name} ({len(data)} entrées)"]
    by_type = {}
    for item in data.values():
        by_type.setdefault(item.get("type", "?"), []).append(item)
    for typ, items in sorted(by_type.items()):
        present = {}
        for it in items:
            for field in WATCHED:
                if field in it or field in it.get("state", {}) or field in it.get("config", {}):
                    present[field] = present.get(field, 0) + 1
        fields = ", ".join(f"{f} {n}/{len(items)}" for f, n in sorted(present.items())) or "aucun"
        lines.append(f"- {typ} ({len(items)}) : {fields}")
    return "\n".join(lines)


def main():
    key = os.environ.get("DECONZ_KEY")
    if not key:
        sys.exit("DECONZ_KEY manquante (clé API deCONZ).")
    base = f"http://{os.environ.get('DECONZ_HOST', 'localhost')}:{os.environ.get('DECONZ_PORT', '9102')}"
    outdir = sys.argv[1] if len(sys.argv) > 1 else "."
    os.makedirs(outdir, exist_ok=True)
    salt = os.urandom(8).hex()
    keep_ids = os.environ.get("KEEP_IDS") == "1"
    summary = ["# Relevé deCONZ (lecture seule)", ""]
    for ep in ENDPOINTS:
        try:
            data = get(base, key, ep)
        except Exception as exc:  # noqa: BLE001 - on veut continuer sur les autres points
            summary.append(f"## {ep} : échec ({type(exc).__name__})")
            continue
        with open(os.path.join(outdir, f"deconz_{ep}.json"), "w", encoding="utf-8") as f:
            json.dump(scrub(data, salt, keep_ids), f, ensure_ascii=False, indent=1)
        if ep in ("sensors", "lights"):
            summary.append(summarize(ep, data))
        else:
            summary.append(f"## {ep} : exporté")
    with open(os.path.join(outdir, "deconz_resume.md"), "w", encoding="utf-8") as f:
        f.write("\n\n".join(summary) + "\n")
    print("\n\n".join(summary))
    print(f"\nFichiers écrits dans {os.path.abspath(outdir)}. Relis-les avant de les partager.")


if __name__ == "__main__":
    main()
