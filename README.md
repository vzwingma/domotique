# Domotique

Système domotique résidentiel basé sur **Domoticz** et une série de bridges Node.js, déployé sur Raspberry Pi via Docker.

## Architecture globale

```
  https://domatique.freeboxos.fr:38243/
          │  (DNS Free → IP publique)
  ┌───────▼──────────────────────────────────────────────────┐
  │  Freebox (routeur FAI)                                   │
  │  NAT : port 38243 (public) → 8243 (Raspberry Pi LAN)     │
  └───────────────────────┬──────────────────────────────────┘
                          │ HTTPS :8243
  ┌─────────────────────────────────────────────────────────┐
  │  Externe : HTTPS :8243      Local : HTTP :8280          │
  │         httpd-proxy (Apache 2.4)                        │
  │  TLS termination            CORS + accès libre          │
  │  Auth déléguée Domoticz     Proxy HTTP                  │
  └───────────────────────┬─────────────────────────────────┘
                          │ ProxyPass
        ┌─────────────────▼──────────────────────────────┐
        │                      Domoticz                  │
        │          (moteur central d'automatisation)     │
        │   scripts dzVents (Lua)  ←→  BDD SQLite        │
        │   :8080 (HTTP interne)    :443 (HTTPS interne) │
        └──────────────┬─────────────────────────────────┘
                       │
        ┌──────────────▼───────────┐
        │    tydom-bridge          │
        │    (Node.js 26 ARM64)    │
        │    port 9001 / 9101      │
        └──────────┬───────────────┘
                   │
        ┌──────────▼───────────┐
        │    Box Tydom         │
        │    (Delta Dore)      │
        │  volets + chauffage  │
        └──────────────────────┘

        ┌──────────────────────┐
        │       deCONZ         │
        │  (passerelle Zigbee) │
        │  port 9102 / 9143    │
        └──────────┬───────────┘
                   │ plugin Domoticz-deCONZ
        ┌──────────▼───────────┐
        │       Domoticz       │
        │   (capteurs Zigbee)  │
        └──────────────────────┘
```

### Accès réseau à Domoticz

| Chemin | URL / Port exposé | Protocole | Filtrage | Cible |
|---|---|---|---|---|
| Accès externe public | `https://domatique.freeboxos.fr:38243/` → Pi `:8243` | HTTPS (TLS terminé par Apache) | Auth déléguée à Domoticz | Domoticz `:443` |
| Accès local LAN | `:8280` | HTTP | Aucun (`Require all granted`) + CORS `*` | Domoticz `:8080` |
| Direct interne | `:8080` | HTTP | Réseau Docker uniquement | — |
| Direct interne TLS | `:443` (publié sur l'hôte en `:8043`) | HTTPS | Aucun | — |

Le **proxy httpd** est le seul point d'entrée depuis l'extérieur. Il assure :
- la terminaison TLS avec un certificat auto-signé embarqué dans l'image Docker, aligné sur `domatique.freeboxos.fr` (CN/SAN),
- la transmission transparente vers Domoticz — **l'authentification est déléguée à Domoticz** (login natif),
- la réécriture des headers CORS sur le VirtualHost local (`:8280`).

Le **routeur Freebox** assure le NAT : le port public `38243` est redirigé vers le port `8243` du Raspberry Pi sur le LAN.

> Voir [`_docker/build_httpd/README.md`](_docker/build_httpd/README.md) pour le détail de la configuration Apache.

## Composants

| Composant | Rôle | Technologie |
|---|---|---|
| [`domoticz/`](domoticz/README.md) | Moteur d'automatisation + scripts Lua dzVents | Domoticz + dzVents |
| [`tydom-bridge/`](tydom-bridge/README.md) | Pont Domoticz ↔ box Tydom (Delta Dore) — volets et thermostat | Node.js 26 (ARM64) |
| [`deCONZ/`](deCONZ/README.md) | Intégration des capteurs Zigbee via passerelle deCONZ | deCONZ (Phoscon) |
| Plugin Linky ([fork `vzwingma/DomoticzLinky`](https://github.com/vzwingma/DomoticzLinky), [rétrodoc](https://github.com/vzwingma/DomoticzLinky/blob/master/docs/RETROCONCEPTION.md)) | Plugin Python Domoticz : consommation / production du compteur Linky (Enedis, via proxy tiers). Embarqué dans l'image Domoticz par la CI depuis le fork `vzwingma/DomoticzLinky`, épinglé sur le SHA du tag `v2.7.0` (mises à jour par PR Renovate revue manuellement, [ADR 007](docs/adr/007-plugins-domoticz-provenance-epinglee.md)) — voir [`docs/ARCHITECTURE.md` § 5.4](docs/ARCHITECTURE.md#54-plugins-python-domoticz-linky-deconz) | Python 3 (plugin Domoticz) |
| [`_docker/build_httpd/`](_docker/build_httpd/README.md) | Proxy Apache frontal : TLS, filtrage User-Agent, deux VirtualHosts | Apache 2.4 (Alpine) |
| [`_docker/`](_docker/build_domoticz/README.md) | Images Docker custom et manifests de déploiement | Docker Compose |

## Prérequis

- **Docker** et **Docker Compose** (déploiement recommandé sur Raspberry Pi)
- **Node.js ≥ 20** (pour tydom-bridge — `tydom-client@0.15.x` utilise `fetch` natif)
- **Architecture ARM** (Raspberry Pi) ou **amd64** selon les images utilisées

## Déploiement rapide

```bash
# Cloner le dépôt
git clone https://github.com/vzwingma/domotique.git
cd domotique/_docker/envs/nas   # ou envs/pi pour deCONZ

# Variables du bridge Tydom : déclarées dans stack.env (lu via env_file par le
# service tydom-bridge du compose NAS ; elles ne sont pas dans domotique-compose.yml).
# stack.env les référence sous forme de placeholders `${NOM}` : fournir leurs valeurs
# via l'environnement de déploiement ou en les renseignant dans stack.env (sans le commiter) :
#   MAC, PASSWD, AUTHAPI, PASSWDAPI pour le bridge Tydom

# Démarrer la stack complète
docker compose -f domotique-compose.yml up -d
```

> **Watchtower** : mentionné comme mécanisme de mise à jour automatique des images, mais **aucun service Watchtower n'est défini** dans les fichiers compose versionnés (`_docker/envs/nas`, `_docker/envs/pi`). À déployer séparément si souhaité.

## CI/CD

### DomoticZ

Lien vers le wiki : https://github.com/vzwingma/domotique/wiki/

[![Build Domoticz ARM Docker Image](https://github.com/vzwingma/domotique/actions/workflows/build-domoticz.yml/badge.svg?branch=master)](https://github.com/vzwingma/domotique/actions/workflows/build-domoticz.yml)

#### Tests et couverture (périmètre : scripts dzVents, `domoticz/scripts/dzVents/`)

- **Commande locale** (Linux / WSL, Lua 5.3, busted et luacov) : `cd domoticz/tests && busted`. Prérequis, couverture, structure et pièges : [`domoticz/tests/README.md`](domoticz/tests/README.md).
- **CI** : le job `test-dzvents` de [`build-domoticz.yml`](.github/workflows/build-domoticz.yml) publie le résumé « Tests et couverture : dzVents (Lua) » (tableau par fichier avec statut, voir [Tableau de bord de couverture](#tableau-de-bord-de-couverture)) dans le *Job Summary* et l'artefact `dzvents-coverage` (90 jours sur `master`, 14 jours ailleurs ; il contient `component-summary.json`). Un test en échec fait échouer le job, donc **`build-push-domoticz` n'est pas exécuté** : l'image Domoticz n'est pas publiée.
- **Couverture** : lignes uniquement, **sans seuil**, étiquetée « composant dzVents » ; le tableau par fichier est à lire plutôt que le total (les flux de bout en bout ne sont pas encore testés). Elle n'est **jamais additionnée** à la couverture du bridge Tydom ; SonarCloud ne porte que `tydom-bridge`.
- Décisions : [ADR 011](docs/adr/011-tests-dzvents-busted-luacov-fake-domoticz.md) (tests), [ADR 012](docs/adr/012-tableau-de-bord-couverture-github-actions.md) (tableau de bord).

### Passerelle TYDOM

[![Quality Gate Status](https://sonarcloud.io/api/project_badges/measure?project=tydom_bridge&metric=alert_status)](https://sonarcloud.io/dashboard?id=tydom_bridge)
[![CodeQL](https://github.com/vzwingma/domotique/actions/workflows/codeql-analysis.yml/badge.svg?branch=master)](https://github.com/vzwingma/domotique/actions/workflows/codeql-analysis.yml)

[![Build Tydom Bridge ARM Docker Image](https://github.com/vzwingma/domotique/actions/workflows/build-tydom.yml/badge.svg?branch=master)](https://github.com/vzwingma/domotique/actions/workflows/build-tydom.yml)

#### Tests et couverture (périmètre : `tydom-bridge/app.js` uniquement)

- **Commande locale** : `npm run test:coverage --prefix tydom-bridge` ; les résultats sont écrits dans `tydom-bridge/coverage/` (`lcov.info`, `coverage-summary.json`, `jest-results.json`, sans rapport HTML ; dossier ignoré par git).
- **CI** : le job `test` de [`build-tydom.yml`](.github/workflows/build-tydom.yml) publie un résumé (tableau par fichier avec statut, métriques et seuils, voir [Tableau de bord de couverture](#tableau-de-bord-de-couverture)) dans le *Job Summary* GitHub Actions et l'artefact `tydom-bridge-coverage` (90 jours sur `master`, 14 jours ailleurs ; il contient `component-summary.json`) ; le job `scan-sonar` transmet le LCOV à [SonarCloud](https://sonarcloud.io/dashboard?id=tydom_bridge) (projet `tydom_bridge`).
- **Seuils bloquants (Jest)** : `coverageThreshold.global` dans [`tydom-bridge/jest.config.js`](tydom-bridge/jest.config.js) = lignes 93 %, instructions 93 %, branches 93 %, fonctions 84 %. Ils ne s'appliquent qu'avec `npm run test:coverage` (pas avec `npm test`) ; en CI, un seuil non atteint fait échouer le job `test`, donc `scan-sonar`, `build-tydom` et la publication de l'image `latest` ne s'exécutent pas (le résumé et l'artefact restent publiés).
- **Cliquet** : seuil = mesure arrondie à l'entier inférieur − 2 points, relevé à chaque lot de tests ; toute baisse doit être justifiée dans la PR. Détail (relèvement, dérogation, non-couverts acceptés) : [`tydom-bridge/README.md`](tydom-bridge/README.md#couverture).
- **Référence** : la mesure Jest fait foi ; SonarCloud reste **informatif** (Quality Gate partagée inchangée, sans condition de couverture).
- **Limites** : seul `tydom-bridge/app.js` est mesuré ici. Les scripts dzVents ont leur propre suite et leur propre mesure (section « DomoticZ » ci-dessus, non additionnée) ; les plugins Python et les configurations Docker ne sont ni testés ni mesurés : ce taux n'est **pas** une couverture globale du dépôt.
- Décisions : [ADR 009](docs/adr/009-visibilite-tests-couverture-par-composant.md) (visibilité), [ADR 010](docs/adr/010-seuils-couverture-tydom-bridge-ratchet-jest.md) (seuils à cliquet) puis [ADR 012](docs/adr/012-tableau-de-bord-couverture-github-actions.md) (tableau de bord).

### Proxy HTTPD

[![Build httpd ARM Docker Image](https://github.com/vzwingma/domotique/actions/workflows/build-httpd.yml/badge.svg?branch=master)](https://github.com/vzwingma/domotique/blob/master/.github/workflows/build-httpd.yml)

### Tableau de bord de couverture

[![Coverage Dashboard](https://github.com/vzwingma/domotique/actions/workflows/coverage-dashboard.yml/badge.svg?branch=master)](https://github.com/vzwingma/domotique/actions/workflows/coverage-dashboard.yml)

Le workflow [**Coverage Dashboard**](https://github.com/vzwingma/domotique/actions/workflows/coverage-dashboard.yml) ([`coverage-dashboard.yml`](.github/workflows/coverage-dashboard.yml)) affiche, dans le *résumé* de son dernier run, la couverture des deux composants testés côte à côte : **dzVents** (Lua) et **tydom-bridge** (Node.js). Ouvrir le dernier run du workflow, puis sa page de résumé ; le même contenu est dans l'artefact `coverage-dashboard` (`dashboard.md` + `dashboard.json`, 90 jours).

- **Déclenchement** : à la fin des workflows « Build Domoticz ARM Docker Image » et « Build Tydom Bridge ARM64 Docker Image » sur un *push* de `master` (même dépôt uniquement), à la demande (`workflow_dispatch`), et sur les PR qui modifient le tableau de bord (`.github/scripts/coverage/**`, `coverage-dashboard.yml`, `domoticz/tests/tools/**`) en **essai à blanc** : le run affiche alors aussi le dernier run de la branche de la PR ; relancer le run une fois les builds terminés pour voir les chiffres du commit courant. Le premier déclenchement par `workflow_run` n'a lieu qu'après la fusion du workflow sur `master` : jusqu'à un premier run `push` de `master` au format v1, la colonne `master` affiche « indisponible ».
- **Lecture** : pour chaque composant, un en-tête (sha court, date, âge des données, conclusion du build, lien vers le run), puis un tableau au format de la section « Summary » de `luacov.report.out` : **Fichier | Lignes couvertes | Manquées | Couverture | Statut**, tri par nom de fichier, ligne **Total**. Pour `tydom-bridge`, s'ajoute le tableau **Lignes / Branches / Fonctions / Instructions** avec le seuil de [`tydom-bridge/jest.config.js`](tydom-bridge/jest.config.js) et la marge.
- **Statut par paliers** : 🟢 ≥ 80 % · 🟡 50–79.99 % · 🟠 >0–49.99 % · ⚪ 0 % (non testé).
- **Badge** : image shields.io **statique** par composant (« dzVents · lignes », « tydom-bridge · lignes »), présente dans les résumés uniquement ; elle ne se met pas à jour dans un `README` (pas de GitHub Pages ni d'endpoint hébergé).
- **Fraîcheur** : ⚠️ si les données ont plus de 7 jours ; artefact absent ou expiré → « indisponible » (le workflow reste vert). Les artefacts `dzvents-coverage` et `tydom-bridge-coverage` (qui contiennent `component-summary.json`) sont conservés 90 jours sur `master`, 14 jours ailleurs.
- **Pas de couverture globale** : aucun taux n'additionne les deux composants (périmètres, métriques et seuils différents) ; les plugins Python et les configurations Docker ne sont pas mesurés.
- **Limites** : pas d'historique ni de tendance, pas de rapport HTML ; l'écart par rapport à `master` dans les PR est reporté.
- **Format et scripts** : fichier commun `component-summary.json` v1 (schéma en tête de [`dashboard.js`](.github/scripts/coverage/dashboard.js)), produit par [`domoticz/tests/tools/coverage_summary.lua`](domoticz/tests/tools/coverage_summary.lua) (`--json`) et [`tydom-summary.js`](.github/scripts/coverage/tydom-summary.js). Les scripts Node sont sous `.github/scripts/coverage/` (jamais sous `tydom-bridge/`, que SonarCloud analyse) ; tests : `node --test .github/scripts/coverage/` (étape du workflow).
- Décision : [ADR 012](docs/adr/012-tableau-de-bord-couverture-github-actions.md).

## Documentation

- [Wiki du projet](https://github.com/vzwingma/domotique/wiki/)
- [dzVents — Orchestration technique](docs/Orchestration.md)
- [dzVents — Rétroconception technique](docs/Retroconception.md)
- [tydom-bridge — README détaillé](tydom-bridge/README.md)
- [domoticz — Scripts dzVents](domoticz/README.md)
- [domoticz — Tests des scripts dzVents (busted + luacov)](domoticz/tests/README.md)
- [deCONZ — Capteurs Zigbee](deCONZ/README.md)
- [Plugins Python Domoticz (Linky, deCONZ) — Architecture](docs/ARCHITECTURE.md#54-plugins-python-domoticz-linky-deconz)
- [Plugin Linky — Rétroconception technique (fork)](https://github.com/vzwingma/DomoticzLinky/blob/master/docs/RETROCONCEPTION.md)
- [Docker — Image Domoticz](_docker/build_domoticz/README.md)
- [Docker — Proxy httpd](_docker/build_httpd/README.md)
