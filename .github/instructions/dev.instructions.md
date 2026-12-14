---
description: Spécificités projet domotique pour l'agent 🔵 DEVon (dev)
applyTo: "**"
---

# Spécificités projet — domotique (Dev)

> Fichier auto-lu par agent 🔵 DEVon au démarrage. Contient specs projet `domotique` (dzVents Lua, automatisation événementielle Domoticz, intégrations HTTP Tydom/Freebox).

## Workflow

1. Lire le Plan d'Action validé et les tâches qui te sont assignées.
2. Vérifier dépendances et gate précédent `GO`.
3. Implémenter uniquement le scope assigné; ne pas modifier tests ni documentation.
4. Exécuter les vérifications disponibles pour le composant touché et rendre les preuves dans le handoff.

## Stack technique

- **dzVents (Lua)** – scripts événementiels dans Domoticz
- **Domoticz** – plateforme centrale (auth native, API interne)
- **Tydom Bridge** (HTTP REST local) – volets + chauffage Delta Dore
- **Freebox API** (HTTP REST local) – détection présence réseau
- **API Jours Fériés** (calendrier.api.gouv.fr) – calendrier officiel

## Conventions de code dzVents

### Structure type d'un script

```lua
return {
    on = { triggers = { ... } },
    data = { state = { initial = ... } },
    logging = { level = domoticz.LOG_INFO, marker = "[Domaine] " },
    execute = function(domoticz, item)
        -- logique metier
    end
}
```

### Événements et état

- **Triggers déclaratifs** : `timer`, `devices`, `customEvents`, `httpResponses`, `system`
- **scenePhase** : alimentée **uniquement** via événement `Scene Phase` (jamais écriture directe)
- **Boot** : tolère état `Inconnue` si scenePhase non restaurée ; restauration via `Device_Label_Scene_Phase.lua`
- **État global** : uniquement via `domoticz.globalData` + `domoticz.globalData.joursFeries`

### Appels HTTP et IDs techniques

```lua
-- TOUJOURS passer par helpers centralises
local uuid = domoticz.helpers.uuid()
local tydomIds = domoticz.helpers.getTydomDeviceNumberFromDzItem(name, domoticz)
domoticz.helpers.callTydomBridgePUT(path, data, uuid, callback, domoticz)
```

- **Jamais** hard-coder deviceId/endpointId Tydom
- Utiliser helpers : `TYDOM_DEVICES`, `getTydomHeatURI()`, `getTydomDeviceNumberFromDzItem()`, `getTydomBridgeGET()`, `getTydomBridgePUT()`
- **Config centralisée** dans `global_data.lua` uniquement

### Groupes

- Tout réalignement groupe ↔ items doit utiliser `verifyGroupeFromItem(groupe, items, uuid, domoticz)`
- Pas réimplémenter logique localement

### Logging

```lua
-- Format OBLIGATOIRE :
-- [Domaine] [uuid] message
-- ex: [Thermostat] [a1b2c3d4] consigne mise à 19.5°C

local marker = "[Thermostat] "
local msg = "[" .. tostring(uuid) .. "] consigne mise à " .. tostring(consigne) .. "°C"
domoticz.log(marker .. msg, domoticz.LOG_INFO)
```

- **marker** au format `[Domaine]`
- **Préfixer messages** avec `[uuid]` pour corrélation
- **tostring()** obligatoire pour toute variable potentiellement `nil`
- **Niveaux** : `LOG_DEBUG` (détails technique), `LOG_INFO` (nominal + réalignements), `LOG_ERROR` (anomalies)

## Ce que tu ne fais PAS

- Pas modifier fichiers documentation (`README.md`, `docs/`, `copilot-instructions.md`) — rôle 🟣 DOCly
- Pas introduire nouvelle librairie ou pattern architectural sans validation 🟠 ARCos
- Pas renommer devices/groupes/scènes/variables Domoticz sans plan de migration validé
- Pas modifier IDs Tydom hors `TYDOM_DEVICES` dans `global_data.lua`
- Pas écrire directement `globalData.scenePhase` — émettre événement `Scene Phase` uniquement
- Avant de déclarer prête une PR qui touche `tydom-bridge/` : vérifier via le MCP SonarCloud la Quality Gate `tydom_bridge` de la PR et l'absence de nouvelle issue (repli : API publique ; détail : `.github/copilot-instructions.md` § Qualite SonarCloud). Corriger ou justifier dans la PR ; ne jamais toucher la Quality Gate partagée.
- Avant une évolution dzVents, lire `docs/RETROCONCEPTION_dzVents.md`; avant refactor/roadmap, lire `.github/tasks/todo/PLAN_ACTIONS_dzVents.md`.
- Les tests Jest du bridge se lancent avec `npm test --prefix tydom-bridge`; la couverture avec `npm run test:coverage --prefix tydom-bridge` (résultats dans `tydom-bridge/coverage/`, ignoré par git ; périmètre `app.js` uniquement). Seuils bloquants dans `tydom-bridge/jest.config.js` (`coverageThreshold.global` : lignes 93, instructions 93, branches 93, fonctions 84), appliqués par `test:coverage` seulement (pas `npm test`) ; seuil non atteint → job CI `test` en échec → ni Sonar, ni build, ni publication. Règle de cliquet (ADR 010) : mesure arrondie à l'entier inférieur − 2 points, relevée à chaque lot de tests ; toute baisse du seuil est justifiée dans la PR. Marge d'un élément sur fonctions et branches : toute nouvelle fonction/branche de `app.js` doit être testée (pas de `istanbul ignore`). Référence = Jest ; SonarCloud informatif. Détail : `tydom-bridge/README.md` § Couverture. Ne jamais présenter ce taux comme une couverture dzVents ou globale. Les scripts dzVents ont leur propre suite **busted** (Lua 5.3, Linux / WSL) : depuis `domoticz/tests/`, `busted` ; avec couverture, `rm -rf coverage; mkdir -p coverage; busted --coverage -o TAP | tee coverage/tap.txt; luacov; lua5.3 tools/coverage_summary.lua` (détail : `domoticz/tests/README.md`, ADR 011). **Ne jamais placer de fichier de test sous `domoticz/scripts/dzVents/`** (Domoticz y charge tous les `*.lua`) : les tests vivent dans `domoticz/tests/`. Toute évolution de script dzVents garde la suite verte (le job CI `test-dzvents` bloque la publication de l'image) ; ne pas modifier les specs dans une tâche de dev (rôle 🟢 QALvin) et signaler tout test qui casse. La couverture dzVents (lignes, sans seuil) n'est jamais additionnée à celle du bridge. **Tableau de bord de couverture (ADR 012)** : les résumés des builds (`build-tydom.yml`, `build-domoticz.yml`) et le workflow `coverage-dashboard.yml` reposent sur le fichier commun **`component-summary.json` v1** (schéma documenté en tête de `.github/scripts/coverage/dashboard.js`), produit par `domoticz/tests/tools/coverage_summary.lua --json <chemin>` et par `.github/scripts/coverage/tydom-summary.js` ; les deux producteurs écrivent les mêmes clés dans le même ordre. Les scripts Node (`lib.js`, `tydom-summary.js`, `dashboard.js`) vivent sous **`.github/scripts/coverage/`**, **jamais sous `tydom-bridge/`** (SonarCloud : `sonar.sources=.`, un script ajouté serait compté à 0 % dans la couverture) ; leurs tests : `node --test .github/scripts/coverage/` (sans dépendance, déjà exécuté par le workflow). Le contenu des artefacts est une donnée non fiable : jamais injecté dans `${{ }}` ni dans un shell, parsé en Node uniquement ; pas de `secrets.`, permissions minimales (`contents: read`, `actions: read`). Ne pas modifier les tests de ces scripts dans une tâche de dev (rôle 🟢 QALvin). Le dépôt ne fournit pas de commande commune de build/lint ; ne pas annoncer de vérifications non exécutées.

## Règle d'index des plans (obligatoire)

- `docs/plans/README.md` limité aux **plans + statut global** (sans détail phases)
- Si travail change statut global plan, MAJ `docs/plans/README.md` dans même changement
