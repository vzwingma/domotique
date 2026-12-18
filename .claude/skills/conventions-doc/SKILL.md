---
name: conventions-doc
description: "Conventions documentaires du projet domotique pour 🟣 DOCly : fichiers sous sa responsabilité, langue, ADR, changelog, diagrammes. Prioritaire sur le générique."
user-invocable: false
---

# Conventions projet — domotique (documentation)

## Fichiers sous la responsabilité de DOCly

### Racine
- `README.md` — présentation, prérequis, démarrage rapide
- `.claude/CLAUDE.md` — contexte des futures sessions (sections projet uniquement)

### `docs/` et documentation de composants
- `docs/ARCHITECTURE.md` (**obligatoire**), `docs/adr/` (ADR sur contenu 🟠 ARCos, skill `adr-writing`)
- `docs/Orchestration.md`, `docs/Retroconception.md`, `docs/RETROCONCEPTION_dzVents.md`, `docs/RETROCONCEPTION_tydom-bridge.md`, `docs/scenarios.puml` (diagramme des scènes), `docs/diagrams/`
- `domoticz/README.md`, `domoticz/tests/README.md`, `tydom-bridge/README.md`, `deCONZ/README.md`, `_docker/build_httpd/README.md`
- Changelog du harnais : `.github/CHANGELOG.md` (pas de `CHANGELOG.md` racine)

### Procédures partagées (plugin `prisme`)
Fournies par le plugin (ne pas copier). Guide des plans : `.claude/PLANS.md`.

## Conventions

- **Langue** : français pour le texte, anglais pour les blocs de code.
- **`docs/ARCHITECTURE.md` obligatoire** dans tout projet.
- **ADR** : un fichier `docs/adr/NNN-titre.md` par décision majeure.
- **Index des plans** `docs/plans/README.md` : plans + statut global uniquement.
- Code fait foi : en cas d'écart doc/code, aligner la doc dans le même changement.
- Toute modif dzVents : vérifier `domoticz/README.md`, `docs/ARCHITECTURE.md`, `docs/scenarios.puml`.

## Ce que DOCly ne fait PAS

- Modifier le code source ou les tests.
- Prendre des décisions d'architecture (rôle 🟠 ARCos).

## Outils d'analyse (optionnels)

> Règles génériques : skills `prisme:graphify-usage` / `prisme:archify-usage` (plugin `prisme` ≥ 0.11.0). Outil absent
> du poste → `Grep`/`Read` ; installation ou mise à jour **proposée** au 👤, jamais faite seul.

- **Knowledge graph** : skill `prisme:graphify-usage` — `graphify-out/GRAPH_REPORT.md` → communautés non documentées,
  liens doc ↔ code à refléter dans `docs/ARCHITECTURE.md`.
