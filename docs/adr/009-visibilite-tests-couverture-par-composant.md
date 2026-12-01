# ADR 009 — Visibilité des tests et de la couverture par composant testé (GitHub Actions + SonarCloud), sans couverture globale du dépôt

---

**Date :** 2026-11-29  
**Statut :** Acceptée
**Suite :** [ADR 010](010-seuils-couverture-tydom-bridge-ratchet-jest.md) — seuils de couverture bloquants (ratchet Jest) ; [ADR 011](011-tests-dzvents-busted-luacov-fake-domoticz.md) — tests des scripts dzVents (busted + luacov), initiative dédiée annoncée ici pour le Lua ; [ADR 012](012-tableau-de-bord-couverture-github-actions.md) — tableau de bord de couverture dans GitHub Actions (résumés enrichis, `component-summary.json` v1, workflow `coverage-dashboard.yml`)
**Décideurs :** 🟠 ARCos + 👤 Développeur humain

---

## Contexte

Le dépôt `domotique` regroupe plusieurs composants de natures différentes. Un seul dispose aujourd'hui d'une suite de tests automatisée : le bridge HTTP `tydom-bridge` (Node.js, Jest).

État constaté :

- **`tydom-bridge`** : 33 tests Jest réussis. Mesure locale de couverture sur `app.js` : **83,33 % des lignes** et **75,6 % des branches**.
- **CI `build-tydom.yml`** : le workflow lance `npm test` **sans couverture** ; ni résultats ni taux de couverture ne sont visibles dans le résumé GitHub Actions, et aucun artefact n'est publié.
- **Job `scan-sonar`** : job séparé, qui **ne reçoit aucun rapport LCOV**. Son périmètre n'est pas défini explicitement (`sonar.sources`, `sonar.tests` et exclusions absents) : SonarCloud n'affiche donc aucune couverture pour le bridge et analyse un périmètre implicite.
- **Scripts dzVents (Lua)** de `domoticz/` : **aucune suite de tests ni mesure de couverture**.

Une décision est nécessaire pour rendre visibles les tests et la couverture là où ils existent, tout en **évitant toute impression de couverture globale du dépôt** : le taux de `tydom-bridge/app.js` ne représente ni les scripts dzVents, ni les plugins Python, ni les configurations Docker.

---

## Décision

**Nous avons décidé** de publier, **par composant testé**, les résultats de tests et la couverture de son périmètre dans le résumé GitHub Actions et en artefact, et de transmettre le LCOV de `tydom-bridge/app.js` à SonarCloud via `sonar.javascript.lcov.reportPaths`, avec `sonar.sources`, `sonar.tests` et des exclusions explicites.

Précisions :

- **Option B** retenue par 👤 au Gate #0.
- **Rapports LCOV et JSON uniquement**, sans rapport HTML.
- **Aucune nouvelle dépendance** (Jest produit déjà la couverture).
- **Libellé par composant** : le résumé GitHub Actions indique explicitement le composant et le périmètre mesuré (`tydom-bridge`, `app.js`) ; il ne présente aucun taux « global ».
- **Aucun plancher Jest bloquant dans ce lot** : décision du Gate #1, priorité à l'import des valeurs dans SonarCloud ; les seuils seront définis après observation.
- **`jest.config.js` exclu de la couverture Sonar** (`sonar.coverage.exclusions=jest.config.js`) : ajustement du Gate #3, ce fichier de configuration était compté à 0 % alors qu'il n'est pas du code applicatif.

---

## Alternatives Considérées

### Option 1 (B) : Résumé GitHub Actions + artefact par composant, LCOV transmis à SonarCloud avec périmètre explicite ✅ Retenue

- **Avantages** : résultats et couverture visibles dès le résumé de la CI ; artefact LCOV/JSON récupérable ; SonarCloud affiche la couverture du bridge avec un périmètre (`sonar.sources`, `sonar.tests`, exclusions) corrigé ; aucune dépendance ni service tiers supplémentaire ; le job `scan-sonar` reste séparé.
- **Inconvénients** : le LCOV est envoyé à SonarCloud ; un script de résumé est à maintenir ; la Quality Gate Sonar peut devenir rouge (non bloquante).

### Option 2 (A) : GitHub Actions seul

- **Avantages** : aucun envoi supplémentaire de données ; changement minimal.
- **Inconvénients** : SonarCloud resterait sans couverture et sans périmètre explicite.
- **Raison du rejet** : ne corrige ni le périmètre Sonar, ni l'absence de couverture dans l'outil d'analyse déjà utilisé.

### Option 3 (C) : Job unique tests + Sonar

- **Avantages** : le LCOV est consommé directement dans le même job, sans transfert d'artefact.
- **Inconvénients** : le secret Sonar serait plus exposé (présent dans le job qui exécute `npm ci` et les tests) ; le chaînage de la CI serait modifié.
- **Raison du rejet** : exposition accrue du secret et modification du chaînage de la CI, pour un gain faible.

### Option 4 (D) : Codecov / Coveralls

- **Avantages** : tableaux de bord et commentaires de couverture sur les PR.
- **Inconvénients** : nouveau service tiers et nouveau secret ; fait doublon avec SonarCloud, déjà en place.
- **Raison du rejet** : multiplie les tiers et les secrets sans besoin supplémentaire.

---

## Conséquences

### Positives
- Visibilité des résultats de tests et de la couverture de `tydom-bridge` dans la CI et dans SonarCloud.
- Base observable dans SonarCloud pour définir ensuite des seuils réalistes.
- Périmètre SonarCloud corrigé et explicite (sources, tests, exclusions).
- Pas d'impression de couverture globale : chaque taux est rattaché à son composant et à son périmètre.

### Négatives / Compromis
- Le LCOV (chemins de fichiers et compteurs de lignes/branches, **sans secret**) est envoyé à SonarCloud.
- La Quality Gate SonarCloud peut passer au rouge (couverture sur le nouveau code, périmètre corrigé) ; elle reste **non bloquante**.
- Un script de résumé est à maintenir dans le workflow.
- Tant qu'aucun seuil n'est fixé, une baisse de couverture reste visible mais ne bloque pas la CI.

### Neutres
- La couverture des scripts dzVents (Lua) nécessitera une **initiative et un ADR dédiés** (réalisés : [ADR 011](011-tests-dzvents-busted-luacov-fake-domoticz.md), plan 014) ; SonarCloud n'est pas le canal de couverture pour Lua.
- Mettre à jour `docs/ARCHITECTURE.md` et le `README.md` de `tydom-bridge` si le fonctionnement de la CI y est décrit (`docs/ARCHITECTURE.md` ne décrit ni Jest ni SonarCloud : inchangé ; `tydom-bridge/README.md` mis à jour).

---

## Mise en œuvre

Voir le plan d'action [`docs/plans/012_visibilite-tests-couverture.plan.md`](../plans/012_visibilite-tests-couverture.plan.md).

- **Fichiers impactés** : `tydom-bridge/jest.config.js`, `tydom-bridge/package.json`, `.gitignore`, `.github/workflows/build-tydom.yml` ; documentation : `README.md`, `tydom-bridge/README.md`, `.github/instructions/dev.instructions.md`, `.github/instructions/qa.instructions.md`.
- **Tâches de suivi** :
  - 🔵 DEVon — configurer la couverture Jest (LCOV + JSON, sans HTML, sans seuil bloquant), le script de résumé et le workflow (résumé, artefact, transmission du LCOV à Sonar, `sonar.sources`, `sonar.tests`, exclusions) ;
  - 🟢 QALvin — vérifier les 33 tests, les taux mesurés et l'import SonarCloud ;
  - 🟣 DOCly — mettre à jour la documentation concernée après stabilisation du code (✅ réalisé en Phase 3).
- **Date d'effet** : à partir de la livraison du plan 012 (après Gate #1).

### Résultats constatés

Livré par les PR #243 (couverture Jest, résumé/artefact CI, LCOV vers SonarCloud) et #244 (exclusion de `jest.config.js`) :

- 33/33 tests Jest verts.
- SonarCloud, projet `tydom_bridge`, branche `master` après fusion : couverture **81,7 %**, lignes **83,6 %**, branches **75,6 %**, 22 lignes non couvertes.
- Périmètre mesuré : `tydom-bridge/app.js` uniquement ; aucune couverture dzVents ni globale du dépôt.
- Aucun seuil bloquant en place : à définir après observation des valeurs SonarCloud (étape suivante de la trajectoire du plan 012).

---

## Références

- Plan d'Action associé : [`docs/plans/012_visibilite-tests-couverture.plan.md`](../plans/012_visibilite-tests-couverture.plan.md)
- [`.github/workflows/build-tydom.yml`](../../.github/workflows/build-tydom.yml)
