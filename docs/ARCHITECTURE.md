# Architecture — Système domotique Domoticz / dzVents

> Document de référence architecture. Dernière mise à jour : novembre 2026.

---

## 1. Vue d'ensemble

Le système domotique repose sur **Domoticz** comme plateforme centrale, avec des scripts d'automatisation écrits en **dzVents (Lua)**. Deux intégrations externes matérielles sont pilotées via des bridges HTTP. L'accès distant passe par un **proxy Apache HTTPD** avec terminaison TLS, exposé via le NAT de la Freebox.

### 1.1 Flux réseau complet (Internet → Domoticz)

```
  https://domatique.freeboxos.fr:38243/
          │  DNS Free → IP publique domicile
          ▼
  ┌─────────────────────────────────────┐
  │  Freebox (routeur FAI)              │
  │  NAT : 38243 public → 8243 Pi LAN  │
  └───────────────┬─────────────────────┘
                  │ HTTPS :8243
                  ▼
  ┌─────────────────────────────────────┐
  │  httpd-proxy (Apache 2.4)           │
  │  VHost :8243 — TLS termination      │
  │  Certificat auto-signé              │
  │  SSLProxy → Domoticz :443           │
  └───────────────┬─────────────────────┘
                  │ HTTPS (SSLProxy)
                  ▼
  ┌─────────────────────────────────────┐
  │  Domoticz :443 (HTTPS interne)      │
  │  Auth native (login Domoticz)       │
  └─────────────────────────────────────┘
```

### 1.2 Scripts dzVents — Couches applicatives

```
┌─────────────────────────────────────────────────────────┐
│                      Domoticz                           │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐  │
│  │  global_*    │  │  Scene_*     │  │  Device_*    │  │
│  │  (socle)     │  │  (orchestr.) │  │  (métier)    │  │
│  └──────────────┘  └──────────────┘  └──────────────┘  │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐  │
│  │  Freebox_*   │  │  Tydom_*     │  │  JoursFeries_│  │
│  │  (présence)  │  │  (volets/    │  │  (API gouv.) │  │
│  │              │  │   chauffage) │  │              │  │
│  └──────────────┘  └──────────────┘  └──────────────┘  │
└───────────────────┬──────────────────────┬──────────────┘
                    │                      │
          ┌─────────▼──────┐   ┌──────────▼──────┐
          │  Tydom Bridge  │   │  Freebox API    │
          │  (volets,      │   │  (LAN, WAN,     │
          │   thermostat)  │   │   présence)     │
          └────────────────┘   └─────────────────┘
```

**Intégrations externes :**

| Intégration | Rôle | Protocole |
|---|---|---|
| **Tydom Bridge** | Pilotage volets + thermostat Delta Dore | HTTP REST local |
| **Freebox** | Détection présence réseau (smartphones) | HTTP REST local |
| **API Jours Fériés** | Calendrier officiel des jours fériés français | HTTPS REST public |
| **Plugins Python (Linky, deCONZ)** | Compteur Enedis ; passerelle Zigbee — exécutés dans Domoticz (voir [§ 5.4](#54-plugins-python-domoticz-linky-deconz)) | Conso API (`conso.boris.sh`, API Enedis V2) ou proxy Legacy (API Enedis v5), HTTPS ; API deCONZ (HTTP local) |

---

## 1bis. Point d'entrée externe et gestion des certificats TLS

### Accès distant

L'accès depuis Internet passe par :

| Étape | Composant | Détail |
|---|---|---|
| DNS public | `domatique.freeboxos.fr` | Domaine Free/Freebox pointant sur l'IP publique du domicile |
| Port externe HTTPS | `38243` | Port exposé sur Internet via règle NAT Freebox |
| NAT Freebox | Freebox (routeur FAI) | Redirige `38243` → `8243` sur le Raspberry Pi (LAN) |
| Proxy Apache | `httpd-proxy` (container Docker) | Écoute `:8243` (HTTPS) et `:8280` (HTTP local) |
| Backend Domoticz | `domoticz` (container Docker) | Auth native Domoticz, écoute `:443` (publié en `:8043`) |

URL d'accès : **`https://domatique.freeboxos.fr:38243/`**

### Gestion du certificat TLS

| Propriété | Valeur |
|---|---|
| Type | Certificat **auto-signé** (CN/SAN = `SERVER_NAME`, 10 ans) |
| Génération | Au premier démarrage, par `_docker/build_httpd/httpd-cert-init.sh` |
| Emplacement | `/usr/local/apache2/conf/ssl_conf/` dans le container, monté en volume |
| Renouvellement | Manuel (supprimer les fichiers du volume avant redémarrage) |
| Let's Encrypt | Non actif : domaine personnel requis ([ADR 002](adr/002-letsencrypt-certificat-proxy-httpd.md), plan 004 suspendu) |

**Pipeline CI/CD :**
- Le `ServerName` Apache est injecté depuis le secret GitHub `SERVER_NAME` lors du build (`__SERVER_NAME__` remplacé dans `httpd.conf`)
- Le certificat n'est **plus embarqué dans l'image** — il est monté via volume Docker au runtime
- L'image est reconstruite automatiquement sur push `master` (workflow `build-httpd.yml`)

**Vérification côté proxy (SSLProxy) :**

La vérification du certificat Domoticz (auto-signé) est désactivée côté Apache :

```apache
SSLProxyVerify none
SSLProxyCheckPeerCN off
SSLProxyCheckPeerName off
SSLProxyCheckPeerExpire off
```

> ℹ️ Le certificat exposé aux clients (VHost :8243) est auto-signé — avertissement navigateur attendu.
> La désactivation SSLProxy concerne uniquement la connexion interne Apache → Domoticz (certificat auto-signé Domoticz interne).

---

## 2. Couches applicatives

L'architecture est organisée implicitement en cinq familles de scripts dzVents.

### 2.1 `global_*` — Socle partagé

| Script | Rôle |
|---|---|
| `global_data.lua` | Constantes de nommage Domoticz, helpers métier, wrappers HTTP Tydom/Freebox, état partagé (`scenePhase`, `joursFeries`), table `TYDOM_DEVICES` (source de vérité unique des identifiants Tydom) |
| `global_HTTP_response.lua` | Callback HTTP générique — journalisation succès/erreurs |

**Helpers clés** (accessibles via `domoticz.helpers.*`) :

| Helper | Description |
|---|---|
| `uuid()` | UUID v4 (`xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx`, une seule valeur retournée) pour la corrélation des logs et headers HTTP |
| `getPresenceDomicile(domoticz)` / `getModeDomicile(domoticz)` | Suffixes de variables (`''`, `'_abs'` ; `''`, `'_vacs'`, `'_ete'`) ; device absent → `LOG_ERROR` et suffixe par défaut `''` |
| `isJourFerie(domoticz)` | Vérifie si la date du jour est un jour férié (lookup dans `globalData.joursFeries`) ; déclenche `JoursFeries Refresh` si la liste est vide |
| `getLevelFromState(item)` | Niveau d'un device : `item.level` (dimmer), `100` (On), `0` (Off) |
| `verifyGroupeFromItem(groupe, items, uuid, domoticz)` | Réalignement état groupe ↔ items unitaires |
| `callTydomBridgeGET(path, uuid, domoticz)` | GET authentifié vers le bridge Tydom |
| `callTydomBridgePUT(path, data, uuid, cb, domoticz)` | PUT authentifié vers le bridge Tydom |
| `getTydomDeviceNumberFromDzItem(name, domoticz)` | Retourne `{ deviceId, endpointId }` Tydom depuis le nom Domoticz |
| `JOURS_FERIES_API_URL` | Constante URL de base de l'API `calendrier.api.gouv.fr` |

### 2.2 `Device_*` / `Devices_*` — Logique métier événementielle

Scripts réagissant aux changements de devices Domoticz ou aux événements internes :

| Script | Rôle |
|---|---|
| `Device_Mode_Domicile.lua` | Gestion du mode Normal / Vacances / Été |
| `Device_Presence_Domicile.lua` | Conversion présence téléphones → présence domicile ; rejeu de scène |
| `Device_Label_Scene_Phase.lua` | Mise à jour de la phase courante (`globalData.scenePhase`) et restauration au démarrage |
| `Devices_Telephones.lua` | Debounce du nombre de téléphones connectés |
| `Devices_TempHumidity.lua` | Agrégation température/humidité multi-capteurs |
| `Devices_Lampes.lua` | Gestion éclairage selon présence, phase de nuit et lever du soleil |
| `Devices_Lampes_Groupe.lua` | Réalignement groupes de lampes |
| `Devices_Ouvertures.lua` | Supervision ouverture prolongée (porte/fenêtre) avec alertes croissantes |
| `Zigbee_health.lua` | Santé du réseau Zigbee lue dans l'API deCONZ (injoignable, muet, batterie), libellés Domoticz via `ZIGBEE_DEVICES` (plan 017) |
| `Zigbee_map.lua` | Carte Zigbee par pièce : réponses deCONZ → fichiers `/tmp` → `zigbee_map.py` (embarqué dans l'image) → `www/templates/ZigbeeMap.html` (menu Custom, plan 017) |

### 2.3 `Groupes_*` — Synchronisation groupes ↔ items

| Script | Rôle |
|---|---|
| `Groupes_Lampes.lua` | Cascade groupe → lampes unitaires |
| `Groupes_Volets.lua` | Cascade groupe → volets unitaires |

### 2.4 `Scene_*` — Orchestration des phases quotidiennes

| Script | Phase | Heure semaine | Heure week-end / férié |
|---|---|---|---|
| `Scene_0_PreparationChauffage.lua` | PreparationChauffage | 7h00 | 8h00 |
| `Scene_1_Reveil.lua` | Reveil | 7h45 | 9h50 |
| `Scene_2a_Journee.lua` | Journee (mode Normal) | 8h05 | 10h00 |
| `Scene_2b_Journee_Ete.lua` | Journee Ete | 10h00 | 10h00 |
| `Scene_2c_Journee_Vacs.lua` | Journee Vacs | 10h00 | 10h00 |
| `Scene_3_Soiree.lua` | Soiree | coucher du soleil +45 min | idem |
| `Scene_4_Nuit.lua` | Nuit | — | — |
| `Scene_4_Nuit_2.lua` | Nuit 2 | 1h00 | 3h00 |

Chaque script `Scene_*` émet systématiquement un événement `Scene Phase` pour mettre à jour `globalData.scenePhase` et le device texte `Phase`.

### 2.5 `Freebox_*`, `Tydom_*`, `JoursFeries_*` — Intégrations externes

| Script | Rôle |
|---|---|
| `Freebox_login.lua` | Authentification Freebox (HMAC via shell `openssl`) et gestion de session |
| `Freebox_statut.lua` | Supervision WAN Freebox |
| `Freebox_LAN_statuts.lua` | Supervision LAN et détection smartphones |
| `Tydom_heat_getTemp.lua` | Lecture température et consigne thermostat |
| `Tydom_heat_setPoint.lua` | Envoi consigne thermostat (PUT) |
| `Tydom_volets_getPosition.lua` | Récupération périodique des positions réelles des volets |
| `Tydom_volets_setPosition.lua` | Envoi position volet et réalignement groupes |
| `Tydom_refresh_values.lua` | Forçage refresh Tydom (`POST /refresh/all`) |
| `JoursFeries_API.lua` | Chargement des jours fériés depuis `calendrier.api.gouv.fr` |

---

## 3. Orchestration des scènes — Cycle journalier

Diagramme d'activité des scénarios (source : `docs/scenarios.puml`) : [ScenariosDomoticz.svg (wiki)](https://raw.githubusercontent.com/wiki/vzwingma/domotique/schema/scenarios/ScenariosDomoticz.svg)

### 3.1 Séquence nominale

```
00:05 le 1er du mois ──► JoursFeries_API ──► globalData.joursFeries
       ↓
07:00 (sem) / 08:00 (WE/férié)
       ├──► Scene_0_PreparationChauffage
       │       └──► Thermostat consigne matin
       ↓
07:45 (sem) / 09:50 (WE/férié)
       ├──► Scene_1_Reveil
       │       └──► Volet chambre ouverture partielle
       ↓
08:05 (sem) / 10:00 (WE/férié)
       ├──► Scene_2a_Journee  [mode Normal]
       │       └──► Volets ouverts + thermostat
       ├── ou Scene_2b_Journee_Ete  [mode Été]
       └── ou Scene_2c_Journee_Vacs  [mode Vacances]
       ↓
coucher soleil +45 min
       ├──► Scene_3_Soiree
       │       ├──► Fermeture volets (individuelle, au max)
       │       └──► Lampe salon allumée si présence
       ↓
01:00 (sem) / 03:00 (WE)
       └──► Scene_4_Nuit_2
               ├──► Thermostat nuit
               └──► Extinction lumières
```

### 3.2 Logique jours fériés

Les scènes 0, 1 et 2a ont deux horaires planifiés dans Domoticz :

- **Slot tôt** (7h00, 7h45, 8h05) : déclenché en semaine → ignoré si `isJourFerie(domoticz) == true`
- **Slot tardif** (8h00, 9h50, 10h00) : déclenché le week-end → exécuté aussi si `isJourFerie(domoticz) == true`

> ⚠️ **Action manuelle Domoticz requise** : il faut ajouter dans le planificateur Domoticz un **3e déclenchement lun-ven** (à l'heure tardive) pour chaque scène concernée :
>
> | Scène | 3e déclenchement à ajouter |
> |---|---|
> | PreparationChauffage | lun-ven 08:00 |
> | Reveil | lun-ven 09:50 |
> | Journee | lun-ven 10:00 |
>
> Sans ce 3e slot, les jours fériés tombant un jour de semaine ne déclenchent pas la version "tardive" de la scène.

---

## 4. Gestion de l'état partagé

### 4.1 `globalData.scenePhase`

Défini dans `global_data.lua` (`data = { scenePhase = { initial = nil } }`), alimenté par `Device_Label_Scene_Phase.lua`.

**Cycle de vie :**

1. `nil` à l'initialisation du module.
2. **Restauration au boot** (`systemStart`) : lecture du device texte `Phase` → si valeur reconnue (`PreparationChauffage`, `Reveil`, `Journee`, `Journee Ete`, `Journee Vacs`, `Soiree`, `Nuit`, `Nuit 2`), restauration ; sinon `'Inconnue'`.
3. **Mise à jour nominale** : à chaque événement `Scene Phase`, la valeur est écrasée.

Consommé par : `getMomentJournee`, `Device_Presence_Domicile.lua`, `Devices_Lampes.lua`.

### 4.2 `globalData.joursFeries`

Défini dans `global_data.lua` (`data = { joursFeries = { initial = {} } }`), alimenté par `JoursFeries_API.lua`.

**Structure :**
```lua
-- { ['2025-01-01'] = true, ['2025-05-01'] = true, ... }
domoticz.globalData.joursFeries
```

**Cycle de vie :**
1. Table vide `{}` à l'initialisation.
2. **Chargement par timer** : timer quotidien `at 00:05` (les formes `at HH:MM on N/M` et `at HH:MM on N` sont invalides en dzVents) ; chargement le 1er du mois uniquement (filtre `domoticz.time.day == 1` dans `execute()`) → GET `calendrier.api.gouv.fr/jours-feries/metropole/{année}.json`.
3. **On-demand** : événement `JoursFeries Refresh` émis par `isJourFerie()` si liste vide au moment de la vérification, ou par le health check.
4. **Réponse HTTP** : le callback `jours_feries_response` construit la table de lookup et l'écrit dans `globalData.joursFeries`.

Consommé par : `domoticz.helpers.isJourFerie(domoticz)` (dans `global_data.lua`), `Health_check_dzVents.lua`.

---

## 5. Composants d'intégration

### 5.1 Tydom Bridge (volets + chauffage)

Le **Tydom Bridge** est un service HTTP local qui traduit les commandes REST en protocole Tydom Delta Dore.

**Flux chauffage :**
```
Scène / Présence → Tydom Thermostat (device Domoticz)
    → Tydom_heat_setPoint.lua → PUT /heat/setpoint
    → Tydom_heat_getTemp.lua (timer horaire) → GET → réalignement
```

**Flux volets :**
```
Scène / Groupe → volet device Domoticz
    → Tydom_volets_setPosition.lua → PUT /volets/position
    → Tydom_volets_getPosition.lua (timer 30 min) → GET → réalignement
```

**Configuration :** identifiants Tydom centralisés dans `TYDOM_DEVICES` de `global_data.lua`. Variables Domoticz : `tydom_bridge_host`, `tydom_bridge_auth`.

### 5.2 Freebox (présence réseau)

La Freebox expose une API locale pour superviser les équipements connectés au LAN.

**Flux d'authentification :**
```
timer 1 min → Freebox_login.lua → /login (challenge)
    → shell openssl HMAC → /login/session → token
    → event freebox_session
    → Freebox_statut.lua + Freebox_LAN_statuts.lua
```

**Détection présence :**
```
Freebox_LAN_statuts → nb smartphones → Equipements Personnels (device)
    → Devices_Telephones.lua (debounce) → event Presence Domicile
    → Device_Presence_Domicile.lua → Présence (device) + rejeu scène
```

**Configuration :** Variables Domoticz : `freebox_host`, `freebox_apptoken`, `livebox_devices`.

### 5.3 API Jours Fériés (calendrier.api.gouv.fr)

API publique officielle du gouvernement français listant les jours fériés en métropole.

**URL :** `https://calendrier.api.gouv.fr/jours-feries/metropole/{année}.json`

**Format de réponse :**
```json
{
  "2025-01-01": "1er janvier",
  "2025-05-01": "Fête du Travail",
  ...
}
```

**Intégration :** `JoursFeries_API.lua` transforme ce dictionnaire en table de lookup Lua `{ ['2025-01-01'] = true, ... }` stockée dans `globalData.joursFeries`. Le helper `isJourFerie(domoticz)` effectue la consultation et déclenche un rechargement automatique si la liste est vide.

### 5.4 Plugins Python Domoticz (Linky, deCONZ)

Deux plugins Python sont embarqués dans l'image Docker Domoticz du projet (`vzwingmadomatic/domoticz`) : **Linky** (compteur Enedis) et **deCONZ** (Zigbee). Contrairement aux bridges 5.1 et 5.2, ils s'exécutent **dans le processus Domoticz** (framework de plugins Python) et sont **supervisés côté dzVents** pour Linky (contrôle de présence par `Config_check.lua`, indicateur n° 6 de `Health_check_dzVents.lua` — voir [§ 6](#6-supervision-et-observabilité)). Le plugin deCONZ n'est pas référencé par dzVents, mais `Zigbee_health.lua` et `Zigbee_map.lua` interrogent directement l'API REST de la passerelle deCONZ (variables utilisateur `deconz_host` et `deconz_apikey`, voir [§ 2.2](#22-device_--devices_--logique-métier-événementielle)).

| Plugin | Rôle | Source embarquée par la CI | Documentation |
|---|---|---|---|
| **Linky** (`key="linky"`, **v3.0.0** épinglé — [plan 011](plans/011_linky_source_conso_api_v2.plan.md)) | Consommation Enedis (courbe de charge, pics, HP/HC) → dispositif `Linky <PRM>` ; production uniquement via la source Legacy | Fork `vzwingma/DomoticzLinky`, **épinglé** sur le commit `c01b94b…` (tag `v3.0.0`) | [Rétroconception du plugin](https://github.com/vzwingma/DomoticzLinky/blob/master/docs/RETROCONCEPTION.md) (fork **maintenu** ; l'upstream `guillaumezin/DomoticzLinky` n'est plus maintenu ni consommé) |
| **deCONZ** | Passerelle Zigbee (ConBee) | `Smanar/Domoticz-deCONZ`, **épinglé** sur le commit `95b8f8b…` (tag `1.0.35`) | [`deCONZ/README.md`](../deCONZ/README.md) |

**Chaîne de construction et de déploiement :**

```
  GitHub (SHA de commit épinglé)      .github/workflows/build-domoticz.yml
  vzwingma/DomoticzLinky @ v3.0.0 ──► jobs download-linky / download-deconz
  Smanar/Domoticz-deCONZ @ 1.0.35           │ artefacts linky-plugin / deconz-plugin
                                            ▼
                                  _docker/build_domoticz/linky | deconz
                                            │ Dockerfile : COPY linky/plugin.py, COPY deconz/*.py
                                            ▼
                                  image vzwingmadomatic/domoticz
                                  /opt/domoticz/userdata/plugins/DomoticzLinky/ (et deCONZ)
                                            │
                                            ▼
                                  _docker/envs/nas/domotique-compose.yml (service domoticz)
```

**Points d'attention :**

- **Provenance épinglée** ([ADR 007](adr/007-plugins-domoticz-provenance-epinglee.md)) : la CI récupère chaque plugin au **SHA de commit** de son tag (`ref: <sha> # <tag>` dans `build-domoticz.yml`) ; le SHA et la version sont tracés dans le Step Summary du job, et un artefact vide fait échouer le build (`if-no-files-found: error`). L'image est ainsi reproductible et une fusion amont n'atteint plus la production sans changement de ce dépôt. Avant l'ADR 007, la CI reprenait la tête de `master` des dépôts amont (upstream `guillaumezin` pour Linky). Historique du pin Linky : `v2.6.1` (`f3df258…`, pin initial, code identique à l'upstream), puis `v2.7.0` (`a7b2320…`, 2026-11-25), puis **`v3.0.0`** (`c01b94b…`) depuis le 2026-11-27 (la CI suivait brièvement `master` entre les deux) ; la v2.7.0 apporte le masquage des secrets dans les logs du plugin et des correctifs (voir le [`CHANGELOG.md` du fork](https://github.com/vzwingma/DomoticzLinky/blob/master/CHANGELOG.md)).
- **Mise à jour des plugins** : Renovate (customManager regex, datasource `github-tags`) détecte les nouveaux tags et ouvre une PR, **sans automerge** : la montée de version est toujours revue manuellement. Procédure : [`_docker/build_domoticz/README.md`](../_docker/build_domoticz/README.md#montée-de-version-dun-plugin).
- **Source des données du plugin Linky** ([ADR 008](adr/008-source-donnees-linky-conso-api-v2.md), plan 011) : Linky n'appelle jamais Enedis directement (un particulier ne peut pas contracter Data Connect) ; depuis la **v3.0.0** il dispose d'une couche source sélectionnable (paramètre `Address` du matériel), voir ci-dessous. Pourquoi : l'ancien proxy tiers est en panne (HTTP 500 depuis le 24/11/2026, dépôt inactif depuis 02/2026) et l'API Enedis Metering Data v5 qu'il relaie est remplacée par l'API « Mesure synchrone V2 ».

  | Source | Service | Authentification | Statut |
  |---|---|---|---|
  | **Conso API** (défaut) | `conso.boris.sh/api/<type>` — API Enedis V2 : courbe de charge au pas de 15 min, puissance maximale quotidienne | jeton personnel Bearer (consentement sur conso.boris.sh, valable 3 ans, révocable chez Enedis), saisi dans les paramètres `Username` (PRM) et `Password` (jeton) du matériel | source principale ; pas de production |
  | **Legacy** | proxy tiers (Device Flow) → API Enedis v5 | consentement affiché dans le log Domoticz | repli jusqu'à la coupure de l'API v5, puis retrait du code (futur plan) |

  Un adaptateur convertit les réponses V2 vers la forme interne du plugin : le cœur (moyenne horaire, HC/HP, cache, devices `Linky <PRM>` et leur historique) est inchangé, donc le même `idx` et l'historique sont conservés lors de la migration. Détail : [rétrodoc du plugin, § 17](https://github.com/vzwingma/DomoticzLinky/blob/master/docs/RETROCONCEPTION.md#17-source-conso-api-v300).
- **Quota Conso API** : service gratuit à quota Enedis partagé ; un usage abusif entraîne un blocage d'IP de plusieurs mois sans recours. Le plugin applique un budget persisté : **au plus 3 requêtes par jour et par PRM** (cycle normal : 2), historique complet étalé (1 lot par jour), une seule nouvelle tentative différée de 3 h, jamais de requêtes parallèles ni de retry immédiat. Le NAS qui héberge Domoticz est le seul émetteur ; ne pas redémarrer le matériel en boucle.
- **Migration v2.x → v3.0.0** : version incompatible — après la montée du pin, le matériel Linky doit être reconfiguré (source Conso API, PRM, jeton) ; tant que le jeton est absent, le plugin s'arrête avec un message d'erreur sans émettre de requête et le health check (indicateur 6) passe en anomalie.
- **Persistance** : jeton Conso API (paramètre du matériel), jetons OAuth Legacy, budget d'appels (`consoapi_budget`) et cache du plugin sont stockés par Domoticz (`Domoticz.Configuration`) dans `domoticz.db`. Le compose NAS ne monte que `domoticz.db` et `scripts/dzVents` : les plugins restent ceux de l'image. Monter tout `/opt/domoticz/userdata` masquerait `plugins/` (voir [`_docker/build_domoticz/README.md`](../_docker/build_domoticz/README.md)).
- **Plateforme** : le workflow construit l'image Domoticz en `linux/arm/v7` (`DOCKER_TARGET_PLATFORM`) ; le job Tydom construit en `linux/arm64`.
- **deCONZ** : le plugin Domoticz communique avec l'API deCONZ ; le conteneur deCONZ (ConBee III) est défini dans `_docker/envs/pi/domotique-compose.yml`, sur un hôte distinct de celui de Domoticz (`envs/nas`).
- **Supervision** : le plugin Linky est supervisé par dzVents (`Config_check.lua` au démarrage, `Health_check_dzVents.lua` chaque jour à 08:00 : device préfixé `Linky` présent, mis à jour depuis moins de 36 h, non `TimedOut` — détail en [§ 6.2](#62-health_check_dzventslua-quotidien-0800)). Le plugin met lui-même le device en `TimedOut` après 1,5 jour sans donnée Enedis ; après un redémarrage de Domoticz, ce `TimedOut` reste faux jusqu'à 1,5 jour, ce que la règle des 36 h couvre. Le PRM (présent dans le nom, l'ID et la description du device) n'est jamais journalisé : les messages ne citent que l'`idx`.

---

## 6. Supervision et observabilité

### 6.1 Config_check.lua (boot)

Déclenché au `systemStart`. Vérifie la présence de tous les devices, groupes, scènes et variables critiques. Le device du plugin Linky est contrôlé par **préfixe** (contrôle 1bis : au moins un device dont le nom commence par `Linky`, prérequis `Linky*`). Émet `LOG_ERROR` par prérequis absent — purement informatif, n'interrompt aucun flux.

### 6.2 Health_check_dzVents.lua (quotidien, 08:00)

Contrôle quotidien de **6 indicateurs de santé** :

| # | Indicateur | Seuil |
|---|---|---|
| 1 | `scenePhase` | Valeur exploitable (pas `nil` ni `'Inconnue'` > 25h) |
| 2 | Device `Phase` | Dernière mise à jour < 25 heures |
| 3 | Device `Freebox` | Dernière mise à jour < 10 minutes |
| 4 | Device `Tydom Temperature` | Dernière mise à jour < 90 minutes |
| 5 | `globalData.joursFeries` | Liste non vide ; déclenche `JoursFeries Refresh` sinon |
| 6 | Plugin Linky (devices préfixés `Linky`) | Au moins un device ; dernière mise à jour < 36 heures (sinon « plugin inactif ») ; non `TimedOut` (plugin : aucune donnée Enedis depuis plus de 1,5 jour) ; erreur interne = anomalie « Linky inaccessible » |

En cas d'indicateur dégradé : `LOG_ERROR` + notification Signal. Si tout est nominal : `LOG_INFO` de synthèse. Les messages de l'indicateur 6 ne citent que l'`idx` du device (le PRM figure dans son nom/ID/description et n'est jamais journalisé). Limite : après un redémarrage de Domoticz, `TimedOut` reste faux jusqu'à 1,5 jour ; la règle des 36 h couvre ce cas.

---

## 7. Bus d'événements internes

Les scripts communiquent via des événements Domoticz personnalisés (`emitEvent` / `customEvents`) :

| Événement | Émetteur | Récepteur(s) |
|---|---|---|
| `Scene Phase` | Tous les scripts `Scene_*` | `Device_Label_Scene_Phase.lua` |
| `Presence Domicile` | `Devices_Telephones.lua` | `Device_Presence_Domicile.lua`, `Devices_Lampes.lua` |
| `Scenario Nuit` | `Scene_4_Nuit.lua`, `Scene_4_Nuit_2.lua` | `Devices_Lampes.lua` |
| `Supervision Ouverture` | `Devices_Ouvertures.lua` | `Devices_Ouvertures.lua` (auto) |
| `freebox_initsession` | Divers | `Freebox_login.lua` |
| `freebox_session` | `Freebox_login.lua` | `Freebox_statut.lua`, `Freebox_LAN_statuts.lua` |
| `freebox_endsession` | `Freebox_LAN_statuts.lua` | `Freebox_login.lua` |
| `JoursFeries Refresh` | `isJourFerie()`, `Health_check_dzVents.lua` | `JoursFeries_API.lua` |

---

## 8. Conventions de nommage

| Préfixe | Famille | Rôle |
|---|---|---|
| `global_*` | Socle | Constantes, helpers, état partagé |
| `Device_*` | Métier device | Logique sur un device métier spécifique |
| `Devices_*` | Métier famille | Logique transverse sur une famille de devices |
| `Groupes_*` | Groupes | Synchronisation groupe ↔ items unitaires |
| `Scene_<N>_*` | Orchestration | Scène chronologique de la journée (N = ordre) |
| `Freebox_*` | Intégration | Présence réseau via Freebox |
| `Tydom_*` | Intégration | Volets et chauffage via bridge Tydom |
| `JoursFeries_*` | Intégration | Calendrier jours fériés via API gouvernementale |

Convention de traçabilité : chaque traitement utilise un `uuid` (v4) propagé dans les logs, événements et headers HTTP (`X-CorrId`) pour corréler les flux asynchrones.
