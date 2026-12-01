# Phase 3 : Documentation

**Plan :** `docs/plans/015_tableau-de-bord-couverture.plan.md`
**Responsable Agent :** 🟣 DOCly
**Date Début :** 2026-12-01
**Date Fin :** 2026-12-01
**Statut :** ✅ COMPLÉTÉE — validation 👤 en attente (Gate #4)

Entrées lues : rapports PHASE_1 et PHASE_2, ADR 012 (statut `Acceptée`, inchangé), journal des gates (Gate #3 = GO). Aucun code, test ni workflow modifié.

---

## 📝 Tâches

### T3.1 - Documenter le tableau de bord

**Statut :** ✅ COMPLÉTÉE

| Fichier | Changement |
|---|---|
| `README.md` | Nouvelle section « Tableau de bord de couverture » (badge de statut et lien vers le workflow `coverage-dashboard.yml`, déclencheurs dont l'essai à blanc, lecture du tableau, paliers, badge statique, âge ⚠️ > 7 j, « indisponible », artefact `coverage-dashboard`, mention **« pas de couverture globale »**, limites, format v1 et scripts) ; rétention des artefacts `dzvents-coverage` / `tydom-bridge-coverage` corrigée (90 j `master` / 14 j ailleurs, contiennent `component-summary.json`) ; renvois ADR 012 |
| `tydom-bridge/README.md` § Couverture | Contenu du résumé CI (tableau par fichier, Total, statuts, métriques avec seuils et marge), rétention 90 / 14 j, `component-summary.json`, script `.github/scripts/coverage/tydom-summary.js` hors `tydom-bridge/` (raison : `sonar.sources=.`), lien vers le tableau de bord |
| `domoticz/tests/README.md` | ADR 012 / plan 015 en tête ; commande `--json` (code 2 sans chemin, code 0 si rapport absent) ; structure : `coverage_summary_spec.lua` (63 tests) et `fixtures/coverage_summary/` (`report.*.txt`, `.gitignore` ignore `luacov.*.out`), `tools/` hors périmètre luacov ; § 7 artefact (90 / 14 j) ; § 8 « Lire le tableau du résumé » (colonnes, tri, Total, paliers, badge statique) et « component-summary.json v1 et tableau de bord » ; chiffres du plan 015 (349 tests, 820 / 1450, 56,55 %, 32 fichiers) |

Choix : la section tableau de bord est dans le `README.md` racine (point d'entrée), les deux autres README y renvoient. Paliers formulés comme dans l'implémentation (🟡 50–79.99 %, 🟠 >0–49.99 %).

### T3.2 - Mettre à jour les consignes

**Statut :** ✅ COMPLÉTÉE

- `.github/instructions/qa.instructions.md` : résumé dzVents enrichi, `--json`, spec et fixtures `report.*.txt`, Summary inchangé avec `tools/` hors périmètre ; bloc « Tableau de bord de couverture (ADR 012) » (format `component-summary.json` v1, paliers, âge, « indisponible », scripts sous `.github/scripts/coverage/` jamais sous `tydom-bridge/`, commande `node --test .github/scripts/coverage/`, premier `workflow_run` après fusion) ; sorties CI tydom-bridge mises à jour.
- `.github/instructions/dev.instructions.md` : format v1 (schéma en tête de `dashboard.js`, deux producteurs), scripts hors `tydom-bridge/` (SonarCloud), `node --test .github/scripts/coverage/`, sécurité (artefacts non fiables, 0 secret, permissions minimales), tests de ces scripts = rôle 🟢 QALvin.

Cohérence avec la CI établie à partir des faits validés (rapports Phase 1 et 2) ; les workflows n'ont pas été modifiés.

### T3.3 - ADR, plan et index

**Statut :** ✅ COMPLÉTÉE

- `docs/adr/012-…md` : nouvelle section « Résultats constatés » (livraison, précision des paliers, preuves chiffrées, limites, **« À constater après fusion »**) ; statut **Acceptée** conservé ; « Neutres » mis à jour (renvois faits, `ARCHITECTURE.md` non modifié).
- `docs/adr/009-…md` : `Suite` complétée avec l'ADR 012.
- `docs/adr/011-…md` : ligne `Suite : ADR 012` ajoutée ; les trois mentions « futur ADR 012 (non créé) » / « prévu au plan 015 » remplacées par un lien vers l'ADR 012.
- `docs/plans/015_…plan.md` : T3.1 à T3.3 ✅, Phase 3 « ✅ Complété — Gate #4 en attente ». **Statut global du plan et `docs/plans/README.md` non modifiés** (⚫ MAINa au Gate #4).
- `docs/ARCHITECTURE.md` : examiné ; aucune section CI/tests (sections 1 à 8 : réseau, couches dzVents, orchestration, état, intégrations, supervision, bus d'événements, nommage) → **rien ajouté** (consigne : ne rien créer).

---

## 🧪 Vérifications (preuves)

| Contrôle | Méthode | Résultat |
|---|---|---|
| Liens relatifs et ancres des 10 fichiers modifiés (README racine, `tydom-bridge/README.md`, `domoticz/tests/README.md`, `qa` / `dev.instructions.md`, ADR 009 / 011 / 012, plan, rapport) | script PowerShell : extraction `](…)`, existence de la cible, présence de l'ancre `#…` dans les titres | **96 liens vérifiés, 0 cible manquante, 0 ancre introuvable** |
| Liens externes ajoutés | relecture : `https://github.com/vzwingma/domotique/actions/workflows/coverage-dashboard.yml` et `…/badge.svg?branch=master` | conformes aux URL demandées (non requêtées) |
| Commandes documentées | relecture vs rapports Phase 1 / 2 | `lua5.3 tools/coverage_summary.lua --json coverage/component-summary.json` (CI), `node --test .github/scripts/coverage/` (127 / 127 en Phase 2) ; non relancées en Phase 3 |
| Fichiers hors périmètre | `git diff --stat` avant commit | aucun code, test, workflow ni `jest.config.js` modifié |

---

## ⏳ À constater après fusion (non constaté)

Le **premier déclenchement réel par `workflow_run`** n'a lieu qu'après la fusion de la PR #251 sur `master` (fusion par 👤). Il **n'est pas constaté** à la date de ce rapport. À vérifier ensuite : run « Coverage Dashboard » déclenché par `workflow_run` après un build sur `master`, colonne `master` au format v1 (plus de « indisponible »), chiffres identiques aux résumés des builds du même sha. Cette preuve sera ajoutée ici et dans la section « Résultats constatés » de l'ADR 012.

---

## 📊 Synthèse de Phase

**Tâches complétées :** 3/3
**Critères de réussite :** liens vérifiés ✅ ; mention « pas de couverture globale » ✅ (README racine, README tests, consignes) ; ADR 012 avec résultats constatés ✅ (premier `workflow_run` consigné « à constater après fusion »)
**Bloqueurs :** Aucun
**Risques :**
- Premier `workflow_run` réel non encore constaté (dépend de la fusion) ; le rendu du badge de statut du README (`?branch=master`) dépend aussi d'un run sur `master`, à constater après fusion.
- L'ADR 012 (Mise en œuvre) cite un renvoi aussi dans l'ADR 010 ; la consigne de phase ne visait que les ADR 009 et 011 : ADR 010 non modifié.
- La Décision de l'ADR 012 parle de paliers « 50–79 % » et « 1–49 % » (non modifiée ; précisé dans « Résultats constatés »).
**❓ Questions pour 👤 :**
- Ajouter aussi un renvoi « Suite : ADR 012 » dans l'ADR 010 ? Par défaut : non, hors consigne.
- Épinglage des actions par hash (zizmor `unpinned-uses`) : hors périmètre, par défaut non (cf. Phase 2).
**Prochaine phase :** Clôture après validation 👤 (Gate #4) : statut global du plan et index `docs/plans/README.md` à passer à terminé par ⚫ MAINa.