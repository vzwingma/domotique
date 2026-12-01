# ADR 010 — Seuils de couverture bloquants pour `tydom-bridge` : complément des tests puis ratchet Jest (`coverageThreshold.global`), SonarCloud informatif

---

**Date :** 2026-11-29  
**Statut :** Acceptée (Gate #1, 2026-12-01)
**Décideurs :** 🟠 ARCos + 👤 Développeur humain

---

## Contexte

L'[ADR 009](009-visibilite-tests-couverture-par-composant.md) et le plan 012 ont rendu **visible** la couverture Jest de `tydom-bridge/app.js` (résumé GitHub Actions, artefact LCOV/JSON, import dans SonarCloud), **sans aucun seuil** : une baisse de couverture reste aujourd'hui visible mais ne bloque rien. L'ADR 009 renvoyait la définition des seuils à une étape ultérieure, après observation.

État constaté :

- **Base mesurée (Jest, `app.js`)** : statements **81,25 %**, branches **75,6 %**, functions **75,86 %**, lines **83,33 %**.
- **SonarCloud, `master`** : couverture **81,7 %**, avec **22 lignes** et **10 conditions** non couvertes.
- **Zones non couvertes** de `app.js` :
  - ligne 10 : valeur par défaut de `NODE_TLS_REJECT_UNAUTHORIZED` ;
  - lignes 19-20 : `process.exit(1)` lorsque l'environnement est incomplet ;
  - lignes 214-218 : route `POST /reconnect` ;
  - lignes 282-299 : arrêt propre (`shutdown`) ;
  - lignes 311-317 : bootstrap `require.main === module`, **non exécutable sous Jest**.
- **`.catch` inatteignables** : ceux de `/reconnect` et du bootstrap ne peuvent pas être déclenchés, car `connectTydom` ne rejette jamais.
- **Quality Gate SonarCloud** du projet `tydom_bridge` : « Budget-Quality Gate », **gate par défaut partagée de l'organisation**, **sans condition de couverture** et **non versionnée** dans le dépôt.
- **Chaîne CI `build-tydom.yml`** : `test` → `scan-sonar` + `build-tydom` → `publish-tydom` (image `latest` sur `master`). Un échec du job `test` **bloque la publication** ; c'est donc le seul point de contrôle bloquant et versionné disponible.

Une décision est nécessaire pour **empêcher les régressions de couverture avant la publication de `latest`**, sans dépendre d'un outil externe ni d'une configuration non versionnée, et sans masquer du code non testé.

---

## Décision

**Nous avons décidé** de compléter la couverture de `tydom-bridge/app.js` **par des tests uniquement** (sans modifier le code de production ni utiliser `istanbul ignore`), puis d'imposer un `coverageThreshold.global` Jest **bloquant** selon une règle de ratchet, SonarCloud restant **informatif**.

Précisions :

- **Option A + S4**, retenues par 👤 au Gate #0 (2026-11-29), en **phases séparées** (tests d'abord, seuils ensuite).
- **Complément de couverture (option A)** : `jest.isolateModules`, espions sur `process.exit`, capture du listener `SIGTERM`, nouveau fichier `tydom-bridge/tests/lifecycle.test.js` et test de `POST /reconnect` dans `tydom-bridge/tests/app.test.js`.
- **Règle de ratchet (option S4)** : seuil = valeur mesurée après le lot de tests, **arrondie à l'entier inférieur, moins 2 points** ; relevé à chaque lot de tests ; toute baisse du seuil est **justifiée dans la PR**.
- **Valeurs provisoires (Gate #0/#1)** : 93 % lignes / 93 % instructions / 90 % branches / 84 % fonctions. Elles ont été **confirmées sur la mesure réelle** au Gate #2, avec un ajustement : branches **93 %** au lieu de 90 % (voir [Résultats constatés](#résultats-constatés)). Elles ne descendent **jamais sous la base de départ**.
- **Référence bloquante = Jest** ; **SonarCloud = indicateur** : la Quality Gate partagée reste inchangée.
- **Périmètre** : `tydom-bridge/app.js` uniquement. Les scripts dzVents sont hors périmètre (initiative séparée, cf. ADR 009).

---

## Alternatives Considérées

### Option 1 (A + S4) : Tests complémentaires sans toucher au code de production, puis seuil Jest en ratchet ✅ Retenue

- **Avantages** : le code embarqué reste inchangé ; le seuil est versionné dans `jest.config.js`, reproductible en local et bloquant dans le job `test`, donc avant la publication de `latest` ; la marge de 2 points absorbe les petites variations sans laisser de régression importante ; le seuil suit la progression réelle de la couverture.
- **Inconvénients** : relèvement manuel des seuils à chaque lot de tests ; friction sur les petits changements ; environ 6 lignes de bootstrap et 2 `.catch` restent non couverts ; le seuil sur les fonctions est serré (1 fonction ≈ 3,4 points).

### Option 2 (B) : Refactor de `start()` et export de `shutdown`

- **Avantages** : bootstrap et arrêt directement testables.
- **Inconvénients** : modifie le code embarqué dans l'image pour gagner environ 4 % de lignes couvertes.
- **Raison du rejet** : le code de production serait modifié pour un gain de couverture, ce qui n'est pas proportionné.

### Option 3 (C) : `istanbul ignore`

- **Avantages** : atteint un taux élevé sans écrire de test supplémentaire.
- **Inconvénients** : masque du code non testé et dégrade la fiabilité de la mesure.
- **Raison du rejet** : le taux affiché ne refléterait plus la réalité.

### Option 4 (S1) : Seuil fixe arrondi 80 / 75 / 75 / 80

- **Avantages** : simple à expliquer ; proche de la base actuelle.
- **Inconvénients** : marge trop large par rapport aux valeurs atteignables après complément des tests ; une régression notable resterait acceptée.
- **Raison du rejet** : marge trop large, protection insuffisante.

### Option 5 (S3) : Quality Gate SonarCloud bloquante

- **Avantages** : contrôle centralisé dans l'outil d'analyse déjà utilisé.
- **Inconvénients** : la gate est **partagée** par l'organisation et **non versionnée** ; la publication dépendrait de la disponibilité de SonarCloud.
- **Raison du rejet** : configuration non reproductible en local ni versionnée, et dépendance de la publication à un service externe.

---

## Conséquences

### Positives
- Les régressions de couverture sont **bloquées avant la publication de `latest`** (échec du job `test`).
- Seuils **versionnés** dans `tydom-bridge/jest.config.js` et **reproductibles en local** (`npm test`).
- La couverture réelle de `app.js` progresse (`/reconnect`, arrêt propre, sortie sur environnement manquant) **sans modifier le code de production** ni masquer de code.

### Négatives / Compromis
- **Friction** sur les petits changements : un ajout de code insuffisamment testé fait échouer la CI.
- **Relèvement manuel** des seuils à chaque lot de tests (règle de ratchet appliquée par les agents et revue en PR).
- Environ **6 lignes de bootstrap** (`require.main === module`) et **2 `.catch`** inatteignables restent non couverts : acceptés et documentés.
- Le seuil sur les **fonctions** est serré : une fonction non couverte pèse environ **3,4 points**.

### Neutres
- La couverture des scripts dzVents (Lua) reste hors périmètre : **initiative séparée**.
- La Quality Gate SonarCloud (« Budget-Quality Gate », partagée) est inchangée ; les valeurs Sonar restent un indicateur.
- Mettre à jour la documentation de la couverture (`README.md`, `tydom-bridge/README.md`, instructions DEVon et QALvin). `docs/ARCHITECTURE.md` ne décrit ni Jest ni SonarCloud : inchangé.
- Cet ADR **complète** l'[ADR 009](009-visibilite-tests-couverture-par-composant.md) sans le remplacer.

---

## Mise en œuvre

Voir le plan d'action [`docs/plans/013_couverture-seuils-tydom-bridge.plan.md`](../plans/013_couverture-seuils-tydom-bridge.plan.md).

- **Fichiers impactés** : `tydom-bridge/tests/app.test.js`, `tydom-bridge/tests/lifecycle.test.js` (nouveau), `tydom-bridge/jest.config.js` ; documentation : `README.md`, `tydom-bridge/README.md`, `.github/instructions/dev.instructions.md`, `.github/instructions/qa.instructions.md`.
- **Tâches de suivi** :
  - 🟢 QALvin — compléter les tests (`jest.isolateModules`, espions `process.exit`, listener `SIGTERM`, `lifecycle.test.js`, test `/reconnect`) sans modifier `app.js` ;
  - 🟢 QALvin — mesurer la couverture réelle après le lot de tests et confirmer les seuils (provisoires : 93 / 93 / 90 / 84) selon la règle de ratchet, sans descendre sous la base actuelle ; *fait : seuils retenus 93 / 93 / 93 / 84 (lignes / instructions / branches / fonctions)* ;
  - 🔵 DEVon — déclarer `coverageThreshold.global` dans `tydom-bridge/jest.config.js` (phase séparée, gate dédié) ;
  - 🟣 DOCly — mettre à jour la documentation concernée après stabilisation du code, et ajouter le renvoi depuis l'ADR 009 (Phase 3).
- **Date d'effet** : à partir de la livraison du plan 013 (après Gate #1) ; seuils bloquants actifs après validation de la phase dédiée.

---

## Résultats constatés

Mesures après le lot de tests du plan 013 (64 tests : 33 historiques + 31 ; `app.js` non modifié, aucun `istanbul ignore`), validées au Gate #2 puis confirmées en CI au Gate #3 :

| Métrique (Jest, `app.js`) | Base de départ | Mesure réelle | Règle (entier inférieur − 2) | Seuil retenu |
|---|---|---|---|---|
| Lignes | 83,33 % | 95,45 % | 93 | **93** |
| Instructions | 81,25 % | 95,13 % | 93 | **93** |
| Branches | 75,6 % | 95,12 % | 93 | **93** (provisoire : 90) |
| Fonctions | 75,86 % (22/29) | 86,2 % (25/29) | 84 | **84** |

- **Branches à 93 au lieu de 90** : la mesure réelle (95,12 %) applique la règle de ratchet à 93 ; la valeur provisoire de 90 % était une estimation avant mesure.
- **SonarCloud (branche)** : couverture **95,4 %**, 6 lignes non couvertes (base `master` : 81,7 %, 22 lignes). Indicateur seulement ; la Quality Gate partagée est inchangée.
- **Blocage vérifié** : seuil `functions` porté temporairement à 100 → `npm run test:coverage` sort en code 1 alors que `npm test` reste vert ; run CI 46603769270 vert. L'arrêt de la chaîne CI (`scan-sonar`, `build-tydom`, `publish-tydom`) est établi par lecture des `needs` du workflow, sans run rouge.
- **Non couverts acceptés** : bootstrap `require.main === module` (`app.listen`, non exécutable sous Jest), `webServer.close` (`webServer` vaut `null` sous Jest) et `.catch` de `/reconnect` (inatteignable).
- **Marge** : d'un seul élément sur les fonctions (25/29 ; 24/29 = 82,76 % < 84 %) et les branches ; toute nouvelle fonction ou branche de `app.js` doit être testée.

---

## Références

- [ADR 009 — Visibilité des tests et de la couverture par composant](009-visibilite-tests-couverture-par-composant.md)
- Plan d'Action associé : [`docs/plans/013_couverture-seuils-tydom-bridge.plan.md`](../plans/013_couverture-seuils-tydom-bridge.plan.md)
- Plan d'Action précédent : [`docs/plans/012_visibilite-tests-couverture.plan.md`](../plans/012_visibilite-tests-couverture.plan.md)
- [`.github/workflows/build-tydom.yml`](../../.github/workflows/build-tydom.yml)
