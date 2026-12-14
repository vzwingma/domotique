# ADR 015 — Plugin REST deCONZ avec topologie, compilé depuis un fork personnel

**Statut :** Acceptée (2026-12-14, relevé `/topology` validé sur le réseau réel)
**Date :** 2026-12-14
**Plan :** [018](../plans/018_topologie-zigbee-maillage.plan.md)

## Contexte
deCONZ officiel (2.33.2) n'expose ni voisinage ni LQI (`GET /map` indisponible ; PR upstream #4136, #4605, #8670 non fusionnées). Le graphe maillé du plan 018 en a besoin. Un fork tiers (`raouldekezel`) propose `GET /topology` ; l'utilisateur ne souhaite pas dépendre de son binaire.

## Décision (👤 2026-12-14)
- Reprendre **uniquement** les commits Topology (FEAT-01/02, `git cherry-pick -x`, auteur conservé) dans `vzwingma/deCONZ-rest-plugin`, branche `deploy` = release amont `v2.33.2` (`a844cd1`) + ces commits. Jamais le `master` du fork (postérieur à la release).
- Compiler dans la CI de ce dépôt (`.github/workflows/build-deconz.yml`, runner arm64 natif), SHA du plugin et SHA-256 tracés dans le résumé du job, image `vzwingmadomatic/deconz:X.Y.Z-topology` dérivée de `deconzcommunity/deconz:X.Y.Z`, plus le tag `latest` (notre propre image, jamais celui de `deconzcommunity`). La version X.Y.Z est celle de la dernière release stable amont contenue dans `deploy`.

## Conséquences
- **+** Aucun binaire tiers ; revue du code faite (lecture seule, 283 lignes, sans dépendance nouvelle) ; retour arrière = relancer l'image d'origine.
- **−** Maintenance : chaque montée de deCONZ est préparée par le workflow `sync-upstream` du fork (PR vers `deploy`, à fusionner) ; `build-deconz.yml` recompile ensuite `deploy` chaque lundi et publie `X.Y.Z-topology` et `latest`. Si l'upstream fusionne un endpoint équivalent, retirer le patch et revenir à l'image officielle.
- Mise à jour : PR de synchronisation dans le fork (validation humaine), build planifié, puis « Pull and redeploy » de la stack Portainer sur le Pi.
