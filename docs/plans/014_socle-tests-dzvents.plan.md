# Plan d'Action 014 — Socle de tests des scripts dzVents

**Document :** `docs/plans/014_socle-tests-dzvents.plan.md`
**Date de création :** 2026-12-01
**Statut :** ✅ Terminé (Gate #4 GO, 2026-12-01)
**Objectif Prioritaire :** HIGH
**ADR associé :** `docs/adr/011-tests-dzvents-busted-luacov-fake-domoticz.md` — `Acceptée` au Gate #1
**Plan précédent :** [013 — Couverture et seuils du bridge Tydom](./013_couverture-seuils-tydom-bridge.plan.md)

---

## 🎯 Objectif Global

Les 32 scripts dzVents (`domoticz/scripts/dzVents/`) n'ont aucun test automatisé.
Ce lot crée un socle de tests Lua exécuté en CI, mesure la couverture (lignes) et la rend visible, sans modifier les scripts de production.
Il couvre en priorité les invariants de non-régression DEV-1, DEV-2, DEV-4 et DEV-5.

### Solution retenue (Gate #0)

Recommandation 🟠 ARCos validée par 👤 :

- **F1 — busted + luacov sous Lua 5.3**, outillage du runtime dzVents officiel. Lua 5.3 confirmé en production par 👤.
- **S1 — faux `domoticz` écrit à la main**, scripts chargés en environnement isolé (`loadfile` avec env dédié) ; détection des globales implicites.
- **Emplacement `domoticz/tests/`** : aucun fichier de test sous `domoticz/scripts/dzVents/` (Domoticz y charge tout `*.lua`).
- **C2 — job `test-dzvents` dans `build-domoticz.yml`**, dont dépend `build-push-domoticz` : un test en échec bloque la publication de l'image. Installation par `apt` (`lua5.3`, `liblua5.3-dev`, `luarocks`) puis busted et luacov épinglés ; pas d'action tierce.
- **V1 — visibilité** : résumé GitHub Actions « Tests et couverture : dzVents (Lua) » et artefact `dzvents-coverage`. SonarCloud écarté (pas d'analyseur Lua, fichiers non indexés), conformément à l'ADR 009.
- **Aucun seuil de couverture** dans ce plan ; les tests en échec bloquent. Le cliquet (lignes, modèle ADR 010) relève d'un plan ultérieur.
- **P1 — périmètre** : contrôle de forme des 32 scripts, helpers de `global_data.lua`, `Device_Label_Scene_Phase.lua`, `Health_check_dzVents.lua`, DEV-1 sur les scènes Nuit. Les flux de bout en bout (présence, Tydom, groupes, Freebox) vont à un plan ultérieur.

### Réponses 👤 aux questions ARCos

| # | Question | Décision |
|---|---|---|
| Q2 | Version Lua en production | Lua 5.3 confirmé |
| Q3 | `helpers.uuid()` non conforme v4 (pas de `4` ni de variante `y`) | Logs de production : valeurs aléatoires distinctes, non v4 (ex. `bc10a3e7-b9c1-85ae-f968-f582b2a115fc`). Test de forme 8-4-4-4-12 et d'unicité ; correction dans un plan ultérieur (finalement corrigée en Phase 2b, voir Gate #3) |
| Q4 | Installation CI | `apt` + luarocks, versions épinglées |
| Q5 | Lancement local | WSL / Linux documenté ; pas d'image Docker dédiée |
| Q6 | Essai SonarCloud | Non : V1 directement |

### Ordre des gates

Ordre nominal : socle et CI (🔵 DEVon) → Gate #2 → tests (🟢 QALvin) → Gate #3 → documentation (🟣 DOCly) → Gate #4.

---

## 🛠️ Phases

### Phase 1 — Socle de tests et CI — ✅ Complété
**Contexte :** installer l'outillage, le chargeur isolé, le faux `domoticz` et le job CI, avec une spec témoin.
**Critères de réussite :**
- `busted` vert en local (WSL/Linux) et en CI.
- `git diff -- domoticz/scripts/dzVents` vide ; `Dockerfile` et la copie `*.lua` inchangés.
- Résumé et artefact publiés même en cas d'échec (`if: always()`).
- `build-push-domoticz` dépend de `test-dzvents` ; job sans secrets ni environnement PROD.
- Versions busted et luacov épinglées à un seul endroit ; job < 2 min avec cache.

#### T1.1 - Configurer busted et luacov
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `domoticz/tests/.busted`, `domoticz/tests/.luacov`
- **Implémenter :** racine `spec/`, chemin `support/`, sortie TAP ; luacov `include` = `scripts/dzVents/*.lua`, `includeuntestedfiles = true`, exclusion de `tests/`, sorties dans `domoticz/tests/coverage/`.
- **Acceptation :** `busted` se lance depuis `domoticz/tests/`.

#### T1.2 - Chargeur isolé et faux `domoticz`
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `domoticz/tests/support/loader.lua`, `domoticz/tests/support/fake_domoticz.lua`
- **Implémenter :** `loadfile(path, 't', env)` avec constantes `domoticz` (LOG_*, PRIORITY_*, NSS_*) et suivi des globales écrites ; `dz.helpers` = `global_data.helpers`, `dz.globalData` depuis `global_data.data`, `dz.data` depuis la section `data` du script. Faux minimal : `devices`/`groups`/`scenes`/`variables` (nil si absent, `forEach`), commandes chaînables (`silent`, `afterSec`, `checkFirst`), enregistrement de `emitEvent`, `openURL`, `executeShellCommand`, `notify`, `log` ; `time` et `lastUpdate.minutesAgo` fixables ; fabriques de déclencheurs (`isTimer`, `isSystemEvent`, `isCustomEvent`, `isHTTPResponse`, `isDevice`).
- **Acceptation :** contrat du faux décrit en tête de `fake_domoticz.lua`.

#### T1.3 - Spec témoin
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `domoticz/tests/spec/harness_spec.lua`
- **Implémenter :** chargement de `global_data.lua` et vérification du branchement `helpers` / `globalData`.
- **Acceptation :** spec verte, prouve le pipeline de bout en bout.

#### T1.4 - Script de résumé
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `domoticz/tests/tools/coverage_summary.lua`
- **Implémenter :** tests réussis/total depuis le TAP, tableau par fichier et total des lignes depuis le rapport luacov, mention « composant dzVents, lignes uniquement » ; message clair si un rapport manque.
- **Acceptation :** markdown valide en cas nominal et en cas de rapport absent.

#### T1.5 - Job CI `test-dzvents`
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `.github/workflows/build-domoticz.yml`
- **Implémenter :** job `permissions: contents: read`, sans environnement ni secrets ; `apt` + luarocks épinglés + cache ; `busted --coverage` puis `luacov` ; résumé et artefact `dzvents-coverage` (14 jours) en `if: always()` ; `build-push-domoticz` ajoute `test-dzvents` à ses `needs`.
- **Acceptation :** run CI vert sur la branche ; déclencheurs et comportement de publication existants inchangés (le job publie aussi sur PR avec le tag de ref, comme aujourd'hui), seul `needs` change.

#### T1.6 - Ignorer les sorties
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `.gitignore`
- **Implémenter :** `domoticz/tests/coverage/`, `luacov.*.out`.
- **Acceptation :** aucune sortie de couverture suivie par git.

### Phase 2 — Tests du périmètre P1 — ✅ Complété
**Contexte :** couvrir les invariants à forte valeur avec le faux minimal, enrichi si besoin (ajouts tracés dans le rapport).
**Critères de réussite :**
- T2.1 à T2.5 verts ; aucun accès réseau ni horloge réelle ; aléatoire initialisé de façon fixe.
- Effets vérifiés (`emitEvent`, `globalData`, commandes, `notify`) plutôt que le texte des logs.
- Environ 60 cas ou plus (ordre de grandeur ajustable).

#### T2.1 - Contrôle de forme des 32 scripts
- **Agent :** 🟢 QALvin
- **Fichier(s) :** `domoticz/tests/spec/scripts_shape_spec.lua`
- **Couvrir :** chargement sous Lua 5.3 ; forme (`on` + `execute`, ou `helpers` + `data` pour `global_data`) ; formats `timer` valides (rejet de `on N/M` et `on N`) ; aucune globale écrite au chargement (liste blanche : `commandArray` de `Config_check`).
- **Acceptation :** 32/32 scripts contrôlés ; un nouveau script est couvert automatiquement.

#### T2.2 - Helpers de `global_data.lua`
- **Agent :** 🟢 QALvin
- **Fichier(s) :** `domoticz/tests/spec/global_data_spec.lua`
- **Couvrir :** `uuid` (forme et unicité) ; `getMomentJournee` (8 phases, `Inconnue`, `nil`) ; `getModeDomicile`, `getPresenceDomicile`, `isWeekEnd`, `isJourFerie` (liste vide → `JoursFeries Refresh`) ; `getLevelFromState`, `httpErrorClass`, `tabContainsItem`, `getNodeFromJSonTreeByName`, `getLinkyDevices` ; cohérence `DEVICES_TOUS_VOLETS` / `TYDOM_DEVICES`, aller-retour des mappings Tydom, `getTydomHeatURI` ; `verifyGroupeFromItem` (réalignement silencieux, absence d'action, éléments manquants) ; wrappers HTTP (URL, méthode, `Authorization`, `X-CorrId`, rappel par défaut, corps PUT) ; routage `notify`.
- **Acceptation :** DEV-4 et DEV-5 couverts.

#### T2.3 - `Device_Label_Scene_Phase.lua`
- **Agent :** 🟢 QALvin
- **Fichier(s) :** `domoticz/tests/spec/device_label_scene_phase_spec.lua`
- **Couvrir :** restauration des 8 phases au démarrage ; device absent, vide ou inconnu → `Inconnue` ; événement `Scene Phase` → `globalData`, `updateText`, `uuid` ; invariant DEV-2 : phases valides = phases non `nil` de `getMomentJournee` = `requiredScenes` de `Config_check`.
- **Acceptation :** DEV-2 couvert.

#### T2.4 - `Health_check_dzVents.lua`
- **Agent :** 🟢 QALvin
- **Fichier(s) :** `domoticz/tests/spec/health_check_spec.lua`
- **Couvrir :** nominal (aucune notification) ; bornes Phase 1500/1501 min, Freebox 10/11, Tydom 90/91, Linky 2160/2161 et `timedOut` ; `Inconnue` ; `joursFeries` vide → `emitEvent` ; Linky absent ; notification unique ; messages Linky limités à l'idx.
- **Acceptation :** 6 indicateurs couverts aux bornes.

#### T2.5 - Non-régression DEV-1 sur les scènes Nuit
- **Agent :** 🟢 QALvin
- **Fichier(s) :** `domoticz/tests/spec/scene_nuit_spec.lua`
- **Couvrir :** `Scene_4_Nuit` et `Scene_4_Nuit_2` émettent `Scene Phase` avec `scene.name` et un `uuid`, sans écrire `globalData.scenePhase`.
- **Acceptation :** écriture directe détectée par le test.

#### T2.6 - Mesure et preuve de blocage
- **Agent :** 🟢 QALvin
- **Fichier(s) :** `docs/plans/014_reports/PHASE_2_COMPLETION_REPORT.md`
- **Couvrir :** couverture par fichier et totale (sans seuil) ; run CI vert, résumé visible ; blocage de la publication prouvé (test en échec local + lecture des `needs`).
- **Acceptation :** mesures consignées, fichiers à 0 % expliqués (hors P1).

### Phase 2b — Corrections issues des tests (ajout Gate #3) — ✅ Terminée
**Contexte :** décisions 👤 au Gate #3 sur les anomalies remontées par QALvin : B1, B2, B3 et B4 corrigées (B1/B3 ajoutées après précision : `helpers.uuid()` est une fonction du projet, pas de Domoticz). B5 (doc timers `JoursFeries_API`) : traité en Phase 3.
**Critères de réussite :**
- Changements chirurgicaux limités aux deux scripts ci-dessous ; tests mis à jour verts en local et en CI.
- Revue automatique du diff de production.

#### T2b.1 - B2 : présence / mode domicile sans device
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `domoticz/scripts/dzVents/global_data.lua` (`getPresenceDomicile`, `getModeDomicile`)
- **Implémenter :** si le device est absent, `LOG_ERROR` (valeur via `tostring()`) et retour du suffixe par défaut `''` au lieu d'une erreur Lua ; comportement nominal inchangé.
- **Acceptation :** aucun appelant impacté (suffixe `''` = Présents / Normal).

#### T2b.2 - B4 : clé `uuid` inutilisée dans `logging`
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `domoticz/scripts/dzVents/Health_check_dzVents.lua`
- **Implémenter :** supprimer `uuid = { initial = "" }` de la section `logging` (jamais lue : le script utilise un `uuid` local).
- **Acceptation :** contrôle de santé inchangé fonctionnellement.

#### T2b.4 - B1 / B3 : `helpers.uuid()`
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `domoticz/scripts/dzVents/global_data.lua` (`uuid`)
- **Implémenter :** B1 : ne retourner que la chaîne (pas le compteur de `string.gsub`). B3 : modèle v4 `xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx` (variante `y` ∈ 8..b déjà gérée).
- **Acceptation :** une seule valeur retournée ; forme v4 conforme ; unicité conservée.

#### T2b.3 - Tests des corrections
- **Agent :** 🟢 QALvin
- **Fichier(s) :** `domoticz/tests/spec/global_data_spec.lua`, `domoticz/tests/spec/health_check_spec.lua`, `docs/plans/014_reports/PHASE_2_COMPLETION_REPORT.md`
- **Couvrir :** remplacer les tests de caractérisation B2 par le comportement corrigé (device absent → `''` + `LOG_ERROR`) ; vérifier que `logging` de Health_check ne contient plus que `level` et `marker` ; `uuid` : une seule valeur retournée et forme v4 (`4` en version, variante `8`-`b`).
- **Acceptation :** suite complète verte ; couverture des fichiers touchés maintenue à 100 %.

### Phase 3 — Documentation — ✅ Complété
**Contexte :** documenter le lancement, le contrat du faux et les règles d'ajout de tests.
**Critères de réussite :**
- Lancement local (WSL/Linux) et CI documentés ; aucune couverture dzVents additionnée à celle du bridge.
- ADR 011 `Acceptée` avec résultats constatés ; renvoi depuis l'ADR 009 ; plan et index synchronisés.

#### T3.1 - Documenter le socle ✅
- **Agent :** 🟣 DOCly
- **Fichier(s) :** `domoticz/tests/README.md` (nouveau), `domoticz/README.md`, `README.md`
- **Implémenter :** commandes, structure, contrat du faux, ajout d'un test, sorties CI.
- **Acceptation :** liens vérifiés.

#### T3.2 - Mettre à jour les consignes ✅
- **Agent :** 🟣 DOCly
- **Fichier(s) :** `.github/instructions/qa.instructions.md`, `.github/instructions/dev.instructions.md`, `.github/copilot-instructions.md`
- **Implémenter :** remplacer « pas de suite unitaire Lua » ; interdiction des tests sous `scripts/dzVents/` ; commande busted dans « Validation attendue ».
- **Acceptation :** consignes cohérentes avec la CI.

#### T3.3 - Clôturer ADR et plan ✅
- **Agent :** 🟣 DOCly
- **Fichier(s) :** `docs/adr/009-visibilite-tests-couverture-par-composant.md`, `docs/adr/011-tests-dzvents-busted-luacov-fake-domoticz.md`, ce plan, `docs/plans/README.md`
- **Implémenter :** renvoi « Suite : ADR 011 », résultats constatés, statuts.
- **Acceptation :** statuts cohérents, index synthétique à jour.

---

## 📊 Résumé par Agent

| Agent | Tâches | Livrable |
|---|---|---|
| 🔵 DEVon | T1.1 – T1.6 | Outillage, chargeur, faux `domoticz`, résumé, job CI |
| 🟢 QALvin | T2.1 – T2.6 | Specs P1, mesure, preuve de blocage |
| 🟣 DOCly | T3.1 – T3.3 | Documentation, consignes, ADR, plan et index |

---

## 📍 Dépendances entre Phases

```
Phase 1 (socle + CI)   → Gate #2 (revue automatique du diff)
    ↓ GO
Phase 2 (tests P1)     → Gate #3
    ↓ GO
Phase 3 (docs)         → Gate #4
```

Dans la Phase 1 : T1.1 → T1.2 → T1.3 → T1.5 ; T1.4 et T1.6 indépendantes.

---

## ✅ Critères de Succès Globaux

1. 32/32 scripts chargés sous Lua 5.3, timers valides, aucune globale imprévue au chargement.
2. Environ 60 cas verts couvrant DEV-1, DEV-2, DEV-4 et DEV-5.
3. Cibles indicatives (non bloquantes) : `Device_Label_Scene_Phase.lua` 100 % des lignes, `Health_check_dzVents.lua` ≥ 90 %, `global_data.lua` ≥ 85 %.
4. Résumé « Tests et couverture : dzVents (Lua) » avec périmètre explicite et artefact `dzvents-coverage`.
5. Un test en échec rend `test-dzvents` rouge et empêche `build-push-domoticz`.
6. Aucun changement sous `domoticz/scripts/dzVents/` hors corrections B1 à B4 (Phase 2b) et B6 / garde `updatePresenceDomicile` (correctif direct demandé par 👤), ni dans le `Dockerfile`.
7. Documentation, consignes et ADR alignés.

---

## ⚠️ Risques

| Risque | Parade |
|---|---|
| Le faux diverge du runtime dzVents réel | Contrat écrit, faux minimal, sémantique dzVents 3.x |
| Version Lua de production différente | Confirmer `_VERSION` ; matrice 5.3/5.4 plus tard si besoin |
| Taux global bas mal interprété | Tableau par fichier, étiquette explicite, aucun seuil |
| Indisponibilité luarocks | Cache et versions épinglées |
| Modification d'un workflow PROD | Job sans secrets ; seul `needs` du job de publication change |

---

## 🚦 Journal des gates

| Gate | Date | Objet | Décision 👤 | Notes |
|---|---|---|---|---|
| #0 | 2026-12-01 | Choix de solution | ✅ GO | Recommandation ARCos F1 + S1 + C2 + V1 + P1 ; réponses Q2-Q6 consignées ci-dessus. |
| #1 | 2026-12-01 | Validation plan | ✅ GO | ADR 011 acceptée. Constat : `build-push-domoticz` s'exécute aussi sur PR (tag de ref), comportement conservé. Phase 1 lancée (🔵 DEVon). |
| #2 | 2026-12-01 | Validation socle et CI | ✅ GO | 14/14 en local (WSL, Lua 5.3.6) et en CI (runs 46612840875 sans cache, 46613580415 avec cache, ~25 s) ; couverture de départ 9,48 % des lignes ; code-review : 0 finding. Réponses : constantes `LOG_*`/`PRIORITY_*` symboliques acceptées, garde-fou `_VERSION == 'Lua 5.3'` conservé, `actions/cache@v6` validé. Phase 2 lancée (🟢 QALvin). |
| #3 | 2026-12-01 | Validation tests P1 | 🔁 AJUSTER | 268/268 (CI 46620485195), 100 % sur les fichiers ciblés, 6 mutations détectées ; code-review : 0 bloquant, 2 mineurs corrigés. Anomalies : B2 et B4 à corriger → Phase 2b ; B1/B3 `uuid()` d'abord laissés tels quels, puis corrigés (T2b.4) après précision que la fonction est interne au projet ; B5 → Phase 3. Demande 👤 : tableau de bord de couverture (SonarCloud si possible, sinon GitHub Actions) → analyse ARCos. |
| #3 bis | 2026-12-01 | Validation tests P1 + corrections B1–B4 | ✅ GO | 275/275 (CI 46626967031), `global_data.lua` et `Health_check_dzVents.lua` à 100 %, 9/9 mutations détectées, échec ⇒ rc=1 via `pipefail \| tee` ; revue du diff de production : 0 finding. Réserve hors périmètre (`updatePresenceDomicile` → `setLevel` sur device absent) reportée à un plan ultérieur. Tableau de bord : Gate #0 tranché (B + C, SonarCloud et Pages écartés) → **plan 015** après clôture du 014 ; les flux critiques et le cliquet dzVents passent à un plan ultérieur. Phase 3 lancée (🟣 DOCly). |
| #4 | 2026-12-01 | Validation documentation + clôture | ✅ GO | Phase 3 DOCly (commit 1ebf7d9) : tests/README, consignes, ADR 011 résultats, ADR 009 renvoi, B5. Correctif direct demandé par 👤 (commit c6f8f25) : B6 `JoursFeries_API` (`day == 1`), garde `updatePresenceDomicile`, §10.5 `devices()` → nil ; 286/286 (CI 46635037975), couverture dzVents 56,55 %. Plan clôturé ; suite : plan 015 (tableau de bord B + C). |
