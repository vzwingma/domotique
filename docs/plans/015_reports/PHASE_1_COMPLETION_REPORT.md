# Phase 1 : Résumés enrichis et tableau de bord

**Plan :** `docs/plans/015_tableau-de-bord-couverture.plan.md`
**Responsable Agent :** 🔵 DEVon
**Date Début :** 2026-12-01
**Date Fin :** 2026-12-01
**Statut :** ✅ COMPLÉTÉE — validation 👤 en attente (Gate #2)

Commit : `16f5cc0` (`feat(ci): coverage dashboard (plan 015 phase 1)`), branche `docs/plan-015-coverage-dashboard`, PR #251 (ouverte).

---

## 📝 Tâches

### T1.1 - Enrichir le résumé dzVents

**Statut :** ✅ COMPLÉTÉE

**Fichiers :** `domoticz/tests/tools/coverage_summary.lua` (réécrit), `.github/workflows/build-domoticz.yml` (job `test-dzvents`).

- Tableau `Fichier | Lignes couvertes | Manquées | Couverture | Statut`, tous les fichiers dans le même tableau, tri par nom (comme luacov), ligne **Total** (valeurs du `Summary` de `luacov.report.out`), légende, paliers 🟢 ≥ 80 · 🟡 50–79.99 · 🟠 >0–49.99 · ⚪ 0.
- Badge shields.io statique `dzVents · lignes` (`-`→`--`, `_`→`__`, tout octet hors `[A-Za-z0-9.~]` en `%XX` : espace `%20`, `%` `%25`, `·` `%C2%B7`), couleur du palier.
- Noms échappés : nom sûr → `` `nom` `` ; sinon `<code>` avec entités (`|`→`&#124;`, `` ` ``→`&#96;`, `<`/`>`/`&`, et `\ * _ [ ] ~ # !`).
- `--json <chemin>` : JSON v1 écrit à la main (clés ordonnées, chaînes échappées : `"`, `\`, caractères de contrôle). `git`/`run` lus par `os.getenv` (`GITHUB_SHA`, `GITHUB_REF`, `GITHUB_RUN_ID`, `GITHUB_SERVER_URL`, `GITHUB_REPOSITORY`), `null` si absents ; `tests` depuis `coverage/tap.txt` sinon `null`. Rapport absent → message, code 0, JSON écrit avec `coverage.lines: null`.
- Testabilité (pour QALvin, T2.1) : le fichier est un module (`require('tools.coverage_summary')` avec `./?.lua` dans `package.path`) ; le CLI ne s'exécute que si `arg[0]` se termine par `coverage_summary.lua` (donc pas sous busted). Fonctions exposées : `parseTap`, `parseReport`, `statusOf`, `colorOf`, `encodeBadgePart`, `badgeUrl`, `escapeText`, `formatName`, `renderMarkdown(model)`, `jsonString`, `jsonObject`, `encodeJson`, `buildSummary(model, getenv, now)`, `parseArgs`, `run(args, {write, writeError, getenv, now})`.
- Workflow : `lua5.3 tools/coverage_summary.lua --json coverage/component-summary.json >> "$GITHUB_STEP_SUMMARY"` ; `retention-days: ${{ github.ref == 'refs/heads/master' && 90 || 14 }}` (le JSON est dans `domoticz/tests/coverage/`, déjà uploadé).
- Écarts mineurs assumés : parsing luacov tolérant aux espaces dans les noms (`(.-)%s+`) ; code de sortie 2 seulement si `--json` est donné sans chemin (erreur d'usage).

### T1.2 - Extraire et enrichir le résumé tydom-bridge

**Statut :** ✅ COMPLÉTÉE

**Fichiers :** `.github/scripts/coverage/tydom-summary.js` (nouveau), `.github/scripts/coverage/lib.js` (nouveau, partagé), `.github/workflows/build-tydom.yml`.

- Node sans dépendance, CommonJS, fonctions exportées (`parseCoverageSummary`, `parseTests`, `readJestConfig`, `buildSummary`, `parseArgs`, `main`), exécution si `require.main === module`.
- Lit `tydom-bridge/coverage/coverage-summary.json` + `jest-results.json` (sinon `tests: null`) et `tydom-bridge/jest.config.js` (`coverageThreshold.global`, `collectCoverageFrom` pour le périmètre). Sortie : badge `tydom-bridge · lignes`, tableau par fichier (chemins relatifs à `tydom-bridge`), Total, tableau des 4 métriques avec seuil et marge (❌ si négative). Phrase « aucune couverture dzVents » supprimée.
- Écrit `tydom-bridge/coverage/component-summary.json` (dossier déjà uploadé ; gitignored ; exclu de l'analyse Sonar par `coverage/**`). Fichier absent → message, code 0.
- Workflow : étape inline remplacée par `node .github/scripts/coverage/tydom-summary.js` ; `retention-days` 90 sur master / 14 ailleurs ; job `scan-sonar` inchangé (`lcov.info` toujours fourni).
- Aucun fichier ajouté sous `tydom-bridge/` ; `jest.config.js` et `sonar-project.properties` inchangés.

### T1.3 - Format commun `component-summary.json` v1

**Statut :** ✅ COMPLÉTÉE

Schéma documenté en commentaire en tête de `.github/scripts/coverage/dashboard.js`. Les deux producteurs écrivent les mêmes clés dans le même ordre (vérifié : `schemaVersion,component,label,scope,tool,tests,coverage,thresholds,files,git,run,generatedAt` des deux côtés, y compris sur les artefacts CI). Choix : `run.id` est une **chaîne** ; `pct` est un nombre 0–100 (2 décimales) ; `files[]` triés par chemin.

### T1.4 - Workflow de tableau de bord

**Statut :** ✅ COMPLÉTÉE

**Fichiers :** `.github/scripts/coverage/dashboard.js`, `.github/scripts/coverage/lib.js`, `.github/workflows/coverage-dashboard.yml` (nouveaux).

- Déclencheurs : `workflow_run` (`Build Domoticz ARM Docker Image`, `Build Tydom Bridge ARM64 Docker Image` — noms vérifiés dans les `name:`), `workflow_dispatch`, `pull_request` (`branches: [master]`, chemins `.github/scripts/coverage/**`, `.github/workflows/coverage-dashboard.yml`, `domoticz/tests/tools/**`). Condition du job conforme à la consigne.
- `permissions: {}` au niveau workflow ; job : `contents: read`, `actions: read` ; `concurrency: coverage-dashboard` (`cancel-in-progress: false`) ; `timeout-minutes: 10` ; `actions/checkout@v7` (`persist-credentials: false`), `actions/setup-node@v7`, `actions/upload-artifact@v7` (versions déjà utilisées) ; 0 `secrets.` ; `GH_TOKEN: ${{ github.token }}` seule expression de donnée.
- `dashboard.js` orchestre via `child_process.execFileSync('gh', [...])` (pas de shell ; valeurs en arguments, `--branch=<nom>` pour qu'un nom de branche ne soit jamais pris pour une option) : `gh run list --repo … --workflow … --branch=master --event push --status completed -L 1 --json databaseId,headSha,conclusion,createdAt,url` puis `gh run download <id> -n <artefact> -D <dir>`. Run inexistant, artefact absent/expiré, JSON illisible ou schéma ≠ 1 → ligne « indisponible », code 0. Le contenu des artefacts n'est lu que par `JSON.parse`, validé (`validateSummary`), et tous les textes passent par `escapeText` ; l'URL de run du JSON n'est affichée que si elle correspond à `https://github.com/<o>/<r>/actions/runs/<n>`.
- Rendu : par composant, en-tête (sha court, date, âge ⚠️ > 7 j, conclusion, lien du run), badge, tableau cible (+ métriques/seuils pour tydom) ; aucun total inter-composants. Sorties : `$GITHUB_STEP_SUMMARY` + artefact `coverage-dashboard` (`dashboard.md` + `dashboard.json`, `retention-days: 90`).
- **Essai à blanc sur PR (approche retenue)** : sur `pull_request`, `dashboard.js` affiche, en plus de la référence `master`, le dernier run terminé de la branche de la PR (`GITHUB_HEAD_REF`, lu dans l'environnement, aucune expression de workflow). Cela montre un rendu réel avant la première fusion, car les anciens artefacts master n'ont pas de JSON v1 (« indisponible » proprement affiché). Limite connue : le run du tableau de bord démarre en même temps que les builds du même commit ; il lit alors le run précédent de la branche (sans JSON v1) → relancer le workflow (`gh run rerun`) une fois les builds terminés (fait, cf. preuves).
- Conçu pour QALvin (T2.2) : fonctions pures exportées (`ageInDays`, `formatAge` avec `now` injectable, `validateSummary`, `renderHeader`, `renderEntry`, `renderDashboard(entries, now)`, `buildDashboardJson`, `collectReference` avec `run` injectable) ; mode hors-ligne `--artifacts-dir <dossier>` (attend `<dossier>/dzvents/component-summary.json` et `<dossier>/tydom-bridge/component-summary.json`) ; `--now <ISO>`.

---

## 🧪 Preuves (commandes et résultats réels)

Lua (WSL Ubuntu-24.04, scripts `.sh` LF hors dépôt dans le dossier `files/` de session ; git jamais lancé depuis WSL) :

| Commande | Résultat |
|---|---|
| `rm -rf coverage; mkdir -p coverage; busted --coverage -o TAP \| tee coverage/tap.txt` | `1..286`, **286 tests verts**, exit 0 |
| `luacov` | exit 0 ; Summary `Total 820 630 56.55%` |
| `lua5.3 tools/coverage_summary.lua --json coverage/component-summary.json` (avec `GITHUB_SHA`, `GITHUB_REF`, `GITHUB_RUN_ID`, `GITHUB_SERVER_URL`, `GITHUB_REPOSITORY`) | exit 0 ; tableau 32 fichiers + `**Total** 820 / 630 / 56.55 % 🟡` ; badge `…/badge/dzVents%20%C2%B7%20lignes-56.55%20%25-yellow` |
| Comparaison JSON ↔ `luacov.report.out` (script node ad hoc) | 32 fichiers identiques (chemin, hits, missed, pct) ; Total 820 / 1450 / 56.55 identique ; JSON v1 parsé par `JSON.parse` ; `git`/`run` renseignés ; `tests` {286, 0, 0, 286} |
| Script Lua ad hoc (hors dépôt) : paliers 0 / 0.01 / 1 / 49.99 / 50 / 79.99 / 80 / 100, encodage badge, noms `a\|b\`c<d>`, nom avec espace, TAP avec échec et skip, JSON échappé, rapport absent (code 0), `--json` sans chemin (code 2) | tous `OK` |

Node :

| Commande | Résultat |
|---|---|
| `npm run test:coverage --prefix tydom-bridge` | 2 suites, **64 tests verts** ; Lines 95.45 % (126/132), Branches 95.12 %, Functions 86.2 %, Statements 95.13 % ; seuils Jest respectés |
| `node --check` sur `dashboard.js`, `lib.js`, `tydom-summary.js` | exit 0 (3/3) |
| `node .github/scripts/coverage/tydom-summary.js` | exit 0 ; `app.js 126 / 6 / 95.45 % 🟢`, Total identique à `coverage-summary.json` ; marges +2.45 / +2.12 / +2.20 / +2.13 pt ; `component-summary.json` valide (`JSON.parse`) |
| `tydom-summary.js --dir <dossier inexistant>` | exit 0 ; messages « indisponible » ; JSON avec `null` |
| `dashboard.js --artifacts-dir <2 JSON locaux> --now 2026-12-01T12:00:00Z` | exit 0 ; deux sections cohérentes (Total dzVents 820/630/56.55 %, tydom 126/6/95.45 %), aucun total global |
| `dashboard.js --artifacts-dir <dossier vide>` / JSON illisible / `schemaVersion: 2` | exit 0 ; « indisponible » (3 motifs distincts) |
| `dashboard.js --repo vzwingma/domotique` (réseau réel, avant PR) | exit 0 ; run master `b998086` listé, artefact sans JSON v1 → « indisponible » |
| Faux `gh` injecté (run en échec ancien, artefact expiré, branche `feat/x; rm -rf /`) | arguments passés tels quels sans shell ; âge 11 j ⚠️, conclusion ❌ ; « indisponible » ; sortie correcte |

Lint des workflows : `actionlint` 1.7.12 (binaire Windows téléchargé depuis les releases `rhysd/actionlint`) sur `coverage-dashboard.yml`, `build-tydom.yml`, `build-domoticz.yml` → **0 anomalie**, exit 0. `zizmor` non lancé. `grep secrets.` dans `coverage-dashboard.yml` : aucun.

CI de la PR #251 (commit `16f5cc0`) :

| Workflow / run | Résultat |
|---|---|
| Build Domoticz ARM Docker Image — run 46640232762 | ✅ success ; job `Tests dzVents (Lua)` vert ; artefact `dzvents-coverage` (`expires_at` 2026-12-15 = 14 j hors master) contient `component-summary.json` |
| Build Tydom Bridge ARM64 Docker Image — run 46640232894 | ✅ success ; `Tests unitaires`, `SonarCloud Scan`, `Build et vérification image` verts ; artefact `tydom-bridge-coverage` (14 j) contient `component-summary.json` + `lcov.info` |
| Coverage Dashboard (essai à blanc) — run 46640233013 | ✅ success (tentative 1 : lancée avant la fin des builds → run précédent sans JSON, « indisponible » ; tentative 2 après les builds : rendu réel des deux composants) |
| CodeQL, SonarCloud Code Analysis, GitGuardian | ✅ |

Chiffres CI (artefacts téléchargés) : dzVents 820/1450, 56.55 %, 286 tests, 32 fichiers = Summary luacov du même run (`Total 820 630 56.55%`) ; tydom-bridge 126/132, 95.45 %, 64 tests, = `coverage-summary.json` du même run. `dashboard.md` de la tentative 2 affiche les mêmes valeurs et les mêmes tableaux (sha `16f5cc0`, conclusion ✅, lien run, âge < 1 h, badges). Le contenu des résumés d'étape (`$GITHUB_STEP_SUMMARY`) n'est pas lisible via l'API : vérifié par équivalence (mêmes fonctions de rendu, artefacts et `dashboard.md`).

---

## 📁 Fichiers de la phase

- Modifiés : `domoticz/tests/tools/coverage_summary.lua`, `.github/workflows/build-domoticz.yml`, `.github/workflows/build-tydom.yml`, `docs/plans/015_tableau-de-bord-couverture.plan.md` (statuts Phase 1), ce rapport.
- Créés : `.github/scripts/coverage/lib.js`, `.github/scripts/coverage/tydom-summary.js`, `.github/scripts/coverage/dashboard.js`, `.github/workflows/coverage-dashboard.yml`.
- Non touchés (vérifié par `git diff --stat`) : `domoticz/scripts/dzVents/`, `tydom-bridge/` (aucun ajout), `jest.config.js`, config SonarCloud, `docs/plans/README.md`, README, ADR.

---

## 📊 Synthèse de Phase

**Tâches complétées :** 4/4
**Critères de réussite :** les deux builds publient tableau + badge + JSON v1 (CI vérifiée) ; `coverage-dashboard.yml` vert en essai à blanc, permissions minimales, 0 `secrets.` ; aucun fichier ajouté sous `tydom-bridge/`, `jest.config.js`/Sonar/dzVents inchangés.
**Bloqueurs :** Aucun
**Risques / points d'attention :**
- Premier `workflow_run` réel seulement après fusion sur `master` (non testable avant) ; à constater en Phase 3.
- Sur PR, `git.sha` du JSON = commit de fusion (`GITHUB_SHA` d'un `pull_request`) ≠ sha de tête affiché par le tableau de bord (issu de `gh run list`) ; sur `master` ils coïncident.
- Aucun test automatisé des nouveaux scripts à ce stade (Phase 2, QALvin) ; pas d'écriture de spec.
- Mise en forme des noms de fichiers à caractères spéciaux : `<code>` + entités (choix documenté) ; à confirmer par QALvin.
- `docs/plans/README.md` non modifié (statut global du plan inchangé : 🔄 En cours).
**❓ Questions pour 👤 :** —
**Prochaine phase :** Phase 2 (🟢 QALvin) après validation 👤 (Gate #2)

## 🔍 Revue automatique (avant Gate #2)

- Code-review : 0 bloquant ; 1 non bloquant corrigé par MAINa — `concurrency` déplacée du workflow vers le job `dashboard` de `coverage-dashboard.yml` (un run ignoré par le filtre `workflow_run` n'annule plus un run master en attente), groupe distinct pour les essais à blanc de PR. actionlint : 0 anomalie.
