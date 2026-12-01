# Phase 1 : Socle de tests et CI

**Plan :** `docs/plans/014_socle-tests-dzvents.plan.md`
**Responsable Agent :** 🔵 DEVon
**Date Début :** 2026-12-01
**Date Fin :** 2026-12-01
**Statut :** ✅ COMPLÉTÉE — Gate #2 en attente (run CI 46612840875 vert)

---

## 📝 Tâches

### T1.1 - Configurer busted et luacov

**Statut :** ✅ DONE

**Fichiers créés / modifiés :**
- `domoticz/tests/.busted` — racine `spec`, motif `_spec`, `lpath ./support/?.lua`, sortie TAP par défaut
- `domoticz/tests/.luacov` — `include = scripts/dzVents/`, `exclude = support/, spec/, tools/`, `includeuntestedfiles = { '../scripts/dzVents' }`, sorties `coverage/luacov.stats.out` et `coverage/luacov.report.out`

**Résultats (preuves) :**
- `busted` se lance depuis `domoticz/tests/` : ✅ atteint — runtime (WSL Ubuntu 24.04, Lua 5.3.6, busted 2.3.0, luacov 0.17.0) : `busted` → 14 tests `ok`, `1..14`.
- Périmètre luacov : ✅ atteint — runtime : `luacov` → rapport avec les 32 scripts `../scripts/dzVents/*.lua` (dont 30 à 0 hit hors global_data / Config_check / Device_Label_Scene_Phase) ; aucun fichier `support/`, `spec/`, `tools/`.

**Notes :**
- Les motifs luacov sont relatifs au nom de fichier sans extension. Sans `includeuntestedfiles` en tableau, luacov ne trouverait pas les scripts (hors dossier courant) : la valeur `true` seule n'a pas été retenue.
- Écart au brief : exclusion écrite `support/`, `spec/`, `tools/` (les supports sont sous `tests/support/`, pas `tests/spec/support/`).
- Piège : si `coverage/` n'existe pas, `busted --coverage` ne produit aucun fichier de stats et ne signale rien (constaté). Le dossier doit être créé avant (`mkdir -p coverage`, fait dans le job CI) ; à documenter en Phase 3.

---

### T1.2 - Chargeur isolé et faux `domoticz`

**Statut :** ✅ DONE

**Fichiers créés / modifiés :**
- `domoticz/tests/support/loader.lua` — `loader.load(nom|chemin)` : `loadfile(path, 't', env)`, `domoticz` avec constantes (LOG_*, PRIORITY_*, SOUND_NONE, NSS_*, ALERTLEVEL_*), `__index` sur `_G`, écritures de globales tracées dans `writes` (rien dans `_G`) ; `loader.listScripts()` (via `lfs`, dépendance de busted) ; `loader.constants()` ; `scriptsDir` = `../scripts/dzVents` (surcharge `DZVENTS_SCRIPTS_DIR`)
- `domoticz/tests/support/fake_domoticz.lua` — `fake.new{...}` ; contrat documenté en tête de fichier ; fabriques `fake.timer/systemEvent/customEvent/httpResponse`

**Résultats (preuves) :**
- Contrat décrit en tête de `fake_domoticz.lua` : ✅ atteint — contrôle statique (relecture) : création, constantes, contexte réel (`dz.helpers` = même table que `global_data.helpers`, `dz.globalData` / `dz.data` depuis les `initial`), collections `nil` si absent + `forEach`, commandes chaînables `silent/afterSec/checkFirst`, enregistrements `emitEvent/openURL/executeShellCommand/notify/log`, temps fixable, `lastUpdate.minutesAgo`, déclencheurs, hors-contrat.
- Chargement isolé réel : ✅ atteint — runtime : `harness_spec` charge `Config_check.lua` (lit `domoticz.LOG_INFO`, écrit `commandArray` : tracé dans `writes`, `_G.commandArray == nil`).

**Notes :**
- Hypothèse : valeurs numériques des constantes (`LOG_ERROR=1, LOG_INFO=2, LOG_DEBUG=3`, `PRIORITY_*`, `ALERTLEVEL_*`) symboliques, non vérifiées contre le runtime dzVents ; les tests doivent comparer à `dz.LOG_*`, pas à des nombres.
- Les commandes sont enregistrées sans modifier l'état du faux (pas de simulation asynchrone) ; `domoticz.utils` (`fromJSON`, `toJSON`, `stringSplit`) hors contrat, à ajouter en Phase 2 / plan 015 si besoin (traçabilité dans le rapport concerné).
- Fichier ajouté non prévu : aucun hors fixture (voir T1.3).

---

### T1.3 - Spec témoin

**Statut :** ✅ DONE

**Fichiers créés / modifiés :**
- `domoticz/tests/spec/harness_spec.lua` — 14 cas : Lua 5.3, loader (global_data, Config_check, globale détectée, script introuvable, liste des scripts), faux (branchement helpers/globalData, `data`, collections, temps, déclencheurs), pipeline réel (`getTydomHeatURI`, `isJourFerie` → `emitEvent`, `verifyGroupeFromItem` → `setLevel(50).silent()`)
- `domoticz/tests/spec/fixtures/writes_global.lua` — script fixture écrivant une globale (non nommé `*_spec`, jamais exécuté par busted)

**Résultats (preuves) :**
- Spec verte, pipeline de bout en bout : ✅ atteint — runtime (WSL) : `cd domoticz/tests && busted` → `ok 1` … `ok 14`, `1..14`, code 0.
- Détection d'une globale écrite : ✅ atteint — runtime : cas `détecte une globale écrite au chargement` vert (`writes.leaked_global == 42`, `_G.leaked_global == nil`).

**Notes :**
- Le cas « Lua 5.3 » échouera volontairement sous un autre `_VERSION` (garde-fou : production = 5.3). À retirer ou assouplir si une matrice 5.3/5.4 est décidée.

---

### T1.4 - Script de résumé

**Statut :** ✅ DONE

**Fichiers créés / modifiés :**
- `domoticz/tests/tools/coverage_summary.lua` — `lua5.3 tools/coverage_summary.lua [tap] [rapport]` → Markdown sur stdout ; tests ok/total (+ échecs listés, skips), tableau par fichier (hits / manquées / %), total lignes, mention « Composant dzVents, lignes uniquement, sans seuil » ; fichier absent → message explicite, code de sortie 0

**Résultats (preuves) :**
- Cas nominal : ✅ atteint — runtime : après `busted --coverage -o TAP > coverage/tap.txt` + `luacov`, `lua5.3 tools/coverage_summary.lua` → titre « Tests et couverture : dzVents (Lua) », `Tests réussis : 14 / 14`, 32 lignes de tableau, `Total 115 / 1213 (9.48 %)`, mention du périmètre ; code 0.
- Rapports absents : ✅ atteint — runtime : `lua5.3 tools/coverage_summary.lua /tmp/absent.tap /tmp/absent.report` → deux messages « indisponible », code 0.
- TAP avec échec : ✅ atteint — runtime : TAP synthétique (`ok`, `not ok`, `# SKIP`) → `1 / 3`, `❌ Tests en échec : 1` avec le nom, code 0 ; et vraie spec en échec temporaire (supprimée) → `14 / 15`, échec listé.

**Notes :**
- Échec réel des tests : porté par l'étape busted du job, jamais par le résumé.

---

### T1.5 - Job CI `test-dzvents`

**Statut :** ✅ DONE (run CI 46612840875 vert)

**Fichiers créés / modifiés :**
- `.github/workflows/build-domoticz.yml` — job `test-dzvents` (ubuntu-latest, `permissions: contents: read`, ni `environment` ni secrets) ; `env` du job : `BUSTED_VERSION: 2.3.0-1`, `LUACOV_VERSION: 0.17.0-1` (seul endroit) ; étapes : checkout@v7, `apt-get install lua5.3 liblua5.3-dev luarocks`, `actions/cache@v6` sur `~/.luarocks` (clé liée aux deux versions), `luarocks --lua-version=5.3 --local install` (si cache manquant), `$HOME/.luarocks/bin` dans `GITHUB_PATH`, `set -o pipefail; mkdir -p coverage; busted --coverage -o TAP | tee coverage/tap.txt`, `luacov` (`if: always()`), résumé `lua5.3 tools/coverage_summary.lua >> "$GITHUB_STEP_SUMMARY"` (`if: always()`), `upload-artifact@v7` `dzvents-coverage` (`domoticz/tests/coverage/`, 14 jours, `if: always()`, `if-no-files-found: warn`) ; `build-push-domoticz.needs` += `test-dzvents`

**Résultats (preuves) :**
- `needs` et job sans secrets/environnement : ✅ atteint — contrôle statique : `python -c "yaml.safe_load(...)"` → jobs `['download-linky','download-deconz','test-dzvents','build-push-domoticz']`, `needs` = `['download-linky','download-deconz','test-dzvents']`, `test-dzvents.environment` = `None`, `permissions` = `{'contents': 'read'}`.
- Autres éléments inchangés : ✅ atteint — contrôle statique : `git diff --stat` → workflow 62 insertions, 0 suppression hors ligne `needs` ajoutée (déclencheurs et job de publication intacts).
- Séquence du job rejouée en local : ✅ atteint — runtime (WSL, utilisateur non root, `luarocks --lua-version=5.3 --local install busted 2.3.0-1` puis `luacov 0.17.0-1`, `PATH` = `~/.luarocks/bin`) : `mkdir -p coverage; busted --coverage -o TAP | tee coverage/tap.txt` → 14 ok ; `luacov` code 0 ; résumé généré. Avec `set -o pipefail` et une spec en échec temporaire : code 1 conservé (nominal : 0).
- Run CI vert sur la branche : ✅ run 46612840875 (PR #249) — `test-dzvents` 28 s sans cache (`Cache not found`), `ok 1..14`, artefact `dzvents-coverage` (25 776 octets), `build-push-domoticz` exécuté après `test-dzvents`. Chemin avec cache restauré à constater au prochain run.
- `actionlint` : non exécuté (indisponible : `go` absent) ; seul le parsing YAML est prouvé.

**Notes :**
- Hypothèse non prouvée localement : `actions/cache@v6` (dernière release vue via `gh api`), `sudo apt-get` sur `ubuntu-latest`, présence d'un compilateur C pour `luasystem`/`luafilesystem` (présent sur les runners GitHub).
- Les dépendances transitives de busted ne sont pas épinglées (seuls busted et luacov le sont) ; le cache atténue la dérive. Le cache n'est écrit qu'après un job réussi.
- Comportement de publication existant conservé (job publié aussi sur PR avec tag de ref) : seul `needs` change.

---

### T1.6 - Ignorer les sorties

**Statut :** ✅ DONE

**Fichiers créés / modifiés :**
- `.gitignore` — `domoticz/tests/coverage/` et `luacov.*.out`

**Résultats (preuves) :**
- Aucune sortie de couverture suivie : ✅ atteint — runtime : `git check-ignore -v` sur `domoticz/tests/coverage/tap.txt`, `domoticz/tests/coverage/luacov.stats.out`, `domoticz/tests/luacov.stats.out` → les trois ignorés (règles lignes 8 et 9) ; `git status --short -uall` après exécution : aucun fichier de `coverage/`.

---

## 📊 Synthèse de Phase

**Tâches complétées :** 6/6
**Critères de réussite :**
- ✅ `busted` vert en local (WSL Ubuntu 24.04, Lua 5.3.6) — ✅ en CI (run 46612840875)
- ✅ `git diff -- domoticz/scripts/dzVents _docker` vide (0 ligne) ; `Dockerfile` et copie `*.lua` inchangés
- ✅ Résumé et artefact `if: always()` (statique) ; fonctionnement rejoué en local
- ✅ `build-push-domoticz` dépend de `test-dzvents` ; job sans secrets ni environnement
- ✅ Versions épinglées à un seul endroit (`env` du job) — durée < 2 min avec cache : non mesurée

**Bloqueurs :** Aucun
**Remarque outillage :** ne pas lancer `git` depuis WSL sur ce dépôt : le `git status` WSL voit tous les fichiers modifiés (fins de ligne / `autocrlf` différents de Windows). Les contrôles git ci-dessus sont faits avec git Windows.
**❓ Questions pour 👤 :**
- Valeurs numériques des constantes `LOG_*` / `PRIORITY_*` / `ALERTLEVEL_*` : acceptable en symboliques ? (aucun test ne doit en dépendre)
- Le garde-fou `_VERSION == 'Lua 5.3'` dans `harness_spec` est-il souhaité durablement ?
- `actions/cache@v6` : confirmer l'usage de cette version majeure (cohérente avec checkout v7 / upload-artifact v7).
**Prochaine phase :** Phase 2 après validation 👤 (Gate #2)


## Revue automatique (avant Gate #2)

Agent code-review sur `dbfab83` : 0 bloquant, 0 non bloquant (config luacov, parseur du résumé, cache luarocks, isolation des globales, sécurité du workflow vérifiés).
