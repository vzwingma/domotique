# Phase 3 : Documentation

**Plan :** `docs/plans/014_socle-tests-dzvents.plan.md`
**Responsable Agent :** 🟣 DOCly
**Date Début :** 2026-12-01
**Date Fin :** 2026-12-01
**Statut :** ✅ COMPLÉTÉE — validation 👤 en attente (Gate #4)

---

## 📝 Tâches

### T3.1 - Documenter le socle

**Statut :** ✅ DONE

**Fichiers créés / modifiés :**
- `domoticz/tests/README.md` — **nouveau** : prérequis (Lua 5.3, busted 2.3.0-1, luacov 0.17.0-1, Linux/WSL), commandes de lancement et séquence de couverture, arborescence, contrat du faux (renvoi vers l'en-tête de `support/fake_domoticz.lua`), ajout d'un test (exemple en pseudo-code), mutations via `DZVENTS_SCRIPTS_DIR`, sorties CI, pièges (dossier `coverage/` absent, `luacov.stats.out` cumulatif, `pipefail` avec `tee`, script `.sh` en LF sous WSL, CRLF)
- `domoticz/README.md` — nouvelle §13 « Tests automatisés » (liens vers `tests/README.md`, le workflow et l'ADR 011) ; helpers (§11) : `uuid` v4 (une seule chaîne), `getPresenceDomicile` / `getModeDomicile` (device absent → `LOG_ERROR` + suffixe `''`) ; **B5** : timers `JoursFeries_API` corrigés (§2.2, tableau §3, §4.1, §12.3)
- `README.md` (racine) — sous « DomoticZ » : sous-section « Tests et couverture (périmètre : scripts dzVents) » (couverture **non additionnée** à celle du bridge), ligne « Limites » ajustée, lien dans « Documentation »
- `docs/ARCHITECTURE.md` — **B5** : diagramme de séquence (`00:05 (timer quotidien)`) et §4.2 (cycle de vie JoursFeries : timer quotidien `at 00:05`, filtrage dans `execute()`) ; helpers : `uuid` v4 et `getPresenceDomicile` / `getModeDomicile`

**Résultats (preuves) :**
- Un nouveau venu peut lancer la suite et la couverture depuis le README : ✅ atteint — **statique** : commandes recopiées de la procédure validée aux Phases 1/2 et du job `test-dzvents` ; aucune exécution dans cette phase (doc seule).
- Liens relatifs valides : ✅ atteint — contrôle scripté (regex `](cible)` + `Test-Path`) sur `domoticz/tests/README.md`, `domoticz/README.md`, `README.md`, `docs/ARCHITECTURE.md`, ADR 009 et 011 : 0 lien cassé.
- Aucune couverture globale additionnée : ✅ atteint — `grep` : seule la valeur dzVents 790/1445 (54,67 %) est citée, étiquetée « composant dzVents, lignes uniquement ».
- B5 : ✅ atteint — `grep` sur `00:05 on` / `00:10 on` dans `domoticz/README.md` et `docs/ARCHITECTURE.md` : plus d'occurrence ; texte aligné sur `JoursFeries_API.lua` (timer `at 00:05`, filtrage dans `execute()`).

**Notes :**
- Le **jour** du filtrage n'est volontairement pas précisé dans les docs produit (voir anomalie B6 ci-dessous).

---

### T3.2 - Mettre à jour les consignes

**Statut :** ✅ DONE

**Fichiers créés / modifiés :**
- `.github/instructions/qa.instructions.md` — « Stratégie QA réelle » : suite busted (commandes, interdiction des tests sous `scripts/dzVents/`, `DZVENTS_SCRIPTS_DIR`, CI bloquante, couverture non additionnée)
- `.github/instructions/dev.instructions.md` — « pas de suite unitaire dzVents » remplacé : commande busted, interdiction des tests sous `scripts/dzVents/`, suite verte requise, rédaction des specs = rôle 🟢 QALvin
- `.github/copilot-instructions.md` — commande busted dans « Validation attendue » + sous-section « Tests dzVents »

**Résultats (preuves) :**
- Plus aucune consigne ne dit « pas de suite unitaire Lua » : ✅ atteint — `grep -i "suite unitaire"` sur `.github/` : aucune occurrence résiduelle.
- Interdiction des tests sous `scripts/dzVents/` présente dans les 3 fichiers : ✅ atteint — statique (relecture).

**Notes :** modifications ciblées, le reste des consignes est inchangé.

---

### T3.3 - Clôturer ADR et plan

**Statut :** ✅ DONE

**Fichiers créés / modifiés :**
- `docs/adr/011-tests-dzvents-busted-luacov-fake-domoticz.md` — section « Résultats constatés » (275 tests verts, CI run 46626967031 ; 790/1445 lignes = 54,67 % ; `global_data.lua` 224/224, `Health_check_dzVents.lua` 68/68, `Device_Label_Scene_Phase.lua` et `Scene_4_Nuit*.lua` à 100 % ; 6 mutations en Phase 2 + 9 en Phase 2b, toutes détectées ; corrections B1–B4) ; `uuid` marqué corrigé (mentions « non corrigé » retirées) ; rejet de SonarCloud pour le Lua confirmé ; « plan 015 » des flux critiques / cliquet → « un plan ultérieur » ; tableau de bord renvoyé au plan 015 / futur ADR 012 (non créé) ; tableau des agents mis à jour
- `docs/adr/009-visibilite-tests-couverture-par-composant.md` — renvoi « Suite : ADR 011 » (en-tête) et mention dans « Neutres »
- `docs/plans/014_socle-tests-dzvents.plan.md` — T3.1–T3.3 ✅, Phase 3 ✅ Complété, « plan 015 » → « un plan ultérieur » (cliquet, flux critiques, correction uuid) ; **statut global laissé « En cours »**
- `docs/plans/014_reports/PHASE_1_COMPLETION_REPORT.md`, `PHASE_2_COMPLETION_REPORT.md` — « plan 015 » → « un plan ultérieur »
- `docs/plans/014_reports/PHASE_3_COMPLETION_REPORT.md` — ce rapport

**Résultats (preuves) :**
- ADR 011 à jour avec les chiffres réels : ✅ atteint — relecture croisée avec le Gate #3 bis et les rapports Phases 1/2.
- Renumérotation cohérente : ✅ atteint — `grep "015"` sur `docs/` et `.github/` : « plan 015 » ne subsiste que pour le tableau de bord (ADR 011 ×3, journal des gates du plan 014, ligne #3 bis) ; les autres occurrences de « 015 » sont étrangères (plan 011, `ADAM-DC-0015`).
- `docs/plans/README.md` (index) inchangé : ✅ atteint — `git status` : fichier non modifié ; MAINa passera le plan à Terminé au Gate #4.
- Aucun code ni test modifié : ✅ atteint — `git status --short` : uniquement des `.md` (11 modifiés + `domoticz/tests/README.md` nouveau + ce rapport) ; aucun `*.lua`, `*.js`, `*.yml`.

**Notes :** aucun commit effectué (réservé à MAINa).

---

## ⚠️ Points relevés pendant la rédaction (hors périmètre, non corrigés)

1. **B6 — condition inversée dans `JoursFeries_API.lua` (l. 39)** : `if (item.isTimer and domoticz.time.day ~= 1) or (customEvent …) then chargerJoursFeries(...)`. Le chargement a donc lieu **tous les jours sauf le 1er**, alors que le commentaire du script (« agir uniquement le 1er du mois »), le log (« timer 1er du mois »), `docs/orchestration_sequence.puml` (l. 28-30, « day == 1 ? sinon return ») et l'idiome de `.github/copilot-instructions.md` indiquent « uniquement le 1er du mois » (`== 1`). À arbitrer par 👤 (correction par 🔵 DEVon dans un plan ultérieur, ou mise à jour du puml/commentaire si le comportement actuel est voulu). Les docs produit modifiées en B5 décrivent le filtre sans citer le jour, pour ne pas figer un comportement douteux.
2. **`domoticz/README.md` §10.5** affirme que `domoticz.devices(name)` « lève une exception » si le device est absent, alors que le faux (« nil si absent comme dzVents 3.x ») et le correctif B2 supposent `nil`. Si le runtime réel lève une exception, B2 serait inefficace en production : à vérifier sur Domoticz. `Config_check` protège déjà au démarrage.
3. **Réserve (Gate #3 bis)** : `Device_Presence_Domicile.updatePresenceDomicile` appelle `setLevel` sur un device Présence absent quand `presenceTels == false` (erreur Lua subsistante), reportée à un plan ultérieur. Non mentionnée dans la doc produit.
4. Pré-existant non vérifié : liens `docs/Orchestration.md` et `docs/Retroconception.md` du `README.md` racine ; `docs/orchestration_sequence.puml` non modifié.
5. Contrôle runtime de la phase : **aucun** (documentation seule). La vérification en WSL des commandes documentées n'a pas été rejouée dans cette phase (essai de script interrompu par un problème de fins de ligne, sans effet sur le dépôt) ; les commandes proviennent des Phases 1/2 et du job CI vert.

---

## 📊 Synthèse de Phase

**Tâches complétées :** 3/3
**Critères de réussite :**
- ✅ `domoticz/tests/README.md` complet et relié depuis `domoticz/README.md` et `README.md`
- ✅ Consignes agents alignées sur la réalité (busted, interdiction sous `scripts/dzVents/`)
- ✅ ADR 011 avec « Résultats constatés », ADR 009 avec renvoi, plan 014 Phase 3 ✅
- ✅ B5 corrigé (timers JoursFeries) dans `domoticz/README.md` et `docs/ARCHITECTURE.md`
- ✅ Renumérotation du plan 015 appliquée
- ✅ 0 lien relatif cassé ; seuls des `.md` modifiés

**Bloqueurs :** Aucun
**❓ Questions pour 👤 :**
1. B6 : faire corriger la condition `day ~= 1` de `JoursFeries_API.lua` (ou le puml) dans un plan ultérieur ?
2. §10.5 : `domoticz.devices(name)` renvoie-t-il `nil` ou lève-t-il une exception sur le Domoticz réel (validité de B2) ?
**Prochaine phase :** aucune — Gate #4 (MAINa : statut Terminé du plan et mise à jour de l'index `docs/plans/README.md`)
