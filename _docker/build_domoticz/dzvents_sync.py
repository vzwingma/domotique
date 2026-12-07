#!/usr/bin/env python3
"""Synchronisation des scripts dzVents entre le dépôt Git et l'éditeur d'événements Domoticz.

Domoticz stocke les scripts édités dans l'UI dans sa base (table EventMaster) et
RÉGÉNÈRE à chaque rechargement le dossier `scripts/dzVents/generated_scripts` : tout
fichier déposé à la main dans ce dossier est supprimé. Cet outil passe donc par l'API
JSON d'administration de Domoticz (`type=command&param=events`), la même que l'éditeur.

Sous-commandes (aucune synchro automatique : tout est déclenché à la main) :
  diff    compare dépôt et Domoticz, ne modifie rien (code retour 1 si écart)
  import  dépôt -> Domoticz (crée ou met à jour ; sauvegarde la version écrasée)
  export  Domoticz -> dépôt (remplace la recopie manuelle en ssh)

Aucune suppression n'est jamais effectuée, ni côté Domoticz, ni côté dépôt.
Bibliothèque standard uniquement (fonctionne dans l'image Domoticz et sur un poste).
"""
import argparse
import base64
import difflib
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from pathlib import Path

INTERPRETER = "dzVents"
DEFAULT_URL = "http://127.0.0.1:8080"
IMAGE_SRC = "/opt/domoticz/dzvents-repo"  # copie de référence embarquée dans l'image
REPO_SRC = "domoticz/scripts/dzVents"
# Dans le conteneur, la source par défaut est la copie embarquée ; sur un poste, le dépôt.
DEFAULT_SRC = os.environ.get("DZVENTS_SRC") or (IMAGE_SRC if Path(IMAGE_SRC).is_dir() else REPO_SRC)


class SyncError(Exception):
    pass


def safe_name(name):
    """Même assainissement que Domoticz pour le nom de fichier généré."""
    cleaned = "".join(c for c in name if c not in "/\\:\0")
    while ".." in cleaned:
        cleaned = cleaned.replace("..", "")
    return cleaned


def norm(text):
    return text.replace("\r\n", "\n").replace("\r", "\n")


class Domoticz:
    def __init__(self, url, user=None, password=None, timeout=30):
        self.url = url.rstrip("/")
        self.timeout = timeout
        self.auth = None
        if user:
            token = base64.b64encode(f"{user}:{password or ''}".encode()).decode()
            self.auth = f"Basic {token}"

    def _open(self, req):
        if self.auth:
            req.add_header("Authorization", self.auth)
        try:
            with urllib.request.urlopen(req, timeout=self.timeout) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            raise SyncError(f"HTTP {exc.code} sur {req.full_url.split('?')[0]} (authentification ?)") from exc
        except (urllib.error.URLError, OSError) as exc:
            raise SyncError(f"Domoticz injoignable ({self.url}) : {exc}") from exc
        except ValueError as exc:
            raise SyncError("Réponse non JSON (authentification requise ?)") from exc

    def _get(self, **params):
        query = urllib.parse.urlencode({"type": "command", "param": "events", **params})
        return self._open(urllib.request.Request(f"{self.url}/json.htm?{query}"))

    def _post(self, fields):
        """POST multipart, comme l'éditeur de l'UI (postCommand)."""
        boundary = uuid.uuid4().hex
        body = b""
        for key, value in fields.items():
            body += (f'--{boundary}\r\nContent-Disposition: form-data; name="{key}"\r\n\r\n'
                     f"{value}\r\n").encode("utf-8")
        body += f"--{boundary}--\r\n".encode()
        req = urllib.request.Request(
            f"{self.url}/json.htm?type=command&param=events", data=body, method="POST",
            headers={"Content-Type": f"multipart/form-data; boundary={boundary}"})
        return self._open(req)

    def list_scripts(self):
        data = self._get(evparam="list")
        if data.get("status") != "OK":
            raise SyncError(f"Liste des événements refusée : {data}")
        return data.get("result", [])

    def load(self, event_id):
        data = self._get(evparam="load", event=event_id)
        if data.get("status") != "OK" or not data.get("result"):
            raise SyncError(f"Lecture de l'événement {event_id} impossible")
        return data["result"][0]

    def save(self, name, body, event_id="", status="1", etype="All"):
        data = self._post({
            "evparam": "create", "eventid": event_id, "name": name,
            "interpreter": INTERPRETER, "eventtype": etype, "xml": body,
            "logicarray": "", "eventstatus": status,
        })
        if data.get("status") != "OK":
            raise SyncError(f"Écriture de « {name} » refusée : {data}")


def remote_scripts(dz):
    """Scripts dzVents de Domoticz : {nom: {id, body, status, type}}."""
    scripts = {}
    for item in dz.list_scripts():
        full = dz.load(item["id"])
        if full.get("interpreter") != INTERPRETER:
            continue
        name = full["name"]
        if name in scripts:
            raise SyncError(f"Nom de script dupliqué dans Domoticz : « {name} »")
        scripts[name] = {"id": item["id"], "body": full.get("xmlstatement", ""),
                         "status": str(full.get("eventstatus", "1")), "type": full.get("type") or "All"}
    return scripts


def repo_scripts(src):
    files = sorted(Path(src).glob("*.lua"))
    if not files:
        raise SyncError(f"Aucun fichier .lua dans {src}")
    return {f.stem: f for f in files}


def show_diff(name, old, new, old_label, new_label):
    lines = difflib.unified_diff(norm(old).splitlines(), norm(new).splitlines(),
                                 f"{old_label}/{name}", f"{new_label}/{name}", lineterm="")
    print("\n".join(lines))


def cmd_diff(dz, args):
    repo, remote = repo_scripts(args.src), remote_scripts(dz)
    differ = False
    for name in sorted(set(repo) | set(remote)):
        if name not in remote:
            print(f"+ {name} : absent de Domoticz (sera créé par import)")
            differ = True
        elif name not in repo:
            print(f"- {name} : absent du dépôt (sera créé dans le dépôt par export)")
            differ = True
        else:
            local = repo[name].read_text(encoding="utf-8")
            if norm(local) != norm(remote[name]["body"]):
                print(f"~ {name} : différent")
                if args.verbose:
                    show_diff(name, remote[name]["body"], local, "domoticz", "depot")
                differ = True
    if not differ:
        print("Dépôt et Domoticz sont synchronisés.")
    return 1 if differ else 0


def cmd_import(dz, args):
    repo, remote = repo_scripts(args.src), remote_scripts(dz)
    backup = Path(args.backup_dir or f"dzvents_backup_{time.strftime('%Y%m%d_%H%M%S')}")
    created = updated = same = 0
    for name, path in repo.items():
        body = path.read_text(encoding="utf-8")
        if not body.strip():
            print(f"! {name} : fichier vide ignoré")
            continue
        cur = remote.get(name)
        if cur is None:
            print(f"+ {name} : création")
            if not args.dry_run:
                dz.save(name, body)
            created += 1
        elif norm(cur["body"]) == norm(body):
            same += 1
        else:
            print(f"~ {name} : mise à jour (version Domoticz sauvegardée dans {backup}/)")
            if not args.dry_run:
                backup.mkdir(parents=True, exist_ok=True)
                (backup / f"{safe_name(name)}.lua").write_text(cur["body"], encoding="utf-8")
                dz.save(name, body, cur["id"], cur["status"], cur["type"])
            updated += 1
    suffix = " (simulation, rien d'écrit)" if args.dry_run else ""
    print(f"Import : {created} créé(s), {updated} mis à jour, {same} inchangé(s){suffix}")
    return 0


def cmd_export(dz, args):
    remote = remote_scripts(dz)
    dest = Path(args.dest)
    created = updated = same = 0
    for name, info in sorted(remote.items()):
        fname = safe_name(name)
        if not fname:
            print(f"! {name} : nom inutilisable, ignoré")
            continue
        target = dest / f"{fname}.lua"
        if not target.exists():
            print(f"+ {fname}.lua : nouveau")
            created += 1
        elif norm(target.read_text(encoding="utf-8")) != norm(info["body"]):
            print(f"~ {fname}.lua : mis à jour")
            updated += 1
        else:
            same += 1
            continue
        if not args.dry_run:
            dest.mkdir(parents=True, exist_ok=True)
            target.write_text(norm(info["body"]), encoding="utf-8", newline="\n")
    suffix = " (simulation, rien d'écrit)" if args.dry_run else ""
    print(f"Export : {created} nouveau(x), {updated} mis à jour, {same} inchangé(s){suffix}")
    return 0


def build_parser():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--url", default=os.environ.get("DOMOTICZ_URL", DEFAULT_URL),
                        help=f"URL de Domoticz (env DOMOTICZ_URL, défaut {DEFAULT_URL})")
    parser.add_argument("--user", default=os.environ.get("DOMOTICZ_USER"), help="env DOMOTICZ_USER")
    parser.add_argument("--password", default=os.environ.get("DOMOTICZ_PASSWORD"), help="env DOMOTICZ_PASSWORD")
    sub = parser.add_subparsers(dest="command", required=True)

    p = sub.add_parser("diff", help="compare dépôt et Domoticz")
    p.add_argument("--src", default=DEFAULT_SRC, help=f"dossier des .lua (défaut : {DEFAULT_SRC}, env DZVENTS_SRC)")
    p.add_argument("-v", "--verbose", action="store_true", help="affiche le diff ligne à ligne")
    p.set_defaults(func=cmd_diff)

    p = sub.add_parser("import", help="dépôt -> Domoticz")
    p.add_argument("--src", default=DEFAULT_SRC, help=f"dossier des .lua (défaut : {DEFAULT_SRC}, env DZVENTS_SRC)")
    p.add_argument("--backup-dir", help="où sauvegarder les versions Domoticz écrasées")
    p.add_argument("--dry-run", action="store_true")
    p.set_defaults(func=cmd_import)

    p = sub.add_parser("export", help="Domoticz -> dépôt")
    p.add_argument("--dest", default=REPO_SRC, help="dossier cible dans le dépôt")
    p.add_argument("--dry-run", action="store_true")
    p.set_defaults(func=cmd_export)
    return parser


def main(argv=None):
    args = build_parser().parse_args(argv)
    try:
        return args.func(Domoticz(args.url, args.user, args.password), args)
    except SyncError as exc:
        print(f"Erreur : {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
