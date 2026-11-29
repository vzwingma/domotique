# Phase 1 : Publication CI de la couverture

**Plan :** `docs/plans/012_visibilite-tests-couverture.plan.md`
**Responsable Agent :** 🔵 DEVon
**Date Début :** 2026-11-29
**Date Fin :** 2026-11-29
**Statut :** ✅ COMPLÉTÉE — validation 👤 en attente (Gate #2)

---

## 📝 Tâches

### T1.1 - Configurer la couverture Jest

**Statut :** ✅ DONE
**Fichiers :** `tydom-bridge/jest.config.js`, `tydom-bridge/package.json`

- `jest.config.js` : `collectCoverageFrom: ['app.js']`, `coverageDirectory: 'coverage'`, `coverageReporters: ['text-summary', 'lcovonly', 'json-summary']`. Aucun `coverageThreshold`, aucun rapport HTML.
- `package.json` : `test` inchangé (`jest --runInBand --forceExit`) ; ajout de `test:coverage` = `jest --runInBand --forceExit --coverage --json --outputFile=coverage/jest-results.json`.
- Preuve : `npm run test:coverage --prefix tydom-bridge` → 33/33 tests verts ; `coverage/` contient `lcov.info` (3097 o, `SF:app.js`), `coverage-summary.json` (669 o), `jest-results.json` (37369 o) ; aucun HTML.
- Preuve : `npm test --prefix tydom-bridge` → `Test Suites: 1 passed`, `Tests: 33 passed, 33 total`.
- Couverture `app.js` mesurée : instructions 81,25 % (117/144), branches 75,6 % (31/41), fonctions 75,86 % (22/29), lignes 83,33 % (110/132) — identique à la mesure de départ du plan.

### T1.2 - Ignorer les rapports générés

**Statut :** ✅ DONE
**Fichiers :** `.gitignore`

- Ajout de `tydom-bridge/coverage/` après `tydom-bridge/node_modules`.
- Preuve : `git check-ignore -v tydom-bridge/coverage/lcov.info` → `.gitignore:7:tydom-bridge/coverage/` ; `git status --short` ne montre aucun fichier de `coverage/`.

### T1.3 - Publier résumé et artefact GitHub Actions

**Statut :** ✅ DONE
**Fichiers :** `.github/workflows/build-tydom.yml` (job `test`)

- `permissions: contents: read` ajouté au job `test`.
- Étape `npm run test:coverage` (remplace `npm test` dans la CI).
- Étape « Publish test and coverage summary » (`if: always()`) : script Node en ligne écrivant dans `GITHUB_STEP_SUMMARY` tests réussis/total, lignes, branches, fonctions, instructions, périmètre `tydom-bridge/app.js` et mention « aucune couverture dzVents ». Fichiers absents ou illisibles tolérés (message « indisponible », étape sans échec).
- Étape `actions/upload-artifact@v7` (`if: always()`), artefact `tydom-bridge-coverage`, chemin `tydom-bridge/coverage/`, `retention-days: 14`, `if-no-files-found: warn`.
- Versions : `gh api` confirme les tags `actions/upload-artifact@v7` (dernière release v7.0.2) et `actions/download-artifact@v8` (v8.0.2) ; `checkout@v7` et `setup-node@v7` existants conservés.
- Preuve YAML : `python yaml.safe_load` OK (jobs `test`, `scan-sonar`, `build-tydom`, `publish-tydom`).
- Preuve résumé : script exécuté localement avec `GITHUB_STEP_SUMMARY` temporaire → `33 / 33`, Lignes 83.33 %, Branches 75.6 %, Fonctions 75.86 %, Instructions 81.25 %, périmètre + dzVents. Cas fichiers absents (via `bash`/WSL, qui n'a pas reçu la variable d'environnement : sortie console) → messages « indisponible », code retour 0. Fichiers temporaires supprimés.

### T1.4 - Transmettre la couverture à SonarCloud

**Statut :** ✅ DONE
**Fichiers :** `.github/workflows/build-tydom.yml` (job `scan-sonar`)

- Étape `actions/download-artifact@v8` (`name: tydom-bridge-coverage`, `path: tydom-bridge/coverage`) avant le scan.
- Args ajoutés : `-Dsonar.sources=.`, `-Dsonar.tests=tests`, `-Dsonar.exclusions=node_modules/**,coverage/**,tests/**`, `-Dsonar.javascript.lcov.reportPaths=coverage/lcov.info` (relatifs à `projectBaseDir=tydom-bridge` ; `SF:app.js` dans le LCOV).
- Jobs `build-tydom` et `publish-tydom` non modifiés ; aucun fichier Docker touché.

---

## 📊 Synthèse de Phase

**Tâches complétées :** 4/4
**Critères de réussite :**
- ✅ `test:coverage` produit `lcov.info`, `coverage-summary.json`, `jest-results.json`.
- ✅ Aucun seuil de couverture bloquant.
- ✅ Résumé et artefact en `if: always()`.
- ✅ `scan-sonar` reçoit le LCOV et un périmètre explicite (import réel en CI à vérifier en Phase 2, T2.2).

**Réserves :**
- Le workflow n'a pas été exécuté sur GitHub : rendu du résumé, artefact et import Sonar à confirmer en T2.2.
- Pas de `permissions` posées sur `scan-sonar` (comportement existant conservé, pour ne pas altérer le scan Sonar).
- `docs/plans/README.md` était déjà modifié avant cette phase (hors périmètre, non touché).

**Bloqueurs :** Aucun
**❓ Questions pour 👤 :** —
**Prochaine phase :** Phase 2 après validation 👤 (Gate #2)
