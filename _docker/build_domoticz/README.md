# Image Docker Domoticz

Image Docker custom basée sur `domoticz/domoticz:latest`, enrichie des scripts dzVents, du plugin Linky et du plugin deCONZ.

---

## Contenu de l'image

L'image est construite depuis `Dockerfile` et embarque :

- **Base** : `domoticz/domoticz:latest` (image officielle Domoticz)
- **Scripts dzVents** : copie de référence des `*.lua` du dépôt dans `/opt/domoticz/dzvents-repo/` (non chargée automatiquement), et l'outil de synchro `dzvents_sync` (`/usr/local/bin`), voir [§ Synchronisation des scripts dzVents](#synchronisation-des-scripts-dzvents)
- **Plugin Linky** : `linky/plugin.py` → `/opt/domoticz/userdata/plugins/DomoticzLinky/`
- **Plugin deCONZ** : `deconz/*.py` → `/opt/domoticz/userdata/plugins/Domoticz-deCONZ/`
- **Dépendances système** : `python3-dev`, `curl`

### Provenance des plugins

Les plugins ne sont pas versionnés dans ce dépôt : le workflow [`build-domoticz.yml`](../../.github/workflows/build-domoticz.yml) les télécharge à chaque build (jobs `download-linky` et `download-deconz`, artefacts déposés dans `linky/` et `deconz/`), **épinglés sur le SHA de commit d'un tag** ([ADR 007](../../docs/adr/007-plugins-domoticz-provenance-epinglee.md)).

| Plugin | Dépôt source | Référence (`ref:` du workflow) | Tag | Remarque |
|---|---|---|---|---|
| Linky | `vzwingma/DomoticzLinky` (fork maintenu) | `a7b232042a0ac725390583416043e327882510d5` | `v2.7.0` | Pin initial : `v2.6.1` (`f3df2584…`) ; monté en `v2.7.0` le 2026-11-25 (masquage des secrets dans les logs, correctifs). L'upstream (`guillaumezin`) n'est plus maintenu ni consommé (avant l'ADR 007, la CI reprenait sa branche `master`). Rétrodoc : [RETROCONCEPTION.md](https://github.com/vzwingma/DomoticzLinky/blob/master/docs/RETROCONCEPTION.md) |
| deCONZ | `Smanar/Domoticz-deCONZ` | `95b8f8baf6aacda21f2e3aec18d75ac705fd0b8a` | `1.0.35` | — |

**Reproductibilité** : un SHA de commit est immuable ; deux builds du même commit de ce dépôt embarquent donc exactement les mêmes plugins. Chaque job trace dans son *Step Summary* le SHA récupéré et la `version=` du `plugin.py`, et l'upload de l'artefact échoue s'il est vide (`if-no-files-found: error`). Voir aussi [`docs/ARCHITECTURE.md` § 5.4](../../docs/ARCHITECTURE.md#54-plugins-python-domoticz-linky-deconz).

### Montée de version d'un plugin

La montée de version est **toujours volontaire et revue** : Renovate n'a pas d'automerge sur ces deux dépendances.

1. **Publier un tag** sur le dépôt du plugin (pour Linky : tag `vX.Y.Z` sur le fork `vzwingma/DomoticzLinky`).
2. **PR Renovate** : Renovate (customManager regex sur `build-domoticz.yml`, datasource `github-tags`, configuré dans [`renovate.json`](../../renovate.json)) détecte le nouveau tag et propose une PR qui met à jour la ligne `ref: <sha> # <tag>`.
   *Alternative manuelle* : modifier la ligne `ref:` qui suit `repository:` dans le job concerné, au format `ref: <sha40> # <tag>`, avec `SHA = git rev-list -n1 <tag>` (SHA du **commit**, pas de l'objet tag annoté). Conserver `ref:` immédiatement après `repository:` (requis par la regex Renovate).
3. **Revue** de la PR : écart entre l'ancien et le nouveau tag, SHA = commit du tag.
4. **Merge** sur `master` : le build reconstruit l'image `latest` avec le nouveau plugin ; vérifier la version dans le log Domoticz après redéploiement.

**Retour arrière** : `git revert` du commit de montée de version (ou re-pin manuel sur l'ancien couple `<sha> # <tag>`), puis merge ; l'image est reconstruite avec le plugin précédent.

---

## Construction de l'image

> ⚠️ L'image est destinée à une **architecture ARM**.
> **Plateforme réellement construite par la CI : `linux/arm/v7`** (variable `DOCKER_TARGET_PLATFORM` de `build-domoticz.yml`). Les exemples ci-dessous utilisent `linux/arm64` : adapter la plateforme à celle de l'hôte cible (l'image publiée par la CI est `linux/arm/v7`).

```bash
# Construction sur ARM (Raspberry Pi)
docker build -t vzwingmadomatic/domoticz:latest .

# Construction multi-arch depuis x86_64 (adapter la plateforme : la CI utilise linux/arm/v7)
docker buildx build --platform linux/arm64 -t vzwingmadomatic/domoticz:latest .
```

## Téléchargement depuis Docker Hub

```bash
docker pull vzwingmadomatic/domoticz:latest
```

---

## Exécution du conteneur

```bash
docker run --name=domoticz -d \
  --privileged \
  --restart=always \
  -p 8080:8080 \
  -p 8443:443 \
  -e TZ=Europe/Paris \
  -v /etc/timezone:/etc/timezone:ro \
  -v /etc/localtime:/etc/localtime:ro \
  -v $DOMOTICZ_PATH/database:/opt/domoticz/userdata \
  -v $DOMOTICZ_PATH/scripts/dzVents:/opt/domoticz/userdata/scripts/dzVents/generated_scripts \
  -t vzwingmadomatic/domoticz:latest
```

### Variables

| Variable | Description |
|---|---|
| `$DOMOTICZ_PATH/database` | Répertoire vers la BDD Domoticz (fichier `domoticz.db`) |
| `$DOMOTICZ_PATH/scripts/dzVents` | Répertoire hôte recevant la sortie générée par Domoticz (montage optionnel, lecture seule en pratique) |
| `TZ` | Fuseau horaire (ex : `Europe/Paris`) |

> **Note :** `generated_scripts` n'est **pas** un dossier d'entrée : c'est la sortie de l'éditeur d'événements Domoticz, vidée et réécrite depuis la base à chaque rechargement des événements (seuls les scripts *actifs* y sont écrits). Y déposer un `.lua` (par ssh ou `COPY`) est sans effet. Le montage de ce dossier (compose NAS : `/volume1/home/vinz/domoticz/scripts/dzVents`) ne sert donc qu'à *lire* ce que Domoticz a généré ; pour charger des scripts, utiliser `dzvents_sync`.

> ⚠️ **Montage de `userdata`** : l'exemple ci-dessus monte `$DOMOTICZ_PATH/database` sur **tout** `/opt/domoticz/userdata`. Ce montage **masque** les répertoires de l'image, dont `plugins/` (Linky, deCONZ) et `scripts/` : les plugins n'apparaîtraient plus dans Domoticz tant que ce répertoire hôte ne les contient pas. Le compose de production (`_docker/envs/nas`) ne monte que le fichier `domoticz.db` (et `scripts/dzVents`). Privilégier ce montage ciblé (jetons OAuth et cache du plugin Linky sont stockés dans `domoticz.db`).

---

## Synchronisation des scripts dzVents

Le dépôt GitHub (`domoticz/scripts/dzVents/*.lua`) est la **source de vérité** ; les scripts doivent aussi être visibles et éditables dans l'éditeur Domoticz (Configuration → Plus d'options → Événements). `dzvents_sync.py` (stdlib Python 3) passe par l'API JSON d'administration de Domoticz (`type=command&param=events`), celle de l'éditeur. Rien n'est automatique et **rien n'est jamais supprimé**.

| Commande | Effet |
|---|---|
| `diff [-v]` | compare dépôt et Domoticz, ne modifie rien (code retour 1 si écart) |
| `import` | dépôt → Domoticz : crée les scripts absents, met à jour les autres (état actif/inactif et type conservés). La version Domoticz écrasée est sauvegardée dans `dzvents_backup_<date>/` |
| `export` | Domoticz → dépôt : écrit/met à jour les `.lua` (remplace la recopie manuelle en ssh) |

Options communes : `--url` (env `DOMOTICZ_URL`, défaut `http://127.0.0.1:8080`), `--user`/`--password` (env `DOMOTICZ_USER`/`DOMOTICZ_PASSWORD`, nécessaires si l'accès n'est pas exempté d'authentification), `--dry-run` pour `import`/`export`, `--src` (défaut : `/opt/domoticz/dzvents-repo` dans le conteneur, sinon `domoticz/scripts/dzVents` ; env `DZVENTS_SRC`), `--dest` (défaut `domoticz/scripts/dzVents` : à passer explicitement pour `export` dans le conteneur).

```bash
# Depuis un poste, dans le dépôt (aucun rebuild d'image nécessaire)
python3 _docker/build_domoticz/dzvents_sync.py --url http://nas:8080 --user admin --password … diff -v
python3 _docker/build_domoticz/dzvents_sync.py --url http://nas:8080 --user admin --password … import
python3 _docker/build_domoticz/dzvents_sync.py --url http://nas:8080 --user admin --password … export   # puis git add/commit

# Dans le conteneur : `dzvents_sync` est dans le PATH (/usr/local/bin) et lié dans /opt/domoticz (`./dzvents_sync`)
# Après un déploiement d'image : charger les scripts embarqués (copie de référence du build)
docker exec domoticz dzvents_sync --user admin --password … diff      # --src par défaut = /opt/domoticz/dzvents-repo dans le conteneur
docker exec domoticz dzvents_sync --user admin --password … import
```

⚠️ **Risque d'écrasement** : un script modifié dans l'UI et non exporté est remplacé par `import`. Workflow sûr : `diff` → `export` si l'UI contient du neuf → commit → `import`. Les sauvegardes `dzvents_backup_*/` sont locales (dans le répertoire courant).

Limites : renommer un script dans l'UI en crée un nouveau à l'import (l'ancien reste) ; les dossiers de l'éditeur ne sont pas gérés ; les scripts désactivés dans l'UI sont exportés mais, côté dépôt, l'état n'est pas conservé (un script nouvellement importé est actif) ; l'API n'a pas pu être testée ici contre une vraie instance (tests sur faux serveur, `python3 -m unittest discover -s tests`) : lancer `diff` d'abord.

---

## Déploiement via Docker Compose

Les manifests sont dans `_docker/envs/` : `envs/nas/domotique-compose.yml` (Domoticz + tydom-bridge + httpd-proxy) et `envs/pi/domotique-compose.yml` (deCONZ). Il n'existe pas de `_docker/domotique-compose.yml`. **Watchtower** n'est défini dans aucun de ces fichiers.

```bash
cd _docker/envs/nas
docker compose -f domotique-compose.yml up -d
```

---

## CI/CD

L'image est reconstruite automatiquement à chaque push sur `master` via GitHub Actions :

[![Build Domoticz ARM Docker Image](https://github.com/vzwingma/domotique/actions/workflows/build-domoticz.yml/badge.svg?branch=master)](https://github.com/vzwingma/domotique/actions/workflows/build-domoticz.yml)
