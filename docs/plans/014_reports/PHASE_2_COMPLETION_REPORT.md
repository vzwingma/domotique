# Phase 2 : Tests des scripts prioritaires

**Plan :** `docs/plans/014_socle-tests-dzvents.plan.md`
**Responsable Agent :** 🟢 QALvin
**Date Début :** 2026-12-01
**Date Fin :** 2026-12-01
**Statut :** ✅ COMPLÉTÉE — validation 👤 en attente (Gate #3)
**Total de cas :** 268 (266 livrés au commit `c4a4f23` + 2 ajoutés par les corrections post-revue, voir § Corrections post-revue)

---

## 📝 Tâches

### T2.1 - Contrôles de forme de tous les scripts

**Statut :** ✅ DONE

**Fichiers créés / modifiés :**
- `domoticz/tests/spec/scripts_shape_spec.lua` — 103 cas (inchangé après revue : les cas ajoutés étendent les listes des cas existants) : 7 rédigés à la main (découverte : 2 cas, 32 scripts et scripts structurants ; validateur de timers : 3 cas ; détection de globales : 2 cas) et 96 générés (3 par script découvert via `loader.listScripts()` : 32 × 3)
- `domoticz/tests/support/spec_support.lua` — **ajout non prévu au plan** : utilitaires partagés par les specs (`seedRandom()` avec graine 20260101, `isUuidShape`, `findUuid`, `UUID_PATTERN`, `isValidTimer`, `readScript`, `logsAtLevel`, `anyLogContains`)

**Résultats (preuves) :**
- Chaque script se charge sans erreur et expose la forme attendue (`on`, `execute`, `logging`/`data` si présents) : ✅ atteint — runtime : 32 cas verts.
- Timers valides : ✅ atteint — runtime : chaque `on.timer` est validé par `isValidTimer` (liste blanche dzVents ; les formes `on N/M` et `on N` sont rejetées, cas de contrôle du validateur verts) → 32 cas verts, y compris `JoursFeries_API.lua` (`'at 00:05'`).
- Aucune globale écrite au chargement hors liste blanche (`commandArray`, comme `Config_check`) : ✅ atteint — runtime : 32 cas verts ; le faux détecte une globale (cas de contrôle).
- Les scripts découverts sont lus par `lfs`, donc un nouveau script est contrôlé sans modifier la spec : ✅ atteint — statique.

**Notes :**
- Le chargement des 32 scripts fait exécuter leurs déclarations (`on`, `data`, `logging`, définitions de fonctions) : c'est la raison pour laquelle aucun script n'est plus à 0 % (voir couverture). Les corps de `execute` des scripts hors P1 ne sont pas exécutés.

---

### T2.2 - Tests de `global_data.lua`

**Statut :** ✅ DONE

**Fichiers créés / modifiés :**
- `domoticz/tests/spec/global_data_spec.lua` — 70 cas

**Résultats (preuves) :**
- `helpers.uuid` : forme 8-4-4-4-12 hexadécimale minuscule et unicité sur N tirages (graine fixée) : ✅ atteint — runtime. La conformité UUID v4 n'est **pas** testée (écart connu, voir questions).
- `getMomentJournee` : 8 phases, `'Inconnue'` et `nil` : ✅ atteint — runtime.
- Mode et présence domicile, `isWeekEnd`, `isJourFerie`, `getLevelFromState`, `httpErrorClass`, `tabContainsItem`, `getNodeFromJSonTreeByName`, `getLinkyDevices` : ✅ atteint — runtime.
- Tydom : mappings, aller-retour, `getTydomHeatURI` ; garde statique « aucun ID Tydom en dur dans le script » : ✅ atteint — runtime et statique.
- `verifyGroupeFromItem` (9 cas) : effets vérifiés sur les commandes (`setLevel(...).silent()`) et non sur les logs : ✅ atteint — runtime.
- Wrappers HTTP Tydom / Freebox (`openURL`) et routage `notify` (priorité, sujet) : ✅ atteint — runtime.

**Notes :**
- Les effets vérifiés sont `emitEvent`, `globalData`, commandes des devices, `notify`, `openURL`. Pour les logs, au plus le niveau (comparé à `dz.LOG_*`) et la présence d'un uuid.
- Cas de caractérisation (comportement actuel, voir bugs) : `getPresenceDomicile` lève une erreur si le device est absent.

---

### T2.3 - Tests de `Device_Label_Scene_Phase.lua` (DEV-1 / DEV-2)

**Statut :** ✅ DONE

**Fichiers créés / modifiés :**
- `domoticz/tests/spec/device_label_scene_phase_spec.lua` — 24 cas (22 + 2 après revue)

**Résultats (preuves) :**
- Boot : les 8 phases valides sont restaurées depuis le device `Phase` ; absent, vide, `nil` ou inconnu → `Inconnue` : ✅ atteint — runtime.
- Événement `Scene Phase` : écrit `globalData.scenePhase`, `updateText` du device, uuid présent : ✅ atteint — runtime.
- **Invariant DEV-2 croisé** : ✅ atteint — runtime. Quatre listes comparées, aucune recopiée en dur : `validPhases` (sondage du boot par une phase candidate), phases pour lesquelles `getMomentJournee` est non nil, `Config_check.requiredScenes` (lu via un faux `dz.scenes` espion), `on.scenes` des scripts `Scene_*`.
- Contrôle du contrôle : ✅ atteint — runtime : une copie temporaire de `Device_Label_Scene_Phase` sans `Nuit 2` fait échouer l'invariant (voir mutations) ; **après revue**, une copie avec une phase **ajoutée** (`Matin`) rompt aussi l'invariant (voir § Corrections post-revue).

---

### T2.4 - Tests de `Health_check_dzVents.lua`

**Statut :** ✅ DONE

**Fichiers créés / modifiés :**
- `domoticz/tests/spec/health_check_spec.lua` — 37 cas

**Résultats (preuves) :**
- Seuils lus dans le script (comparaisons strictes `>`) : Phase `> 25*60` = 1500 min, Freebox `> 10`, Tydom `> 90`, Linky `> 36*60` = 2160 min puis `timedOut` (`elseif`). **Aucun écart avec la doc** `copilot-instructions` (Phase < 25 h, Freebox < 10 min, Tydom < 90 min, Linky 36 h) : la valeur du seuil est nominale, seuil + 1 min est une anomalie.
- Bornes testées : ✅ atteint — runtime : Phase 1500 (ok) / 1501 (anomalie), Freebox 10 / 11, Tydom 90 / 91, Linky 2160 / 2161 + `timedOut`.
- Phase `Inconnue` (transitoire ou périmé), `joursFeries` vide ou `nil`, Linky absent, énumération des devices impossible → anomalie « Linky inaccessible » : ✅ atteint — runtime.
- Synthèse : tous indicateurs dégradés → 6 anomalies, **une seule** notification (Signal / `NSS_HTTP`, priorité normale), un seul événement, résumé au niveau `LOG_ERROR` avec uuid ; aucune anomalie → ni notification ni événement : ✅ atteint — runtime.
- Les messages Linky ne contiennent que l'idx (pas de PRM) : ✅ atteint — runtime.

---

### T2.5 - Tests de `Scene_4_Nuit` et `Scene_4_Nuit_2`

**Statut :** ✅ DONE

**Fichiers créés / modifiés :**
- `domoticz/tests/spec/scene_nuit_spec.lua` — 20 cas (10 par script, via une boucle)

**Résultats (preuves) :**
- `Scene Phase` émis avec idx 4, `scene.name` et un uuid valide : ✅ atteint — runtime.
- DEV-1 : `globalData` enveloppé dans un proxy, **aucune écriture** pendant `execute` : ✅ atteint — runtime.
- `Scenario Nuit` émis avec le **même** uuid que `Scene Phase` : ✅ atteint — runtime.
- Thermostat selon la présence (`_abs`) : ✅ atteint — runtime.
- Garde statique : seul `Device_Label_Scene_Phase.lua` affecte `globalData.scenePhase` : ✅ atteint — statique (lecture des 32 scripts).
- Détection de régression (écriture directe dans `Scene_4_Nuit_2`) : ✅ atteint — voir mutations.

---

### T2.6 - Mesure de couverture et rapport

**Statut :** ✅ DONE

**Résultats (preuves) :**

Commandes (WSL Ubuntu-24.04, Lua 5.3.6, busted 2.3.0, luacov 0.17.0, depuis `domoticz/tests/`) :

| Commande | Résultat |
|---|---|
| `busted -o TAP` | 266 `ok`, 0 `not ok`, `1..266`, code 0 |
| 3 exécutions successives | 3 × (266 ok, 0 échec, code 0) |
| `busted --shuffle -o TAP` × 3 | 3 × (266 ok, 0 échec, code 0) |
| `mkdir -p coverage; set -o pipefail; busted --coverage -o TAP \| tee coverage/tap.txt` | 266 ok, code 0 |
| `luacov` | code 0 |
| `lua5.3 tools/coverage_summary.lua` | `Tests réussis : 266 / 266`, `Total 783 / 1438 (54.45 %)` |

Nombre de cas : 266 = 14 (harness, Phase 1) + 103 (T2.1) + 70 (T2.2) + 22 (T2.3) + 37 (T2.4) + 20 (T2.5). Ce chiffre dépasse largement l'objectif ~60 parce que T2.1 génère 96 cas paramétrés (3 par script). Sans eux : 266 − 96 = 170 cas rédigés dont 14 de Phase 1, soit 156 pour la Phase 2. Aucun test `pending` ni ignoré.

Couverture par fichier (sortie de `tools/coverage_summary.lua`, lignes uniquement) :

| Fichier | Couverte | Manquées | % | Cible |
|---|---:|---:|---:|---|
| `Device_Label_Scene_Phase.lua` | 32 | 0 | 100.00 | 100 % ✅ |
| `Health_check_dzVents.lua` | 69 | 0 | 100.00 | ≥ 90 % ✅ |
| `global_data.lua` | 216 | 0 | 100.00 | ≥ 85 % ✅ |
| `Scene_4_Nuit.lua` | 19 | 0 | 100.00 | — |
| `Scene_4_Nuit_2.lua` | 15 | 0 | 100.00 | — |
| `Config_check.lua` | 93 | 2 | 97.89 | — |
| 26 autres scripts | 10 à 17 | 4 à 72 | 17.24 à 71.43 | — |
| **Total (32 scripts)** | **783** | **655** | **54.45** | sans seuil |

Les 26 autres scripts (`Device_*`, `Devices_*`, `Freebox_*`, `Groupes_*`, `JoursFeries_API`, `Scene_0..3`, `Supervision_IoT_devices`, `Tydom_*`, `global_HTTP_response`) : **aucun n'est à 0 %** car T2.1 les charge ; leur couverture ne vient que des lignes exécutées au chargement (déclarations `on` / `data` / `logging`, définitions de fonctions). Les corps de `execute` ne sont pas testés : hors périmètre du plan 014 (suite : un plan ultérieur).

Évolution du dénominateur : 1213 lignes en Phase 1 → 1438 en Phase 2, car luacov compte désormais comme lignes exécutables celles qui s'exécutent au chargement des 32 scripts. Le total n'est donc pas comparable à celui de la Phase 1 (9.48 %).

Lignes manquées de `Config_check.lua` : ligne 56 (`return true` de `checkExists`, atteint seulement si tout est présent) et ligne 174 (log « Contrôle OK »). Hors périmètre P1.

**Détection de régression (mutations temporaires, non conservées) :**

Méthode : copie des 32 scripts hors dépôt (`~/dz_mut` sous WSL), modification par `sed`, puis `DZVENTS_SCRIPTS_DIR=~/dz_mut busted`. La copie est supprimée ensuite ; le dépôt n'est jamais modifié.

| # | Mutation | Code | Cas en échec (extraits) |
|---|---|---:|---|
| M1 | Ajout de `domoticz.globalData.scenePhase = "Nuit 2"` dans `Scene_4_Nuit_2` | 1 | 2 : `Scene_4_Nuit_2 … aucune écriture dans globalData` (DEV-1) ; garde statique « seul Device_Label_Scene_Phase écrit scenePhase » |
| M2 | Retrait de `['Nuit 2'] = true` de `validPhases` | 1 | 4 : restauration des 8 phases, moment de journée exploitable, 2 variantes de l'invariant DEV-2 |
| M3 | Seuil Freebox `> 10` → `> 11` | 1 | 5 : borne 11 min, synthèse (6 anomalies), notification Signal, résumé ERROR |
| M4 | Seuil Tydom `> 90` → `> 91` | 1 | 2 : borne 91 min, synthèse |

Retour à l'état initial : `git diff --stat -- domoticz/scripts/dzVents _docker .github` → vide (code 0) ; `git status --short` → uniquement les 5 specs et `support/spec_support.lua` (nouveaux), plus ce rapport.

**Preuve du blocage CI :**
- Statique : `.github/workflows/build-domoticz.yml` ligne 130 `build-push-domoticz`, `needs: [download-linky, download-deconz, test-dzvents]` (ligne 69 : job `test-dzvents`). Un échec de `busted` fait échouer `test-dzvents` et empêche donc la publication.
- Runtime : avec `set -o pipefail`, `busted --coverage -o TAP | tee …` renvoie le code 1 quand une mutation est active (cf. M1 à M4 : code de sortie de busted 1), sans `pipefail` le code du `tee` masquerait l'échec (déjà prévu dans le job).
- Non prouvé : un run CI vert de la Phase 2 (rien n'est commité ni poussé ; MAINa poussera après revue). Le nombre de cas attendu dans le résumé du job est 266.

**Notes :**
- `support/fake_domoticz.lua`, `support/loader.lua`, `.busted`, `.luacov` : **inchangés**. Aucun enrichissement du faux n'a été nécessaire (pas besoin de `domoticz.utils`, `scenes`, `variables` supplémentaires ; l'espion de `dz.scenes` pour `Config_check` est construit dans la spec). `harness_spec` reste vert (14/14).

---

## 🔧 Corrections post-revue (2 findings non bloquants)

Constat de départ : 266/266 verts en CI (commit `c4a4f23`). Aucun fichier sous `domoticz/scripts/dzVents`, `_docker`, `.github` modifié (`git diff --stat` vide). Fichiers touchés : `tests/spec/device_label_scene_phase_spec.lua`, `tests/spec/scripts_shape_spec.lua`, `tests/support/spec_support.lua`.

**Finding 1 — l'invariant DEV-2 ne détectait que la suppression d'une phase.**
- Cause : `universe()` ne contenait que les scènes de `Config_check`, celles des `Scene_*` et 4 leurres ; une phase ajoutée à `validPhases` ou à `global_data` n'était jamais sondée.
- Correctif : `universe()` ajoute désormais toutes les phases lues **dans le code** (`phasesDeclaredInCode` : clés `['…'] = true` du bloc `validPhases = { … }` de `Device_Label_Scene_Phase.lua` + littéraux `scenePhase == '…'` de `global_data.lua`, via `support.readScript`). `boot()` / `validPhasesFromBoot()` acceptent un script de référence (chemin d'une variante hors dépôt, `os.tmpname()`, même mécanisme que le contrôle `Nuit 2`).
- 2 cas ajoutés : « l'univers sondé contient les phases lues dans le code » (les phases du code = les 8 scènes exigées) et contrôle du contrôle « le sondage détecte une phase AJOUTÉE à validPhases » (copie avec `['Matin'] = true` : `Matin` entre dans l'univers, est restaurée au boot, et l'égalité avec les scènes exigées est rompue).

**Finding 2 — `isValidTimer` rejetait des formats dzVents valides.**
- Correctif : réécriture en grammaire `règle [between X and Y] [on <jours>]` ou `between X and Y [on <jours>]`. Suffixe ` on <jours>` valable pour **toutes** les règles (jours = `weekdays`, `weekends` ou liste `mon..sun` ; `on 1/1`, `on 1`, `on 15` restent rejetés). Ajout de `at sunrise|sunset|solarnoon`, `at HH:*`, `between X and Y` (X, Y = `HH:MM` ou `sunrise|sunset|solarnoon`, éventuellement `N minutes before|after …` ; seul ou après une règle `every …`).
- Cas ajoutés **aux listes** des 3 cas existants (`scripts_shape_spec.lua`, donc aucun cas de plus) : formats acceptés (`at sunset`, `at sunrise`, `at solarnoon`, `at 15:*`, `every 10 minutes on mon,tue`, `every 5 minutes between 08:00 and 12:00`, `between sunset and sunrise`, `between 2 minutes after sunset and …`, etc.) ; rejets conservés + nouveaux (`every 10 minutes on 1`, `at sunset on 1/1`, `at 24:*`, `between 25:00 and 12:00`, `between sunset and noon`, `at 08:00 between … and …`…).
- Limite : sémantique de combinaison volontairement prudente (`between` après une règle `at …` rejeté ; `on <jours>` après `between`, pas avant). À élargir si un script réel utilise une autre forme (les 32 timers actuels restent tous valides).

**Preuves (WSL Ubuntu-24.04, Lua 5.3.6, busted 2.3.0, depuis `domoticz/tests/`) :**

| Commande | Résultat |
|---|---|
| `busted -o TAP` | 268 `ok`, 0 `not ok`, `1..268`, code 0 |
| 3 exécutions + 3 × `busted --shuffle -o TAP` | 6 × (268 ok, 0 échec, code 0) |
| `set -o pipefail; busted --coverage -o TAP \| tee coverage/tap.txt` ; `luacov` ; `lua5.3 tools/coverage_summary.lua` | codes 0 ; `Tests réussis : 268 / 268` ; `Total 783 / 1438 (54.45 %)` (inchangé : seuls les specs et le support changent) |

Mutations « phase ajoutée » (copie hors dépôt `~/dz_mut`, `DZVENTS_SCRIPTS_DIR`, supprimée ensuite) :

| # | Mutation | Code | Cas en échec |
|---|---|---:|---|
| M5 | `['Matin'] = true` ajouté à `validPhases` | 1 | 3 : univers sondé = phases du code, `validPhases` du boot = scènes exigées, `validPhases` du boot = phases non nil de `getMomentJournee` |
| M6 | `or scenePhase == 'Matin'` ajouté dans `getMomentJournee` (`global_data.lua`) | 1 | 3 : univers sondé = phases du code, phases à moment non nil = scènes exigées, `validPhases` du boot = phases non nil de `getMomentJournee` |
| M2 (rejouée) | retrait de `Nuit 2` de `validPhases` | 1 | 5 (dont le contrôle « AJOUTÉE », dont le motif d'injection disparaît : assertion explicite sur le remplacement) |

Avant correctif, M5 et M6 n'étaient pas sondées (phase absente de `universe()`).

Limite : la détection de régression du validateur de timers n'a pas été mutée ; elle repose sur les cas de contrôle (acceptations/rejets) verts.

---

## 🛠️ Phase 2b — corrections (🔵 DEVon, T2b.1 à T2b.4)

**Statut :** ✅ code livré (🔵 DEVon, T2b.1/2/4) et tests adaptés (🟢 QALvin, T2b.3) ; non commité (⚫ MAINa commite) ; validation 👤 (Gate #3) en attente. T2b.4 = extension de scope validée par 👤 (B1 + B3).

**Fichiers modifiés (production uniquement ; aucun test ni doc de plan touché) :**
- `domoticz/scripts/dzVents/global_data.lua` : `getPresenceDomicile`, `getModeDomicile` (B2), `helpers.uuid` (B1, B3)
- `domoticz/scripts/dzVents/Health_check_dzVents.lua` : section `logging` (B4)

### T2b.1 — B2 : device absent (`getPresenceDomicile` / `getModeDomicile`)
- Le device est récupéré dans une variable locale ; s'il est `nil` : `domoticz.log("Device Présence Domicile introuvable : " .. tostring(<nom>), LOG_ERROR)` (idem « Mode Domicile ») puis `return ''`.
- Sinon : comportement inchangé (mêmes suffixes, mêmes logs). Seule différence : `levelName` est passé par `tostring()` dans le log (identique pour une chaîne ; un `levelName` `nil` ne lève plus d'erreur et donne le suffixe `''`).
- Sémantique vérifiée dans `fake_domoticz.lua` : `dz.devices('Nom')` renvoie `nil` si absent (comme dzVents 3.x) → pas de `pcall`.

**Appelants vérifiés (grep `getPresenceDomicile|getModeDomicile` sur `domoticz/scripts`) — retour `''` sûr :**

| Appelant | Usage du suffixe | Effet de `''` |
|---|---|---|
| `Scene_0_PreparationChauffage` | `VAR_TEMPERATURE_MATIN .. presence` | variable « Présents » |
| `Scene_1_Reveil` | `presence == '' and (mode == '' or '_ete')` | traité comme Présent / Normal |
| `Scene_2a_Journee` | `mode ~= ''` → ignoré ; suffixe de variables | traité comme Normal / Présent |
| `Scene_2b_Journee_Ete` | `mode ~= '_ete'` → ignoré | scène ignorée (comme Normal) |
| `Scene_2c_Journee_Vacs` | `mode ~= '_vacs'` → ignoré ; `presence == ''` | scène ignorée / Présent |
| `Scene_3_Soiree` | `presence == ''` (lampe), `mode == '_ete'` | Présent / Normal |
| `Scene_4_Nuit` | `VAR_TEMPERATURE_SOIR .. presence` | variable « Présents » |
| `Device_Presence_Domicile` (l.23, l.35) | suffixe de variable ; `presence == ''` / `'_abs'` | voir réserve |

Aucun appelant ne teste `nil` ni n'attend une erreur ; tous ne comparent qu'à `''`, `'_abs'`, `'_vacs'`, `'_ete'`. **Réserve** : dans `Device_Presence_Domicile.updatePresenceDomicile`, le même device absent est ensuite déréférencé (`presenceDomDevice.setLevel`) si `presenceTels == false` : l'erreur Lua subsiste dans ce cas précis (hors scope, signalée ; `Config_check` signale déjà le prérequis au boot). Le remplacement d'une erreur par un défaut est le comportement décidé au Gate #3 pour B2.

### T2b.2 — B4 : clé `uuid` de `logging`
- Suppression de `uuid = { initial = "" }` (et de la virgule précédente) : `logging` ne contient plus que `level` et `marker`. Le `uuid` local (`domoticz.helpers.uuid()`) n'est pas touché.

### T2b.4 — B1 + B3 : `helpers.uuid()`
- B3 : template `xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx` (version 4 littérale ; `y` ∈ `[89ab]` via le `random(8, 0xb)` déjà présent).
- B1 : `return (string.gsub(...))` (parenthèses) : une seule valeur renvoyée (le compteur de remplacements est supprimé).
- Rien d'autre (pas de `randomseed` ajouté ; utilisation de `math.random` inchangée).

### Diff résumé (`git diff` complet fourni dans le handoff / la réponse)

```
Health_check_dzVents.lua : -        marker = '[HEALTH CHECK] ',  +        marker = '[HEALTH CHECK] '   ;  -        uuid = { initial = "" }
global_data.lua (B2)      : +devicePresence/deviceMode locaux, +if nil → log LOG_ERROR + return '' ; tostring(levelName) dans le log
global_data.lua (B1, B3)  : template '…-4xxx-yxxx-…' ; return (string.gsub(...))
```

### Vérifications
Commandes (WSL Ubuntu-24.04, utilisateur `docker`, `~/qa-run.sh busted -o TAP`, depuis `domoticz/tests/`) :

| Commande | Résultat |
|---|---|
| `busted -o TAP` après T2b.1 + T2b.2 | 267 `ok`, **1 `not ok`**, `1..268` |
| `busted -o TAP` après T2b.4 | 267 `ok`, **1 `not ok`** (inchangé), `1..268` |
| Contrôle direct (20 000 tirages, `loader.load('global_data').helpers.uuid`) | 0 non conforme à `^%x{8}-%x{4}-4%x{3}-[89ab]%x{3}-%x{12}$` ; `select('#', uuid()) == 1` |
| `busted --coverage` + `luacov` + `coverage_summary.lua` (après T2b.1/2) | `Total 803 / 1459 (55.04 %)` ; `global_data.lua` 236 / 237 (99.58 %) : la ligne du log `LOG_ERROR` de la branche « device absent » de `getModeDomicile` n'est plus couverte (non testée device absent ; la branche Présence l'est par le test de caractérisation, qui échoue) |

### Tests à adapter (🟢 QALvin, T2b.3 + T2b.4) — constat de DEVon, traité ci-dessous (§ T2b.3)

**Échec(s) constaté(s) du fait des changements — 1 seul cas :**
1. `spec/global_data_spec.lua` @ l.101 — « T2.2 — helpers de global_data.lua getModeDomicile / getPresenceDomicile getPresenceDomicile : lève une erreur si le device Présence est absent (comportement actuel) » (`Expected a different error. Caught: (no error)`) → à remplacer par : device absent → `''` + un log `LOG_ERROR` ; ajouter le cas équivalent pour `getModeDomicile` (non couvert aujourd'hui, nécessaire pour maintenir 100 % de `global_data.lua`).

**Aucun cas ne casse du fait de B1/B3** (les tests `uuid` n'assertent que la forme 8-4-4-4-12 et l'unicité, volontairement sans v4) : ils restent verts mais ne détectent plus ni une régression v4 ni le retour double. À adapter :
- `spec/global_data_spec.lua` l.19-20 (commentaire Q3 devenu faux) et le cas « respecte la forme 8-4-4-4-12 » (l.21) : asserter la forme v4 `^%x{8}-%x{4}-4%x{3}-[89ab]%x{3}-%x{12}$` (en Lua : motifs explicites, pas de quantificateur `{n}`), sur ≥ 50 tirages ;
- ajouter un cas « une seule valeur retournée » : `assert.are.equal(1, select('#', helpers.uuid()))` (B1) ;
- `tests/support/spec_support.lua` (`UUID_PATTERN` / `isUuidShape`, commentaire l.5-6 « PAS la conformité v4 ») : durcir en v4 ou ajouter `isUuidV4` ; usages : `health_check_spec.lua:332`, `scene_nuit_spec.lua:99`, `global_data_spec.lua:24`.
- `Health_check_dzVents` : ajouter l'assertion `logging` = `{ level, marker }` uniquement (B4).

**Observation (code de sortie) :** DEVon avait observé un code 0 malgré 1 `not ok` avec certaines redirections WSL. Reconfirmé par QALvin (§ T2b.3, preuve 5) : avec un échec volontaire, `set -o pipefail; busted -o TAP | tee coverage/tap.txt` et la variante `--coverage` renvoient **rc = 1** (script `.sh` en LF lancé par `wsl -d Ubuntu-24.04 -- bash <script>`, sans passer de commande composée à travers le quoting PowerShell → wsl).

### T2b.3 — Tests des corrections (🟢 QALvin) — ✅

**Fichiers modifiés (tests uniquement ; aucun script de production ni doc hors ce rapport) :**
- `domoticz/tests/spec/global_data_spec.lua` : bloc `uuid` (v4) et bloc `getModeDomicile / getPresenceDomicile` (B2)
- `domoticz/tests/spec/health_check_spec.lua` : cas `logging` (B4)
- `domoticz/tests/support/spec_support.lua` : `UUID_PATTERN` / `isUuidShape` / `findUuid` durcis en v4 (usages inchangés : `health_check_spec` `findUuid`/`isUuidShape`, `scene_nuit_spec` `isUuidShape`) ; en-tête mis à jour

**Cas modifiés / ajoutés : 268 → 275 (+7).**

| Fichier | Cas | Contrôle |
|---|---|---|
| `global_data_spec` | `uuid` « respecte la forme UUID v4 » (50 tirages, remplace l'ancien « 8-4-4-4-12 ») | `support.isUuidShape` v4 + longueur 36 ; commentaire Q3 (« non-v4 toléré ») supprimé |
| `global_data_spec` | `uuid` « renvoie une seule valeur » (+1) | `select('#', helpers.uuid()) == 1` (B1) |
| `global_data_spec` | `uuid` « 200 tirages : tous conformes v4 » (+1) | motif explicite `^%x%x%x%x%x%x%x%x%-%x%x%x%x%-4%x%x%x%-[89ab]%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$` + minuscules (B3) |
| `global_data_spec` | `uuid` « ancien format rejeté par le validateur » (+1) | contrôle du contrôle : version 8, variante `c`, majuscules rejetés ; v4 valide accepté |
| `global_data_spec` | `getPresenceDomicile` device absent → `''` + 1 `LOG_ERROR` contenant le nom du device (remplace le test de caractérisation qui attendait une erreur) | B2 |
| `global_data_spec` | `getModeDomicile` device absent → `''` + 1 `LOG_ERROR` contenant le nom du device (+1) | B2 (seule ligne de `global_data.lua` non couverte → 100 %) |
| `global_data_spec` | device présent : aucun `LOG_ERROR` (+1) ; `levelName` nil → `''` sans erreur (+1) | non-régression nominale / `tostring()` du log INFO |
| `health_check_spec` | `logging` ne contient que `level` (INFO) et `marker` ; `uuid` absent (+1) | B4 |

**Preuves (WSL Ubuntu-24.04, Lua 5.3, busted 2.3.0, depuis `domoticz/tests/`, scripts `.sh` en LF) :**

| # | Commande | Résultat |
|---|---|---|
| 1 | `busted -o TAP` | 275 `ok`, 0 `not ok`, `1..275`, rc = 0 ; aucun avertissement ni dépréciation |
| 2 | 2 × `busted --shuffle -o TAP` | 2 × (275 `ok`, 0 échec, rc = 0) |
| 3 | `set -o pipefail; mkdir -p coverage; busted --coverage -o TAP \| tee coverage/tap.txt` ; `luacov` ; `lua5.3 tools/coverage_summary.lua` (étapes CI, `coverage/` vierge) | rc = 0, 0 ; `Tests réussis : 275 / 275` ; **Total 790 / 1445 (54.67 %)** ; `global_data.lua` **224 / 224 (100 %)** ; `Health_check_dzVents.lua` **68 / 68 (100 %)** |
| 4 | Mutations sur copie (ci-dessous) | 9 mutations, 9 détectées (rc = 1) ; témoin non muté rc = 0 |
| 5 | Échec volontaire (spec temporaire, supprimée) : `set -o pipefail; busted -o TAP \| tee coverage/tap.txt` et `busted --coverage -o TAP \| tee …` | **rc = 1** dans les deux cas ; TAP : 275 `ok` + 1 `not ok` ; le résumé indique `Tests réussis : 275 / 276`, `Tests en échec : 1` |

Couverture : `Device_Label_Scene_Phase`, `Scene_4_Nuit`, `Scene_4_Nuit_2` restent à 100 %. Le total 54.67 % est celui d'une mesure **vierge** : `luacov.stats.out` s'**accumule** d'un run à l'autre (un premier run sur un `coverage/` ancien donnait 805 / 1460 = 55.14 %, valeur faussée par des statistiques périmées, de même que le 803 / 1459 relevé avant adaptation). Toujours supprimer `coverage/` (ou `luacov.stats.out`) avant une mesure.

**Preuve de détection de régression (mutations).** Copies de `scripts/dzVents` dans `/tmp` (WSL) lues via `DZVENTS_SCRIPTS_DIR`, jamais le dépôt ; copies supprimées ensuite (`git diff -- domoticz/scripts/dzVents` inchangé).

| # | Mutation (copie) | rc | Cas en échec |
|---|---|---:|---|
| M7 | `uuid()` : parenthèses retirées (retour double, B1) | 1 | 1 : `renvoie une seule valeur` |
| M8 | ancien template `xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx` (B3) | 1 | 7 : 2 cas `uuid` v4, 3 cas `Health_check` (uuid dans les journaux), 2 cas `Scene_4_Nuit` / `Scene_4_Nuit_2` (uuid de forme valide) |
| M9 | variante hors 8..b (`random(8, 0xb)` → `random(0, 0xf)`) | 1 | 7 (mêmes cas que M8 : 200 tirages) |
| M10 | version `5` au lieu de `4` | 1 | 7 (mêmes cas que M8) |
| M11 | `getModeDomicile` : garde nil désactivée | 1 | 1 : `device Mode absent` |
| M12 | `getPresenceDomicile` : garde nil désactivée | 1 | 1 : `device Présence absent` |
| M13 | `getPresenceDomicile` : `LOG_ERROR` → `LOG_INFO` | 1 | 1 : `device Présence absent` |
| M14 | `getModeDomicile` : `LOG_ERROR` → `LOG_INFO` | 1 | 1 : `device Mode absent` |
| M15 | `Health_check` : `uuid = { initial = "" }` remis dans `logging` (B4) | 1 | 1 : `logging ne contient que level et marker` |

Détail méthodologique : une première version de M7 (sed cassant la syntaxe, fichiers en CRLF) faisait échouer 156 cas par erreur de chargement ; elle a été corrigée et seule la mutation valide (1 cas) est retenue.

Limites : le test `isUuidShape` de `scene_nuit_spec` / `health_check_spec` couvre désormais aussi la forme v4 (M8–M10), mais l'unicité sur 1000 tirages (inchangée) reste le seul garde contre une dégradation de l'aléa (ex. `random` constant) ; `Device_Presence_Domicile.updatePresenceDomicile` n'est pas testé (hors périmètre, voir réserve ci-dessus).

---

## 🐞 Observations et bugs de production (B1–B4 corrigés en Phase 2b ; B5 = doc, Phase 3)

| # | Constat | Gravité | Statut / traitement dans les tests |
|---|---|---|---|
| B1 | `helpers.uuid()` renvoyait **2 valeurs** (compteur de `string.gsub` non encapsulé). | Faible | ✅ Corrigé (T2b.4). Testé : `select('#', helpers.uuid()) == 1` (mutation M7) |
| B2 | `getPresenceDomicile` / `getModeDomicile` levaient une erreur si le device était absent ; protégé par `Config_check` au boot. | Faible | ✅ Corrigé (T2b.1) : `''` + `LOG_ERROR`. Testé pour les deux helpers (M11–M14). **Réserve hors périmètre (maintenue)** : `Device_Presence_Domicile.updatePresenceDomicile` appelle `setLevel` sur un device Présence absent quand `presenceTels == false` → l'erreur Lua subsiste dans ce cas |
| B3 | L'uuid n'était pas conforme UUID v4 (log prod : `bc10a3e7-b9c1-85ae-f968-f582b2a115fc`, version `8`). | Faible (écart connu, Q3) | ✅ Corrigé (T2b.4) : version 4 + variante 8..b. Testé sur 50 puis 200 tirages + validateur du support (M8–M10) |
| B4 | `Health_check_dzVents.lua` déclarait `uuid = { initial = "" }` dans `logging` (jamais lu). | Faible | ✅ Corrigé (T2b.2). Testé : `logging` = `level` + `marker` (M15) |
| B5 | Doc obsolète : `domoticz/README.md:158` et `docs/ARCHITECTURE.md:274` citent `JoursFeries_API.lua` avec `at 00:05 on 1/1` et `at 00:10 on 1` (formats invalides) ; le script réel a `timer = { 'at 00:05' }`. | Doc | À corriger par 🟣 DOCly (Phase 3) |

---

## 📊 Synthèse de Phase

**Tâches complétées :** 6/6
**Critères de réussite :**
- ✅ `busted` : 275 cas (268 + 7 de la Phase 2b), 0 échec, stable (1 exécution + 2 `--shuffle` après T2b.3) — exécution locale WSL ; CI : 266/266 au commit `c4a4f23`, 275 attendus après poussée (non commité). Les chiffres « 266 » de T2.6 décrivent l'état livré au commit `c4a4f23`.
- ✅ Cibles de couverture : `Device_Label_Scene_Phase` 100 % (cible 100 %), `Health_check_dzVents` 100 % (≥ 90 %), `global_data` 100 % (≥ 85 %) ; total 54.67 % (mesure vierge après Phase 2b, sans seuil)
- ✅ Régressions détectées : 4 mutations, chacune fait échouer ≥ 2 cas
- ✅ Invariant DEV-2 croisé sans liste recopiée
- ✅ `git diff -- _docker .github` vide ; sous `domoticz/scripts/dzVents` : uniquement les corrections B1–B4 de DEVon (Phase 2b, Gate #3), aucune modification par QALvin
- ✅ Tests déterministes : pas de réseau, temps du faux fixé, `math.randomseed(20260101)`

**Bloqueurs :** Aucun
**Remarque outillage :** exécution via WSL Ubuntu-24.04 (utilisateur `docker`) ; `git` uniquement côté Windows. Sous WSL, un lanceur hors dépôt positionne `PATH` et `luarocks --lua-version=5.3 path`, puis exécute `busted` depuis `domoticz/tests/`. Scripts `.sh` en LF lancés par `wsl -- bash <script>` (le quoting PowerShell → wsl fausse les codes retour).

**❓ Questions pour 👤 :**
- B1–B4 : décisions prises au Gate #3 et appliquées (voir ci-dessus) ; plus de question ouverte.
- Réserve B2 : corriger `Device_Presence_Domicile.updatePresenceDomicile` (déréférencement d'un device Présence absent si `presenceTels == false`) dans un plan ultérieur ?
- Cible couverture globale : un seuil sur le total (aujourd'hui sans seuil, 54.67 %) est-il souhaité en Phase 3 ? Il reste dominé par les `execute` des 26 scripts non testés.

**Prochaine phase :** Phase 3 (documentation, 🟣 DOCly) après validation 👤 (Gate #3)
