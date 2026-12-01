# ADR 012 — Tableau de bord de couverture dans GitHub Actions : résumés enrichis par composant, format `component-summary.json` v1 et workflow `coverage-dashboard.yml`, sans SonarCloud Lua ni GitHub Pages

---

**Date :** 2026-12-01  
**Statut :** Acceptée
**Décideurs :** 🟠 ARCos + 👤 Développeur humain

---

## Contexte

La couverture est aujourd'hui visible **par composant**, mais **dispersée** :

- **`tydom-bridge`** : résumé du job `test` de `build-tydom.yml`, artefact LCOV/JSON, import dans SonarCloud, seuils Jest bloquants (`coverageThreshold.global`) — voir [ADR 009](009-visibilite-tests-couverture-par-composant.md) et [ADR 010](010-seuils-couverture-tydom-bridge-ratchet-jest.md) ;
- **dzVents** : résumé luacov par fichier dans le job `test-dzvents` de `build-domoticz.yml`, artefact `dzvents-coverage`, **sans seuil** — voir [ADR 011](011-tests-dzvents-busted-luacov-fake-domoticz.md).

Il n'existe **aucune vue commune** aux deux composants, ni badge. 👤 demande un tableau de bord : dans SonarCloud si possible, sinon dans GitHub Actions.

Vérification de **SonarCloud pour Lua** (code source du scanner SonarQube 10.7 ; le moteur de SonarCloud n'est pas public, son comportement est présumé identique) :

- **Pas d'analyseur Lua** et pas d'extension possible sur SonarCloud (le plugin communautaire `sonar-lua` ne fonctionne que sur SonarQube Server auto-hébergé).
- Un fichier sans langage est indexé, mais le scanner **ignore volontairement la couverture générique** (`sonar.coverageReportPaths`) d'un fichier sans langage (`GenericCoverageReportParser`, message « doesn't have a known language »). La voie supportée est donc **impossible**.
- Rattacher `*.lua` à un autre langage par `sonar.lang.patterns.<clé>` est **techniquement possible** (la propriété remplace les motifs du langage), mais l'analyseur de ce langage lirait du Lua : erreurs d'analyse, faux problèmes, fichiers affichés sous un mauvais langage, mesures trompeuses. La propriété n'est pas documentée pour SonarCloud et peut casser sans prévenir. Il faudrait en plus un convertisseur luacov → XML générique et un second projet SonarCloud en mode monorepo.

Le rejet de SonarCloud pour Lua (ADR 009, ADR 011 « V2 ») était fait **sans essai** ; il est désormais **appuyé par le code**.

Contraintes :

- **Dépôt public**, aucun secret littéral dans les scripts dzVents (jetons lus depuis des variables Domoticz) ; le projet SonarCloud `tydom_bridge` a pour base `tydom-bridge/` (`sonar.sources=.`) : tout script ajouté sous `tydom-bridge/` serait compté (à 0 %) dans sa couverture.
- Les deux composants n'ont **ni le même périmètre ni les mêmes métriques** : `tydom-bridge` mesure lignes, branches, fonctions et instructions avec seuils ; dzVents ne mesure que les lignes (luacov), sans seuil, avec un dénominateur volontairement large (ADR 011).
- Les artefacts de couverture sont aujourd'hui conservés **14 jours**.
- Un workflow `workflow_run` s'exécute avec les droits du dépôt et lit des artefacts produits par d'autres workflows : il doit être strictement filtré.
- `workflow_run` ne se déclenche qu'une fois le fichier de workflow présent sur `master` (amorçage à prévoir).

Une décision est nécessaire pour **donner une vue commune, lisible et sûre de la couverture des deux composants**, sans service tiers, sans secret, sans nouvelle plateforme à activer et sans fausser les mesures existantes.

---

## Décision

**Nous avons décidé** de consolider la couverture dans GitHub Actions uniquement : des **résumés enrichis par composant** (tableau par fichier avec statut), un **format commun `component-summary.json` v1** produit par chaque job de test, et un **workflow `coverage-dashboard.yml`** qui affiche les deux composants côte à côte dans son résumé et dans un artefact `coverage-dashboard`, **sans jamais additionner leurs taux**. SonarCloud reste limité à `tydom-bridge` et **GitHub Pages n'est pas utilisé**.

Précisions (décision de 👤 au Gate #0, 2026-12-01, qui prime sur la recommandation initiale d'ARCos « B + C + D ») :

- **B + C uniquement** : voir [Alternatives](#alternatives-considérées).
- **Format d'affichage** : pour chaque composant, un tableau calqué sur la section « Summary » de `luacov.report.out` : colonnes **Fichier | Lignes couvertes (Hits) | Manquées (Missed) | Couverture**, plus une **ligne Total** ; une colonne **Statut** s'y ajoute, par paliers validés par 👤 : 🟢 ≥ 80 % · 🟡 50–79 % · 🟠 1–49 % · ⚪ 0 % (non testé). Tri par nom de fichier comme luacov, tous les fichiers dans le même tableau (y compris à 0 %), légende, noms de fichiers échappés dans le markdown (`|`, `` ` ``, `<`, `>`).
- **Jamais de taux global** : chaque composant garde son périmètre, ses métriques et ses seuils ; le tableau de bord ne calcule aucun total commun.
- **Format `component-summary.json` v1**, lu seul par le tableau de bord (il ne relit ni les formats Jest ni luacov) :
  - `schemaVersion: 1`, `component` (`tydom-bridge` | `dzvents`), `label`, `scope`, `tool` ;
  - `tests {passed, failed, skipped, total} | null` ;
  - `coverage {lines, branches, functions, statements}`, chaque entrée `{covered, total, pct} | null` (pour dzVents, `branches`, `functions` et `statements` valent `null`) ;
  - `thresholds` : pour `tydom-bridge`, lu depuis `jest.config.js` (source de vérité) ; pour dzVents, `null` ;
  - `files[]`, `git {sha, ref}`, `run {id, url}`, `generatedAt`.
- **Workflow `coverage-dashboard.yml`** :
  - déclencheurs : `workflow_run` (fin des deux workflows de build, **push sur `master`** uniquement), `workflow_dispatch`, et `pull_request` filtré par chemins en **essai à blanc** (seul moyen de valider le workflow avant sa fusion sur `master`) ;
  - récupère, pour chaque workflow, le dernier run `push` terminé sur `master` (`gh run list --workflow … --branch master --event push --status completed -L1`, puis `gh run download`) ;
  - affiche la **conclusion** du run (un échec reste visible) et l'**âge** des données (⚠️ au-delà de 7 jours) ; un artefact absent ou expiré donne la ligne « indisponible » et un code de sortie 0 ;
  - `concurrency: coverage-dashboard`, `cancel-in-progress: false` ;
  - artefact `coverage-dashboard` (markdown + `dashboard.json`).
- **Badges** : oui, **y compris dzVents** malgré son taux bas assumé (libellé « dzVents · lignes »). Sans GitHub Pages, ce sont des **images shields.io statiques** (`img.shields.io/badge/<libellé>-<valeur>-<couleur>`) générées dans les résumés, avec la couleur du palier ; **aucun endpoint JSON hébergé**.
- **Conservation des artefacts** : `retention-days` à **90 jours sur `master`**, **14 jours ailleurs**, dans les deux workflows de build et dans le tableau de bord.
- **Scripts** sous **`.github/scripts/coverage/`** (Node sans dépendance npm ; Lua sans dépendance en plus), **jamais sous `tydom-bridge/`** pour ne pas fausser SonarCloud.
- **Sécurité** :
  - `permissions: {}` au niveau du workflow, puis `contents: read` et `actions: read` pour le job du tableau de bord ;
  - **aucun secret** (jeton `GITHUB_TOKEN` seulement), actions officielles `actions/*` uniquement ;
  - filtre `workflow_run` : `event == 'push' && head_branch == 'master' && head_repository.full_name == github.repository` ;
  - le contenu des artefacts est une **donnée non fiable** : parsing JSON en Node uniquement, **jamais injecté dans `${{ }}` ni dans le shell** ; aucun checkout de code de PR.
- **Reporté** : l'écart de couverture par rapport à `master` dans les résumés de PR (référence par cache) fera l'objet d'un lot ultérieur.
- **SonarCloud inchangé** : aucun projet Lua créé, Quality Gate partagée et seuils Jest non modifiés. Le rapport HTML n'est pas introduit : l'ADR 009 (« rapports LCOV et JSON uniquement, sans HTML ») reste valable.

---

## Alternatives Considérées

### Option 1 (B + C) : résumés GitHub Actions enrichis + workflow de tableau de bord commun ✅ Retenue

- **Avantages** :
  - aucune permission d'écriture, aucun service ni secret en plus, aucune action manuelle (hors fusion) ;
  - statut par fichier lisible, vue commune des deux composants (tests, lignes, branches, seuils, fraîcheur, lien vers le run) ;
  - seulement `contents: read` et `actions: read` ;
  - cohérent avec l'ADR 009 (sans service tiers, sans HTML) ;
  - le format `component-summary.json` v1 découple l'affichage des formats Jest et luacov et reste extensible.
- **Inconvénients** :
  - **pas d'historique durable ni de tendance** ; données périmées si les artefacts expirent ;
  - pas d'URL fixe publique, pas de rapport HTML ligne à ligne ;
  - badges statiques visibles seulement dans les résumés ;
  - trois scripts et un format à maintenir ;
  - `workflow_run` à filtrer strictement.

### Option 2 (B + C + D) : option 1 + GitHub Pages (rapports HTML, historique, badges) — recommandation initiale d'ARCos

- **Avantages** : URL fixe, historique et tendance, rapports HTML ligne à ligne, badges dynamiques (endpoint JSON) dans le `README.md`.
- **Inconvénients** : Pages à activer (Source « GitHub Actions ») ; permissions `pages: write` et `id-token: write` sur un job ; rapport HTML Jest contraire à l'ADR 009 ; logique d'historique à maintenir sans droit d'écriture sur le dépôt ; publication publique du code source dans les rapports (déjà public, sans secret).
- **Raison du rejet** : **rejeté par 👤** au Gate #0 (Pages écarté). Il n'y aura donc ni historique, ni rapport HTML publié, ni badge dynamique.

### Option 3 (A) : SonarCloud pour Lua via `sonar.lang.patterns`

- **Avantages** : un seul outil, déjà utilisé.
- **Inconvénients** : voie supportée impossible (couverture générique ignorée sans langage) ; l'astuce détourne l'analyseur d'un autre langage et produit des **mesures trompeuses**, repose sur une propriété non documentée pour SonarCloud (casse silencieuse possible) ; convertisseur luacov → XML générique à écrire ; second projet SonarCloud en monorepo.
- **Raison du rejet** : non supporté, mesures trompeuses et fragilité ; **rejeté par 👤**. Le rejet de l'ADR 009 et de l'ADR 011 est confirmé par le code du scanner.

### Option 4 (E) : commentaire persistant sur les PR

- **Avantages** : visible directement dans la PR.
- **Inconvénients** : `pull-requests: write` ; schéma `workflow_run` risqué avec les PR de forks (contenu non fiable dans un contexte avec droits d'écriture) ; doublon avec le résumé déjà visible dans les checks ; PR surtout issues de Renovate.
- **Raison du rejet** : gain faible pour un risque et une permission d'écriture en plus ; non retenu.

### Option 5 : Codecov ou Coveralls

- **Avantages** : visuel sur les PR, historique.
- **Inconvénients** : service tiers et secret en plus.
- **Raison du rejet** : déjà rejetés par l'[ADR 009](009-visibilite-tests-couverture-par-composant.md).

---

## Conséquences

### Positives
- **Vue commune** des deux composants dans un seul résumé, avec sha, date, lien vers le run, tests, lignes (et branches, fonctions, instructions pour `tydom-bridge`), seuils et marge ; **aucun chiffre global**.
- **Statut par fichier** (🟢 🟡 🟠 ⚪) et tableaux au format familier de `luacov.report.out`, y compris pour `tydom-bridge`.
- **Aucun service tiers, aucun secret ajouté**, permissions de lecture seule.
- **Rejet de SonarCloud pour Lua fondé sur le code source**, plus seulement présumé.
- **Données plus durables** : artefacts conservés 90 jours sur `master`.
- Format `component-summary.json` v1 : un troisième composant pourra être ajouté sans changer l'affichage.

### Négatives / Compromis
- **Pas d'historique ni de tendance**, pas de rapport HTML ; la limite « pas de tableau de bord historique » de l'ADR 011 **demeure**.
- **Badges statiques** : images shields.io générées dans les résumés seulement ; **ils ne se mettent pas à jour dans le `README.md`** (pas d'endpoint hébergé). Dépendance d'affichage à shields.io (aucun secret, aucune donnée sensible dans l'URL).
- **Badge dzVents bas** (taux de départ volontairement bas, ADR 011) : assumé, libellé « dzVents · lignes » et lien vers le détail par fichier.
- **Données périmées** si les artefacts expirent (90 jours sur `master`) : âge affiché, ⚠️ au-delà de 7 jours.
- **`workflow_run` avec les droits du dépôt** : filtre strict et traitement des artefacts comme non fiables obligatoires ; surface d'attaque limitée mais réelle.
- **Amorçage** : `workflow_run` ne se déclenche qu'après fusion sur `master` ; avant, seul l'essai à blanc sur `pull_request` valide le workflow.
- **Maintenance** : deux ou trois scripts (`tydom-summary.js`, `dashboard.js`, `coverage_summary.lua` étendu) et un format versionné ; risque d'injection markdown par les noms de fichiers, traité par l'échappement.
- **Écart vs `master` reporté** : les résumés de PR n'indiquent pas encore l'évolution de la couverture.
- Modifie deux workflows de build (`build-tydom.yml`, `build-domoticz.yml`) : retrait du script de résumé du YAML, ajout de `component-summary.json` à l'artefact, `retention-days`.

### Neutres
- **Complète** les [ADR 009](009-visibilite-tests-couverture-par-composant.md), [ADR 010](010-seuils-couverture-tydom-bridge-ratchet-jest.md) et [ADR 011](011-tests-dzvents-busted-luacov-fake-domoticz.md) **sans les remplacer** ; les renvois « Suite : ADR 012 » seront ajoutés dans ces ADR en phase de documentation du plan.
- Quality Gate SonarCloud partagée et seuils Jest (`coverageThreshold.global`) **inchangés**.
- `docs/ARCHITECTURE.md` : mise à jour éventuelle en phase de documentation, sans section dédiée par défaut.

---

## Mise en œuvre

Voir le plan d'action [`docs/plans/015_tableau-de-bord-couverture.plan.md`](../plans/015_tableau-de-bord-couverture.plan.md).

- **Fichiers impactés** :
  - `.github/scripts/coverage/tydom-summary.js`, `.github/scripts/coverage/dashboard.js` (et leurs tests `node --test`) ;
  - `.github/workflows/coverage-dashboard.yml` (nouveau), `.github/workflows/build-tydom.yml`, `.github/workflows/build-domoticz.yml` (`component-summary.json`, `retention-days`) ;
  - `domoticz/tests/tools/coverage_summary.lua` (statuts, tableau « Summary », mode JSON) et sa spec `domoticz/tests/spec/coverage_summary_spec.lua` ;
  - documentation : `README.md`, `tydom-bridge/README.md`, `domoticz/tests/README.md`, `.github/instructions/dev.instructions.md`, `.github/instructions/qa.instructions.md`, renvois dans les ADR 009, 010 et 011.
  - **Non modifiés** : `domoticz/scripts/dzVents/`, `tydom-bridge/app.js`, `tydom-bridge/jest.config.js` (lu, non modifié), configuration SonarCloud ; **aucun fichier ajouté sous `tydom-bridge/`**.
- **Tâches de suivi** :
  - 🔵 DEVon — format JSON v1 et résumés enrichis (statuts, tableau « Summary », Total), `conclusion` et âge des données, script `dashboard.js`, workflow `coverage-dashboard.yml` (permissions, filtre `workflow_run`, essai à blanc, `concurrency`), `retention-days` 90/14, badges shields.io statiques (libellé, valeur et couleur correctement encodés dans l'URL) ;
  - 🟢 QALvin — tests sur fichiers d'exemple sans réseau (nominal, fichier absent, test en échec, noms de fichiers contenant `|`, `<`, `` ` ``, JSON non conforme), comparaison chiffrée entre les résumés et le tableau de bord pour un même sha, vérification qu'aucun `secrets.` ni injection de contenu d'artefact dans `${{ }}` n'existe dans le workflow, revue des `permissions` ;
  - 🟣 DOCly — documentation, renvois dans les ADR 009/010/011, section « Résultats constatés » de cet ADR à la clôture, index des plans.
- **Date d'effet** : après la clôture du plan 014 et le Gate #1 du plan 015.

---

## Références

- [ADR 009 — Visibilité des tests et de la couverture par composant](009-visibilite-tests-couverture-par-composant.md)
- [ADR 010 — Seuils de couverture bloquants pour `tydom-bridge` (ratchet Jest)](010-seuils-couverture-tydom-bridge-ratchet-jest.md)
- [ADR 011 — Tests des scripts dzVents : busted + luacov, faux `domoticz`, couverture sans seuil](011-tests-dzvents-busted-luacov-fake-domoticz.md)
- Plan d'Action associé : [`docs/plans/015_tableau-de-bord-couverture.plan.md`](../plans/015_tableau-de-bord-couverture.plan.md)
- [`.github/workflows/build-tydom.yml`](../../.github/workflows/build-tydom.yml), [`.github/workflows/build-domoticz.yml`](../../.github/workflows/build-domoticz.yml)
