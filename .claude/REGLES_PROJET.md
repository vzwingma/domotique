# Règles du projet domotique

Ces règles s'appliquent en priorité dans domoticz/scripts/dzVents. Le dépôt automatise un système résidentiel via Domoticz/dzVents, bridges HTTP Tydom et Freebox, deCONZ et Docker Compose.

## Mode de communication

Mode caveman full actif par defaut. Desactiver uniquement sur demande explicite (`stop caveman` ou `normal mode`).

## Agents et orchestration

Le workflow multi-agents est orchestre par MAINa et comporte des gates humains obligatoires :
- ARCos : analyse architecturale en lecture seule, au moins deux options et recommandation
- DEVon : implementation dans le scope valide
- QALvin : tests et verification qualite
- DOCly : documentation apres validation des tests, sauf redaction ADR autorisee entre Gate #0 et #1
- MAINa : cadrage, plan persistant, delegations et gates #0 a #4

Specificites projet par role : skills `.claude/skills/conventions-{orchestrator,architect,dev,qa,doc}/SKILL.md`.

Les sous-agents ne s'adressent pas directement a l'humain : ils rendent un bloc `handoff` a MAINa, qui presente preuves, questions et risques au gate.

### Regle obligatoire MAINa — plan + ADR

Toute initiative architecturale ou infrastructure (nouvelle fonctionnalite, migration, changement de composant) doit produire **avant** de marquer la tache terminee :
1. Un fichier `Plan d'Action` dans `docs/plans/NNN_nom.plan.md` (incrementer le numero)
2. Un ADR dans `docs/adr/NNN-titre-court.md` si decision architecturale majeure
3. Une mise a jour de l'index `docs/plans/README.md`

Ces livrables sont crees dans le meme lot que l'implementation, pas apres coup.
Les gates suivent `le skill `gate-protocol` du plugin vzw-agents`; ne jamais passer a la phase suivante sans decision explicite `GO`.

## Sources de verite

- Lire docs/RETROCONCEPTION_dzVents.md avant toute evolution de comportement.
- Lire docs/plans/archive/PLAN_ACTIONS_dzVents.md avant toute proposition de refactoring/roadmap.
- Lire domoticz/scripts/dzVents/global_data.lua avant toute modification dzVents.
- TYDOM_DEVICES dans global_data.lua est l'unique source de verite des IDs Tydom.
- Config_check.lua est la liste de prerequis Domoticz (devices, groupes, scenes, variables).
- En cas d'ecart doc/code, le code fait foi puis la documentation est alignee dans le meme changement.

## Etat documentaire du depot

- Lire `docs/adr/` pour connaitre les ADRs existants (ADR-TEMPLATE.md + ADRs numerotes).
- Lire `docs/plans/README.md` pour connaitre les plans d'action et leur statut global.
- Les references BEST_PRACTICES.md, CODING_STANDARDS.md, CONTRIBUTING.md, CHANGELOG.md et configuration ESLint ne sont pas presentes au niveau du repo (hors dependances node_modules).
- En cas d'ecart doc/code, corriger la doc dans le meme changement que le code.

## Architecture dzVents

Traiter dzVents comme un systeme evenementiel:
- global_*: constantes, helpers, wrappers HTTP, etat partage
- Device_* et Devices_*: logique metier reactant aux evenements
- Groupes_*: synchronisation groupe -> items et items -> groupe
- Scene_*: orchestration des phases quotidiennes
- Freebox_* et Tydom_*: integrations externes et callbacks HTTP

Regles de coherence:
- scenePhase doit etre maintenue via l'evenement custom Scene Phase.
- La restauration au boot est geree par Device_Label_Scene_Phase.lua.
- Preserver la propagation uuid et la correlaton des logs de bout en bout.

Les plans et rapports sont dans `docs/plans/`; le guide reste `.claude/PLANS.md`. Modeles : `docs/ARCHITECTURE.template.md` et `docs/adr/ADR-TEMPLATE.md`.

## Priorites de travail

Jusqu'a stabilisation:
1. corriger les bugs confirmes
2. securiser l'etat partage et scenePhase
3. renforcer la robustesse des integrations HTTP
4. reduire le couplage hard-code
5. ameliorer observabilite et duplication
6. ajouter de nouvelles fonctionnalites ensuite

## Non-regression dzVents

### DEV-1
- Tydom_heat_getTemp.lua: utiliser nil, jamais null.
- global_data.lua: declarer les variables temporaires en local.
- Device_Mode_Domicile.lua: mettre a jour previousMode en fin de traitement.
- Device_Presence_Domicile.lua: stocker/comparer une valeur simple (levelName), pas un objet device.
- Scene_4_Nuit_2.lua: ne jamais ecrire globalData.scenePhase directement, emettre Scene Phase.

### DEV-2 (boot scenePhase)
- Device_Label_Scene_Phase.lua doit ecouter system start et Scene Phase.
- Toute nouvelle phase Scene_* doit etre ajoutee dans validPhases.
- Fallback Inconnue est intentionnel et doit etre tolere par tous les consommateurs.
- getMomentJournee retourne nil quand scenePhase == Inconnue.
- Toujours logger les valeurs potentiellement nil via tostring().

### DEV-4 (Tydom + prerequis)
- Interdiction de hard-coder deviceId/endpointId Tydom.
- Utiliser getTydomHeatURI(domoticz) pour les scripts Tydom_heat_*.
- En cas de remplacement materiel, modifier TYDOM_DEVICES uniquement.
- Toute nouvelle dependance Domoticz critique doit etre ajoutee a Config_check.lua.

### DEV-5 (groupes + health check)
- Tout realignement groupe <- items passe par verifyGroupeFromItem(groupe, items, uuid, domoticz).
- Mettre a jour les appels dans Groupes_Volets.lua, Tydom_volets_setPosition.lua, Devices_Lampes_Groupe.lua si la hierarchie change.
- Health_check_dzVents.lua (08:00) controle 6 indicateurs:
  - scenePhase exploitable
  - device Phase recemment mis a jour (< 25h)
  - Freebox recente (< 10 min)
  - Tydom Temperature recente (< 90 min)
  - globalData.joursFeries non vide (emet JoursFeries Refresh si vide)
  - plugin Linky (devices dont le nom commence par 'Linky') : aucun device = anomalie ; lastUpdate > 36h = plugin inactif ; sinon timedOut (plugin : aucune donnee Enedis > 1,5 j) = anomalie ; messages avec idx uniquement (jamais le nom/ID/PRM)
- Config_check.lua exige au moins un device dont le nom commence par 'Linky' (prerequis "Linky*")
- Zigbee_health.lua (13:50 + customEvent `Zigbee Health Refresh`) supervise deCONZ separement : variables utilisateur `deconz_host` et `deconz_apikey`, cle API jamais journalisee

## Conventions de logs

Dans tous les scripts dzVents:
- marker au format [Domaine]
- message au format [uuid] message
- LOG_DEBUG pour details techniques
- LOG_INFO pour nominal et realignements
- LOG_ERROR pour anomalies
- tostring() obligatoire pour toute variable pouvant etre nil

## Regles d'edition dzVents

- Faire des changements chirurgicaux, flux par flux.
- Avant d'editer un script: identifier triggers, evenements emis, donnees lues, effets de bord Domoticz/Freebox/Tydom.
- Conserver les noms d'evenements existants sauf migration explicite.
- Ne pas renommer devices/groupes/scenes/variables Domoticz sans plan de migration valide.
- Ne pas casser la tracabilite uuid.

### Syntaxe timer dzVents (regles critiques)

Formats valides pour le champ `timer` :
- `'at HH:MM'` — quotidien a l'heure donnee
- `'at HH:MM on weekdays'` / `'at HH:MM on weekends'`
- `'at HH:MM on mon,tue,wed,thu,fri'`

Formats INVALIDES (causent un crash au chargement du module) :
- `'at HH:MM on N/M'` — la notation date N/M (ex: 1/1 pour 1er janvier) n'est PAS supportee
- `'at HH:MM on N'` (N = jour du mois) — syntaxe incertaine, a eviter

Pour un declenchement le 1er de chaque mois ou le 1er janvier : utiliser `'at HH:MM'` (quotidien) et filtrer dans execute() :
```lua
if item.isTimer and domoticz.time.day ~= 1 then return end
```

## Regles par domaine

### Scenes
- Garder la coherence avec Device_Label_Scene_Phase.lua.
- Verifier impacts chauffage, lumieres, volets, presence.
- Tolerer explicitement l'etat Inconnue.

### Presence
- Revalider la chaine Freebox_LAN_statuts -> Devices_Telephones -> Device_Presence_Domicile -> consommateurs.

### Tydom
- Distinguer ecriture et reconciliation.
- Eviter les incoherences entre etat Domoticz et etat reel Tydom.
- Utiliser domoticz.helpers.TYDOM_DEVICES + helpers de mapping dedies.

### Freebox
- Preserver la sequence d'authentification.
- Traiter la construction de commandes shell comme sensible.

### Groupes
- Verifier les deux sens (groupe -> items et items -> groupe).
- Preserver les realignements silencieux.

## Validation attendue

Pour toute modification dzVents, verifier au minimum:
- suite de tests dzVents verte : depuis `domoticz/tests/` (Linux / WSL), `busted` (detail et couverture : `domoticz/tests/README.md`, ADR 011) ; CI = job `test-dzvents`, bloquant pour la publication de l'image Domoticz
- comportement direct du script
- flux cross-scripts impacte
- coherence scenePhase
- qualite des logs (marker, uuid, niveau)
- coherence des realignements de groupes
- seuils/indicateurs Health_check_dzVents.lua si polling modifie
- documentation impactee : domoticz/README.md, docs/ARCHITECTURE.md, docs/scenarios.puml (diagramme d'activite des scenes), docs/adr/ si decision architecturale majeure

### Tests dzVents

- Suite busted + luacov (Lua 5.3) dans `domoticz/tests/` ; **aucun fichier de test sous `domoticz/scripts/dzVents/`** (Domoticz y charge tous les `*.lua`).
- Couverture en lignes uniquement, sans seuil, jamais additionnee a celle de `tydom-bridge` (SonarCloud = `tydom-bridge` uniquement).
- Le faux `domoticz` n'est pas le runtime dzVents : un test vert ne remplace pas la validation sur Domoticz.

### Qualite SonarCloud (avant PR)

- Perimetre : projet SonarCloud `tydom_bridge` (organisation `vzwingma-github`), sources `tydom-bridge/` uniquement (job `scan-sonar` de `build-tydom.yml`, lance aussi sur les PR). dzVents, `_docker/` et `.github/scripts/` ne sont pas analyses : ne pas annoncer de verification Sonar pour eux.
- Toute PR qui touche `tydom-bridge/` : une fois le job `scan-sonar` termine sur la PR, verifier via le **MCP SonarCloud** (outils SonarQube MCP, ex. `get_project_quality_gate_status`, `search_sonar_issues_in_projects`, avec `projectKey=tydom_bridge` et le numero de PR) :
  - Quality Gate de la PR = `OK` ;
  - aucune nouvelle issue ouverte (bug, vulnerabilite, code smell) ni hotspot non revu.
- Quality Gate KO ou nouvelle issue : corriger dans la PR, ou justifier explicitement dans la description de la PR. Ne jamais modifier la Quality Gate partagee ni marquer une issue « won't fix » / « false positive » sans accord explicite de l'utilisateur.
- MCP indisponible : repli sur l'API publique, sans jeton (`https://sonarcloud.io/api/qualitygates/project_status?projectKey=tydom_bridge&pullRequest=<n>` et `https://sonarcloud.io/api/issues/search?componentKeys=tydom_bridge&pullRequest=<n>&resolved=false`). Si aucune des deux n'est accessible, le dire : ne pas annoncer une verification non executee.
- Couverture : la reference bloquante reste Jest (`coverageThreshold`) ; la couverture SonarCloud est informative.

## Point faible ouvert

Quand vous touchez le script concerne, renforcer la resilience de global_HTTP_response.lua (au-dela de la journalisation simple).

## A eviter

- Ne pas refondre toute l'architecture en un seul changement.
- Ne pas melanger bugfix, nouvelle feature et refacto large sans justification explicite.
- Ne pas introduire de dependance externe sans necessite claire.
- Ne pas supposer qu'un ID ou nom hard-code peut changer sans audit des dependances.

---

## Architecture infrastructure (_docker/)

Le systeme est deploye via Docker Compose sur **NAS** (`_docker/envs/nas/domotique-compose.yml`) et **Raspberry Pi** (deCONZ, `_docker/envs/pi/domotique-compose.yml`).

| Composant | Hote | Image | Ports (hote → conteneur) | Role |
|---|---|---|---|---|
| `httpd-proxy` | NAS | `vzwingmadomatic/httpd` (Apache 2.4) | 8243, 8280 | Proxy frontal, point d'entree externe : 8243 (TLS) → `domoticz:443`, 8280 (HTTP) → `domoticz:8080` |
| `domoticz` | NAS | `vzwingmadomatic/domoticz` | 8080, 8043 → 443 | Moteur domotique central |
| `tydom-bridge` | NAS | `vzwingmadomatic/domoticz-tydom` | 9101 → 9001 | Bridge HTTP <-> protocole Tydom Delta Dore |
| `deconz` | Pi | `vzwingmadomatic/deconz` (deCONZ officiel + plugin REST `/topology`, ADR 015) | 9102, 9143, 5900 | Passerelle Zigbee |
| `portainer_agent` | Pi | `portainer/agent` | 9001 | Agent vers le Portainer du NAS (`_docker/envs/pi/portainer-compose.yml`) |

**Acces externe :** `https://domatique.freeboxos.fr:38243/` — NAT Freebox 38243→8243 (HTTPS).

**Certificat TLS :** auto-signe (CN/SAN `domatique.freeboxos.fr`), genere au premier demarrage par `_docker/build_httpd/httpd-cert-init.sh` et conserve sur le volume monte dans `/usr/local/apache2/conf/ssl_conf`. Let's Encrypt non actif (ADR 002, plan 004 suspendu : domaine personnel requis).

**Configuration :** `_docker/build_httpd/httpd.conf` est la source de verite de la config Apache. Le placeholder `__SERVER_NAME__` est substitue par le secret GitHub `SERVER_NAME` au build CI/CD.
