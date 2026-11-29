# Phase 2 : Vérification

**Plan :** `docs/plans/012_visibilite-tests-couverture.plan.md`
**Responsable Agent :** 🟢 QALvin (T2.1), ⚫ MAINa (exécution CI T2.2)
**Date Début :** 2026-11-29
**Date Fin :** 2026-11-29
**Statut :** ✅ COMPLÉTÉE — validation 👤 en attente

---

## 📝 Tâches

### T2.1 - Vérifier en local

**Statut :** ✅ DONE

**Fichiers créés / modifiés :** aucun (rapports générés puis supprimés).

**Résultats (preuves) :**
- `npm run test:coverage --prefix tydom-bridge` : ✅ sortie 0, 33/33 tests verts.
- `npm test --prefix tydom-bridge` : ✅ 33/33 tests verts.
- Rapports : ✅ `lcov.info`, `coverage-summary.json`, `jest-results.json`; LCOV avec `SF:app.js`; aucun HTML.
- Couverture Jest de `app.js` : instructions 81,25 % (117/144), branches 75,6 % (31/41), fonctions 75,86 % (22/29), lignes 83,33 % (110/132).
- `git check-ignore` : ✅ `tydom-bridge/coverage/` ignoré.

### T2.2 - Vérifier la CI et Sonar

**Statut :** ✅ DONE

**Résultats (preuves) :**
- Branche de validation `ci/tydom-coverage-sonar`, commit `4108003`.
- `gh workflow run build-tydom.yml --ref ci/tydom-coverage-sonar` : ✅ run [46308042917](https://github.com/vzwingma/domotique/actions/runs/46308042917) vert.
- Jobs : ✅ tests, ✅ SonarCloud, ✅ build/vérification image ARM64 ; publication `latest` ignorée hors `master`.
- Artefact : ✅ `tydom-bridge-coverage`, 7 047 octets.
- Log Sonar : ✅ `Analysing [.../tydom-bridge/coverage/lcov.info]`, aucun chemin non résolu, `ANALYSIS SUCCESSFUL`.
- API SonarCloud, branche `ci/tydom-coverage-sonar` : ✅ couverture 80,8 %, lignes 82,4 %, branches 75,6 %, 136 lignes à couvrir, 24 non couvertes.
- Branche principale SonarCloud : couverture encore 0,0 % tant que le lot n'est pas fusionné dans `master`.

**Notes :**
- L'écart lignes Jest/Sonar (83,33 % vs 82,4 %) vient du dénombrement Sonar (136 lignes à couvrir contre 132 pour Jest). Le critère de cohérence ±0,5 point est donc non atteint sur les lignes, mais les branches sont identiques.
- La détection d'une régression par seuil n'est plus dans le périmètre : aucun seuil bloquant n'a été retenu au Gate #1.

**Ajustement Gate #3 (`jest.config.js` compté à 0 % par Sonar) :**
- Après la fusion de la PR #243, Sonar mesurait sur `master` : 80,8 % de couverture, avec `jest.config.js` à 0 % (2 lignes non couvertes).
- Correctif : `-Dsonar.coverage.exclusions=jest.config.js` dans `scan-sonar`, branche `ci/sonar-coverage-exclusions`, commit `8775301`.
- `npm run test:coverage --prefix tydom-bridge` : ✅ 33/33 tests, pourcentages Jest inchangés.
- Run [46310276672](https://github.com/vzwingma/domotique/actions/runs/46310276672) : ✅ vert, sans publication `latest` hors `master`.
- API SonarCloud, branche `ci/sonar-coverage-exclusions` : ✅ couverture 81,7 %, lignes 83,6 %, branches 75,6 %, 134 lignes à couvrir, 22 non couvertes.
- L'écart sur les lignes entre Jest et Sonar passe à 0,27 point (83,33 % contre 83,6 %) : critère ±0,5 point atteint.

---

## 📊 Synthèse de Phase

**Tâches complétées :** 2/2
**Critères de réussite :**
- ✅ 33/33 tests verts et rapports produits.
- ✅ Résumé, artefact et import Sonar vérifiés en CI.

**Bloqueurs :** Aucun
**❓ Questions pour 👤 :** Fusionner la PR de `ci/sonar-coverage-exclusions` vers `master` ? Cette fusion déclenche aussi la publication de l'image `latest`.
**Prochaine phase :** Phase 3 après validation 👤 (Gate #3)
