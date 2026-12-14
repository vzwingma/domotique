# deCONZ — Intégration des capteurs Zigbee

Composant de la stack domotique gérant la passerelle Zigbee **deCONZ** (firmware Phoscon / RaspBee). Il assure la communication entre les capteurs et actionneurs Zigbee et Domoticz via un plugin dédié.

---

## Rôle dans la stack

```
Capteurs/actionneurs Zigbee
         │  (protocole Zigbee)
         ▼
   [deCONZ / Phoscon]  ←→  Interface web Phoscon (port 9102)
         │  (plugin Domoticz-deCONZ)
         ▼
      Domoticz
```

deCONZ tourne en tant que conteneur Docker et expose :
- **Port 9102** : interface web Phoscon (configuration, appairage des capteurs)
- **Port 9143** : WebSocket (pour l'intégration temps réel avec le plugin Domoticz)

---

## Déploiement Docker

Le service deCONZ est déclaré dans `_docker/domotique-compose.yml` :

```yaml
deconz:
  image: deconzcommunity/deconz:latest
  ports:
    - 9102:9102    # Interface web Phoscon
    - 9143:9143    # WebSocket
  environment:
    - DECONZ_WS_PORT=9143
    - DECONZ_WEB_PORT=9102
  devices:
    - /dev/ttyAMA0:/dev/ttyAMA0   # RaspBee (UART Raspberry Pi)
  volumes:
    - /etc/timezone:/etc/timezone:ro
    - /etc/localtime:/etc/localtime:ro
    - /home/pi/appli/deCONZ:/opt/deCONZ   # Persistance config et BDD réseau Zigbee
  restart: always
```

Le volume `/home/pi/appli/deCONZ` (monté sur `/opt/deCONZ` dans le conteneur) contient :
- `config.ini` — configuration deCONZ (contrôleur, HTTP, réseau Zigbee)
- `zll.db` — base de données SQLite du réseau Zigbee (nœuds, groupes, scènes)
- `zcldb.txt` — base de données ZCL (Zigbee Cluster Library)

---

## Intégration avec Domoticz

Le plugin **Domoticz-deCONZ** est installé directement dans l'image Docker de Domoticz
(voir `_docker/build_domoticz/Dockerfile`).

Il se connecte à deCONZ via le WebSocket (port 9143) pour recevoir les événements Zigbee en temps réel
et expose les capteurs/actionneurs comme devices Domoticz natifs.

### Configuration du plugin dans Domoticz

Dans le panneau **Configuration → Hardware** de Domoticz :
- Type : `deCONZ`
- Remote Address : `deconz` (nom du service Docker) ou adresse IP
- Port : `9102`
- WebSocket port : `9143`

---

## Configuration deCONZ (`config.ini`)

Paramètres clés du fichier de configuration :

| Section | Paramètre | Valeur | Description |
|---|---|---|---|
| `[http]` | `port` | `9102` | Port de l'interface web Phoscon |
| `[controller]` | `apsAcksEnabled` | `false` | Acquittements APS désactivés |
| `[discovery]` | `zdp\mgmtLqiInterval` | `180` | Intervalle de scan LQI (qualité signal) |
| `[remote]` | `default\ip` | `127.0.0.1` | Adresse de Domoticz pour la liaison retour |
| `[remote]` | `default\port` | `8080` | Port de Domoticz |

---

## Outils de relevé et d'inventaire (plan 017)

Scripts Python (bibliothèque standard seule) dans `deCONZ/tools/`.

| Outil | Rôle |
|---|---|
| `probe_deconz.py` | Relevé en lecture seule de l'API (`sensors`, `lights`, `groups`, `config`). Variables : `DECONZ_HOST`, `DECONZ_PORT`, `DECONZ_KEY` ; `KEEP_IDS=1` conserve les `uniqueid` réels (nécessaire à l'inventaire) |
| `zigbee_inventory.py` | Rapproche deCONZ et Domoticz par `uniqueid` et produit le bloc Lua `ZIGBEE_DEVICES` de `global_data.lua` ; signale éléments sans correspondance et orphelins |

Régénérer l'inventaire après un ajout, un retrait ou un renommage d'appareil :

```bash
KEEP_IDS=1 DECONZ_HOST=<ip> DECONZ_KEY=<clé> python3 deCONZ/tools/probe_deconz.py ./releve
# Domoticz : /json.htm?type=command&param=getdevices&filter=all&used=all  -> devices.json
# Domoticz : /json.htm?type=command&param=getplans                         -> plans.json
python3 deCONZ/tools/zigbee_inventory.py releve/deconz_sensors.json releve/deconz_lights.json devices.json plans.json
```

Les fichiers de relevé contiennent des identifiants Zigbee réels : ne pas les committer.

### Supervision (`Zigbee_health.lua`)

Script dzVents quotidien (13:50) qui lit `/sensors` et `/lights` dans deCONZ et notifie les appareils injoignables, muets ou à batterie faible. Prérequis : créer dans Domoticz les variables utilisateur `deconz_host` (ex. `http://192.168.1.10:9102`) et `deconz_apikey`, et vérifier que Domoticz joint l'API deCONZ (hôtes distincts).

| Règle | Seuil |
|---|---|
| Batterie faible | moins de 20 % |
| Capteur injoignable | `reachable = false` |
| Capteur périodique muet (température, humidité, pression) | plus de 24 h |
| Contact ou bouton muet | plus de 7 jours |
| Lumière hors réseau | plus de 24 h, sauf lumières murales (`ZIGBEE_LUMIERES_MURALES` dans `global_data.lua`, Cuisine et Salon : jamais d'alerte, coupure à l'interrupteur = normal) |

---

## Accès à l'interface Phoscon

```
http://<IP_RASPBERRYPI>:9102
```

L'interface Phoscon permet :
- L'appairage de nouveaux capteurs Zigbee
- La visualisation du réseau Zigbee (carte des nœuds)
- La gestion des groupes et scènes Zigbee
- La mise à jour OTA des firmwares des équipements

---

## Remarques

- Le fichier `zll.db` contient l'état complet du réseau Zigbee — **toujours inclure ce fichier dans les sauvegardes**.
- En cas de remplacement du RaspBee, le réseau Zigbee doit être recréé (réappairage de tous les capteurs).
- Le contrôleur Zigbee est accessible via `/dev/ttyAMA0` (UART Raspberry Pi) — ce device doit être disponible sur l'hôte.
## Cartographie du réseau (`tools/zigbee_map.py`)

Génère `zigbee-map.mmd` (Mermaid, lisible dans GitHub) et `zigbee-map.html` (page autonome, thème sombre,
responsive, bouton « Problèmes seulement »), regroupés par pièce, avec les libellés Domoticz. Mêmes seuils que
`Zigbee_health.lua`. Aucune clé API ni identifiant Zigbee dans les sorties. deCONZ n'expose pas la topologie
(liens, LQI) : la carte est par pièce, pas un graphe de liens.

```bash
# Hors ligne (exports /sensors et /lights)
python3 deCONZ/tools/zigbee_map.py --sensors sensors.json --lights lights.json --sortie zigbee-map
# En ligne (GET seulement)
DECONZ_HOST=http://<ip> DECONZ_KEY=<clé> python3 deCONZ/tools/zigbee_map.py --sortie zigbee-map
```
Tests : `python3 -I deCONZ/tools/tests/test_zigbee_map.py`.

### Exposition dans Domoticz (page Custom, `Zigbee_map.lua`)

Le générateur est embarqué dans l'image Domoticz (`/opt/domoticz/zigbee-map/`). `Zigbee_map.lua` (timer 13:55 et
customEvent `Zigbee Map Refresh`, déclenché par le bouton « Actualiser » de la page) récupère `/sensors` et `/lights`,
les écrit dans `/tmp`, lance `zigbee_map.py --format fragment` et produit
`/opt/domoticz/www/templates/ZigbeeMap.html`, visible dans le menu **Custom** de Domoticz (authentification gérée par
Domoticz, aucune modification Apache). Prérequis : variables `deconz_host` et `deconz_apikey` (déjà créées pour
`Zigbee_health.lua`), script `Zigbee_map.lua` et `global_data.lua` importés dans l'éditeur dzVents. Le fichier vit dans
le conteneur : il est régénéré au prochain déclenchement après une recréation (lancer `Zigbee Map Refresh` à la main).

**Alerte maillage (`Zigbee_health.lua`)** : si `/topology` répond, un appareil de l'inventaire dont le **meilleur lien** (dans les deux sens) est sous LQI 100 est signalé « maillage faible (meilleur LQI N) ». Un lien faible isolé, normal entre routeurs, ne déclenche rien ; le coordinateur, les appareils hors inventaire et les appareils absents du maillage sont ignorés. Sans endpoint (404), ce contrôle est sauté.

### Vue technique : maillage (`/topology`, plan 018)

Avec l'image `vzwingmadomatic/deconz:2.33.2-topology` (plugin REST compilé par la CI depuis `vzwingma/deCONZ-rest-plugin`),
`GET /api/<clé>/topology` renvoie les liens de voisinage (`source`, `target`, `lqi`, `relation`, `depth`). Si
`zigbee_map.py` reçoit `--topologie <fichier>`, il produit en plus la vue technique : SVG statique (sans script), pièces en
cadres pointillés, trait épais = lien parent → enfant, trait fin = voisinage, épaisseur selon le LQI, **orange avec le LQI
affiché sous le seuil de 100**, appareils absents du maillage (par exemple lumières coupées au mur) en pointillé.
Un appui sur un appareil surligne ses liens (avec leur LQI) et ses voisins, le reste est estompé ; un appui ailleurs réinitialise
(CSS pur `:has()` + focus, sans JavaScript, car Domoticz insère la page comme fragment).
`Zigbee_map.lua` demande `/topology` en plus (facultatif : sans l'endpoint, seule la vue par pièce est générée) et écrit
`ZigbeeMapTechnique.html` (menu **Custom**). Aucune adresse IEEE dans les sorties.
Les LQI sont mesurés par sens : une arête garde le meilleur des deux sens (`lqi_ab`/`lqi_ba`).
