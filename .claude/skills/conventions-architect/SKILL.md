---
name: conventions-architect
description: "Conventions architecturales du projet domotique pour 🟠 ARCos : couches, état, accès réseau, routage, bibliothèques autorisées, intégrations externes. Prioritaire sur le générique."
user-invocable: false
---

# Conventions projet — domotique (architecture)

## Document d'architecture

Lire `docs/ARCHITECTURE.md` (si présent) : stack, couches, composants clés. Toute proposition doit rester
cohérente avec l'existant. Absent → le signaler et suggérer à 🟣 DOCly de le créer en fin d'initiative.

## Conventions architecturales

- **Organisation dzVents** (événementiel) : `global_*` (constantes, helpers, wrappers HTTP, état partagé) ; `Device_*`/`Devices_*` (logique métier) ; `Groupes_*` (synchro groupe↔items) ; `Scene_*` (phases quotidiennes) ; `Freebox_*`/`Tydom_*` (intégrations externes, callbacks HTTP).
- **État partagé** : `globalData` dzVents ; `scenePhase` modifiée uniquement via l'événement custom `Scene Phase` (jamais en écriture directe), restaurée au boot par `Device_Label_Scene_Phase.lua`.
- **Identifiants Tydom** : `TYDOM_DEVICES` dans `global_data.lua` = unique source de vérité ; prérequis Domoticz dans `Config_check.lua`.
- **Accès externe** : HTTP via les wrappers `global_*` (résilience de `global_HTTP_response.lua` à renforcer) ; traçabilité `uuid` de bout en bout.
- **Déploiement** : Docker Compose sur NAS (httpd-proxy, domoticz, tydom-bridge) et Raspberry Pi (deconz) ; config Apache = `_docker/build_httpd/httpd.conf`.
- **Bibliothèques autorisées** : aucune dépendance externe sans nécessité claire ; toute nouvelle dépendance structurante = ADR.

## Décisions d'architecture (ADR)

- Fichier `docs/adr/NNN-titre-court.md` pour chaque décision majeure : nouveau framework ou dépendance
  structurante, changement de pattern, décision de sécurité, choix de structure.
- ARCos prépare le contenu ; 🟣 DOCly rédige le fichier (skill `adr-writing`).

## Intégrations externes

- **Tydom (Delta Dore)** via `tydom-bridge` (HTTP :9101) ; **Freebox** (API + commandes shell : zone sensible) ; **deCONZ** (Zigbee, :9102 ; dzVents interroge l'API REST via `ZIGBEE_DEVICES`, clé = uniqueid, plugin REST `/topology`, ADR 014/015) ; **api.gouv** (jours fériés, ADR 001) ; **Enedis/Linky** (ADR 008).
- Configuration : `_docker/envs/nas/domotique-compose.yml`, `_docker/envs/pi/domotique-compose.yml`, secrets GitHub (`SERVER_NAME`…) ; jamais de secret en clair.
- Distinguer écriture et réconciliation (Tydom) ; préserver la séquence d'authentification Freebox.

## Handoff vers ⚫ MAINa

ARCos ne crée ni tâches ni plan. Il livre : analyse comparative (≥ 2 options) + recommandation, puis
découpage **candidat** (tâches logiques + dépendances + effort) comme entrée du Plan d'Action.

## Outils d'analyse (optionnels)

> Règles génériques : skills `prisme:graphify-usage` / `prisme:archify-usage` (plugin `prisme` ≥ 0.11.0). Outil absent
> du poste → `Grep`/`Read` ; installation ou mise à jour **proposée** au 👤, jamais faite seul.

- **Knowledge graph** : skill `prisme:graphify-usage` — `graphify-out/GRAPH_REPORT.md` (god nodes, communautés, ponts)
  pour couplage et rayon d'impact de chaque option ; points sensibles : `global_data.lua` (`TYDOM_DEVICES`), `global_*`, `Config_check.lua`, `Device_Label_Scene_Phase.lua`.
- **Architecture** : skill `prisme:archify-usage` — Archify **non installé** à date. Proposer son installation au 👤
  quand une analyse aurait servi (choix d'architecture, refonte, revue de gate) ; langage visé : Lua (dzVents) non pris en charge, JS pour `tydom-bridge/`.
