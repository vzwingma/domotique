# Plan d'Action 018 — Topologie Zigbee : graphe maillé (scénario B du plan 017)

**Document :** `docs/plans/018_topologie-zigbee-maillage.plan.md`
**Date de création :** 2026-12-14
**Statut :** 🚧 EN COURS (Phase 0 : fork fusionné, image `vzwingmadomatic/deconz:2.33.2-topology` publiée ; test sur le Pi à faire par 👤, Gate #0 à valider)
**Objectif Prioritaire :** LOW (confort : dessin du maillage)
**ADR associé :** `docs/adr/015-plugin-rest-deconz-topologie-fork.md` — `Proposée` (à passer `Acceptée` ou `Rejetée` au Gate #0)
**Plan précédent :** [017 — Supervision Zigbee et cartographie](./017_supervision-zigbee-cartographie.plan.md) (scénario A livré et validé sur l'instance)

---

## 🎯 Objectif Global

Compléter la carte par pièce (plan 017) par un **graphe maillé** : liens entre appareils (voisins, LQI), avec les **frontières de pièces en pointillé**, dans une **vue « technique »** (seconde page *Custom* de Domoticz), à côté de la vue normale par pièce. Les liens faibles (LQI bas) sont signalés en **warning** (orange), jamais en alerte rouge.

Décisions 👤 (2026-12-13/14) : graphe maillé avec pièces en pointillé ; liens faibles en warning ; vue technique dans Domoticz ; but = **dessin du maillage** (pas l'optimisation des routeurs) ; un test sur une autre image est acceptable.

## 🔎 Constat de départ

- deCONZ officiel n'expose pas la topologie (`GET /map` : « method GET not available », constaté le 2026-12-13). Les PR upstream [#4136](https://github.com/dresden-elektronik/deconz-rest-plugin/pull/4136), [#4605](https://github.com/dresden-elektronik/deconz-rest-plugin/pull/4605) et [#8670](https://github.com/dresden-elektronik/deconz-rest-plugin/pull/8670) ne sont pas fusionnées.
- Installation réelle : deCONZ **2.33.2**, API 1.16.0, ConBee III, conteneur `deconzcommunity/deconz:latest` sur le Pi (`_docker/envs/pi/domotique-compose.yml`), canal 15.
- **Décision 👤 (2026-12-14) :** ne pas dépendre du binaire ni du fork de tiers. On reprend **uniquement le delta Topology** du fork [`raouldekezel/deconz-rest-plugin`](https://github.com/raouldekezel/deconz-rest-plugin) (branche `deploy`) dans le fork de l'utilisateur [`vzwingma/deCONZ-rest-plugin`](https://github.com/vzwingma/deCONZ-rest-plugin), puis on **compile nous-mêmes** avec la CI du dépôt.

### Évaluation du delta (revue du code, 2026-12-14)

Le fork de Raoul est la release amont `v2.33.2` (commit `a844cd1`, « Bump version to v2.33.2 ») plus 5 commits, **352 lignes ajoutées, aucune suppression de code existant** :

| Commit | Contenu | À reprendre ? |
|---|---|---|
| `089b845` FEAT-01 (#3) | `rest_topology.cpp` (nouvelle route `GET /api/<clé>/topology`), 4 lignes de branchement dans `de_web_plugin.cpp`, déclarations, ligne `CMakeLists.txt` | **Oui** |
| `dab83fe` FEAT-02 (#6) | `zdp/zdp_handlers.cpp` : mémorise les tables de voisins reçues dans les `Mgmt_Lqi_rsp` (relation, profondeur, LQI) et les expose | **Oui** |
| `0187ef4` FEAT-02 (#7) | complète avec les voisins connus du cœur et absents de la table (enfants du coordinateur) | **Oui** |
| `25041ed` SPIKE-01 (#4) | `scripts/Dockerfile.build` + `scripts/build-plugin.sh` (build reproductible Debian 12 / Qt 5.15, `deconz-lib` épinglé au commit `6c69a3c1`) | **Adapter** : base de notre job CI (le fork porte la logique de build, la CI du dépôt la lance) |
| `283a855` | `FORK_WORKFLOW.md` (process personnel de Raoul) | **Non** (hors périmètre « uniquement Topology ») |

Constats de la revue : code **en lecture seule** (aucune écriture sur le réseau Zigbee, pas de nouvelle dépendance, pas d'accès réseau) ; la route est derrière la clé API comme les autres modules REST ; l'état ajouté est une table en mémoire (par nœud) vidée au redémarrage ; les tables ne se remplissent que quand deCONZ interroge les routeurs (`Mgmt_Lqi`), donc le premier relevé après un démarrage peut être partiel. Le patch correspond à la PR upstream #8670 : si elle est fusionnée, on retire le patch.

**Important :** le plugin doit être compilé sur la **release 2.33.2** (commit `a844cd1`), pas sur le `master` du fork (`497fe78`, 2026-12-02, postérieur), car il est chargé par le cœur propriétaire de la même release.

## ⚠️ Risques

| Risque | Parade |
|---|---|
| Plugin compilé sur une base incompatible avec le cœur deCONZ | Branche `deploy` = `a844cd1` + 3 commits Topology ; image de base épinglée en `2.33.2` ; `deconz-lib` épinglé |
| Architecture du Pi inconnue (arm64 ou armv7) : un runner arm64 sait rarement exécuter de l'armv7 | À confirmer (`uname -m` sur le Pi) ; sinon compilation sous QEMU (lente) |
| Mise à jour de l'image deCONZ → plugin incompatible | Montée de version = PR du workflow `sync-upstream` du fork (rejeu des commits Topology sur la nouvelle release stable, validation humaine) + build planifié ; `latest` = notre image, retour arrière par tag versionné |
| Coupure Zigbee pendant le test (un seul ConBee) | Test hors heures utiles ; retour arrière en relançant le conteneur d'origine |
| Voisinage incomplet ou périmé | Âge du relevé affiché ; lien non observé en gris, jamais en alerte |
| Licence | Fichiers sous BSD (en-tête dresden elektronik) : conserver les en-têtes et l'auteur des commits (`git cherry-pick`) |

## 🛠️ Phases

### Phase 0 — Fork, build et test — 📝 À faire
- **T0.1 ✅ (fusionnée, `deploy` = `3c2da3c`) (🔵 DEVon, repo `deCONZ-rest-plugin`)** [PR #1](https://github.com/vzwingma/deCONZ-rest-plugin/pull/1) : Créer la branche `deploy` à partir de `a844cd1` et y reprendre par `git cherry-pick` les commits `089b845`, `dab83fe`, `0187ef4` (auteur conservé), plus les scripts de build adaptés. Une PR par lot, relue par 👤.
- **T0.2 ✅ (PR #269 fusionnée, image publiée) (🔵 DEVon, repo `domotique`)** `.github/workflows/build-deconz.yml` + `_docker/build_deconz/Dockerfile` ; runner `ubuntu-24.04-arm` (Pi en aarch64, confirmé) : CI : un job qui récupère `vzwingma/deCONZ-rest-plugin` à un **SHA épinglé** (même principe que l'[ADR 007](../adr/007-plugins-domoticz-provenance-epinglee.md)), compile `libde_rest_plugin.so` dans le conteneur Debian 12 / Qt 5.15, publie le `.so` en artefact avec son SHA-256 dans le *Step Summary*, puis une image **`vzwingmadomatic/deconz:2.33.2-topology`** (`FROM deconzcommunity/deconz:2.33.2` + le `.so` sur `/usr/share/deCONZ/plugins/libde_rest_plugin.so`). Intégré à la CI existante (`build-domoticz.yml` ou workflow voisin), lancé sur PR sans publication.
- **T0.3 (🔵 DEVon + 👤)** procédure dans `_docker/envs/pi/deconz-topology-test-compose.yml` : Test sur une autre image : copier `/home/pi/appli/deCONZ` vers un répertoire de test, arrêter `deconz` (un seul ConBee), lancer l'image de test, relever `/topology`, puis relancer `deconz`. Prod intacte. `deCONZ/tools/probe_deconz.py` étendu au GET `/topology` (clé en variable d'environnement).
**👤 Gate #0 :** go/no-go sur le relevé (nombre de liens, complétude) et ADR 015 (exécuter un plugin compilé depuis un fork personnel).

### Relevé réel du 2026-12-14 (Gate #0)
`GET /topology` répond (deCONZ 2.33.2, image de test) : 31 liens (27 voisinages, 5 parents → enfants), 11 noeuds : coordinateur, 5 routeurs (Lumière Nous, Lumière TV G., Lumière Bébé, Prise TV D., Prise Veilleuse Bébé) et 5 capteurs Aqara (enfants). Absents, comme attendu : Lumière Cuisine et Lumière Salon (coupées au mur : un routeur éteint n'a pas de table), les contacts Balcon D/G, Fenêtre bébé et Porte (sans doute rattachés à ces lumières), et le capteur Chambre Bébé (muet depuis 28 jours). LQI de 54 à 255 ; tous les capteurs ≥ 190. Seuls liens sous 100 : autour des deux prises (Prise TV D. ↔ Prise Veilleuse Bébé = 54), alors que le coordinateur les entend à 163-202 : le LQI est directionnel, d'où « meilleur des deux sens » pour la notion de lien faible.

### Phase 1 — Modèle et génération du graphe — 🔄 codée (Gate #2 à valider)
- **T1.1 ✅ (🔵 DEVon)** `deCONZ/tools/zigbee_map.py` : lecture du JSON `/topology` (`source`, `target`, `lqi`, `relation`, `depth`, `lastupdated`), jointure `uniqueid` avec `ZIGBEE_DEVICES`, repli sur la carte par pièce si l'endpoint est absent.
- **T1.2 ✅ (🔵 DEVon)** Sorties : Mermaid (sous-graphes par pièce) et **SVG statique** (cadres de pièces en pointillé, coordinateur au centre, épaisseur du lien selon le LQI, orange sous le seuil), sans JavaScript ni CDN.
- **T1.3 ✅ (🟢 QALvin)** (13 tests Python, 372 specs busted) Jeu de données figé et tests (stdlib) : lien OK, faible, absent, appareil sans pièce, sans parent, relevé périmé.
**👤 Gate #2 :** rendu validé visuellement (téléphone et grand écran).

### Phase 2 — Exposition, alerte et déploiement — 📝 À faire
- **T2.1 ✅ (🔵 DEVon)** Seconde page *Custom* `ZigbeeMapTechnique` (même mécanisme que `Zigbee_map.lua`, vue technique) ; la vue normale reste inchangée.
- **T2.2 ✅ (🔵 DEVon)** Seuil de LQI bas (à calibrer sur le relevé) : « lien faible » en **warning** dans `Zigbee_health.lua` (3e appel `/topology`, facultatif ; règle validée 👤 le 2026-12-14 : un appareil est signalé si son **meilleur** lien, dans les deux sens, est sous LQI 100 ; un lien faible isolé n'alerte pas), sans toucher aux règles existantes.
- **T2.3 (🔵 DEVon)** Déploiement : `_docker/envs/pi/domotique-compose.yml` passe à `vzwingmadomatic/deconz:latest` (notre image ; tag versionné `X.Y.Z-topology` pour le retour arrière). Sans `/topology`, la carte par pièce continue de fonctionner.
**👤 Gate #2 bis :** validation sur instance.

### Phase 3 — Tests · Phase 4 — Documentation — 📝 À faire
- Tests busted et Python ; `deCONZ/README.md` (procédure de montée de version et de retour arrière), `docs/ARCHITECTURE.md`, ADR 015 `Acceptée` ou `Rejetée`.

## 📋 Journal des gates

| Gate | Statut |
|---|---|
| #0 Go/no-go sur le relevé `/topology` et ADR 015 | — |
| #1 Validation du plan | — |
| #2 Code | — |
| #3 Tests | — |
| #4 Documentation | — |
