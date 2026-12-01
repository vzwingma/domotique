# ADR 011 — Tests des scripts dzVents : busted + luacov (Lua 5.3), faux `domoticz` écrit à la main, job CI `test-dzvents` bloquant, couverture visible sans seuil

---

**Date :** 2026-12-01  
**Statut :** Proposée
**Décideurs :** 🟠 ARCos + 👤 Développeur humain

---

## Contexte

Les **32 scripts dzVents** (`domoticz/scripts/dzVents/*.lua`) n'ont **aucun test automatisé**. L'[ADR 009](009-visibilite-tests-couverture-par-composant.md) avait renvoyé le Lua à une initiative dédiée et posé que **SonarCloud n'est pas le canal de couverture pour Lua**. Le plan 014 ouvre cette initiative.

Contraintes constatées :

- **Chargement par Domoticz** : l'image copie `domoticz/scripts/dzVents/*.lua` (sans sous-dossiers) dans `generated_scripts`, et le compose NAS monte directement ce dossier. **Tout fichier placé sous `scripts/dzVents/`, même dans un sous-dossier, risque d'être chargé comme script.**
- **Lecture de `domoticz` au chargement** : plusieurs scripts accèdent à `domoticz` dès leur chargement (par exemple `logging = { level = domoticz.LOG_DEBUG }` dans `Device_Label_Scene_Phase.lua`, `Health_check_dzVents.lua`, `Config_check.lua`) ; `Config_check.lua` écrit aussi une globale (`commandArray = {}`). Un chargeur de test doit fournir `domoticz` et isoler l'environnement.
- **Version Lua** : l'image part de `domoticz/domoticz:latest`, **non épinglée** ; la version ne se lit pas dans le dépôt. L'outillage de test officiel de dzVents (`dzVents/runtime/tests/README.md`, dépôt Domoticz) demande **Lua 5.3**, busted et luacov. **5.3 est une hypothèse**, à confirmer via `_VERSION` en production.
- **CI** : seul `.github/workflows/build-domoticz.yml` concerne `domoticz/`. Il n'a pas de filtre `paths` et enchaîne `download-linky` et `download-deconz`, puis `build-push-domoticz` (environnement PROD). **Aucun job de test.**
- **SonarCloud** : pas d'analyseur Lua (le plugin communautaire `sonar-lua` ne tourne que sur SonarQube auto-hébergé) ; l'import générique de couverture ne s'applique qu'aux fichiers indexés, ce qui n'est très probablement pas le cas de `.lua` ; le projet `tydom_bridge` a pour base `tydom-bridge/`.
- **Écart constaté** : `helpers.uuid()` (`global_data.lua`) utilise le modèle `xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx`, sans chiffre de version `4` ni marqueur de variante : le résultat **n'est pas un UUID v4 conforme**, alors que la convention projet l'exige.
- Pas de dépendance superflue, pas de refonte des scripts.

Une décision est nécessaire pour **mettre en place un socle de tests Lua reproductible et bloquant avant la publication de l'image Domoticz**, sans toucher aux scripts de production ni dépendre d'un service externe.

---

## Décision

**Nous avons décidé** de tester les scripts dzVents avec **busted et luacov sous Lua 5.3**, à l'aide d'un **faux contexte `domoticz` écrit à la main** chargé en environnement isolé, depuis `domoticz/tests/`, exécutés par un job CI `test-dzvents` dont dépend la publication de l'image Domoticz ; la couverture (lignes) est visible uniquement dans le résumé GitHub Actions et en artefact, **sans seuil** dans ce plan.

Précisions (décisions par défaut retenues au Gate #0, **à confirmer par 👤 au Gate #1**) :

- **F1 + S1 + C2 + V1 + P1** : voir [Alternatives](#alternatives-considérées).
- **Version Lua** : 5.3, **hypothèse** à confirmer par un log ponctuel de `_VERSION` en production.
- **Chargement isolé** : chaque script est chargé par `loadfile(path, 't', env)` ; l'environnement expose les constantes `domoticz` (`LOG_*`, `PRIORITY_*`, `NSS_*`) et trace les écritures de globales (utile pour la règle DEV-1).
- **Emplacement** : `domoticz/tests/` — **jamais** sous `domoticz/scripts/dzVents/`.
- **CI (C2)** : job `test-dzvents` dans `build-domoticz.yml`, sans secrets ni environnement PROD (`permissions: contents: read`) ; `build-push-domoticz` en dépend. Résumé et artefact `dzvents-coverage` publiés même en cas d'échec.
- **Installation CI** : `apt` (`lua5.3`, `liblua5.3-dev`, `luarocks`), puis busted et luacov **à versions épinglées** ; **aucune action GitHub tierce**.
- **Couverture (V1)** : lignes uniquement (luacov ne mesure pas les branches), `includeuntestedfiles = true` (dénominateur = les 32 scripts, taux de départ volontairement bas), étiquetée « composant dzVents, lignes uniquement » et **jamais additionnée** à celle de `tydom-bridge`. SonarCloud écarté.
- **Seuil** : **aucun** dans le plan 014. Les **tests en échec bloquent** ; le cliquet sur les lignes (modèle [ADR 010](010-seuils-couverture-tydom-bridge-ratchet-jest.md)) relève d'un **plan 015**.
- **Périmètre (P1)** : socle et invariants — contrôle de forme des 32 scripts, helpers de `global_data.lua`, `Device_Label_Scene_Phase.lua`, `Health_check_dzVents.lua`, non-régression DEV-1 sur `Scene_4_Nuit_2`. Les flux critiques sont reportés au plan 015.
- **Aucune modification des scripts de production** : l'écart `helpers.uuid()` est **seulement constaté** et testé sur la forme (8-4-4-4-12 hexadécimal, unicité) ; sa correction éventuelle relève d'un plan ultérieur.
- **Lancement local** : documenté pour **WSL / Linux** uniquement (pas de commande Docker).

---

## Alternatives Considérées

### Option 1 (F1 + S1 + C2 + V1 + P1) : busted + luacov, faux `domoticz` à la main, job bloquant, résumé + artefact ✅ Retenue

- **Avantages** :
  - busted/luacov est l'outillage de référence des tests dzVents ;
  - espions et bouchons intégrés (luassert) pour vérifier `emitEvent`, `openURL`, `notify`, `setLevel().silent()` ;
  - `--coverage` natif, sortie TAP ; `dkjson` livré avec busted ;
  - faux minimal, rapide, déterministe, extensible selon un contrat écrit ;
  - C2 reproduit le schéma de `build-tydom.yml` : un test en échec **bloque la publication** de l'image qui embarque les scripts ;
  - aucun service tiers, cohérent avec l'ADR 009.
- **Inconvénients** :
  - arbre de dépendances luarocks (compilation C), accès réseau à luarocks en CI (réduit par cache et versions épinglées) ;
  - installation pénible sous Windows (WSL requis) ;
  - le faux peut diverger du vrai runtime ;
  - le job tourne à chaque push de `build-domoticz.yml` (pas de filtre `paths`, environ 1 minute) ;
  - pas d'historique de tendance de couverture.

### Option 2 (F2) : luaunit + luacov

- **Avantages** : un seul fichier Lua copiable dans le dépôt, style xUnit, sortie JUnit.
- **Inconvénients** : pas d'espions ni de bouchons à écrire soi-même ; tests plus verbeux ; luacov reste nécessaire.
- **Raison du rejet** : faute d'espions et de bouchons, le gain d'installation ne compense pas le surcoût d'écriture.

### Option 3 (F3) : harnais maison

- **Avantages** : aucune dépendance.
- **Inconvénients** : assertions, lanceur et rapports à réinventer ; la couverture demande quand même luacov ou un `debug.sethook` maison.
- **Raison du rejet** : tout serait à réinventer, avec maintenance et rapports pauvres.

### Option 4 (S2) : runtime dzVents officiel comme simulateur

- **Avantages** : API fidèle (adaptateurs, `Time`, chaînage des commandes).
- **Inconvénients** : le runtime attend des structures venant du C++ ; API interne instable ; couplage à l'image `latest` non épinglée ; code GPLv3 à copier ou à récupérer à un commit fixe ; mise en place lourde.
- **Raison du rejet** : effort élevé et casse probable à chaque mise à jour de Domoticz.

### Option 5 (S3) : combinaison faux écrit à la main + modules officiels

- **Avantages** : fidélité ciblée sur quelques modules (`Time`, JSON).
- **Inconvénients** : deux mécanismes à maintenir.
- **Raison du rejet** : complexité prématurée ; **reportée** et envisageable si une divergence du faux est constatée.

### Option 6 : tests dans un conteneur Domoticz réel

- **Avantages** : exécution au plus près de la production.
- **Inconvénients** : base de données et appareils de test nécessaires ; lent ; l'image n'a pas d'interpréteur Lua en ligne de commande.
- **Raison du rejet** : lourd et lent pour un gain marginal.

### Option 7 (C1) : workflow séparé `test-dzvents.yml` filtré par `paths`

- **Avantages** : isolé, ne touche pas au workflow PROD, ne tourne que si pertinent.
- **Inconvénients** : des workflows parallèles **ne bloquent pas** la publication de l'image.
- **Raison du rejet** : ne protège pas la publication.

### Option 8 (C3) : workflow réutilisable appelé par les deux

- **Avantages** : une seule définition, lancement autonome et blocage.
- **Inconvénients** : sur-ingénierie pour un seul job.
- **Raison du rejet** : complexité non justifiée.

### Option 9 (V2) : V1 + import générique SonarCloud (nouveau projet)

- **Avantages** : un seul tableau de bord.
- **Inconvénients** : les fichiers Lua ne sont pas indexés, donc la couverture serait très probablement ignorée ; nouveau projet et nouveau secret.
- **Raison du rejet** : effort pour un résultat probablement nul ; non essayé (V1 acceptée sans essai).

### Option 10 (V3) : Codecov ou Coveralls

- **Avantages** : visuel sur les PR.
- **Inconvénients** : service et secret en plus.
- **Raison du rejet** : déjà rejetée par l'ADR 009.

### Option 11 (P2) : P1 + flux critiques dans le même plan

- **Avantages** : une seule initiative.
- **Inconvénients** : faux bien plus riche (HTTP, `fromJSON`, scènes) ; phase de tests trop grosse pour une revue.
- **Raison du rejet** : P1 permet de valider le faux avant de l'enrichir ; les flux critiques vont au plan 015.

### Option 12 : actions `leafo/gh-actions-lua` / `gh-actions-luarocks` pour l'installation

- **Avantages** : installation plus courte.
- **Inconvénients** : actions tierces dont le runtime Node vieillit.
- **Raison du rejet** : `apt` + luarocks épinglés évitent toute action tierce ; variante acceptable seulement épinglée par SHA.

---

## Conséquences

### Positives
- **Non-régression automatisée** des règles DEV-1, DEV-2, DEV-4 et DEV-5.
- Détection des **globales implicites** et des **timers invalides** (rejet de `on N/M` et `on N`).
- **Publication de l'image bloquée** si un test échoue (`build-push-domoticz` dépend de `test-dzvents`).
- **Aucun impact** sur l'exécution dans Domoticz : scripts de production, `Dockerfile` et commande `cp *.lua` inchangés.
- Couverture visible par fichier dès le plan 014, avant tout seuil.

### Négatives / Compromis
- Le **faux est à maintenir** et peut diverger du vrai dzVents (fausse confiance) ; parade : contrat écrit, faux minimal, tout ajout tracé.
- Couverture limitée aux **lignes** (luacov ne mesure pas les branches).
- **Taux de départ bas** (les 32 scripts sont au dénominateur, la plupart à 0 % hors périmètre P1) : choix assumé, étiqueté et sans seuil.
- **Pas de tableau de bord historique** ni de tendance.
- **Installation locale pénible sous Windows** : WSL ou Linux requis, pas de commande Docker fournie.
- **Modification d'un workflow PROD** (`build-domoticz.yml`) : limitée à un job sans secrets et au `needs` de la publication.
- **Version Lua non confirmée** : si la production n'est pas en 5.3, les tests pourraient valider un comportement différent ; matrice 5.3 + 5.4 envisageable plus tard.
- **Écart `uuid()`** (non v4, possible répétition des valeurs aléatoires si le générateur n'est pas initialisé) non corrigé dans ce plan : seule la forme est testée.

### Neutres
- Mettre à jour la documentation (`domoticz/tests/README.md`, `domoticz/README.md`, `README.md`) et les instructions de rôle (`qa.instructions.md`, `dev.instructions.md`, `copilot-instructions.md`, section « Validation attendue »). `docs/ARCHITECTURE.md` : inchangé, comme pour l'ADR 009, sauf avis contraire de 👤.
- Cet ADR **complète** l'[ADR 009](009-visibilite-tests-couverture-par-composant.md) (renvoi « Suite : ADR 011 » à ajouter en Phase 3) et s'appuie sur l'[ADR 010](010-seuils-couverture-tydom-bridge-ratchet-jest.md) pour le futur cliquet.
- Un **plan 015** couvrira les flux critiques (présence, rappels Tydom, cascades de groupes, scènes) puis le cliquet sur les lignes.

---

## Mise en œuvre

Voir le plan d'action [`docs/plans/014_socle-tests-dzvents.plan.md`](../plans/014_socle-tests-dzvents.plan.md).

- **Fichiers impactés** :
  - `domoticz/tests/.busted`, `domoticz/tests/.luacov` ;
  - `domoticz/tests/support/loader.lua`, `domoticz/tests/support/fake_domoticz.lua` ;
  - `domoticz/tests/tools/coverage_summary.lua` ;
  - `domoticz/tests/spec/*_spec.lua` ;
  - `.github/workflows/build-domoticz.yml` (job `test-dzvents`, `needs` de `build-push-domoticz`) ;
  - `.gitignore` (`domoticz/tests/coverage/`, `luacov.*.out`) ;
  - documentation : `domoticz/tests/README.md`, `domoticz/README.md`, `README.md`, `.github/instructions/dev.instructions.md`, `.github/instructions/qa.instructions.md`, `.github/copilot-instructions.md`.
- **Tâches de suivi** :
  - 🔵 DEVon — Phase 1 (T1.x) : configurations busted et luacov, chargeur isolé + faux `domoticz`, spec témoin, script de résumé, job `test-dzvents`, `.gitignore` ; versions busted et luacov épinglées à un seul endroit (variables d'environnement du job) ; `git diff -- domoticz/scripts/dzVents` vide ;
  - 🟢 QALvin — Phase 2 (T2.x) : contrôle de forme des 32 scripts, helpers de `global_data.lua`, `Device_Label_Scene_Phase.lua`, `Health_check_dzVents.lua`, non-régression DEV-1 ; tests sans horloge réelle ni réseau, aléatoire initialisé de façon fixe, effets vérifiés plutôt que le texte des logs ; mesure de couverture consignée, sans seuil ;
  - 🟣 DOCly — Phase 3 : documentation listée ci-dessus, section « Résultats constatés » de cet ADR, renvoi depuis l'ADR 009.
- **Date d'effet** : après le Gate #1 du plan 014.

---

## Références

- [ADR 009 — Visibilité des tests et de la couverture par composant](009-visibilite-tests-couverture-par-composant.md)
- [ADR 010 — Seuils de couverture bloquants pour `tydom-bridge` (ratchet Jest)](010-seuils-couverture-tydom-bridge-ratchet-jest.md)
- Plan d'Action associé : [`docs/plans/014_socle-tests-dzvents.plan.md`](../plans/014_socle-tests-dzvents.plan.md)
- [`.github/workflows/build-domoticz.yml`](../../.github/workflows/build-domoticz.yml)
- `dzVents/runtime/tests/README.md` (dépôt Domoticz) — outillage de test officiel (Lua 5.3, busted, luacov)
