# Phase 2 : Tests et validation

**Plan :** `docs/plans/015_tableau-de-bord-couverture.plan.md`
**Responsable Agent :** 🟢 QALvin
**Date Début :** 2026-12-01
**Date Fin :** 2026-12-01
**Statut :** ✅ COMPLÉTÉE — validation 👤 en attente (Gate #3)

Commit des tests : `896df87` (`test(coverage): specs for coverage summaries and dashboard (plan 015 phase 2)`), branche `docs/plan-015-coverage-dashboard`, PR #251 (ouverte). Aucun code de production modifié.

---

## 📝 Tâches

### T2.1 - Tester le résumé dzVents

**Statut :** ✅ COMPLÉTÉE

**Fichiers :**
- `domoticz/tests/spec/coverage_summary_spec.lua` (63 tests)
- `domoticz/tests/spec/fixtures/coverage_summary/` : `report.nominal.txt`, `report.special.txt`, `tap.ok.txt`, `tap.mixed.txt`

Couverture fonctionnelle :
- nominal : Total = ligne `Total` du `Summary` luacov, tri par nom, légende, périmètre ;
- paliers aux bornes `0 / 0.01 / 1 / 49.99 / 50 / 79.99 / 80 / 100` (en nombre et en chaîne) ;
- noms avec `|`, `<`, `` ` `` (échappement) ; URL de badge encodée (espace, `·`, `-`, `_`, `%`) ;
- rapport absent : message, code 0 ; JSON écrit avec `coverage.lines: null` ;
- TAP : échec, skip, todo, troncature à 20 ;
- JSON v1 : clés ordonnées, `null`, échappement des chaînes, nombres à 2 décimales, validité vérifiée avec `dkjson` (dépendance de busted) ;
- CLI : `run`, `parseArgs` (dont `--json` sans chemin → code 2), fin de ligne CRLF.

Les fixtures sont nommées `report.*.txt` : le nom `luacov.*.out` est ignoré par `.gitignore`.

**Non-impact sur la mesure dzVents** : `.luacov` n'inclut que `scripts/dzVents/` ; `tools/`, `spec/` et `support/` sont exclus. Mesure après ajout de la spec : Total **820 / 630 sur 1450 lignes, 32 fichiers**, identique à avant, sans aucune entrée `tools/`, `spec/` ou `support/`.

### T2.2 - Tester les scripts Node

**Statut :** ✅ COMPLÉTÉE

**Fichiers :**
- `.github/scripts/coverage/lib.test.js`, `tydom-summary.test.js`, `dashboard.test.js` (127 tests, `node:test` + `node:assert`, aucune dépendance)
- `.github/scripts/coverage/fixtures/` : `tydom/` (jest.config.js, `coverage/coverage-summary.json`, `coverage/jest-results.json`), `tydom-below/` (marge négative), `dashboard/dzvents/component-summary.json`, `dashboard/tydom-bridge/component-summary.json` (rien sous `tydom-bridge/`)
- `.github/workflows/coverage-dashboard.yml` : étape `Test coverage scripts` (`node --test .github/scripts/coverage/`) avant `Build coverage dashboard`. Le filtre `pull_request` couvrait déjà `.github/scripts/coverage/**`.

Couverture fonctionnelle :
- `lib.js` : paliers aux bornes, badge, échappement, tableaux ;
- `tydom-summary.js` : nominal, `coverage-summary.json` absent (message, code 0), seuils et marges dont marge négative (❌), chemins absolus ramenés au relatif, échappement ;
- `dashboard.js` : deux composants, un composant indisponible, données périmées > 7 j ⚠️ (date injectée / `--now`), run en échec visible, JSON invalide, `schemaVersion` inconnu, aucun total global (texte et JSON), `collectReference` avec `run` injectable (run inexistant, artefact absent), mode hors-ligne `--artifacts-dir`.

### T2.3 - Valider le workflow de tableau de bord

**Statut :** ✅ COMPLÉTÉE

Voir « Essai à blanc » et « Revue de sécurité » ci-dessous.

---

## 🧪 Preuves

### Tests (commande → résultat)

| Commande | Résultat |
|---|---|
| WSL Ubuntu-24.04, `domoticz/tests` : `busted` complet (`--coverage`, via `dev-cov.sh`) | `1..349`, exit 0 : **349 verts** (286 existants + 63 nouveaux), 0 échec, 0 skip |
| `node --test .github/scripts/coverage/` (Windows, Node v26.12.1) | **127 / 127** verts |
| Même commande en CI, étape `Test coverage scripts` (Linux), run `46643774758` | **127 / 127** verts |
| `actionlint` 1.7.12 sur `coverage-dashboard.yml`, `build-tydom.yml`, `build-domoticz.yml` | 0 anomalie, exit 0 |

Tests ignorés ou désactivés : **aucun**.

Alerte CodeQL (PR #251, sha `896df87`) : `js/incomplete-url-substring-sanitization` (high) sur `lib.test.js` l. 189 (`text.includes('img.shields.io')` dans une assertion négative). Faux positif de test, corrigé en remplaçant l'assertion par l'absence d'image Markdown / de chemin `/badge/` ; `node --test` reste à 127 / 127.

### Couverture

- dzVents (luacov, inchangé) : **Total 820 / 630 sur 1450 lignes, 56.55 %, 32 fichiers**.
- Scripts Node (`node --test --experimental-test-coverage`) : **98.83 % lignes, 100 % branches, 98 % fonctions** (seuil visé ≥ 80 %).
  - `lib.js` 100 %, `tydom-summary.js` 100 %, `dashboard.js` 97.71 % lignes.
  - Non couvert, volontairement : `dashboard.js` l. 183-190, `ghRunner` réel (appelle `gh`, réseau) ; testé via l'injection de `run`.
- Le module Lua `tools/coverage_summary.lua` est hors périmètre luacov par conception (`.luacov`) ; sa couverture est démontrée par les mutations ci-dessous et par les 63 tests (toutes fonctions exposées exercées).

### Détection de régression (mutations)

Mutations faites sur des **copies hors dépôt** (WSL `~/qa_mut` ; `%TEMP%`), le code de production n'a jamais été modifié. Toutes détectées.

| # | Côté | Mutation | Tests en échec |
|---|---|---|---:|
| M1 | Lua | palier `>= 80` → `> 80` | 4 |
| M2 | Lua | palier `>= 50` → `> 50` | 5 |
| M3 | Lua | palier `> 0` → `>= 0` | 6 |
| M4 | Lua | pipe `\|` non échappé | 3 |
| M5 | Lua | tri des fichiers inversé | 2 |
| M6 | Lua | flottant JSON sans 2 décimales | 2 |
| N1 | Node | `lib.js` : `pct > 80` | 3 |
| N2 | Node | `lib.js` : `pct >= 0` | 3 |
| N3 | Node | `dashboard.js` : `days >= STALE_DAYS` | 1 |
| N4 | Node | `lib.js` : `delta > 0` (marge) | 1 |
| N5 | Node | `tydom-summary.js` : `missed + 1` | 5 |

Contrôle final : `git diff --stat` sur `.github/scripts/coverage/{lib,tydom-summary,dashboard}.js` et `domoticz/tests/tools/` → **vide**.

### Essai à blanc sur la PR (T2.3)

CI du sha de tête `896df87` : tout vert.

| Workflow | Run | Résultat |
|---|---|---|
| Build Domoticz ARM Docker Image | `46643774517` | ✅ success |
| Build Tydom Bridge ARM64 Docker Image | `46643774572` | ✅ success |
| Build HTTPD ARM Docker Image | `46643774686` | ✅ success |
| CodeQL | `46643774891` | ✅ success |
| Coverage Dashboard, tentative 1 (lancée en même temps que les builds) | `46643774758` | ✅ success |
| Coverage Dashboard, tentative 2 (`gh run rerun 46643774758`, après la fin des builds) | `46643774758` | ✅ success |

Artefacts téléchargés (`gh run download 46643774758 -n coverage-dashboard`, `…517 -n dzvents-coverage`, `…572 -n tydom-bridge-coverage`) et comparés par script (tous « OK ») :

| Contrôle | Résultat |
|---|---|
| Total dzVents du dashboard = ligne `Total` du `Summary` de `luacov.report.out` du run `…517` | 820 / 630 / 56.55 % ✅ |
| 32 fichiers du dashboard = lignes du `Summary` (chemin, hits, missed, %) | ✅ |
| Tests dzVents | 349 / 349 ✅ |
| `summary` dzVents du dashboard = `component-summary.json` de l'artefact | identique ✅ |
| tydom lignes / branches / fonctions / instructions vs `coverage-summary.json` | 126/132 = 95.45 %, 39/41 = 95.12 %, 25/29 = 86.20 %, 137/144 = 95.13 % ✅ |
| `summary` tydom du dashboard = `component-summary.json` de l'artefact | identique ✅ |
| Tests tydom = `numTotalTests` de `jest-results.json` | 64 ✅ |
| Seuils (jest.config.js) et marges affichés | 93 / 93 / 84 / 93 → +2.45 / +2.12 / +2.20 / +2.13 pt ✅ |

Constats du rendu réel :
- Deux sections côte à côte (dzVents, tydom-bridge), **aucun taux global**.
- Référence `master` : « ⚠️ indisponible » pour les deux composants (le dernier run `push` de master est antérieur au format v1 : comportement attendu avant fusion, code 0).
- Référence « essai à blanc » : sha `896df87` (sha de tête du run, issu de l'API des runs), âge < 1 h, lien de run correct.
- `git.sha` écrit dans `component-summary.json` par un run `pull_request` est le sha du *merge commit* (`55911c8`, `GITHUB_SHA`), différent du sha de tête : cosmétique, voir risques.

### Revue de sécurité du workflow `coverage-dashboard.yml`

| Contrôle | Constat |
|---|---|
| Permissions | `permissions: {}` au niveau workflow ; job : `contents: read` + `actions: read` uniquement ✅ |
| Filtre `workflow_run` | `if` du job : `event == 'push'` ET `head_branch == 'master'` ET `head_repository.full_name == github.repository` (les runs de PR / forks sont ignorés) ✅ |
| `concurrency` | au niveau du **job** ; groupe `coverage-dashboard-master` (runs master) ou `coverage-dashboard-<ref>` (PR) ; `cancel-in-progress: false` ✅ |
| `secrets.` | `grep secrets\.` → 0 occurrence ; seul jeton : `GH_TOKEN: ${{ github.token }}` (permissions du job) ✅ |
| Injection | seules expressions : `github.event_name`, `github.event.workflow_run.{event,head_branch,head_repository.full_name}` et `github.ref` dans `if` / `concurrency` (comparaisons, jamais dans un `run:`), `github.token` en `env`. Les `run:` sont des commandes fixes. Contenu des artefacts / noms de branches lu uniquement par Node. ✅ |
| Checkout | `persist-credentials: false` ; sur `workflow_run`, la branche par défaut est extraite, aucun code de PR n'est exécuté avec des droits élevés ✅ |
| `pull_request_target` | absent ✅ |
| actionlint 1.7.12 | 0 anomalie ✅ |
| zizmor 1.33.1 (`uvx zizmor --offline`) | 5 constats (1 supprimé), 4 « high » : voir ci-dessous |

Constats zizmor (aucun lié à une injection, aucune permission excessive) :
- `dangerous-triggers` (`workflow_run`, confiance moyenne) : risque classique d'exécuter du code non fiable avec des droits ; **atténué** par le filtre (push sur master, même dépôt), les permissions en lecture seule, l'absence de secret et l'absence d'exécution de contenu d'artefact. Faux positif assumé.
- `unpinned-uses` ×3 (`actions/checkout@v7`, `setup-node@v7`, `upload-artifact@v7`) : actions non épinglées par hash. **Convention actuelle du dépôt** : tous les workflows (`build-*.yml`) utilisent des tags de version (gérés par Renovate). Hors périmètre du plan ; à décider par 👤 (voir questions).

---

## 🔍 Observations (aucun bug bloquant)

Aucun bug de production trouvé. Points mineurs, non corrigés (code de production non modifié) :
1. `dashboard.js` : `Number(run.databaseId)` afficherait `#NaN` si l'identifiant n'était pas numérique (cas impossible avec `gh`).
2. `validateSummary` rejette `coverage.lines` *absent* (undefined) ; seul `null` est accepté. Conforme au schéma v1, à connaître.
3. `ghRunner` (appel réel à `gh`) non couvert par les tests unitaires (l. 183-190) ; couvert par l'essai à blanc.

---

## 📊 Synthèse de Phase

**Tâches complétées :** 3/3
**Tests :** 349 busted (286 + 63) + 127 `node --test`, tous verts ; 0 ignoré
**Couverture :** dzVents inchangée (820/630 sur 1450, 32 fichiers) ; scripts Node 98.83 % lignes
**Mutations :** 11/11 détectées
**CI PR #251 :** verte (sha `896df87`)
**Bloqueurs :** Aucun
**Risques :**
- Le premier `workflow_run` réel n'aura lieu qu'après fusion sur `master` (comportement du déclencheur) ; la colonne `master` sera « indisponible » tant qu'un run `push` au format v1 n'aura pas existé.
- `git.sha` d'un run `pull_request` = sha du merge commit (cosmétique, l'en-tête du dashboard utilise le sha de tête du run).
- Actions non épinglées par hash (convention du dépôt, signalé par zizmor).

**❓ Questions pour 👤 :**
- Épingler les actions par hash (zizmor `unpinned-uses`) dans les workflows ? Hors périmètre du plan 015 (convention actuelle : tags + Renovate). Par défaut : non.

**Prochaine phase :** Phase 3 (🟣 DOCly) après validation 👤 (Gate #3)
