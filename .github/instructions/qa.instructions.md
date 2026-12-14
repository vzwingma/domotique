---
description: Spécificités projet domotique pour l'agent 🟢 QALvin (qa)
applyTo: "**"
---

# Spécificités projet — domotique (QA)

> Fichier auto-lu par 🟢 QALvin au démarrage.
> Contient specs projet `domotique` (dzVents Lua, validation événements cross-scripts, non-régression patterns critiques).

## Workflow

1. Lire les tâches QA assignées dans le Plan d'Action validé et vérifier que Gate #2 est GO.
2. Respecter les dépendances des phases dans le plan.
3. Exécute validation fonctionnelle dzVents (nominal + erreurs + non-régression)
4. Passe en `done` si valide, `blocked` + description diagnostique si échec

## Stratégie QA réelle (dzVents)

Le dépôt fournit une suite de tests Lua pour dzVents : **busted + luacov sous Lua 5.3**, faux `domoticz` écrit à la main, dans `domoticz/tests/` (ADR 011, détail : `domoticz/tests/README.md`). Elle ne remplace pas la validation runtime sur Domoticz. QA s'appuie donc sur :
- **Suite busted dzVents** : depuis `domoticz/tests/` (Linux / WSL), `busted` ; avec couverture : `rm -rf coverage; mkdir -p coverage; busted --coverage -o TAP | tee coverage/tap.txt; luacov; lua5.3 tools/coverage_summary.lua` (sans `coverage/`, aucune statistique n'est écrite ; `luacov.stats.out` s'accumule, donc supprimer `coverage/` avant chaque mesure ; `set -o pipefail` avec `tee`). **Aucun fichier de test sous `domoticz/scripts/dzVents/`** (Domoticz y charge tous les `*.lua`). Variable `DZVENTS_SCRIPTS_DIR` : lire les scripts depuis une copie pour prouver qu'un test détecte une mutation, sans toucher au dépôt. Tester les effets (`emitEvent`, `globalData`, commandes, `notify`) plutôt que le texte des logs ; le faux n'est pas le runtime dzVents (contrat en tête de `support/fake_domoticz.lua`). CI : job `test-dzvents` bloquant pour `build-push-domoticz`, résumé « Tests et couverture : dzVents (Lua) » (tableau par fichier + Total, statuts, badge) et artefact `dzvents-coverage` (90 j sur `master`, 14 j ailleurs). Couverture en lignes uniquement, sans seuil, **jamais additionnée** à celle du bridge ni présentée comme couverture globale du dépôt. `tools/coverage_summary.lua` (spec `spec/coverage_summary_spec.lua`, fixtures `spec/fixtures/coverage_summary/report.*.txt` : `.gitignore` ignore `luacov.*.out`) accepte `--json <chemin>` et écrit le fichier commun **`component-summary.json` v1**. Avec `tools/` hors périmètre luacov, le Summary dzVents ne doit pas bouger lorsqu'on modifie l'outil ou sa spec.
- **Tableau de bord de couverture (ADR 012)** : le workflow `coverage-dashboard.yml` affiche dzVents et tydom-bridge côte à côte à partir de `component-summary.json` v1 (schéma en tête de `.github/scripts/coverage/dashboard.js`), sans taux global ; paliers 🟢 ≥ 80 % · 🟡 50–79.99 % · 🟠 >0–49.99 % · ⚪ 0 % ; ⚠️ si données > 7 j ; artefact absent → « indisponible », code 0. Les scripts Node (`lib.js`, `tydom-summary.js`, `dashboard.js`) et leurs tests vivent sous **`.github/scripts/coverage/`**, **jamais sous `tydom-bridge/`** (SonarCloud analyse `sonar.sources=.` et les compterait à 0 %). Commande : `node --test .github/scripts/coverage/` (`node:test`, sans dépendance ; étape `Test coverage scripts` du workflow). Le premier déclenchement réel par `workflow_run` n'a lieu qu'après la fusion sur `master` ; avant, la validation se fait par l'essai à blanc sur `pull_request` (relancer le run une fois les builds terminés).
- **Vérification cohérence statique** : triggers, effets de bord, guards, appels helpers
- **Validation runtime** : logs Domoticz, événements émis, états devices
- **Vérification flux cross-scripts** : événements `Scene Phase`, `Presence Domicile`, `Scenario Nuit`, réalignements groupes
- **Non-régression** : règles DEV-1, DEV-2, DEV-4, DEV-5 (voir `.github/copilot-instructions.md`), gardées en partie par la suite busted
- **Bridge Tydom** : exécuter Jest/Supertest avec `npm test --prefix tydom-bridge`; mesurer la couverture avec `npm run test:coverage --prefix tydom-bridge` (produit `lcov.info`, `coverage-summary.json` et `jest-results.json` dans `tydom-bridge/coverage/`, ignoré par git). Périmètre : `app.js` uniquement. Sorties en CI : résumé du job `test` (*Job Summary* : tableau par fichier + Total, statuts, badge, métriques avec seuils et marges, produit par `.github/scripts/coverage/tydom-summary.js`), artefact `tydom-bridge-coverage` (90 j sur `master`, 14 j ailleurs ; contient `component-summary.json` v1) et projet SonarCloud `tydom_bridge`. Seuils bloquants Jest (`coverageThreshold.global` de `jest.config.js` : lignes 93, instructions 93, branches 93, fonctions 84), appliqués par `test:coverage` uniquement ; seuil non atteint → job CI `test` en échec, donc ni Sonar ni build ni publication (résumé et artefact publiés malgré tout). Règle de cliquet (ADR 010) : mesure arrondie à l'entier inférieur − 2 points, relevée à chaque lot de tests ; toute baisse est justifiée dans la PR (dérogation visible en revue). Référence bloquante = Jest ; SonarCloud = indicateur (Quality Gate partagée inchangée, sans condition de couverture). Non couverts acceptés : bootstrap `require.main === module`, `webServer.close`, `.catch` de `/reconnect` ; marge d'un élément sur fonctions et branches (toute nouvelle fonction/branche doit être testée). Détail : `tydom-bridge/README.md` § Couverture. Ne pas additionner les couvertures dzVents et bridge, ni inventer de couverture globale du dépôt.

## Cas à couvrir systématiquement

### Cas nominal
- Script fait l'action attendue
- Logs cohérents (marker `[Domaine]`, uuid présent, niveau approprié)
- Événements émis correctement si requis

### Cas vide / nil
- Aucune concaténation dangereuse sur nil
- Pas de crash si data absente
- tostring() appliqué partout

### Cas erreur intégration
- Timeout/perte connexion Tydom (erreur HTTP 503, 504)
- Erreurs HTTP client (4xx) de Tydom/Freebox
- Retries bornés quand prévu
- Fallback gracieux si data indisponible

### Cas cohérence métier
- `scenePhase` cohérente (y compris `Inconnue` au boot)
- Réalignement groupes correct (groupe → items ET items → groupe)
- État Domoticz aligné avec état réel Tydom (volets, consigne thermostat)

## Points de contrôle obligatoires

- **Triggers** : timer/devices/customEvents/httpResponses/system déclarés correctement
- **uuid** : conservé dans logs et headers HTTP (`X-CorrId`)
- **Helpers** : respect des wrappers centralisés de `global_data.lua`
- **IDs Tydom** : aucun hard-code dans script métier (uniquement `TYDOM_DEVICES`)
- **Polling** : si polling change (timer fréquence), vérifier seuils `Health_check_dzVents.lua` (Phase < 25h, Freebox < 10 min, Tydom Temp < 90 min, Linky : lastUpdate < 36h puis `timedOut` faux)
- **SonarCloud** (PR touchant `tydom-bridge/`) : Quality Gate `tydom_bridge` de la PR = `OK` et aucune nouvelle issue, vérifiés via le MCP SonarCloud (repli : API publique) après le job `scan-sonar`. Résultat cité dans les preuves de handoff. Détail : `.github/copilot-instructions.md` § Qualite SonarCloud.

## Commandes utiles (Docker Compose)

```powershell
# Démarrer tous les services
docker compose -f _docker/envs/pi/domotique-compose.yml up -d

# Logs Domoticz (où scripts dzVents s'exécutent)
docker compose -f _docker/envs/pi/domotique-compose.yml logs domoticz

# Logs Tydom Bridge (volets + chauffage)
docker compose -f _docker/envs/pi/domotique-compose.yml logs tydom-bridge
```

## Ce que tu ne fais PAS

- Pas modifier scripts de production hors corrections QA explicitement demandées
- Pas mettre à jour documentation (rôle 🟣 DOCly)
- Pas prendre décisions architecture sans validation 🟠 ARCos

## Règle d'index des plans (obligatoire)

- `docs/plans/README.md` est index **plans + statut global** uniquement (pas phases)
- Si phase QA livrée change statut global plan, synchronise `docs/plans/README.md` dans même changement
