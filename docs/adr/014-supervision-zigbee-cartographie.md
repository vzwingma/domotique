# ADR 014 — Supervision Zigbee et cartographie du réseau

**Date :** 2026-12-11
**Statut :** Proposée (option A+B retenue au Gate #0 ; exposition E1 retenue)
**Décideurs :** 🟠 ARCos + 👤 Développeur humain
**Plan :** [017](../plans/017_supervision-zigbee-cartographie.plan.md)

---

## Contexte

La supervision actuelle (`Supervision_IoT_devices.lua`) vérifie seulement la batterie et l'absence de données sur 7 jours. Le réseau Zigbee (deCONZ, ConBee III, hôte distinct de Domoticz) n'a ni indicateur de santé ni vue d'ensemble. La topologie réelle n'est pas garantie dans l'API REST publique de deCONZ.

## Options

| Option | Description | Avantages | Inconvénients |
|---|---|---|---|
| A | État par appareil via l'API REST, carte regroupée par pièce | Supporté, simple | Pas de liens réels |
| B | A + voisinage/LQI (WebSocket, `zll.db`) | Vraie topologie | Format non documenté, fragile |
| C | A + liens parent exposés par l'API | Compromis | Dépend de la Phase 0 |

## Décision

**A + B si faisable (Gate #0, 2026-12-11).** A est livré dans tous les cas ; B (liens, LQI) n'est conservé que si la Phase 0 en prouve la stabilité, sinon repli sur A.

Quel que soit le choix :
- alertes dans dzVents, sans modifier le plugin `Domoticz-deCONZ` (épinglé, ADR 007) ;
- cartographie générée hors Domoticz (script Python, sorties Mermaid + HTML), en mode hors ligne testable ;
- clé API deCONZ uniquement en variable d'environnement ;
- exposition de la carte : recommandation E1 (page personnalisée Domoticz, authentification gérée par Domoticz), puis app mobile ; **jamais d'alias statique Apache sur le vhost externe**, qui contournerait l'authentification déléguée à Domoticz. Voir le plan 017.

## Mise à jour 2026-12-11 (relevé Phase 0)

- L'option B n'est pas réalisable via l'API REST ni `zll.db` (aucun voisinage ni LQI). Confirmé le 2026-12-13 : `GET /api/<clé>/map` répond « method GET not available » (endpoint proposé dans les PR deconz-rest-plugin #4136 et #4605, non fusionnées). **Décision 👤 : repli sur A, carte par pièce** ; à ré-évaluer si deCONZ officiel expose un jour le voisinage.
- Les éléments affichés doivent porter le **libellé Domoticz**, rapprochés par `uniqueid` (puis nom, puis table manuelle). Voir le plan 017.

- Jointure mesurée : 27/27 par `uniqueid`. Libellés et pièces lus dans Domoticz (`getdevices`, `getplans`) ; la santé est lue dans deCONZ, car le `LastUpdate` des devices du plugin est rafraîchi en bloc.

## Conséquences

- Nouvel outil `deCONZ/tools/` et script dzVents de santé.
- Dépendance à l'accessibilité de l'API deCONZ depuis l'hôte qui exécute l'outil.
- Cette ADR sera complétée (décision, alternatives écartées) à l'issue du Gate #0.
