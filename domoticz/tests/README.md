# Tests des scripts dzVents

Socle de tests automatisés des scripts `domoticz/scripts/dzVents/*.lua` : **busted** (tests) et **luacov** (couverture, lignes uniquement) sous **Lua 5.3**, avec un **faux contexte `domoticz` écrit à la main**.

Décision : [ADR 011](../../docs/adr/011-tests-dzvents-busted-luacov-fake-domoticz.md) · plan d'action : [plan 014](../../docs/plans/014_socle-tests-dzvents.plan.md) · CI : job `test-dzvents` de [`build-domoticz.yml`](../../.github/workflows/build-domoticz.yml).

> **Règle absolue : aucun fichier de test sous `domoticz/scripts/dzVents/`.** Domoticz y charge tous les `*.lua` (l'image copie ce dossier, et le compose NAS le monte directement). Tout ce qui concerne les tests vit dans `domoticz/tests/`.

## 1. Prérequis

| Élément | Version | Remarque |
|---|---|---|
| Lua | **5.3** (`lua5.3`, `liblua5.3-dev`) | Version du runtime dzVents en production. `harness_spec.lua` échoue volontairement sous un autre `_VERSION` (garde-fou `_VERSION == 'Lua 5.3'`). |
| luarocks | celui de la distribution | Installation de busted et luacov. |
| busted | **2.3.0-1** | Épinglé dans `build-domoticz.yml` (`BUSTED_VERSION`, seul endroit). |
| luacov | **0.17.0-1** | Épinglé dans `build-domoticz.yml` (`LUACOV_VERSION`). |

Lancement local supporté : **Linux ou WSL** (Ubuntu). Pas d'image Docker dédiée aux tests, pas de support natif Windows (busted compile des modules C).

Installation (Debian/Ubuntu/WSL, sans droits root pour les rocks) :

```bash
sudo apt-get install -y lua5.3 liblua5.3-dev luarocks
luarocks --lua-version=5.3 --local install busted 2.3.0-1
luarocks --lua-version=5.3 --local install luacov 0.17.0-1
eval "$(luarocks --lua-version=5.3 path)"
export PATH="$HOME/.luarocks/bin:$PATH"
```

> Les valeurs de versions ci-dessus doivent rester alignées sur `BUSTED_VERSION` / `LUACOV_VERSION` du workflow : en cas d'écart, le workflow fait foi.

## 2. Lancer les tests

Toutes les commandes se lancent **depuis `domoticz/tests/`** (les chemins de `.busted` et `.luacov` y sont relatifs).

```bash
cd domoticz/tests

# Tests seuls (sortie TAP par défaut, voir .busted)
busted

# Un seul fichier de spec
busted spec/global_data_spec.lua

# Ordre aléatoire (détecte les dépendances entre tests)
busted --shuffle

# Tests + couverture + résumé (même séquence que la CI)
rm -rf coverage; mkdir -p coverage
busted --coverage -o TAP | tee coverage/tap.txt
luacov
lua5.3 tools/coverage_summary.lua
```

Sorties (dossier `coverage/`, ignoré par git) : `tap.txt` (TAP de busted), `luacov.stats.out` (statistiques brutes), `luacov.report.out` (rapport par fichier).

### Pièges

- **Sans dossier `coverage/`, `busted --coverage` n'écrit aucune statistique et ne signale aucune erreur.** Toujours faire `mkdir -p coverage` avant (le job CI le fait).
- **`luacov.stats.out` s'accumule d'un run à l'autre.** Supprimer `coverage/` (`rm -rf coverage; mkdir -p coverage`) avant chaque mesure, sinon le taux est faussé par des statistiques périmées.
- **`set -o pipefail` est indispensable avec `| tee`** : sans lui, le code de retour est celui de `tee` (0) et masque l'échec des tests. Avec `pipefail`, un test en échec donne un code 1.
- **Depuis Windows, ne pas passer une commande composée à `wsl` depuis PowerShell** : le quoting PowerShell → `wsl` fausse les codes de retour. Écrire un script `.sh` en **fins de ligne LF** et le lancer par `wsl -- bash script.sh`.
- **`git` : l'utiliser côté Windows, pas depuis WSL, sur ce dépôt** (les fins de ligne / `autocrlf` y font apparaître tous les fichiers comme modifiés).
- Les scripts dzVents peuvent être en **CRLF** : un `sed` approximatif sur une copie casse la syntaxe (voir § 6).

## 3. Structure

```
domoticz/tests/
├── .busted                      # racine spec/, motif _spec, lpath ./support/?.lua, sortie TAP
├── .luacov                      # périmètre : scripts/dzVents ; exclut support/, spec/, tools/
├── support/
│   ├── loader.lua               # chargement isolé d'un script (loadfile avec environnement dédié)
│   ├── fake_domoticz.lua        # faux contexte `domoticz` (contrat en tête de fichier)
│   └── spec_support.lua         # utilitaires partagés (uuid v4, validateur de timers, journaux, graine)
├── spec/
│   ├── harness_spec.lua                   # spec témoin du socle (Lua 5.3, loader, faux, pipeline)
│   ├── scripts_shape_spec.lua             # forme, timers et globales des 32 scripts (auto-découverte)
│   ├── global_data_spec.lua               # helpers de global_data.lua
│   ├── device_label_scene_phase_spec.lua  # restauration des phases, invariant DEV-2
│   ├── health_check_spec.lua              # 6 indicateurs de Health_check_dzVents.lua, bornes
│   ├── scene_nuit_spec.lua                # DEV-1 sur Scene_4_Nuit et Scene_4_Nuit_2
│   ├── jours_feries_spec.lua              # JoursFeries_API : timer le 1er du mois, refresh à la demande
│   ├── presence_domicile_spec.lua         # Device_Presence_Domicile : Absents / retour, device absent
│   └── fixtures/writes_global.lua         # script fixture (n'est pas une spec, jamais exécuté)
├── tools/coverage_summary.lua   # résumé Markdown (TAP + rapport luacov) pour la CI
└── coverage/                    # sorties (ignoré par git)
```

- **`loader.lua`** : `loader.load('nom_du_script')` charge `../scripts/dzVents/nom_du_script.lua` par `loadfile(path, 't', env)`. L'environnement fournit un `domoticz` limité aux constantes (`LOG_*`, `PRIORITY_*`, `NSS_*`, …), laisse lire les fonctions standard, et **trace toute globale écrite** par le script dans une table `writes` sans toucher à `_G` (détection des globales implicites). `loader.listScripts()` énumère les scripts présents.
- **Dossier des scripts** : `../scripts/dzVents`, surchargeable par la variable d'environnement **`DZVENTS_SCRIPTS_DIR`** (voir § 6).
- **Aucun accès réseau, aucune horloge réelle** : le faux fixe le temps, et les specs initialisent l'aléatoire (`support.seedRandom()`, graine fixe).

## 4. Contrat du faux `domoticz`

Le contrat complet est décrit **en tête de [`support/fake_domoticz.lua`](support/fake_domoticz.lua)** (source de vérité ; tout ajout au faux y est ajouté). Résumé :

| Élément | Comportement |
|---|---|
| Création | `local dz = fake.new{ devices, groups, scenes, variables, time, script, data, globalData }` ; le résultat est le `domoticz` passé à `execute(domoticz, item)`. |
| Contexte réel reproduit | `dz.helpers` = `global_data.helpers` (même table), `dz.globalData` et `dz.data` initialisés depuis les `initial` de `global_data.data` et de la section `data` du script. |
| Collections | `dz.devices('Nom')` renvoie l'objet, ou **`nil` si absent** ; un nombre cherche par `idx` ; `dz.devices()` donne une collection avec `forEach` (`filter`, `reduce`, `find` absents). Idem `groups`, `scenes`, `variables`. |
| Commandes | `setLevel`, `switchOn`, `switchOff`, `open`, `close`, `setState`, `updateText`, `updateSetPoint` sont **enregistrées** dans `dz.fake.calls.commands` et **ne modifient pas l'état du faux** (pas de simulation asynchrone) ; chaînables : `.silent()`, `.afterSec(n)`, `.checkFirst()`. |
| Enregistrements | `dz.fake.calls.emitEvent`, `openURL`, `executeShellCommand`, `notify`, `log`, `commands` ; `dz.fake.reset()` les vide. |
| Temps | `dz.time` fixe (2026-01-07 12:00, mercredi, `wday = 4`) ; `dz.fake.setTime{...}` ; `lastUpdate.minutesAgo` fixé via la spec du device (`minutesAgo`). |
| Déclencheurs | Fabriques : `fake.timer(...)`, `fake.systemEvent(...)`, `fake.customEvent(name, data)`, `fake.httpResponse{...}` ; un device, groupe ou scène ajouté par `dz.fake.addDevice/addGroup/addScene` sert de déclencheur d'appareil. |
| Pilotage | `dz.fake.addDevice(name, spec)`, `addGroup`, `addScene`, `setVariable(name, value)`, `setTime`, `reset`. |
| **Hors contrat** | `domoticz.utils`, `fromJSON` / `toJSON`, historique de `data`, `afterMin`, `forSec`, indexation `devices[...]`… : **absents**, une erreur explicite signale leur usage. |

Limites à garder en tête :

- Le faux **n'est pas le runtime dzVents** : il reproduit la surface utilisée par les scripts du dépôt (sémantique dzVents 3.x). Il peut diverger du runtime réel ; un test vert ne prouve pas le comportement sur Domoticz.
- Les constantes (`LOG_ERROR = 1`, `LOG_INFO = 2`, `LOG_DEBUG = 3`, `PRIORITY_*`, `ALERTLEVEL_*`) sont **symboliques** : ne pas comparer à des nombres, comparer à `dz.LOG_*`.

## 5. Ajouter un test

1. Créer `spec/<nom>_spec.lua` (busted ne lance que les fichiers `*_spec.lua` de `spec/`). Un nouveau **script** dzVents n'a pas besoin d'être déclaré : `scripts_shape_spec.lua` le découvre (`loader.listScripts()`) et contrôle sa forme (`on` + `execute`), la validité de ses `timer` et l'absence de globale écrite au chargement.
2. Charger le script **dans chaque test** (`loader.load`), pour ne partager aucun état entre cas, puis construire le faux avec les devices nécessaires.
3. Appeler `execute` avec un déclencheur construit par une fabrique, puis **vérifier les effets** (`emitEvent`, `globalData`, commandes, `notify`, `openURL`) plutôt que le texte des logs. Pour les logs : au plus le niveau (comparé à `dz.LOG_*`) et la présence d'un uuid.
4. Rester déterministe : `support.seedRandom()` si l'aléatoire intervient (`helpers.uuid()`), `dz.fake.setTime{...}` pour le temps, aucun réseau.
5. Contrôler le contrôle : quand un test garde une règle (DEV-1, DEV-2…), prouver qu'il détecte la violation (voir § 6).

Exemple (pseudo-code d'illustration ; `Mon_script` et `Nom du device` n'existent pas) :

```lua
local loader = require('loader')
local fake = require('fake_domoticz')
local support = require('spec_support')

describe('Mon_script.lua', function()
  it('émet un événement avec un uuid de corrélation', function()
    support.seedRandom()
    local script = loader.load('Mon_script')
    local dz = fake.new{ script = script }
    dz.fake.addDevice('Nom du device', { levelName = 'Présents' })

    script.execute(dz, fake.timer('at 08:00'))

    local events = dz.fake.calls.emitEvent
    assert.are.equal(1, #events)
    assert.is_true(support.isUuidShape(events[1].data.uuid))
  end)
end)
```

Si un script utilise une surface absente du faux, **enrichir le faux** (et son contrat en tête de `fake_domoticz.lua`) plutôt que contourner dans la spec.

## 6. Mutations : vérifier qu'un test détecte une régression

`DZVENTS_SCRIPTS_DIR` fait lire les scripts depuis une **copie** : on modifie la copie, jamais le dépôt.

```bash
cd domoticz/tests
cp -r ../scripts/dzVents /tmp/dz_mut

# Témoin : copie non modifiée, doit rester verte (rc=0)
DZVENTS_SCRIPTS_DIR=/tmp/dz_mut busted ; echo "rc=$?"

# Modifier la copie (éditeur, ou sed) : un seuil, une affectation interdite…
DZVENTS_SCRIPTS_DIR=/tmp/dz_mut busted ; echo "rc=$?"   # rc=1 attendu : la mutation est détectée

rm -rf /tmp/dz_mut
```

Une mutation non détectée = test trop faible. Attention aux fins de ligne CRLF des scripts : une mutation qui casse la syntaxe fait échouer de nombreux cas par erreur de chargement, ce qui ne prouve rien. Ne pas mesurer la couverture sur une copie.

Dans le plan 014, toutes les mutations jouées ont été détectées : 6 en Phase 2 (DEV-1 sur `Scene_4_Nuit_2`, DEV-2 sur `validPhases` et `getMomentJournee`, seuils du health check) et 9 en Phase 2b (`helpers.uuid()`, device absent des helpers de présence et de mode, `logging` du health check).

## 7. Sorties en CI

Le job **`test-dzvents`** de [`build-domoticz.yml`](../../.github/workflows/build-domoticz.yml) (`ubuntu-latest`, `permissions: contents: read`, ni secrets ni environnement PROD) :

1. installe `lua5.3`, `liblua5.3-dev`, `luarocks` par `apt`, puis busted et luacov (`luarocks --local`, versions épinglées) ; le répertoire `~/.luarocks` est mis en cache (`actions/cache@v6`, clé liée aux deux versions) ;
2. lance `set -o pipefail; mkdir -p coverage; busted --coverage -o TAP | tee coverage/tap.txt`, puis `luacov` ;
3. publie, **même en cas d'échec** (`if: always()`), le résumé **« Tests et couverture : dzVents (Lua) »** dans le *Job Summary* (généré par `tools/coverage_summary.lua`) et l'artefact **`dzvents-coverage`** (`domoticz/tests/coverage/`, 14 jours).

**Un test en échec ⇒ code de retour 1 ⇒ `test-dzvents` rouge ⇒ `build-push-domoticz` (qui en dépend par `needs`) n'est pas exécuté** : l'image Domoticz n'est pas publiée.

## 8. Couverture : comment la lire

- **Lignes uniquement** (luacov ne mesure pas les branches), **aucun seuil** : seuls les tests en échec bloquent.
- Le dénominateur contient **les 32 scripts** (`includeuntestedfiles`), y compris ceux qui ne sont pas testés. Le chargement des 32 scripts (`scripts_shape_spec.lua`) exécute leurs déclarations (`on`, `data`, `logging`, définitions de fonctions), mais **les corps de `execute` des scripts hors périmètre ne sont pas exécutés** : le taux total est donc bas et peu significatif ; lire le **tableau par fichier**.
- Périmètre testé (plan 014) : contrôle de forme des 32 scripts, helpers de `global_data.lua`, `Device_Label_Scene_Phase.lua`, `Health_check_dzVents.lua`, non-régression DEV-1 sur `Scene_4_Nuit` / `Scene_4_Nuit_2`. Les flux critiques de bout en bout (présence, Tydom, groupes, Freebox…) sont hors périmètre.
- Ce taux est celui **du composant dzVents**. **Ne jamais l'additionner ni le fusionner** avec la couverture du bridge Tydom ([`tydom-bridge/README.md`](../../tydom-bridge/README.md)) : SonarCloud ne porte que `tydom-bridge` (pas d'analyseur Lua, la couverture générique des fichiers sans langage reconnu est ignorée).

Résultats constatés au Gate #3 (CI run 46626967031) : **275 tests verts** ; **790 / 1445 lignes (54,67 %)** ; `global_data.lua`, `Health_check_dzVents.lua`, `Device_Label_Scene_Phase.lua`, `Scene_4_Nuit.lua` et `Scene_4_Nuit_2.lua` à 100 %. Chiffres datés : relire le dernier run pour la valeur courante.
