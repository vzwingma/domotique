# Plan d'Action 012 — Visibilité des tests et de la couverture

**Document :** `docs/plans/012_visibilite-tests-couverture.plan.md`
**Date de création :** 2026-11-29
**Statut :** ✅ Complété (2026-11-29) — Gates #0 à #4 ✅ GO
**Objectif Prioritaire :** HIGH
**ADR associé :** `docs/adr/009-visibilite-tests-couverture-par-composant.md` — `Acceptée` au Gate #1

---

## 🎯 Objectif Global

Les tests Jest du bridge Tydom existent, mais leurs résultats et leur couverture ne sont pas visibles en CI ni transmis à SonarCloud.
Le lot rend visibles, sans les extrapoler au dépôt entier, les résultats et la couverture de `tydom-bridge/app.js`, et prépare la trajectoire de couverture dzVents.

### Solution retenue (Gate #0)

Option B : résumé GitHub Actions et artefact de couverture, puis transmission du LCOV de `tydom-bridge/app.js` à SonarCloud dans le job existant `scan-sonar`.

### Mesure de départ

- `npm test --prefix tydom-bridge -- --coverage --coverageReporters=text --collectCoverageFrom=app.js` : 33/33 tests verts.
- `app.js` : 81,25 % instructions, 75,6 % branches, 75,86 % fonctions, 83,33 % lignes.
- dzVents : 32 scripts Lua versionnés, aucune suite de tests ni couverture mesurée.

### Trajectoire proposée

1. Rendre visible la couverture existante du bridge (ce plan).
2. Observer les valeurs dans SonarCloud, puis définir des seuils et la cible du bridge.
3. Choisir et outiller un socle de tests dzVents compatible avec la version Lua de Domoticz (ADR dédié).
4. Couvrir les flux critiques : `scenePhase`, présence, Tydom, groupes et health check.
5. Étendre aux autres flux et relever progressivement les seuils par composant.

---

## 🛠️ Phases

### Phase 1 — Publication CI de la couverture — ✅ Complété
**Contexte :** `build-tydom.yml` exécute `npm test` sans couverture ; `scan-sonar` repart d'un checkout neuf et ne reçoit aucun rapport.
**Critères de réussite :**
- ✅ `npm run test:coverage --prefix tydom-bridge` produit `lcov.info`, `coverage-summary.json` et `jest-results.json`.
- ✅ Aucun seuil de couverture bloquant n'est ajouté.
- ✅ Le résumé et l'artefact sont publiés même si les tests échouent.
- ✅ `scan-sonar` reçoit le LCOV et un périmètre Sonar explicite.

#### T1.1 - Configurer la couverture Jest
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `tydom-bridge/jest.config.js`, `tydom-bridge/package.json`
- **Implémenter :**
  - collecte limitée à `app.js`, rapports `text-summary`, `lcovonly` et `json-summary`
  - aucun `coverageThreshold`
  - script `test:coverage` produisant aussi `coverage/jest-results.json`
- **Acceptation :** commande verte en local, trois fichiers produits, `npm test` inchangé.

#### T1.2 - Ignorer les rapports générés
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `.gitignore`
- **Implémenter :** ignorer `tydom-bridge/coverage/`.
- **Acceptation :** aucun rapport généré n'apparaît dans `git status`.

#### T1.3 - Publier résumé et artefact GitHub Actions
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `.github/workflows/build-tydom.yml`
- **Implémenter :**
  - exécuter `test:coverage` dans le job `test`
  - publier tests réussis/total, lignes, branches, fonctions et instructions dans `GITHUB_STEP_SUMMARY`
  - mentionner le périmètre `tydom-bridge/app.js` et l'absence de couverture dzVents
  - publier l'artefact `tydom-bridge-coverage` (14 jours) avec `if: always()`
- **Acceptation :** YAML valide, permissions minimales, absence de rapport toléré.

#### T1.4 - Transmettre la couverture à SonarCloud
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `.github/workflows/build-tydom.yml`
- **Implémenter :**
  - télécharger l'artefact dans `tydom-bridge/coverage/`
  - déclarer `sonar.javascript.lcov.reportPaths=coverage/lcov.info`, `sonar.sources=.`, `sonar.tests=tests`
  - exclure `node_modules/**` et `coverage/**`
- **Acceptation :** chemins relatifs à `projectBaseDir=tydom-bridge`; jobs Docker inchangés.

### Phase 2 — Vérification — ✅ Complété
**Contexte :** valider la publication sans changer les tests ni le code applicatif.
**Critères de réussite :**
- ✅ 33/33 tests verts et rapports de couverture produits.
- ✅ Résumé, artefact et import Sonar sont vérifiés en CI si les accès sont disponibles.

#### T2.1 - Vérifier en local
- **Agent :** 🟢 QALvin
- **Fichier(s) :** `tydom-bridge/`
- **Couvrir :** exécution de la couverture, présence des rapports, `git status` propre.
- **Acceptation :** 33/33 verts et pourcentages relevés.

#### T2.2 - Vérifier la CI et Sonar
- **Agent :** 🟢 QALvin
- **Fichier(s) :** run GitHub Actions du lot
- **Couvrir :** résumé, artefact, log Sonar, tableau de bord et build Docker.
- **Acceptation :** LCOV lu sans chemin non résolu ; couverture Sonar non nulle, cohérente à ±0,5 point.

### Phase 3 — Documentation — ✅ Complété
**Contexte :** documenter la commande, les rapports et le périmètre réel.
**Critères de réussite :**
- ✅ Les README et consignes citent la commande de couverture.
- ✅ Aucune documentation n'annonce de couverture dzVents ou globale du dépôt.
- ✅ ADR, plan et index sont synchronisés.

#### T3.1 - Mettre à jour la documentation
- **Agent :** 🟣 DOCly
- **Fichier(s) :** `README.md`, `tydom-bridge/README.md`, `.github/instructions/dev.instructions.md`, `.github/instructions/qa.instructions.md`
- **Implémenter :** commande, emplacement des résultats, absence provisoire de seuil et limites.
- **Acceptation :** liens vérifiés et périmètre explicite.

#### T3.2 - Clôturer ADR et plan
- **Agent :** 🟣 DOCly
- **Fichier(s) :** `docs/adr/009-visibilite-tests-couverture-par-composant.md`, ce plan, `docs/plans/README.md`
- **Implémenter :** statuts finaux et synthèse des preuves.
- **Acceptation :** statuts cohérents et index synthétique à jour.

---

## 📊 Résumé par Agent

| Agent | Tâches | Livrable |
|---|---|---|
| 🔵 DEVon | T1.1 – T1.4 | Configuration Jest, `.gitignore` et workflow CI |
| 🟢 QALvin | T2.1 – T2.2 | Preuves locales et vérification CI/Sonar |
| 🟣 DOCly | T3.1 – T3.2 | Documentation, ADR, plan et index synchronisés |

---

## 📍 Dépendances entre Phases

```
Phase 1 (code)    → Gate #2
    ↓ GO
Phase 2 (tests)   → Gate #3
    ↓ GO
Phase 3 (docs)    → Gate #4
```

---

## ✅ Critères de Succès Globaux

1. Le résumé GitHub affiche 33/33 tests verts et les quatre pourcentages de `app.js`.
2. L'artefact contient `lcov.info`, `coverage-summary.json` et `jest-results.json`.
3. Aucun seuil bloquant n'est introduit avant observation des valeurs Sonar.
4. SonarCloud importe le LCOV et n'analyse pas `tests/**` comme source.
5. Les rapports ne sont ni commités ni embarqués dans l'image Docker.
6. La documentation distingue la couverture mesurée du bridge de l'absence de couverture dzVents.

---

## 🚦 Journal des gates

| Gate | Date | Objet | Décision 👤 | Notes |
|---|---|---|---|---|
| #0 | 2026-11-29 | Choix de solution | ✅ GO | Option B : résumé/artefact GitHub + LCOV SonarCloud. |
| #1 | 2026-11-29 | Validation plan | ✅ GO | Priorité : faire apparaître les valeurs dans SonarCloud ; aucun seuil bloquant dans ce lot. ADR 009 acceptée. |
| #2 | 2026-11-29 | Validation code | ✅ GO | Tests locaux 33/33 ; YAML valide ; code-review : aucun problème significatif. |
| #3 | 2026-11-29 | Validation tests | 🔁 AJUSTER | Retour 👤 : Sonar compte `jest.config.js` à 0 %. Correctif : `sonar.coverage.exclusions=jest.config.js` (PR `ci/sonar-coverage-exclusions`). |
| #3 | 2026-11-29 | Validation tests (après ajustement) | ✅ GO | PR #244 fusionnée ; SonarCloud `master` : couverture 81,7 %, lignes 83,6 %, branches 75,6 %, 22 lignes non couvertes. |
| #4 | 2026-11-29 | Validation documentation | ✅ GO | README, README bridge, consignes DEV/QA, ADR 009, plan et index synchronisés. Plan clôturé. |
