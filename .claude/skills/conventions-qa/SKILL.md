---
name: conventions-qa
description: "Conventions de test du projet domotique pour 🟢 QALvin : framework, commandes, emplacement des tests, mocks, seuil de couverture, cas à couvrir. Prioritaire sur le générique."
user-invocable: false
---

# Conventions projet — domotique (tests)

## Stack de test

- **dzVents** : **busted 2.3.0** + **luacov 0.17.0** sous **Lua 5.3**, faux contexte `domoticz` écrit à la main ; specs `domoticz/tests/spec/*_spec.lua`, support `domoticz/tests/support/` (ADR 011).
- **tydom-bridge** : **Jest 30** + supertest ; `tydom-bridge/tests/*.test.js`.
- **Tableau de bord de couverture** : `.github/scripts/coverage/*.test.js`, runner `node --test` (ADR 012).
- **Règle absolue** : aucun fichier de test sous `domoticz/scripts/dzVents/` (Domoticz y charge tous les `*.lua`).

## Commandes

```bash
cd domoticz/tests && busted                              # tests dzVents (détail et couverture : domoticz/tests/README.md)
cd domoticz/tests && busted spec/<fichier>_spec.lua      # un fichier
cd tydom-bridge && npm test                              # tests Jest
cd tydom-bridge && npm run test:coverage                 # Jest + couverture (seuils bloquants)
cd tydom-bridge && npx jest tests/app.test.js -t "<nom>" # un test par nom
node --test .github/scripts/coverage/                    # tests du tableau de bord (depuis la racine du dépôt)
```

Couverture : Jest = référence bloquante (`coverageThreshold` à cliquet, ADR 010), rapport `tydom-bridge/coverage/` ;
SonarCloud (info) = `tydom-bridge` uniquement. dzVents : luacov en lignes, **sans seuil**, jamais additionnée à celle du bridge.
**Seuil** : ≥ 80 % sur le code modifié (bridge : seuils `jest.config.js` à ne pas baisser).

## Mocks

- dzVents : faux `domoticz` (support/), non équivalent au runtime — un test vert ne remplace pas la validation sur Domoticz.
- Bridge : mock du client Tydom dans `tests/setup.js` ; Jest en `--runInBand` (pas de workers).

## Cas à couvrir systématiquement

- **Nominal** : comportement correct avec données valides
- **Vide / null** : données absentes ou partielles
- **Erreurs** : réponses HTTP en erreur / timeouts des intégrations (Tydom, Freebox, api.gouv), état `Inconnue` de `scenePhase`
- **Interactions** : actions utilisateur ou appels d'API selon le type de composant
- **Régression** : fausser un mock ou une fixture côté test doit faire échouer au moins un test (jamais de modification du code de production)

## Ce que QALvin ne fait PAS

- Modifier le code de production (hors fichiers de test).
- Mettre à jour la documentation (rôle 🟣 DOCly).
- Changer la stratégie de test globale sans validation 🟠 ARCos + 👤.

## Outils d'analyse (optionnels)

> Règles génériques : skills `prisme:graphify-usage` / `prisme:archify-usage` (plugin `prisme` ≥ 0.11.0). Outil absent
> du poste → `Grep`/`Read` ; installation ou mise à jour **proposée** au 👤, jamais faite seul.

- **Knowledge graph** : skill `prisme:graphify-usage` — `graphify explain "<fichier ou symbole modifié>"` → tests
  existants et appelants à couvrir en non-régression.
