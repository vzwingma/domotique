# Plan d'Action 018 — Topologie Zigbee : graphe maillé (scénario B du plan 017)

**Document :** `docs/plans/018_topologie-zigbee-maillage.plan.md`
**Date de création :** 2026-12-14
**Statut :** 📝 PLANIFIÉ (Gate #0 à valider)
**Objectif Prioritaire :** LOW (confort : dessin du maillage)
**ADR associé :** à créer au Gate #0 (`docs/adr/015-...`) : exécuter un plugin deCONZ non officiel
**Plan précédent :** [017 — Supervision Zigbee et cartographie](./017_supervision-zigbee-cartographie.plan.md) (scénario A livré et validé sur l'instance)

---

## 🎯 Objectif Global

Compléter la carte par pièce (plan 017) par un **graphe maillé** : liens entre appareils (voisins, LQI), avec les **frontières de pièces en pointillé**, dans une **vue « technique »** (seconde page *Custom* de Domoticz), à côté de la vue normale par pièce. Les liens faibles (LQI bas) sont signalés en **warning** (orange), jamais en alerte rouge.

Décisions 👤 (2026-12-13/14) : graphe maillé avec pièces en pointillé ; liens faibles en warning ; vue technique dans Domoticz ; but = **dessin du maillage** (pas l'optimisation des routeurs) ; un test sur une autre image est acceptable.

## 🔎 Constat de départ

- deCONZ officiel n'expose pas la topologie (`GET /map` : « method GET not available », constaté le 2026-12-13). Les PR upstream [#4136](https://github.com/dresden-elektronik/deconz-rest-plugin/pull/4136) (DOT) et [#4605](https://github.com/dresden-elektronik/deconz-rest-plugin/pull/4605) (JSON) ne sont pas fusionnées.
- Installation réelle : deCONZ **2.33.2**, API 1.16.0, ConBee III, conteneur `deconzcommunity/deconz:latest` (Pi, `_docker/envs/pi/domotique-compose.yml`), canal 15.
- Le [fork `raouldekezel/deconz-rest-plugin`](https://github.com/raouldekezel/deconz-rest-plugin) publie des versions **calées sur 2.33.2** (`v2.33.2-raoul.1`, `.2`, pré-versions) qui ajoutent `GET /topology` (voisins + LQI, d'après leur description ; format JSON non vérifié) et se déploient en **montant `libde_rest_plugin.so` en lecture seule** sur `/usr/share/deCONZ/plugins/libde_rest_plugin.so` dans un conteneur 2.33.2 (Qt5). Retour arrière : retirer le montage et redémarrer.
- Limites connues du fork : projet personnel, pré-version ; architecture des binaires publiés non vérifiée (la cible est un Pi) ; certains appareils sur batterie n'ont pas de parent connu (issue FEAT-02 du fork).

## ⚠️ Risques

| Risque | Parade |
|---|---|
| Binaire non officiel dans la boucle Zigbee (confiance, supply chain) | Compiler depuis les sources au commit épinglé (`scripts/build-plugin.sh`), sinon vérifier le SHA-256 publié ; pas de mise en production avant revue du code de l'endpoint |
| Binaire ARM absent ou incompatible | Phase 0 : tester sur le Pi ; compilation croisée sinon |
| Mise à jour de deCONZ → plugin incompatible, REST HS | Épingler la version de l'image (plus de `latest`) tant que le plugin est monté ; retour arrière = retirer le montage |
| Coupure Zigbee pendant le test (un seul ConBee) | Test hors heures utiles, quelques minutes ; l'état précédent est restauré en relançant le conteneur d'origine |
| Voisinage incomplet ou périmé (tables des routeurs, appareils sur batterie sans parent) | Afficher l'âge du relevé ; lien « non observé » en gris, jamais en alerte |
| Format JSON modifié par une version du fork | Mode hors ligne testé sur export figé ; garde-fous de format dans le générateur |

## 🛠️ Phases

### Phase 0 — Spike en lecture seule — 📝 À faire
**Critères :** `GET /topology` répond sur le réseau réel, relevé JSON conservé (anonymisé), rapport `018_reports/PHASE_0_...md`.
- **T0.1 (🟠 ARCos)** Lire le code de l'endpoint du fork (surface d'attaque, écritures éventuelles, dépendances) ; décider « binaire publié » ou « compilé par nous ».
- **T0.2 (🔵 DEVon + 👤)** Procédure de test sur une autre image : copier `/home/pi/appli/deCONZ` vers un répertoire de test, arrêter `deconz` (le ConBee n'est utilisable que par un conteneur), lancer `deconz-test` avec le `.so` monté, relever `/topology`, puis arrêter le test et relancer `deconz`. Prod intacte.
- **T0.3 (🔵 DEVon)** Étendre `deCONZ/tools/probe_deconz.py` : GET `/topology` (clé en variable d'environnement, anonymisation par défaut).
**👤 Gate #0 :** go/no-go sur la base du relevé (nombre de liens, complétude, ARM OK) et ADR 015.

### Phase 1 — Modèle et génération du graphe — 📝 À faire
- **T1.1 (🔵 DEVon)** `deCONZ/tools/zigbee_map.py` : lecture du JSON `/topology`, jointure par `uniqueid`/adresse avec `ZIGBEE_DEVICES` (libellés et pièces Domoticz), repli sur la carte par pièce si `/topology` est absent.
- **T1.2 (🔵 DEVon)** Sorties : Mermaid (sous-graphes par pièce) et **SVG statique** (disposition calculée en Python : cadres de pièces en pointillé, coordinateur au centre, liens dont l'épaisseur suit le LQI, orange sous le seuil), sans JavaScript ni CDN.
- **T1.3 (🟢 QALvin)** Jeu de données figé et tests (stdlib) : liens OK, faible, absent, appareil sans pièce, appareil sans parent.
**👤 Gate #2 :** rendu validé visuellement (téléphone et grand écran).

### Phase 2 — Exposition et alerte — 📝 À faire
- **T2.1 (🔵 DEVon)** Seconde page *Custom* `ZigbeeMapTechnique` (même mécanisme que `Zigbee_map.lua`, vue technique) ; la vue normale reste inchangée.
- **T2.2 (🔵 DEVon)** Seuil de LQI bas (à calibrer sur le relevé) : ligne « lien faible » en **warning** dans `Zigbee_health.lua`, sans changer les règles existantes.
- **T2.3 (🔵 DEVon)** Déploiement : `_docker/envs/pi/domotique-compose.yml` (montage du `.so`, image épinglée en 2.33.2) après validation ; sans `/topology`, la carte par pièce continue de fonctionner.
**👤 Gate #2 bis :** validation sur instance.

### Phase 3 — Tests · Phase 4 — Documentation — 📝 À faire
- Tests busted et Python, couverture du nouveau code ; `deCONZ/README.md`, `docs/ARCHITECTURE.md`, ADR 015 `Acceptée` ou `Rejetée`, procédure de mise à jour et de retour arrière.

## 📋 Journal des gates

| Gate | Statut |
|---|---|
| #0 Go/no-go sur le relevé `/topology` et ADR 015 | — |
| #1 Validation du plan | — |
| #2 Code | — |
| #3 Tests | — |
| #4 Documentation | — |
