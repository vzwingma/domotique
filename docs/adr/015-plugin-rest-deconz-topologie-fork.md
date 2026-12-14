# ADR 015 — Plugin REST deCONZ avec topologie, compilé depuis un fork personnel

**Statut :** Proposée (Gate #0 du plan 018 à valider)
**Date :** 2026-12-14
**Plan :** [018](../plans/018_topologie-zigbee-maillage.plan.md)

## Contexte
deCONZ officiel (2.33.2) n'expose ni voisinage ni LQI (`GET /map` indisponible ; PR upstream #4136, #4605, #8670 non fusionnées). Le graphe maillé du plan 018 en a besoin. Un fork tiers (`raouldekezel`) propose `GET /topology` ; l'utilisateur ne souhaite pas dépendre de son binaire.

## Décision (👤 2026-12-14)
- Reprendre **uniquement** les commits Topology (FEAT-01/02, `git cherry-pick -x`, auteur conservé) dans `vzwingma/deCONZ-rest-plugin`, branche `deploy` = release amont `v2.33.2` (`a844cd1`) + ces commits. Jamais le `master` du fork (postérieur à la release).
- Compiler dans la CI de ce dépôt (`.github/workflows/build-deconz.yml`, runner arm64 natif), source épinglée par SHA, SHA-256 tracé, image `vzwingmadomatic/deconz:2.33.2-topology` dérivée de `deconzcommunity/deconz:2.33.2` (jamais `latest`).

## Conséquences
- **+** Aucun binaire tiers ; revue du code faite (lecture seule, 283 lignes, sans dépendance nouvelle) ; retour arrière = relancer l'image d'origine.
- **−** Maintenance : chaque montée de deCONZ est préparée par le workflow `sync-upstream` du fork (PR vers `deploy`, à fusionner) ; `build-deconz.yml` recompile ensuite `deploy` chaque lundi et publie `X.Y.Z-topology` et `latest`. Si l'upstream fusionne un endpoint équivalent, retirer le patch et revenir à l'image officielle.
- Statut final (`Acceptée`/`Rejetée`) fixé au Gate #0 après le relevé sur le réseau réel.
