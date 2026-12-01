# ADR 011 — Tests des scripts dzVents : busted + luacov (Lua 5.3), faux `domoticz` écrit à la main, job CI `test-dzvents` bloquant, couverture visible sans seuil

---

**Date :** 2026-12-01  
**Statut :** Acceptée (Gate #1 du plan 014, 2026-12-01)
**Suite :** [ADR 012](012-tableau-de-bord-couverture-github-actions.md) — tableau de bord de couverture dans GitHub Actions (plan 015)
**Décideurs :** 🟠 ARCos + 👤 Développeur humain

---

## Contexte

Les **32 scripts dzVents** (`domoticz/scripts/dzVents/*.lua`) n'ont **aucun test automatisé**. L'[ADR 009](009-visibilite-tests-couverture-par-composant.md) avait renvoyé le Lua à une initiative dédiée et posé que **SonarCloud n'est pas le canal de couverture pour Lua**. Le plan 014 ouvre cette initiative.

Contraintes constatées :

- **Chargement par Domoticz** : l'image copie `domoticz/scripts/dzVents/*.lua` (sans sous-dossiers) dans `generated_scripts`, et le compose NAS monte directement ce dossier. **Tout fichier placé sous `scripts/dzVents/`, même dans un sous-dossier, risque d'être chargé comme script.**
- **Lecture de `domoticz` au chargement** : plusieurs scripts accèdent à `domoticz` dès leur chargement (par exemple `logging = { level = domoticz.LOG_DEBUG }` dans `Device_Label_Scene_Phase.lua`, `Health_check_dzVents.lua`, `Config_check.lua`) ; `Config_check.lua` écrit aussi une globale (`commandArray = {}`). Un chargeur de test doit fournir `domoticz` et isoler l'environnement.
- **Version Lua** : l'image part de `domoticz/domoticz:latest`, **non épinglée** ; la version ne se lit pas dans le dépôt. L'outillage de test officiel de dzVents (`dzVents/runtime/tests/README.md`, dépôt Domoticz) demande **Lua 5.3**, busted et luacov. **Lua 5.3 confirmé en production** par 👤 (2026-12-01).
- **CI** : seul `.github/workflows/build-domoticz.yml` concerne `domoticz/`. Il n'a pas de filtre `paths` et enchaîne `download-linky` et `download-deconz`, puis `build-push-domoticz` (environnement PROD). **Aucun job de test.**
- **SonarCloud** : pas d'analyseur Lua (le plugin communautaire `sonar-lua` ne tourne que sur SonarQube auto-hébergé) ; l'import générique de couverture ne s'applique qu'aux fichiers indexés, ce qui n'est pas le cas de `.lua` (le scanner ignore la couverture générique des fichiers sans langage reconnu — constat confirmé au Gate #3 bis) ; le projet `tydom_bridge` a pour base `tydom-bridge/`.
- **Écart constaté** : `helpers.uuid()` (`global_data.lua`) utilisait le modèle `xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx`, sans chiffre de version `4` ni marqueur de variante : le résultat n'était **pas un UUID v4 conforme**, alors que la convention projet l'exige. **Corrigé en Phase 2b** (voir [Résultats constatés](#résultats-constatés)).
- Pas de dépendance superflue, pas de refonte des scripts.

Une décision est nécessaire pour **mettre en place un socle de tests Lua reproductible et bloquant avant la publication de l'image Domoticz**, sans toucher aux scripts de production ni dépendre d'un service externe.

---

## Décision

**Nous avons décidé** de tester les scripts dzVents avec **busted et luacov sous Lua 5.3**, à l'aide d'un **faux contexte `domoticz` écrit à la main** chargé en environnement isolé, depuis `domoticz/tests/`, exécutés par un job CI `test-dzvents` dont dépend la publication de l'image Domoticz ; la couverture (lignes) est visible uniquement dans le résumé GitHub Actions et en artefact, **sans seuil** dans ce plan.

Précisions (validées par 👤 au Gate #1) :

- **F1 + S1 + C2 + V1 + P1** : voir [Alternatives](#alternatives-considérées).
- **Version Lua** : 5.3, confirmée en production.
- **Chargement isolé** : chaque script est chargé par `loadfile(path, 't', env)` ; l'environnement expose les constantes `domoticz` (`LOG_*`, `PRIORITY_*`, `NSS_*`) et trace les écritures de globales (utile pour la règle DEV-1).
- **Emplacement** : `domoticz/tests/` — **jamais** sous `domoticz/scripts/dzVents/`.
- **CI (C2)** : job `test-dzvents` dans `build-domoticz.yml`, sans secrets ni environnement PROD (`permissions: contents: read`) ; `build-push-domoticz` en dépend. Résumé et artefact `dzvents-coverage` publiés même en cas d'échec.
- **Installation CI** : `apt` (`lua5.3`, `liblua5.3-dev`, `luarocks`), puis busted et luacov **à versions épinglées** ; **aucune action GitHub tierce**.
- **Couverture (V1)** : lignes uniquement (luacov ne mesure pas les branches), `includeuntestedfiles = true` (dénominateur = les 32 scripts, taux de départ volontairement bas), étiquetée « composant dzVents, lignes uniquement » et **jamais additionnée** à celle de `tydom-bridge`. SonarCloud écarté ; ce rejet est **confirmé** : le scanner ignore la couverture générique des fichiers sans langage reconnu. Un tableau de bord de couverture (résumés enrichis, workflow `coverage-dashboard.yml`) est traité par le **plan 015** et l'[ADR 012](012-tableau-de-bord-couverture-github-actions.md).
- **Seuil** : **aucun** dans le plan 014. Les **tests en échec bloquent** ; le cliquet sur les lignes (modèle [ADR 010](010-seuils-couverture-tydom-bridge-ratchet-jest.md)) relève d'**un plan ultérieur**.
- **Périmètre (P1)** : socle et invariants — contrôle de forme des 32 scripts, helpers de `global_data.lua`, `Device_Label_Scene_Phase.lua`, `Health_check_dzVents.lua`, non-régression DEV-1 sur `Scene_4_Nuit_2`. Les flux critiques sont reportés à un plan ultérieur.
- **Scripts de production** : aucune modification prévue par le plan. Les anomalies remontées par les tests (dont l'écart `helpers.uuid()`) ont été corrigées en **Phase 2b**, sur décision de 👤 au Gate #3 (voir [Résultats constatés](#résultats-constatés)).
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
- **Raison du rejet** : effort pour un résultat probablement nul ; non essayé (V1 acceptée sans essai). **Rejet confirmé** : le scanner SonarCloud ignore la couverture générique des fichiers sans langage reconnu, ce qui est le cas du Lua.

### Option 10 (V3) : Codecov ou Coveralls

- **Avantages** : visuel sur les PR.
- **Inconvénients** : service et secret en plus.
- **Raison du rejet** : déjà rejetée par l'ADR 009.

### Option 11 (P2) : P1 + flux critiques dans le même plan

- **Avantages** : une seule initiative.
- **Inconvénients** : faux bien plus riche (HTTP, `fromJSON`, scènes) ; phase de tests trop grosse pour une revue.
- **Raison du rejet** : P1 permet de valider le faux avant de l'enrichir ; les flux critiques vont à un plan ultérieur.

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
- **Pas de tableau de bord historique** ni de tendance dans ce lot (visibilité limitée au résumé GitHub Actions et à l'artefact) ; un tableau de bord a été traité ensuite par le plan 015 ([ADR 012](012-tableau-de-bord-couverture-github-actions.md)), sans historique non plus.
- **Installation locale pénible sous Windows** : WSL ou Linux requis, pas de commande Docker fournie.
- **Modification d'un workflow PROD** (`build-domoticz.yml`) : limitée à un job sans secrets et au `needs` de la publication.
- **Version Lua liée à l'image `latest`** : 5.3 confirmée aujourd'hui ; une montée de version Domoticz pourrait la changer (matrice 5.3 + 5.4 envisageable plus tard).
- **Écart `uuid()` corrigé en Phase 2b** (`helpers.uuid()` renvoie désormais un UUID v4 conforme) : plus de dette sur ce point ; le test vérifie la forme v4 et l'unicité.

### Neutres
- Documentation et instructions de rôle mises à jour en Phase 3 (`domoticz/tests/README.md`, `domoticz/README.md`, `README.md`, `qa.instructions.md`, `dev.instructions.md`, `copilot-instructions.md`, section « Validation attendue »). `docs/ARCHITECTURE.md` : correction ponctuelle (timers de `JoursFeries_API.lua`, helpers `uuid`, `getPresenceDomicile`, `getModeDomicile`), sans section dédiée aux tests.
- Cet ADR **complète** l'[ADR 009](009-visibilite-tests-couverture-par-composant.md) (renvoi « Suite : ADR 011 » ajouté en Phase 3) et s'appuiera sur l'[ADR 010](010-seuils-couverture-tydom-bridge-ratchet-jest.md) pour le futur cliquet.
- **Un plan ultérieur** couvrira les flux critiques (présence, rappels Tydom, cascades de groupes, scènes) puis le cliquet sur les lignes.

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
  - 🔵 DEVon — Phase 1 (T1.x) : configurations busted et luacov, chargeur isolé + faux `domoticz`, spec témoin, script de résumé, job `test-dzvents`, `.gitignore` ; versions busted et luacov épinglées à un seul endroit (variables d'environnement du job) ; `git diff -- domoticz/scripts/dzVents` vide ; Phase 2b (T2b.x) : corrections de production décidées au Gate #3 ;
  - 🟢 QALvin — Phase 2 (T2.x) : contrôle de forme des 32 scripts, helpers de `global_data.lua`, `Device_Label_Scene_Phase.lua`, `Health_check_dzVents.lua`, non-régression DEV-1 ; tests sans horloge réelle ni réseau, aléatoire initialisé de façon fixe, effets vérifiés plutôt que le texte des logs ; mesure de couverture consignée, sans seuil ;
  - 🟣 DOCly — Phase 3 : documentation listée ci-dessus, section « Résultats constatés » de cet ADR, renvoi depuis l'ADR 009 (✅ réalisé en Phase 3).
- **Date d'effet** : après le Gate #1 du plan 014.

### Résultats constatés

Livré par le plan 014 (PR #249), validé au Gate #3 bis (2026-12-01) :

- **275 tests verts** (CI run 46626967031) sous Lua 5.3, busted 2.3.0-1 et luacov 0.17.0-1.
- **Couverture (lignes, composant dzVents uniquement, sans seuil)** : 790 / 1445 lignes, soit **54,67 %** ; le total est dominé par les corps de `execute` des 26 scripts hors périmètre (seules leurs déclarations sont exécutées au chargement). `global_data.lua` 224 / 224 et `Health_check_dzVents.lua` 68 / 68 ; `Device_Label_Scene_Phase.lua`, `Scene_4_Nuit.lua` et `Scene_4_Nuit_2.lua` à 100 %. Les cibles indicatives du plan (100 %, ≥ 90 %, ≥ 85 %) sont dépassées.
- **Détection de régression** : 6 mutations en Phase 2 et 9 en Phase 2b, **toutes détectées** (copie des scripts lue via `DZVENTS_SCRIPTS_DIR`, dépôt jamais modifié).
- **Blocage de la publication prouvé** : un test en échec donne un code de retour 1 (`set -o pipefail` avec `tee`), donc `test-dzvents` rouge, donc `build-push-domoticz` (qui en dépend par `needs`) non exécuté. Résumé « Tests et couverture : dzVents (Lua) » et artefact `dzvents-coverage` publiés.
- **Corrections de production issues des tests (Phase 2b, décidées par 👤 au Gate #3)**, limitées à `global_data.lua` et `Health_check_dzVents.lua` :
  - `helpers.uuid()` renvoie **une seule valeur**, une chaîne au format **UUID v4** (`xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx`, `y` ∈ `8..b`) ;
  - `getPresenceDomicile` / `getModeDomicile` : device absent → `LOG_ERROR` et suffixe par défaut `''`, au lieu d'une erreur Lua ;
  - clé `uuid` inutilisée retirée de la section `logging` de `Health_check_dzVents.lua`.
- **Tableau de bord de couverture** (résumés GitHub Actions enrichis, workflow consolidé) : traité par le **plan 015** et l'[ADR 012](012-tableau-de-bord-couverture-github-actions.md) ; SonarCloud (Lua) et GitHub Pages sont écartés.
- **Suite** : les flux critiques de bout en bout et le cliquet sur les lignes relèvent d'**un plan ultérieur**.

---

## Références

- [ADR 009 — Visibilité des tests et de la couverture par composant](009-visibilite-tests-couverture-par-composant.md)
- [ADR 010 — Seuils de couverture bloquants pour `tydom-bridge` (ratchet Jest)](010-seuils-couverture-tydom-bridge-ratchet-jest.md)
- Plan d'Action associé : [`docs/plans/014_socle-tests-dzvents.plan.md`](../plans/014_socle-tests-dzvents.plan.md)
- [`.github/workflows/build-domoticz.yml`](../../.github/workflows/build-domoticz.yml)
- `dzVents/runtime/tests/README.md` (dépôt Domoticz) — outillage de test officiel (Lua 5.3, busted, luacov)
