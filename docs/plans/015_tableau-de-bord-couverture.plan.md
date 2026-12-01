# Plan d'Action 015 — Tableau de bord de couverture (GitHub Actions)

**Document :** `docs/plans/015_tableau-de-bord-couverture.plan.md`
**Date de création :** 2026-12-01
**Statut :** ✅ Terminé (réserve : premier déclenchement `workflow_run` sur `master` à constater après fusion de la PR #251)
**Objectif Prioritaire :** MEDIUM
**ADR associé :** `docs/adr/012-tableau-de-bord-couverture-github-actions.md` — `Acceptée` (Gate #1)
**Plan précédent :** [014 — Socle de tests des scripts dzVents](./014_socle-tests-dzvents.plan.md)

---

## 🎯 Objectif Global

La couverture est mesurée par composant mais dispersée : `tydom-bridge` (résumé du job `test`, artefact, SonarCloud) et dzVents (résumé luacov, artefact `dzvents-coverage`, hors SonarCloud). Il n'existe ni vue commune ni lecture par fichier homogène.
Résultat attendu : un tableau par composant, au format de la section « Summary » de `luacov.report.out`, dans le résumé de chaque build et dans un workflow de tableau de bord commun, avec statut par paliers et badge.

### Solution retenue (Gate #0)

Analyse 🟠 ARCos (5 options), décision 👤 du 2026-12-01 : **B + C**.

- **B — résumés enrichis** dans `build-tydom.yml` et `build-domoticz.yml` : tableau `Fichier | Lignes couvertes | Manquées | Couverture | Statut` + ligne **Total**, paliers 🟢 ≥ 80 % · 🟡 50–79 % · 🟠 1–49 % · ⚪ 0 %, badge shields.io statique par composant (dzVents inclus), fichier commun `coverage/component-summary.json` (schéma v1) dans chaque artefact.
- **C — workflow `coverage-dashboard.yml`** : lit le dernier run `push` sur `master` de chaque build, affiche les deux tableaux côte à côte (sha, date, conclusion, lien du run, âge des données) dans son résumé et un artefact `coverage-dashboard`.
- **Écartés** : A (SonarCloud Lua via `sonar.lang.patterns`, non supporté), D (GitHub Pages : pas d'historique ni de HTML publié), E (commentaire PR). **Reporté** : écart vs `master` dans les PR.
- **Invariants** : jamais de taux global additionnant les composants ; SonarCloud et seuils Jest inchangés ; aucun secret ; scripts sous `.github/scripts/coverage/` (hors `tydom-bridge/`, pour ne pas abaisser la couverture SonarCloud).

### Format cible (par composant)

```markdown
### Couverture : dzVents (Lua) ![dzVents · lignes](https://img.shields.io/badge/...)

| Fichier | Lignes couvertes | Manquées | Couverture | Statut |
|---|---:|---:|---:|:---:|
| `scripts/dzVents/global_data.lua` | 224 | 0 | 100.00 % | 🟢 |
| ... | | | | |
| **Total** | **820** | **630** | **56.55 %** | 🟡 |
```

Pour `tydom-bridge`, mêmes colonnes calculées sur les lignes (`coverage-summary.json`), complétées par le tableau existant Lignes / Branches / Fonctions / Instructions avec seuil (lu dans `jest.config.js`) et marge.

---

## 🛠️ Phases

### Phase 1 — Résumés enrichis et tableau de bord — ✅ Complété — Gate #2 en attente
**Contexte :** `domoticz/tests/tools/coverage_summary.lua` produit déjà un tableau par fichier ; le résumé `tydom-bridge` est un script Node inline dans `build-tydom.yml` (texte « aucune couverture dzVents » devenu faux). Artefacts conservés 14 j. `workflow_run` ne se déclenche qu'une fois le workflow présent sur `master` : avant fusion, validation par essai à blanc sur `pull_request`.
**Critères de réussite :**
- ✅ Les deux builds publient le tableau cible, le badge et `component-summary.json` v1 ; comportement « fichier absent → message, code 0 » conservé.
- ✅ `coverage-dashboard.yml` vert en essai à blanc sur la PR ; permissions minimales ; 0 `secrets.`.
- ✅ Aucun fichier ajouté sous `tydom-bridge/` ; `jest.config.js`, seuils et config SonarCloud inchangés ; aucun fichier sous `domoticz/scripts/dzVents/` modifié.

#### T1.1 - Enrichir le résumé dzVents
- **Statut :** ✅ Complété
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `domoticz/tests/tools/coverage_summary.lua`, `.github/workflows/build-domoticz.yml`
- **Implémenter :**
  - colonnes Hits / Missed / Couverture / Statut + Total (valeurs du rapport luacov), tri par nom comme luacov, noms échappés (`|`, `` ` ``, `<`, `>`) ;
  - badge shields.io statique (libellé `dzVents · lignes`, couleur selon palier) ;
  - option `--json <chemin>` écrivant `coverage/component-summary.json` v1 (sérialisation à la main, sans dépendance) ;
  - artefact `dzvents-coverage` : `retention-days` 90 sur `master`, 14 ailleurs.
- **Acceptation :** total identique à `luacov.report.out` ; JSON v1 valide ; rapport absent → message et code 0.

#### T1.2 - Extraire et enrichir le résumé tydom-bridge
- **Statut :** ✅ Complété
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `.github/scripts/coverage/tydom-summary.js` (nouveau), `.github/workflows/build-tydom.yml`
- **Implémenter :**
  - script Node sans dépendance remplaçant le heredoc : tableau par fichier (lignes), Total, statut, badge `tydom-bridge · lignes`, tableau des 4 métriques avec seuil et marge (seuils lus dans `tydom-bridge/jest.config.js`) ;
  - suppression de la mention « aucune couverture dzVents » ; écriture de `coverage/component-summary.json` v1 ;
  - artefact `tydom-bridge-coverage` : 90 j sur `master`, 14 ailleurs ; job `scan-sonar` inchangé.
- **Acceptation :** valeurs identiques à `coverage-summary.json` ; SonarCloud reçoit toujours `lcov.info`.

#### T1.3 - Format commun `component-summary.json` v1
- **Statut :** ✅ Complété
- **Agent :** 🔵 DEVon
- **Fichier(s) :** produits par T1.1 et T1.2 (schéma documenté en tête de `.github/scripts/coverage/dashboard.js`)
- **Implémenter :** `schemaVersion: 1`, `component`, `label`, `scope`, `tool`, `tests {passed, failed, skipped, total} | null`, `coverage.lines {covered, total, pct}` (+ `branches`, `functions`, `statements` pour tydom, `null` pour dzVents), `thresholds | null`, `files[] {path, covered, missed, pct}`, `git {sha, ref}`, `run {id, url}`, `generatedAt`.
- **Acceptation :** les deux producteurs écrivent le même schéma.

#### T1.4 - Workflow de tableau de bord
- **Statut :** ✅ Complété (preuve CI de l'essai à blanc : voir rapport de phase)
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `.github/scripts/coverage/dashboard.js` (nouveau), `.github/workflows/coverage-dashboard.yml` (nouveau)
- **Implémenter :**
  - déclencheurs : `workflow_run` (les deux builds, `completed`), `workflow_dispatch`, `pull_request` filtré par chemins (essai à blanc) ;
  - filtre `workflow_run` : `event == 'push'`, `head_branch == 'master'`, même dépôt ; `permissions: {}` au niveau workflow, `contents: read` + `actions: read` sur le job ; `concurrency: coverage-dashboard` sans annulation ;
  - récupération du dernier run `push` terminé sur `master` de chaque build (`gh run list` / `gh run download`, `GITHUB_TOKEN`) ; artefact absent ou expiré → ligne « indisponible », code 0 ;
  - rendu : en-tête par composant (sha court, date, conclusion, lien, âge ⚠️ > 7 j), badge, tableau cible ; aucun total inter-composants ; artefact `coverage-dashboard` (markdown + JSON) 90 j ;
  - contenu des artefacts parsé en Node uniquement, jamais injecté dans `${{ }}` ni dans le shell.
- **Acceptation :** essai à blanc vert sur la PR ; les chiffres affichés égalent ceux des résumés des builds pour le même sha.

### Phase 2 — Tests et validation — ✅ Complété — Gate #3 en attente
**Contexte :** valider les trois scripts sur des fichiers d'exemple, sans réseau, et la sécurité du workflow.
**Critères de réussite :**
- ✅ Tests verts en local et en CI ; régressions détectées (mutation).
- ✅ Revue des permissions et du filtre `workflow_run` consignée.

#### T2.1 - Tester le résumé dzVents
- **Statut :** ✅ Complété (busted 349/349 = 286 + 63 ; Summary luacov inchangé 820/630 sur 1450, 32 fichiers ; 6 mutations Lua détectées)
- **Agent :** 🟢 QALvin
- **Fichier(s) :** `domoticz/tests/spec/coverage_summary_spec.lua`, fixtures sous `domoticz/tests/spec/fixtures/`
- **Couvrir :** nominal (Total = luacov), paliers aux bornes (0 / 1 / 49.99 / 50 / 79.99 / 80 / 100), rapport absent, TAP avec échec, nom de fichier avec `|`, `<`, `` ` ``, JSON v1.
- **Acceptation :** suite busted complète verte ; mutation sur un palier détectée.

#### T2.2 - Tester les scripts Node
- **Statut :** ✅ Complété (`node --test` 127/127 en local et en CI, étape ajoutée à `coverage-dashboard.yml` ; couverture 98.83 % lignes ; 5 mutations Node détectées)
- **Agent :** 🟢 QALvin
- **Fichier(s) :** `.github/scripts/coverage/*.test.js` (`node --test`, sans dépendance), fixtures associées ; exécution ajoutée au workflow concerné
- **Couvrir :** `tydom-summary.js` (nominal, fichiers absents, seuils/marges, échappement) ; `dashboard.js` (deux composants, un composant indisponible, données périmées, run en échec, JSON invalide ou schéma inconnu, aucun total global).
- **Acceptation :** `node --test` vert en local et en CI.

#### T2.3 - Valider le workflow
- **Statut :** ✅ Complété (essai à blanc run 46643774758 relancé après les builds 46643774517 / 46643774572, chiffres identiques ; permissions, filtre, concurrency, 0 `secrets.` ; actionlint 0, zizmor : `workflow_run` atténué + actions non épinglées = convention du dépôt)
- **Agent :** 🟢 QALvin
- **Fichier(s) :** `docs/plans/015_reports/PHASE_2_COMPLETION_REPORT.md`
- **Couvrir :** essai à blanc sur la PR (n° de run) ; comparaison chiffrée dashboard / résumés ; contrôle permissions, filtre et absence de `secrets.` (actionlint/zizmor si disponibles, sinon relecture consignée).
- **Acceptation :** preuves (commandes, runs) dans le rapport.

### Phase 3 — Documentation — ✅ Complété
**Contexte :** rendre le tableau de bord trouvable et documenter le format.
**Critères de réussite :**
- ✅ Liens vérifiés ; mention « pas de couverture globale » ; ADR 012 avec résultats constatés.

#### T3.1 - Documenter le tableau de bord
- **Statut :** ✅ Complété
- **Agent :** 🟣 DOCly
- **Fichier(s) :** `README.md`, `tydom-bridge/README.md`, `domoticz/tests/README.md`
- **Implémenter :** lien vers le workflow `coverage-dashboard` (et son badge de statut), lecture du tableau et des paliers, conservation des artefacts.
- **Acceptation :** liens vérifiés.

#### T3.2 - Mettre à jour les consignes
- **Statut :** ✅ Complété
- **Agent :** 🟣 DOCly
- **Fichier(s) :** `.github/instructions/qa.instructions.md`, `.github/instructions/dev.instructions.md`
- **Implémenter :** format `component-summary.json` v1, scripts hors `tydom-bridge/`, commande `node --test`.
- **Acceptation :** consignes cohérentes avec la CI.

#### T3.3 - Clôturer ADR et plan
- **Statut :** ✅ Complété (statut global du plan et index `docs/plans/README.md` inchangés : Gate #4 par ⚫ MAINa ; premier `workflow_run` réel « à constater après fusion », consigné dans l'ADR 012 et le rapport)
- **Agent :** 🟣 DOCly
- **Fichier(s) :** `docs/adr/012-*.md`, `docs/adr/009-*.md`, `docs/adr/011-*.md`, ce plan, `docs/plans/README.md`
- **Implémenter :** résultats constatés ADR 012, renvois « Suite : ADR 012 » dans 009 et 011, statuts.
- **Acceptation :** statuts cohérents, index synthétique à jour.

---

## 📊 Résumé par Agent

| Agent | Tâches | Livrable |
|---|---|---|
| 🔵 DEVon | T1.1 – T1.4 | Résumés enrichis, format JSON v1, workflow de tableau de bord |
| 🟢 QALvin | T2.1 – T2.3 | Tests busted et `node --test`, validation du workflow |
| 🟣 DOCly | T3.1 – T3.3 | Documentation, consignes, ADR, plan et index |

---

## 📍 Dépendances entre Phases

```
Phase 1 (code + CI)   → Gate #2 (revue automatique du diff)
    ↓ GO
Phase 2 (tests)       → Gate #3
    ↓ GO
Phase 3 (docs)        → Gate #4
```

Dans la Phase 1 : T1.3 (schéma) avec T1.1 et T1.2 → T1.4.
Après fusion sur `master` : premier déclenchement réel par `workflow_run` à constater (preuve ajoutée au rapport de Phase 3).

---

## ✅ Critères de Succès Globaux

1. Chaque build affiche un tableau par fichier au format luacov (couvertes / manquées / couverture / statut + Total) et un badge.
2. `coverage-dashboard.yml` affiche les deux composants avec sha, date, conclusion, lien et âge ; aucun chiffre global.
3. Valeurs du tableau de bord identiques aux résumés des builds pour le même sha.
4. Workflow de tableau de bord : 0 secret, `contents: read` + `actions: read` uniquement, filtre `workflow_run` strict, exécution < 2 min.
5. Aucun fichier ajouté sous `tydom-bridge/` ; couverture SonarCloud `tydom_bridge` et seuils Jest inchangés.
6. Scripts de résumé testés (busted, `node --test`) en CI.

---

## 🚦 Journal des gates

| Gate | Date | Objet | Décision 👤 | Notes |
|---|---|---|---|---|
| #0 | 2026-12-01 | Choix de solution | ✅ GO | B + C retenus ; A (SonarCloud Lua) et D (Pages) écartés ; écart vs `master` reporté ; badges pour les deux composants, paliers 80/50/1/0 validés ; format « Summary » de `luacov.report.out` ; démarrage après clôture du plan 014. |
| #1 | 2026-12-01 | Validation plan | ✅ GO | PR #251 ; ADR 012 → Acceptée (tri par nom aligné sur le format luacov) ; Phase 1 lancée (🔵 DEVon). 👤 autorise ensuite l'enchaînement de toutes les étapes (« tu peux engager toutes les étapes ») : gates suivants consignés sur preuves, arrêt en cas de blocage. |
| #2 | 2026-12-01 | Validation code phase 1 | ✅ GO (délégation 👤) | busted 286/286, Total 820/630/56.55 % = luacov ; jest 64 verts, 126/132 = coverage-summary.json ; actionlint 0 ; CI PR verte (builds, essai à blanc 46640233013, Sonar, CodeQL). Code-review : 0 bloquant, 1 non bloquant corrigé (concurrency déplacée au niveau du job, groupe distinct pour les PR). Phase 2 lancée (🟢 QALvin). |
| #3 | 2026-12-01 | Validation tests phase 2 | ✅ GO (délégation 👤) | busted 349/349 (Summary luacov inchangé 820/630/1450, 32 fichiers) ; node --test 127/127, couverture scripts 98.83 % lignes / 100 % branches ; 11/11 mutations détectées ; essai à blanc 46643774758 = artefacts du même sha ; actionlint 0, zizmor : `dangerous-triggers` atténué, `unpinned-uses` = convention du dépôt (épinglage par hash hors périmètre, non retenu par défaut) ; CI verte sur 6ecf62d. Phase 3 lancée (🟣 DOCly). |
| #4 | 2026-12-01 | Validation documentation + clôture | ✅ GO (délégation 👤) | Phase 3 DOCly (23cc637 + 9eb2904) : README racine (badge + lien workflow), READMEs composants, consignes QA/DEV, ADR 012 résultats constatés (Acceptée), renvois ADR 009/011 ; 96 liens relatifs vérifiés, 0 manquant ; CI PR verte. Réserves : premier `workflow_run` réel après fusion ; message du commit 23cc637 (créé depuis le poste 👤) sans rapport avec son contenu → squash conseillé à la fusion. Questions tranchées par 👤 : pas de renvoi dans l'ADR 010, pas d'épinglage des actions par hash. |
