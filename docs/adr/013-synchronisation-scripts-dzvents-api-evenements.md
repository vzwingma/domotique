# ADR 013 — Synchronisation des scripts dzVents via l'API d'événements Domoticz

**Date :** 2026-12-07
**Statut :** Acceptée
**Décideurs :** 🟠 ARCos + 👤 Développeur humain

---

## Contexte

Les scripts dzVents du dépôt (`domoticz/scripts/dzVents`) étaient copiés par le `Dockerfile` dans `scripts/dzVents/generated_scripts`, et ce dossier est monté depuis le NAS en production. Or `generated_scripts` est une **sortie** : à chaque rechargement des événements, Domoticz y supprime tous les fichiers puis réécrit les scripts *actifs* de sa base (table `EventMaster`, source de l'éditeur UI). Les scripts du dépôt n'étaient donc jamais pris en compte, et seul le sens UI → dépôt (recopie ssh) fonctionnait.

## Décision

**Nous avons décidé de** charger et extraire les scripts par l'API JSON d'administration de Domoticz (`type=command&param=events`, `evparam=list|load|create`), via un outil unique `_docker/build_domoticz/dzvents_sync.py` (sous-commandes `diff`, `import`, `export`), déclenché à la main. Le `Dockerfile` n'écrit plus dans `generated_scripts` : il embarque une copie de référence dans `/opt/domoticz/dzvents-repo/` et l'outil (`/usr/local/bin/dzvents_sync`).

## Alternatives considérées

### Option 1 : API d'événements, déclenchement manuel ✅ Retenue
- **Avantages** : scripts visibles/éditables dans l'UI ; fonctionne à distance sans rebuild ; stdlib seule ; sauvegarde avant écrasement ; jamais de suppression.
- **Inconvénients** : API interne non versionnée (peut changer) ; écrasement possible d'une modif UI non exportée (atténué par `diff` et la sauvegarde).

### Option 2 : `COPY` dans `scripts/dzVents/scripts/` (scripts fichiers)
- **Avantages** : simple, chargé au démarrage.
- **Inconvénients** : scripts absents de l'éditeur UI (exigence non satisfaite) ; deux emplacements pour un même script si l'UI est aussi utilisée.

### Option 3 : import automatique au démarrage du conteneur (entrypoint)
- **Avantages** : déploiement sans action.
- **Inconvénients** : écrase silencieusement l'UI à chaque redémarrage ; surcharge l'entrypoint de l'image officielle. Écartée ; reste ajoutable plus tard si besoin.

## Conséquences

- Flux de travail : `diff` → `export` (si l'UI a du neuf) → commit → `import`.
- Le montage `generated_scripts` du compose NAS n'est plus nécessaire à l'import ; il reste utile pour lire la sortie générée.
- Limites : renommage UI = nouveau script à l'import ; dossiers d'événements non gérés ; protocole vérifié sur le code source Domoticz et un faux serveur, pas sur instance réelle (à valider par un `diff` puis un `import` sur un script).
