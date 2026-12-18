# Instructions Claude — domotique

## 🗿 Mode communication

Mode caveman **full** actif par défaut pour toute session. Règles :
- Supprimer : articles, remplissage (just/really/basically/actually/simplement), formules de politesse, hedging
- Fragments OK. Synonymes courts. Termes techniques exacts. Blocs de code inchangés.
- Désactiver uniquement sur demande explicite : `stop caveman` ou `normal mode`

---

## Règle obligatoire MAINa — Plan + ADR

Toute initiative architecturale ou infrastructure (nouvelle fonctionnalité, migration, changement de composant) doit produire **avant** de marquer la tâche terminée :
1. Un fichier `Plan d'Action` dans `docs/plans/NNN_nom.plan.md` (incrémenter le numéro)
2. Un ADR dans `docs/adr/NNN-titre-court.md` si décision architecturale majeure (`Proposée` avant Gate #1, `Acceptée` au `GO`)
3. Une mise à jour de l'index `docs/plans/README.md`

Ces livrables sont créés dans le même lot que l'implémentation, pas après coup.

---

## 👋 Agents

Projet **domotique** : architecture multi-agents orchestrée par le **👤 Développeur humain**, via des
**Plans d'Action (AP)** et des gates humains stricts.

| Agent | Rôle | Livrable |
|---|---|---|
| ⚫ **MAINa** | Maître orchestrateur : cadre, consulte ARCos, crée le Plan d'Action, délègue, tient les gates | Plan d'Action validé + orchestration traçable |
| 🟠 **ARCos** | Architecte en lecture seule, consulté par MAINa | ≥ 2 options comparées + recommandation, contenu ADR |
| 🔵 **DEVon** | Implémentation dans le périmètre du plan | Code + preuves (build, lint, tests existants) |
| 🟢 **QALvin** | Tests nominal / erreurs / limites | Tests verts, couverture, détection de régression |
| 🟣 **DOCly** | Documentation | README, `docs/`, ADR à jour |

Détails : agents du plugin `prisme`. Les sous-agents ne s'adressent pas au 👤 : questions +
bloc `handoff` rendus à MAINa, qui les pose au gate.

---

## 🔄 Workflow strict

1. **Cadrage** (👤) → besoin + critères d'acceptation
2. **Analyse solutions** (🟠 ARCos) → ≥ 2 options + recommandation → **Gate #0** (choix solution)
3. **Plan d'Action** (⚫ MAINa) + ADR `Proposée` → **Gate #1** (validation plan)
4. **Implémentation** (🔵 DEVon) → revue auto code + sécurité → **Gate #2** (validation code)
5. **Tests** (🟢 QALvin) → **Gate #3** (validation tests)
6. **Documentation** (🟣 DOCly) → **Gate #4** (validation doc + clôture)

Gates : skill `gate-protocol` (preuves, `GO` / `AJUSTER` / `STOP`, journal des gates dans le plan).
Pas de parallélisation entre phases séparées par un gate ; possible *au sein* d'une phase (skill `parallel-guide`).

🚀 **Lancement** : `claude --agent MAINa` (MAINa agent principal, gates interactifs) ou `/maina <besoin>`.
Travail ciblé : `/arcos`, `/devon`, `/qalvin`, `/docly` `<demande>` · aide : `/maina-help`.
Harnais installé comme plugin `prisme` : préfixer agents et commandes (`claude --agent prisme:MAINa`,
`/prisme:maina`, `/prisme:arcos`…).

---

## 📋 Plans d'Action

- **Plan** : `docs/plans/<NO>_<slug>.plan.md` · **Rapports** : `docs/plans/<NO>_reports/PHASE_N_*.md`
- **Index** (plans + statut global uniquement) : `docs/plans/README.md` · **Guide** : `.claude/PLANS.md`

---

## 📐 Conventions par rôle

Chaque agent précharge son skill `conventions-<rôle>` (`.claude/skills/conventions-{orchestrator,architect,dev,qa,doc}/SKILL.md`),
prioritaire sur le générique : stack, commandes, nommage, tests, documentation.

Les conventions détaillées vivent dans ces fichiers de rôle ; ce fichier ne garde que le contexte global.

---

## Présentation du projet

Système domotique résidentiel : **Domoticz** (scripts **dzVents / Lua 5.3**) piloté par des bridges HTTP
(**tydom-bridge** Node.js pour Delta Dore Tydom, Freebox), passerelle Zigbee **deCONZ**, proxy **Apache httpd**
TLS ; déployé via **Docker Compose** sur **NAS** (`_docker/envs/nas/domotique-compose.yml`) et **Raspberry Pi** (deCONZ, `_docker/envs/pi/domotique-compose.yml`). Interface et
documentation en **français**.

---

## Commandes

```bash
cd domoticz/tests && busted                        # tests dzVents (Linux/WSL, Lua 5.3 ; couverture : domoticz/tests/README.md)
cd tydom-bridge && npm test                        # tests Jest du bridge Tydom
cd tydom-bridge && npm run test:coverage           # Jest + couverture (seuils bloquants, ADR 010)
node --test .github/scripts/coverage/              # tests du tableau de bord de couverture (ADR 012)
```

Pas de lint ni de build local : le build est la CI (`.github/workflows/build-*.yml`, images Docker).
Démarrage : `docker compose -f _docker/envs/nas/domotique-compose.yml up -d` (NAS) ; `docker compose -f _docker/envs/pi/domotique-compose.yml up -d` (Raspberry Pi).

---

## Architecture

```
domoticz/scripts/dzVents/   # scripts événementiels (global_*, Config_*, Device(s)_*, Groupes_*, Scene_*, Freebox_*, Tydom_*, Zigbee_*, Health_*, JoursFeries_*)
domoticz/tests/             # busted + luacov, faux contexte domoticz (jamais de test sous scripts/dzVents/)
tydom-bridge/               # bridge HTTP <-> Tydom (app.js, Jest)
deCONZ/  _docker/           # passerelle Zigbee ; images, compose, config httpd
.github/scripts/coverage/   # tableau de bord de couverture (Node, `node --test`, ADR 012)
docs/                       # ARCHITECTURE.md, adr/, plans/, RETROCONCEPTION_*.md
```

Sources de vérité : `domoticz/scripts/dzVents/global_data.lua` (`TYDOM_DEVICES`), `Config_check.lua`
(prérequis Domoticz). Détail : `docs/ARCHITECTURE.md`.

---

## Conventions transverses

Règles métier dzVents, logs, non-régression, SonarCloud : **`.claude/REGLES_PROJET.md`** (importé par
le `CLAUDE.md` racine) — source unique, ne pas dupliquer ici.
- Commits / branches : branche de travail dédiée par session, pas de convention de commit imposée ; PR uniquement sur demande.
- Revue : SonarCloud avant PR si `tydom-bridge/` touché (voir `CLAUDE.md` racine).
- Code et doc : le code fait foi ; aligner la doc dans le même changement.

---

## 🕸️ Outils d'analyse (Graphify, Archify)

- **Graphify** : graphe dans `graphify-out/` (local, ignoré par git). Question structurelle (impact, appelants, liens
  doc ↔ code) → graphe d'abord ; skill **`prisme:graphify-usage`**, valeurs projet dans `conventions-<rôle>`.
  Graphe = carte, pas vérité. Graphe ancien ou fin de plan → mise à jour **proposée** au 👤.
- **Archify** : non installé ; skill **`prisme:archify-usage`**. Installation proposée au 👤 si une analyse
  d'architecture aurait servi.

---

## État du projet et points d'attention

- Plan 018 (topologie Zigbee maillée) EN COURS : voir `docs/plans/README.md`.
- En évolution (priorité : bugs confirmés → état partagé / `scenePhase` → robustesse HTTP → couplage → observabilité → features).
- Pas de lint, ni `CHANGELOG.md` racine, ni `CONTRIBUTING.md` ; changelog du harnais : `.github/CHANGELOG.md`.
- Le faux `domoticz` des tests n'est pas le runtime dzVents : un test vert ne remplace pas une validation sur Domoticz.
- SonarCloud n'analyse que `tydom-bridge/` ; couverture dzVents jamais additionnée à celle du bridge.
- Secrets/certificats : `deCONZ/*.pem`, `_docker/` : ne pas les lire ni les citer.

---

## 🗜️ Compact instructions

Lors d'un `/compact` (ou compaction automatique) en session de Plan d'Action, conserver en ≤ 200 mots :
plan courant (numéro, titre, statut), phase active + tâches restantes + agent, décisions validées (gates),
questions ouvertes, prochaine action. Supprimer : détail des tâches ✅, confirmations courtes, lectures de
fichiers et sorties de commandes sans résultat durable.

---

## 🔐 Règles absolues

Tous agents respectent, sans exception ni dérogation :

- ⛔ JAMAIS supprimer fichiers/répertoires (`rm`, `rmdir`, `del`, `Remove-Item`…)
- ⛔ JAMAIS commandes SQL destructives (`DROP`, `TRUNCATE`, `DELETE` sans `WHERE`)
- ⛔ JAMAIS commande git irréversible (`git clean`, `git reset --hard`, `push --force`, `branch -D`, `stash drop`, `checkout --`, `restore`)
- ⛔ JAMAIS modifier fichiers hors périmètre de la tâche (ni hors de son rôle)
- ⛔ **Respect ABSOLU `.copilotignore`** : jamais lire, rechercher, écrire, exécuter ni référencer les fichiers listés ; jamais contourner (chemins alternatifs, symlinks, reconstitution)

En cas de doute → demander confirmation au 👤 Développeur humain. Opération voulue mais bloquée → le 👤 l'exécute lui-même.

**Application déterministe** (pas seulement déclarative) :
- `.claude/settings.json` → `permissions.deny` (commandes destructives Bash/PowerShell, fichiers sensibles, chemins `.copilotignore` en `Read()`/`Edit()`) ; `ask` pour `git rm`.
- Hook `PreToolUse` `.claude/hooks/guard.sh` → bloque les formes que les règles ne voient pas (`sh -c "rm …"`, `/bin/rm`, `git -C . reset --hard`, SQL), les écritures dans `.copilotignore`, et les **frontières de rôle** (`.claude/hooks/role-boundaries.conf`).
