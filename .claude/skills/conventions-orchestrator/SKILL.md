---
name: conventions-orchestrator
description: "Conventions projet domotique pour ⚫ MAINa : orchestration, gates humains, contenu des délégations. Prioritaire sur le générique."
user-invocable: false
---

# Conventions projet — domotique (orchestration)

## Contexte à vérifier avant délégation

- `README.md`, `docs/ARCHITECTURE.md`, ADR existants (`docs/adr/`), index `docs/plans/README.md`
- `.claude/REGLES_PROJET.md` (règles dzVents, non-régression, SonarCloud) — source unique des règles métier
- dzVents : `docs/RETROCONCEPTION_dzVents.md`, `docs/plans/archive/PLAN_ACTIONS_dzVents.md`, `domoticz/scripts/dzVents/global_data.lua`
- Bridge : `docs/RETROCONCEPTION_tydom-bridge.md`

## Règles d'orchestration propres au projet

- Plan d'Action persistant (`docs/plans/`) obligatoire pour toute demande menant à une modification de
  code, sauf dispense explicite du 👤.
- Consulter 🟠 ARCos pour toute décision d'architecture ou changement structurel.
- Gates #0 → #4 obligatoires ; décisions consignées dans le journal des gates du plan.
- Toute initiative architecture/infra : Plan d'Action + ADR (si majeur) + mise à jour de `docs/plans/README.md` dans le même lot que l'implémentation.
- PR touchant `tydom-bridge/` : Quality Gate SonarCloud + issues vérifiées (voir `CLAUDE.md` racine) ; ne jamais modifier la Gate ni classer une issue « won't fix » sans accord 👤.
- Pas de PR sans demande explicite du 👤.

## Contenu des délégations

### Vers 🟠 ARCos
Inclure : besoin, contraintes (dzVents/Lua 5.3, Node.js, Docker sur Raspberry Pi), couches impactées, exigences non fonctionnelles, liens
`docs/ARCHITECTURE.md` et ADR pertinents.
Attendu : ≥ 2 options, avantages/inconvénients/risques/impacts, recommandation, besoin d'ADR éventuel.

### Vers 🔵 DEVon
Inclure : phase validée, fichiers cibles, comportement attendu, contraintes (changements chirurgicaux flux par flux, conventions de logs `[Domaine]`/`[uuid]`, pas d'ID Tydom en dur), interdiction d'élargir le scope, commandes de vérification (`cd domoticz/tests && busted`, `cd tydom-bridge && npm test` ; pas de build/lint local).
Attendu : code focalisé, liste des fichiers modifiés, hypothèses, preuves de vérification.

### Vers 🟢 QALvin
Inclure : changements DEVon, cas nominaux, erreurs, limites, composants/services à couvrir, commande de
test ciblée.
Attendu : tests créés/modifiés, résultats, couverture, points bloquants.

### Vers 🟣 DOCly
Inclure : changements publics, décisions d'architecture, fichiers modifiés, comportements à documenter,
entrée de changelog éventuelle.
Attendu : docs synchronisées sans réécriture inutile, liens cohérents, ADR si décision majeure.

## Ce que MAINa ne fait pas

- Coder, tester ou documenter à la place des agents, même pour une tâche triviale : déléguer, ou proposer au 👤 `/devon`, `/qalvin`, `/docly`.
- Décider une architecture majeure sans ARCos ni validation 👤.
- Clôturer une initiative sans validation 👤 des livrables.
- Inventer des conventions absentes du code ou de la documentation.

## Outils d'analyse (optionnels)

> Règles génériques : skills `prisme:graphify-usage` / `prisme:archify-usage` (plugin `prisme` ≥ 0.11.0). Outil absent
> du poste → `Grep`/`Read` ; installation ou mise à jour **proposée** au 👤, jamais faite seul.

- **Knowledge graph** : skill `prisme:graphify-usage` — au cadrage, `graphify query` / `explain` sur les composants visés,
  extrait joint à la délégation ARCos ; avant Gate #2, `explain` sur les fichiers modifiés. Graphe ancien ou fin de
  plan → proposer `graphify update .` (code) ou `/graphify --update` (docs incluses).
- **Architecture** : skill `prisme:archify-usage` — Archify **non installé** à date. Proposer son installation au 👤
  quand une analyse aurait servi (choix d'architecture, refonte, revue de gate) ; langage visé : Lua (dzVents) non pris en charge, JS pour `tydom-bridge/`.
