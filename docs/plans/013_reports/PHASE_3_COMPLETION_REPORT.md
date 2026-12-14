# Phase 3 : Documentation

**Plan :** `docs/plans/013_couverture-seuils-tydom-bridge.plan.md`
**Responsable Agent :** 🟣 DOCly (T3.1, T3.2)
**Date Début :** 2026-12-01
**Date Fin :** 2026-12-01
**Statut :** ✅ COMPLÉTÉE — Gate #4 ✅ GO (2026-12-01)

---

## 📝 Tâches

### T3.1 - Mettre à jour la documentation

**Agent :** 🟣 DOCly
**Statut :** ✅ DONE

**Fichiers modifiés :**

| Fichier | Changement |
|---|---|
| `README.md` (sous-section « Tests et couverture ») | Remplacement de « aucun seuil bloquant » par : seuils Jest (lignes 93, instructions 93, branches 93, fonctions 84), application par `test:coverage` seulement, effet CI (job `test` en échec → ni Sonar, ni build, ni `latest` ; résumé et artefact publiés malgré tout), règle de cliquet, Jest = référence / Sonar informatif. Renvoi vers `tydom-bridge/README.md#couverture` pour le détail ; ADR 010 ajouté à côté de l'ADR 009. |
| `tydom-bridge/README.md` (section « Couverture ») | Section détaillée : tableau seuils / mesures, comportement CI, référence Jest vs Sonar informatif (Quality Gate « Budget-Quality Gate » partagée, non modifiée), règle de cliquet avec procédure de **relèvement** et de **dérogation** (justification dans la PR), marge d'un élément sur fonctions et branches, non-couverts acceptés (bootstrap `require.main === module`, `webServer.close`, `.catch` de `/reconnect`), liens ADR 009 et 010. |
| `.claude/skills/conventions-dev/SKILL.md` (ligne « Les tests Jest du bridge… ») | « aucun seuil bloquant… sans `coverageThreshold` » remplacé par les seuils, le cliquet, l'obligation de tester toute nouvelle fonction/branche, Jest = référence, renvoi au README du bridge. |
| `.claude/skills/conventions-qa/SKILL.md` (ligne « Bridge Tydom ») | « Aucun seuil bloquant… ≥ 80 % indicatif » remplacé par les seuils, le cliquet, la dérogation, la référence Jest, les non-couverts acceptés et la marge. |

**Résultats (preuves) :**
- Recherche `aucun seuil` (insensible à la casse) dans `README.md`, `tydom-bridge/README.md`, `.claude/skills/conventions-*/SKILL.md` : aucune occurrence restante.
- Seuils recopiés depuis `tydom-bridge/jest.config.js` (lu) : `{ lines: 93, statements: 93, branches: 93, functions: 84 }`. Mesures reprises des faits validés (Rapport Phase 2) : 95,13 % instructions, 95,12 % branches, 86,2 % fonctions (25/29), 95,45 % lignes ; Sonar branche 95,4 %.
- Périmètre `app.js` uniquement rappelé ; aucune couverture dzVents annoncée (les scripts Lua restent « ni testés ni mesurés »).
- **Liens relatifs vérifiés** (`Test-Path` sur chaque cible, résolue depuis le dossier du fichier source) : `README.md` → `tydom-bridge/jest.config.js`, `tydom-bridge/README.md`, ADR 009, ADR 010, `.github/workflows/build-tydom.yml` ; `tydom-bridge/README.md` → `jest.config.js`, ADR 009, ADR 010, `../.github/workflows/build-tydom.yml` ; tous `True`. Ancre `#couverture` : titre `### Couverture` présent dans `tydom-bridge/README.md` (ligne 135).
- Les ancres internes d'ADR (`#résultats-constatés`) n'ont pas été testées dans un rendu GitHub ; vérification par lecture du titre uniquement.

### T3.2 - Clôturer ADR et plan

**Agent :** 🟣 DOCly
**Statut :** ✅ DONE

**Fichiers modifiés :**

| Fichier | Changement |
|---|---|
| `docs/adr/009-visibilite-tests-couverture-par-composant.md` | Ligne `**Suite :** ADR 010` ajoutée sous l'en-tête ; statut **inchangé** (`Acceptée`). |
| `docs/adr/010-seuils-couverture-tydom-bridge-ratchet-jest.md` | Statut inchangé (`Acceptée (Gate #1, 2026-12-01)`). Nouvelle section **« Résultats constatés »** (tableau base de départ / mesure / règle / seuil retenu, Sonar 95,4 %, blocage vérifié, non-couverts acceptés, marge). Bullet « Valeurs provisoires » de la Décision et tâche de suivi QALvin mis à jour : branches **93 au lieu de 90** (valeur provisoire), après mesure réelle de 95,12 %. |
| `docs/plans/013_couverture-seuils-tydom-bridge.plan.md` | Phase 3 : `⏳ Planifié` → `✅ Complété` ; statut global : `✅ Complété — clôture formelle soumise au Gate #4 (⏳ en attente)`. **Journal des gates non modifié** (Gate #4 reste `⏳ En attente`). |
| `docs/plans/README.md` | 013 retiré de « Plans planifiés / en cours » et ajouté à « Plans complétés » avec **COMPLÉTÉ** (index synthétique, sans détail de phase). |

**Résultats (preuves) :**
- `git status --short` : 8 fichiers modifiés, tous de documentation (voir « Hygiène »).
- Statuts cohérents : ADR 009 `Acceptée`, ADR 010 `Acceptée`, plan et index « Complété ».
- Liens ajoutés ADR 009 → ADR 010, ADR 010 → ADR 009, plan 013, workflow ; `docs/plans/README.md` → plan 013 : tous résolus (`Test-Path` → `True`).

Écart à signaler : l'index porte « COMPLÉTÉ » alors que le Gate #4 est en attente ; c'est le libellé demandé, la clôture formelle restant soumise à 👤 (mention portée dans le plan).

---

## 📊 Synthèse de Phase

**Tâches complétées :** 2/2 (T3.1, T3.2 🟣 DOCly)
**Tests :** non exécutés dans cette phase (documentation uniquement) ; état de référence : 64/64 verts (2 suites), Phase 2.
**Couverture Jest (`app.js`) citée :** 95,13 % instructions · 95,12 % branches · 86,2 % fonctions · 95,45 % lignes ; seuils 93 / 93 / 84 / 93 (instructions / branches / fonctions / lignes).
**Critères de réussite :**
- ✅ Seuils, règle de relèvement et procédure de dérogation documentés (`tydom-bridge/README.md`, résumés dans `README.md` et instructions DEVon / QALvin).
- ✅ Lignes non couvertes acceptées (bootstrap, `webServer.close`, `.catch` inatteignable) expliquées dans `tydom-bridge/README.md` et l'ADR 010.
- ✅ ADR 010 `Acceptée` avec résultats constatés, renvoi depuis l'ADR 009, plan et index synchronisés.

**Hygiène :** modifications limitées à la documentation ; ni code, ni tests, ni workflow, ni `jest.config.js` touchés ; journal des gates inchangé ; `docs/ARCHITECTURE.md` non modifié (ne décrit ni Jest ni SonarCloud, cf. ADR 010) ; branche `test/tydom-coverage-phase1` inchangée ; rien commité ni poussé. Le plan 013 portait déjà une modification non commitée (journal des gates, Gate #3) avant cette phase ; elle est conservée.
**Bloqueurs :** Aucun
**❓ Questions pour 👤 (Gate #4) :**
1. Valider la clôture formelle du plan 013 (statut global déjà « Complété » dans l'index et le plan, Gate #4 en attente).

**Prochaine étape :** Gate #4 (👤), puis commit/PR par 👤 ; en PR, toute baisse future de seuil doit être justifiée.
