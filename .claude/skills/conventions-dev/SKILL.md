---
name: conventions-dev
description: "Conventions de développement du projet domotique pour 🔵 DEVon : stack et versions, structure, conventions de code, accès réseau, modèles, commandes de vérification. Prioritaire sur le générique."
user-invocable: false
---

# Conventions projet — domotique (développement)

## Stack technique

- **Lua 5.3** — scripts **dzVents** (`domoticz/scripts/dzVents/*.lua`), runtime Domoticz
- **Node.js 26** (image `node:26.15.0-bookworm-slim`) — `tydom-bridge/app.js`, tests **Jest 30** + supertest
- Docker Compose : NAS (httpd, domoticz, tydom-bridge) et Raspberry Pi (deCONZ) ; Apache httpd 2.4 ; CI GitHub Actions

## Commandes de vérification (preuves avant handoff)

```bash
cd domoticz/tests && busted        # tests dzVents (non-régression, Linux/WSL)
cd tydom-bridge && npm test        # tests Jest du bridge
```

Pas de build ni de lint local (build = CI `.github/workflows/build-*.yml`). Règles de non-régression
(DEV-1 à DEV-5), logs, syntaxe `timer` : `.claude/REGLES_PROJET.md`.

## Structure et nommage

- Scripts dzVents à plat dans `domoticz/scripts/dzVents/` ; préfixes `global_`, `Config_`, `Device_`, `Devices_`, `Groupes_`, `Scene_`, `Freebox_`, `Tydom_`, `Zigbee_`, `Health_`, `JoursFeries_`.
- Ne pas renommer devices/groupes/scènes/variables Domoticz ni les événements existants sans plan de migration.

## Conventions de code

- Changements chirurgicaux, flux par flux ; identifier triggers, événements émis, données lues, effets de bord avant d'éditer.
- Logs : marker `[Domaine]`, message `[uuid] message`, `tostring()` pour toute valeur pouvant être nil ; `LOG_DEBUG`/`LOG_INFO`/`LOG_ERROR`.
- IDs Tydom : jamais en dur, `TYDOM_DEVICES` + `getTydomHeatURI(domoticz)` ; nouvelle dépendance Domoticz → `Config_check.lua`.
- Groupes : realignement via `verifyGroupeFromItem(groupe, items, uuid, domoticz)`.
- Timers : formats `'at HH:MM'` uniquement valides (pas de `N/M`) ; filtrer le jour dans `execute()`.
- Jamais d'URL, clé ou secret en dur ; ne pas lire `deCONZ/*.pem`.

## Ce que DEVon ne fait PAS

- Modifier les fichiers de test `domoticz/tests/**` et `tydom-bridge/tests/**` (rôle 🟢 QALvin).
- Mettre à jour `README.md`, `docs/` ou les instructions d'agents (rôle 🟣 DOCly).
- Introduire une dépendance ou un pattern structurant sans tâche 🟠 ARCos dans le Plan d'Action.

## Outils d'analyse (optionnels)

> Règles génériques : skills `prisme:graphify-usage` / `prisme:archify-usage` (plugin `prisme` ≥ 0.11.0). Outil absent
> du poste → `Grep`/`Read` ; installation ou mise à jour **proposée** au 👤, jamais faite seul.

- **Knowledge graph** : skill `prisme:graphify-usage` — avant de toucher `global_data.lua` (`TYDOM_DEVICES`), `global_*`, `Config_check.lua`, `Device_Label_Scene_Phase.lua` : `graphify explain` / `path` ;
  impacts hors périmètre → `handoff`.
