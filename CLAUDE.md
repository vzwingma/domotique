# CLAUDE.md — domotique

Les règles du dépôt sont dans les instructions Copilot, chargées ici :

@.github/copilot-instructions.md

Consignes par rôle : skills `.claude/skills/conventions-{orchestrator,architect,dev,qa,doc}/SKILL.md` ; contexte harnais : `.claude/CLAUDE.md`.

## Vérification qualité SonarCloud (avant PR)

Pour toute PR qui touche `tydom-bridge/` (seul périmètre analysé, projet `tydom_bridge`, organisation `vzwingma-github`) :

1. Attendre la fin du job `scan-sonar` de `build-tydom.yml` sur la PR.
2. Via le MCP SonarCloud : Quality Gate de la PR (`get_project_quality_gate_status`, `projectKey=tydom_bridge`, `pullRequest=<n>`) et issues ouvertes de la PR (`search_sonar_issues_in_projects`, `projects=["tydom_bridge"]`, `pullRequestId=<n>`).
3. Gate KO ou nouvelle issue : corriger dans la PR ou justifier dans sa description. Ne jamais modifier la Quality Gate ni passer une issue en « won't fix » / « false positive » sans accord de l'utilisateur.
4. Citer le résultat (statut de la Gate, nombre d'issues) dans le message de fin ou la description de la PR.

Si le MCP n'est pas chargé dans la session, utiliser l'API publique (sans jeton) :

```bash
curl -s "https://sonarcloud.io/api/qualitygates/project_status?projectKey=tydom_bridge&pullRequest=<n>"
curl -s "https://sonarcloud.io/api/issues/search?componentKeys=tydom_bridge&pullRequest=<n>&resolved=false"
```

Sessions cloud : un Network secret (hôtes `sonarcloud.io` et `api.sonarcloud.io`, en-tête `Authorization`) authentifie ces appels ; ne jamais afficher ni copier le jeton. L'API v2 (`https://api.sonarcloud.io/...`) n'est joignable que si l'hôte est autorisé dans l'environnement.

Si aucune des deux n'est accessible, le dire : ne jamais annoncer une vérification non exécutée. dzVents, `_docker/` et `.github/scripts/` ne sont pas analysés par SonarCloud.
