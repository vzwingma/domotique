# Phase 2 : Seuils bloquants

**Plan :** `docs/plans/013_couverture-seuils-tydom-bridge.plan.md`
**Responsables Agents :** 🔵 DEVon (T2.1), 🟢 QALvin (T2.2)
**Date Début :** 2026-12-01
**Date Fin :** 2026-12-01
**Statut :** ✅ COMPLÉTÉE — validation 👤 en attente

---

## 📝 Tâches

### T2.1 - Configurer `coverageThreshold`

**Agent :** 🔵 DEVon
**Statut :** ✅ DONE

**Fichiers créés / modifiés :** `tydom-bridge/jest.config.js` (commit `519a8c1`).

**Résultats (preuves) :**
- `coverageThreshold.global` = `{ lines: 93, statements: 93, branches: 93, functions: 84 }` (valeurs du Gate #2). Commentaire de configuration mis à jour (seuils bloquants à cliquet, ADR 010).
- Aucune nouvelle dépendance ; `app.js`, `package.json` et workflow inchangés.
- `npm run test:coverage --prefix tydom-bridge` : 64/64 ; 95,13 % instructions, 95,12 % branches, 86,2 % fonctions, 95,45 % lignes (au-dessus des seuils).
- Note de traçabilité : le commit `519a8c1` est intitulé `docs(plan): update status to Phase 2…` mais contient aussi le changement de `jest.config.js` (+6/−1) avec la mise à jour du plan (+7/−4).

### T2.2 - Vérifier le blocage

**Agent :** 🟢 QALvin
**Statut :** ✅ DONE

**Fichiers créés / modifiés :** ce rapport uniquement. `jest.config.js` modifié temporairement puis restauré (`git checkout --`) ; `tydom-bridge/coverage/` supprimé.

#### 1. Blocage local (seuil `functions` temporairement à 100, non commité)

| Étape | Commande | Résultat |
|---|---|---|
| Seuil à 100, **sans** couverture | `npm test --prefix tydom-bridge` | ✅ sortie 0, 64/64 : le seuil n'est pas appliqué hors `test:coverage` (critère « `npm test` inchangé »). |
| Seuil à 100, **avec** couverture | `npm run test:coverage --prefix tydom-bridge` | ❌ **sortie 1**. Tests 64/64 verts, mais : `Jest: Coverage for functions (86.2%) does not meet "global" threshold (100%)`. |
| Restauration | `git checkout -- tydom-bridge/jest.config.js` | ✅ `git status --short` vide, `git diff --stat` vide, ligne 18 : `functions: 84`. |
| Vraie config | `npm run test:coverage --prefix tydom-bridge` | ✅ sortie 0, 64/64 ; 95,13 / 95,12 / 86,2 / 95,45 %. |
| Nettoyage | suppression de `tydom-bridge/coverage/` | ✅ `Test-Path` → `False`. |

Écart de libellé : le message réel de Jest est `Coverage for functions (86.2%) does not meet "global" threshold (100%)`, et non « coverage threshold for functions (100%) not met » (formulation des anciennes versions de Jest). Même sémantique : métrique, mesure et seuil sont nommés, et la sortie est ≠ 0.

La preuve porte sur le seuil `functions` ; les trois autres (lignes, instructions, branches) sont déclarés dans la même clé `global` mais n'ont pas été individuellement mis en échec.

#### 2. Run CI de la branche

Run [46603769270](https://github.com/vzwingma/domotique/actions/runs/46603769270) — workflow « Build Tydom Bridge ARM64 Docker Image », branche `test/tydom-coverage-phase1`, SHA `519a8c18d5cd1a8adbd172cb1a293d2a2b20b631`, déclenché par `workflow_dispatch` (la branche n'est pas dans les `push` du workflow). `gh run watch … --exit-status` : terminé, statut `completed`/`success` (durée ≈ 65 s).

| Job | Statut | Détail |
|---|---|---|
| Tests unitaires (`test`) | ✅ success | `npm ci`, `npm run test:coverage` (avec seuils), résumé du job, upload de l'artefact : toutes les étapes en succès. |
| SonarCloud Scan (`scan-sonar`) | ✅ success | Téléchargement de l'artefact de couverture, analyse `tydom_bridge`. |
| Build et vérification image ARM64 (`build-tydom`) | ✅ success | Build local sans push, vérification arch / Node / tydom-client / OpenSSL. |
| Build and push ARM64 image (`publish-tydom`) | ⏭️ skipped | Attendu : publication réservée à `master`. |

- Artefact `tydom-bridge-coverage` : présent (8 440 octets, non expiré).
- Mesure SonarCloud (API, branche `test/tydom-coverage-phase1`) :

| Métrique | Valeur |
|---|---|
| `coverage` | **95,4 %** |
| `line_coverage` | 95,5 % |
| `branch_coverage` | 95,1 % |
| `uncovered_lines` | 6 |

Identique à la mesure de la Phase 1 (les tests n'ont pas changé). L'API ne permet pas d'afficher la révision de l'analyse (`project_analyses/search` refuse les branches non `LONG`) : la correspondance avec le SHA `519a8c1` repose sur le succès du job `scan-sonar` de ce run, pas sur la révision lue côté Sonar.

#### 3. La chaîne CI s'arrête si le job `test` échoue

Preuve **statique** (lecture de `.github/workflows/build-tydom.yml`) ; aucun commit rouge poussé, aucune exécution CI en échec provoquée.

| Élément | Constat |
|---|---|
| `scan-sonar` | `needs: [ test ]` (direct). |
| `build-tydom` | `needs: [ test ]` (direct). |
| `publish-tydom` | `needs: [ build-tydom, scan-sonar ]` : dépend de `test` **transitivement** (pas de `needs: test` direct). Sans `if: always()` / `!cancelled()` sur ces jobs, un job dont un `needs` n'est pas en succès est ignoré, ce qui se propage jusqu'à `publish-tydom`. Son `if:` ne porte que sur la branche et l'événement. |
| Étape « Run unit tests with coverage » | `npm run test:coverage` sans `continue-on-error` : un seuil non atteint (sortie 1) fait échouer le job `test`. |
| Étapes « Publish test and coverage summary » et « Upload coverage report » | `if: always()` : elles s'exécutent même après échec des tests ; résumé et artefact restent disponibles pour le diagnostic. Le résumé gère l'absence de rapport. |
| `scan-sonar` après échec de `test` | Ignoré (condition par défaut `success()`), donc aucune analyse Sonar sur une couverture sous seuil. |

Limite : le comportement « jobs ignorés » est la sémantique documentée de GitHub Actions pour `needs`, déduite du fichier ; le run 46603769270 ne l'a pas exercée (tous les `needs` étaient verts, et `publish-tydom` a été ignoré pour une autre raison, sa condition `if`).

#### Détection de régression

Le seuil est lui-même la détection : porté à 100, il fait échouer `test:coverage` (sortie 1) alors que les 64 tests passent, et la restauration rétablit la sortie 0. Aucun code de production ni test modifié.

---

## 📊 Synthèse de Phase

**Tâches complétées :** 2/2 (T2.1 🔵 DEVon, T2.2 🟢 QALvin)
**Tests :** 64/64 verts (2 suites) ; aucun test ajouté, ignoré ou désactivé.
**Couverture Jest (`app.js`) :** 95,13 % instructions · 95,12 % branches · 86,2 % fonctions · 95,45 % lignes ; seuils 93 / 93 / 84 / 93.
**Critères de réussite :**
- ✅ `coverageThreshold.global` présent avec les valeurs validées (lignes 93, instructions 93, branches 93, fonctions 84).
- ✅ Un seuil non atteint fait échouer `test:coverage` (sortie 1, message Jest). L'arrêt de la chaîne CI avant Sonar et Docker est établi par lecture du workflow (`needs`), non par un run rouge.
- ✅ `npm test` (sans couverture) reste vert avec le seuil à 100 : le seuil n'y est pas appliqué.
- ✅ Run CI `46603769270` : jobs `test`, `scan-sonar` et `build-tydom` verts, `publish-tydom` ignoré (hors `master`) ; Sonar branche 95,4 %.

**Hygiène :** `git status` vide après restauration ; `tydom-bridge/coverage/` supprimé ; rien commité ni poussé ; branche inchangée.
**Bloqueurs :** Aucun
**❓ Questions pour 👤 (Gate #3) :**
1. Une exécution CI en échec volontaire (branche jetable) pour observer le saut de `scan-sonar` / `build-tydom` est-elle souhaitée, ou la preuve par lecture du workflow suffit-elle ?
2. Valider le seuil de fonctions à 84 % : une seule fonction perdue (25 → 24/29 = 82,76 %) fait échouer la CI (compromis déjà identifié dans l'ADR 010).

**Prochaine phase :** Phase 3 (documentation, 🟣 DOCly) après validation 👤 (Gate #3)
