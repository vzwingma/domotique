# Plan 016 — Synchronisation des scripts dzVents (dépôt ↔ éditeur Domoticz)

**Statut :** COMPLÉTÉ (en attente de validation sur instance réelle)
**ADR :** [013](../adr/013-synchronisation-scripts-dzvents-api-evenements.md)

## Objectif
Le dépôt reste la source de vérité ; les scripts sont aussi visibles/éditables dans l'UI Domoticz ; plus de recopie ssh.

## Tâches
| ID | Tâche | Statut |
|---|---|---|
| T1.1 | `_docker/build_domoticz/dzvents_sync.py` : `diff`, `import`, `export`, `--dry-run`, sauvegarde avant écrasement | ✅ |
| T1.2 | Tests sur faux serveur (`_docker/build_domoticz/tests/`) | ✅ |
| T1.3 | `Dockerfile` : fin du `COPY` vers `generated_scripts`, copie de référence + outil | ✅ |
| T1.4 | README `_docker/build_domoticz`, ADR 013, index des plans | ✅ |
| T2.1 | Validation sur l'instance NAS (`diff -v`, puis `import`) | 👤 à faire |
