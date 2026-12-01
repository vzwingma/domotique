# Plan d'Action 013 — Couverture et seuils du bridge Tydom

**Document :** `docs/plans/013_couverture-seuils-tydom-bridge.plan.md`
**Date de création :** 2026-11-29
**Statut :** ✅ Complété (2026-12-01) — Gates #0 à #4 ✅ GO
**Objectif Prioritaire :** HIGH
**ADR associé :** `docs/adr/010-seuils-couverture-tydom-bridge-ratchet-jest.md` — `Acceptée` au Gate #1
**Plan précédent :** [012 — Visibilité des tests et de la couverture](./012_visibilite-tests-couverture.plan.md)

---

## 🎯 Objectif Global

La couverture de `tydom-bridge/app.js` est visible dans GitHub Actions et SonarCloud depuis le plan 012, sans seuil.
Ce lot couvre les zones encore non testées, sans modifier le code de production, puis bloque toute régression par un seuil Jest versionné.

### Solution retenue (Gate #0)

- **A — tests uniquement :** `jest.isolateModules`, espions sur `process.exit`, capture du listener `SIGTERM`. Aucun changement dans `app.js` et aucun `istanbul ignore`.
- **S4 — seuil Jest à cliquet :** `coverageThreshold.global` = mesure arrondie à l'entier inférieur moins 2 points, relevé à chaque lot. SonarCloud reste informatif ; la Quality Gate partagée n'est pas modifiée.
- Phases séparées : les seuils sont fixés après mesure réelle.

### Mesure de départ

| Source | Instructions | Branches | Fonctions | Lignes |
|---|---|---|---|---|
| Jest (`app.js`) | 81,25 % | 75,6 % | 75,86 % (22/29) | 83,33 % |
| SonarCloud `master` | couverture 81,7 % | 75,6 % | — | 83,6 % (22 lignes non couvertes) |

Zones non couvertes : ligne 10 (TLS par défaut), 19-20 (`exit(1)` si variable manquante), 214-218 (`POST /reconnect`), 282-299 (`shutdown`), 311-317 (démarrage direct, non exécutable sous Jest).

### Adaptation de l'ordre des gates

Le livrable principal est une suite de tests et `app.js` n'est pas modifié. La phase de tests précède donc la phase de configuration :
tests (🟢 QALvin) → Gate #2 → seuils (🔵 DEVon, vérifiés par 🟢 QALvin) → Gate #3 → documentation (🟣 DOCly) → Gate #4.
La revue automatique avant le Gate #2 porte sur le diff des tests.

---

## 🛠️ Phases

### Phase 1 — Tests complémentaires et mesure — ✅ Complété
**Contexte :** couvrir les zones atteignables sans modifier `app.js` et mesurer la base qui fixera les seuils.
**Critères de réussite :**
- ✅ Les 33 tests existants restent verts et inchangés dans leur intention.
- ✅ `git diff` vide sur `tydom-bridge/app.js`.
- ✅ Aucun avertissement de listeners (`MaxListenersExceededWarning`) ni de handle ouvert.
- ✅ Résultats stables sur 3 exécutions consécutives.

#### T1.1 - Tester `POST /reconnect`
- **Agent :** 🟢 QALvin
- **Fichier(s) :** `tydom-bridge/tests/app.test.js`
- **Couvrir :** réponse 202 et `status: 'connecting'`, puis retour à `connected` et fermeture de l'ancien client. Conserver la référence `mockClient` partagée (`createClient.mockReturnValueOnce(mockClient)`).
- **Acceptation :** les groupes de tests existants ne sont pas perturbés.

#### T1.2 - Tester le chargement du module
- **Agent :** 🟢 QALvin
- **Fichier(s) :** `tydom-bridge/tests/lifecycle.test.js` (nouveau)
- **Couvrir :** valeur par défaut de `NODE_TLS_REJECT_UNAUTHORIZED` et sa conservation si elle est définie ; `process.exit(1)` et message `[FATAL]` si une variable requise manque, dans le processus Jest (instrumenté).
- **Acceptation :** `process.env`, espions et listeners restaurés dans `afterEach`.

#### T1.3 - Tester l'arrêt propre
- **Agent :** 🟢 QALvin
- **Fichier(s) :** `tydom-bridge/tests/lifecycle.test.js`
- **Couvrir :** `shutdown` via le listener `SIGTERM` d'une instance isolée : état `disconnected`, client fermé et mis à `null`, erreur de `close()` journalisée, `exit(0)` après 500 ms (fake timers), cas sans client.
- **Acceptation :** l'instance partagée de `app.test.js` n'est jamais arrêtée.

#### T1.4 - Couvrir les branches d'erreur restantes
- **Agent :** 🟢 QALvin
- **Fichier(s) :** `tydom-bridge/tests/app.test.js` ou `lifecycle.test.js`
- **Couvrir :** erreurs qui ne sont pas des `Error` (chaîne, objet sans `message`) et message `Erreur interne`.
- **Acceptation :** branches correspondantes couvertes dans le rapport Jest.

#### T1.5 - Mesurer et proposer les seuils
- **Agent :** 🟢 QALvin
- **Fichier(s) :** `docs/plans/013_reports/PHASE_1_COMPLETION_REPORT.md`
- **Couvrir :** `npm test` et `npm run test:coverage --prefix tydom-bridge` (3 exécutions), quatre métriques Jest, lignes restantes non couvertes et justification.
- **Acceptation :** seuils proposés selon la règle (entier inférieur − 2), jamais sous la base de départ.

### Phase 2 — Seuils bloquants — ✅ Complété
**Contexte :** figer les seuils validés au Gate #2.
**Critères de réussite :**
- ✅ `coverageThreshold.global` présent avec les valeurs validées.
- ✅ Un seuil non atteint fait échouer `test:coverage` et arrête la chaîne CI avant Sonar et Docker.
- ✅ `npm test` (sans couverture) reste inchangé.

#### T2.1 - Configurer `coverageThreshold`
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `tydom-bridge/jest.config.js`
- **Implémenter :** `coverageThreshold.global` (lignes, instructions, branches, fonctions) avec les valeurs du Gate #2. Aucune nouvelle dépendance ; workflow inchangé.
- **Acceptation :** `npm run test:coverage --prefix tydom-bridge` vert.

#### T2.2 - Vérifier le blocage
- **Agent :** 🟢 QALvin
- **Fichier(s) :** `docs/plans/013_reports/PHASE_2_COMPLETION_REPORT.md`
- **Couvrir :** seuil temporairement porté à 100 en local (non commité) : code de sortie ≠ 0 et message Jest ; run CI de la branche : jobs verts, résumé, artefact et mesure SonarCloud.
- **Acceptation :** preuves de blocage local et run CI vert.

### Phase 3 — Documentation — ✅ Complété
**Contexte :** remplacer « aucun seuil bloquant » par la règle de cliquet.
**Critères de réussite :**
- ✅ Seuils, règle de relèvement et procédure de dérogation documentés.
- ✅ Lignes non couvertes acceptées (démarrage direct, `.catch` inatteignables) expliquées.
- ✅ ADR 010 `Acceptée`, renvoi depuis l'ADR 009, plan et index synchronisés.

#### T3.1 - Mettre à jour la documentation
- **Agent :** 🟣 DOCly
- **Fichier(s) :** `README.md`, `tydom-bridge/README.md`, `.github/instructions/dev.instructions.md`, `.github/instructions/qa.instructions.md`
- **Implémenter :** seuils bloquants, référence Jest, Sonar informatif, cliquet et dérogation ; périmètre `app.js` uniquement.
- **Acceptation :** liens vérifiés, aucune couverture dzVents annoncée.

#### T3.2 - Clôturer ADR et plan
- **Agent :** 🟣 DOCly
- **Fichier(s) :** `docs/adr/009-visibilite-tests-couverture-par-composant.md`, `docs/adr/010-seuils-couverture-tydom-bridge-ratchet-jest.md`, ce plan, `docs/plans/README.md`
- **Implémenter :** renvoi « Suite : ADR 010 », valeurs finales, statuts.
- **Acceptation :** statuts cohérents et index synthétique à jour.

---

## 📊 Résumé par Agent

| Agent | Tâches | Livrable |
|---|---|---|
| 🟢 QALvin | T1.1 – T1.5, T2.2 | Tests complémentaires, mesure, vérification du blocage |
| 🔵 DEVon | T2.1 | `coverageThreshold` dans `jest.config.js` |
| 🟣 DOCly | T3.1 – T3.2 | Documentation, ADR, plan et index synchronisés |

---

## 📍 Dépendances entre Phases

```
Phase 1 (tests + mesure)  → Gate #2 (validation tests et choix des seuils)
    ↓ GO
Phase 2 (seuils)          → Gate #3
    ↓ GO
Phase 3 (docs)            → Gate #4
```

---

## ✅ Critères de Succès Globaux

1. `tydom-bridge/app.js` n'est pas modifié et aucun `istanbul ignore` n'est ajouté.
2. Tous les tests sont verts et stables (3 exécutions).
3. Couverture Jest proche des estimations : lignes ≈ 95 %, instructions ≈ 95 %, branches ≈ 92 %, fonctions ≈ 86 %.
4. `coverageThreshold.global` bloquant, fixé à la mesure (entier inférieur) moins 2 points.
5. Un seuil non atteint arrête la CI avant Sonar et la publication Docker.
6. SonarCloud reflète la hausse ; sa Quality Gate partagée n'est pas modifiée.
7. Documentation et ADR alignés.

---

## 🚦 Journal des gates

| Gate | Date | Objet | Décision 👤 | Notes |
|---|---|---|---|---|
| #0 | 2026-11-29 | Choix de solution | ✅ GO | A (tests seuls) + S4 (cliquet Jest, Sonar informatif), phases séparées. Options `coverageProvider` explicite et ligne « Seuils » au résumé CI écartées. |
| #1 | 2026-12-01 | Validation plan | ✅ GO | ADR 010 acceptée. Phase 1 lancée (🟢 QALvin). |
| #2 | 2026-12-01 | Validation tests et choix des seuils | ✅ GO | 64/64 tests, 6 ordres aléatoires verts ; Jest 95,13 / 95,12 / 86,2 / 95,45 ; Sonar branche 95,4 % ; code-review : 0 bloquant, 2 mineurs corrigés. Seuils retenus : lignes 93, instructions 93, branches 93, fonctions 84. |
| #3 | 2026-12-01 | Validation seuils | ✅ GO | Blocage local prouvé (functions=100 → sortie 1) ; `npm test` non impacté ; run 46603769270 vert ; Sonar branche 95,4 %. Arrêt de chaîne CI prouvé par lecture des `needs`. |
| #4 | 2026-12-01 | Validation documentation | ✅ GO | README, README bridge, consignes DEV/QA, ADR 009/010, plan et index synchronisés ; PR #248 verte. Plan clôturé. |
