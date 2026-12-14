# Plan d'Action 017 — Supervision de la santé Zigbee et cartographie du réseau

**Document :** `docs/plans/017_supervision-zigbee-cartographie.plan.md`
**Date de création :** 2026-12-11
**Statut :** ✅ Complété (2026-12-14) — supervision de la santé Zigbee validée en production ; carte par pièce (page Custom Domoticz) validée sur l'instance. La topologie maillée (scénario B) est reprise dans le plan 018.
**Objectif Prioritaire :** MEDIUM
**ADR associé :** `docs/adr/014-supervision-zigbee-cartographie.md` — `Proposée` (à passer `Acceptée` au Gate #0)
**Plan précédent :** [016 — Synchronisation des scripts dzVents](./016_synchronisation-scripts-dzvents.plan.md)

---

## 🎯 Objectif Global

Jusqu'au 2026-12-11, `Supervision_IoT_devices.lua` (supprimée, voir ci-dessous) ne vérifiait que deux choses, une fois par jour (13:45) : batterie < 20 % et absence de données depuis 7 jours (`seuilData` = 10080 min). Il ne voit ni un capteur « injoignable », ni un routeur dont le signal est mauvais, ni la forme du maillage.

Ce lot ajoute :

1. **Une alerte de santé Zigbee** (dzVents) : appareil muet, injoignable, batterie faible, lien faible.
2. **Une cartographie lisible** du réseau, générée à partir de l'API deCONZ, au format Mermaid + page HTML autonome.

Inspiration : la page « Network health » de ZHA (Home Assistant 2026.12), sans changer de plateforme (cf. fil « Comparer Domoticz à Home Assistant et Jeedom »).

### Contraintes connues

- deCONZ tourne sur un **hôte distinct** de Domoticz (`envs/pi`, ConBee III) ; Domoticz sur le NAS (`envs/nas`). L'API deCONZ doit être joignable depuis le conteneur Domoticz (port `9102`, clé API requise).
- Aucun script dzVents ne référence le plugin deCONZ aujourd'hui (ARCHITECTURE § 5.4).
- Le plugin `Smanar/Domoticz-deCONZ` reste épinglé (ADR 007) ; pas de modification du plugin.
- Les scripts dzVents ne doivent pas être modifiés hors périmètre ; tests via le socle Lua du plan 014.

### Hypothèse à vérifier (Phase 0)

La topologie (qui est relié à qui, avec quel LQI) n'est **pas garantie** dans l'API REST publique de deCONZ. La Phase 0 tranche entre :

| Option | Source des liens | Avantage | Risque |
|---|---|---|---|
| A | API REST (`/sensors`, `/lights`, `/config`) : état, `lastseen`, batterie, `reachable`, mais pas de liens | Simple, supportée | Carte par pièce/type, sans liens réels |
| B | Voisinage/LQI lu côté deCONZ (`zll.db`, WebSocket ou outil `zdp`) | Vraie topologie maillée | Format non documenté, fragile aux mises à jour |
| C | A + liens `parent` quand l'API les expose | Compromis | À mesurer |

**Décision 👤 (Gate #0, 2026-12-11) : A + B si faisable.** A est le socle livré dans tous les cas. B (liens et LQI) est visé et conservé seulement si la Phase 0 prouve que le format est lisible et stable ; sinon repli sur A, sans bloquer le plan.

---

## 🧭 Cartographie : parti pris de lisibilité

Principes pour que la carte se lise d'un coup d'œil :

- **Regroupement par pièce** (sous-graphes), pas par type d'appareil.
- **Forme = rôle** : coordinateur (ConBee III) au centre, routeurs (prises, ampoules) en losange, capteurs sur batterie en rectangle arrondi.
- **Couleur = état** : vert OK, orange attention (batterie < 20 % ou LQI faible), rouge injoignable ou muet, gris inconnu. Jamais la couleur seule : une étiquette texte (« 12 % », « muet 3 j ») double le signal.
- **Étiquettes courtes** : nom + batterie + « vu il y a ». Pas d'identifiant Zigbee sur la carte, seulement dans le détail.
- **Épaisseur du lien = LQI** (si option B/C).
- **Légende fixe** en haut, taille d'écran téléphone prise en compte (page HTML responsive, thème sombre comme l'app mobile).
- **Sorties :** `zigbee-map.mmd` (versionné, lisible dans GitHub) et `zigbee-map.html` (autonome). Voir « Exposition de la carte » plus bas.

Aperçu du rendu cible (données fictives) :

```mermaid
flowchart TB
  classDef ok fill:#1b5e20,stroke:#66bb6a,color:#fff
  classDef warn fill:#e65100,stroke:#ffb74d,color:#fff
  classDef bad fill:#b71c1c,stroke:#ef9a9a,color:#fff
  classDef coord fill:#0d47a1,stroke:#90caf9,color:#fff

  C{{"ConBee III<br/>coordinateur"}}:::coord

  subgraph Salon
    S1["Prise TV<br/>routeur · vu 2 min"]:::ok
    S2(["Température salon<br/>batterie 78 %"]):::ok
  end
  subgraph Chambres
    B1(["Ouverture fenêtre<br/>batterie 14 %"]):::warn
    B2(["Température chambre<br/>muet depuis 3 j"]):::bad
  end
  subgraph Extérieur
    E1(["Sonde jardin<br/>batterie 52 %"]):::ok
  end

  C --- S1
  S1 --- S2
  C --- B1
  C -. lien faible .- B2
  S1 --- E1
```

---

## 🔎 Résultat de la Phase 0 (relevé du 2026-12-11)

Relevé sur l'instance réelle (ConBee III, deCONZ 2.33.2) : 27 entrées `sensors` et 8 `lights`.

| Constat | Conséquence |
|---|---|
| `reachable`, `lastseen`, `battery`, `lastannounced` présents sur tous les capteurs et lumières | Option **A** confirmée, alertes faisables |
| Aucun champ `parent`, `neighbors`, `lqi`, `rssi` dans l'API REST ; aucune table de voisinage dans une copie de `zll.db` (`source_routes` vide) | Option **B** non réalisable avec ces sources. Reste à tester WebSocket ou l'interface de deCONZ ; sinon **repli sur A** (décision déjà prévue) |
| 27 entrées `sensors` = quelques appareils physiques : un capteur Aqara expose 3 entrées (température, humidité, pression) partageant le même `nwkaddress` | La carte et les alertes regroupent par **appareil physique** (`nwkaddress`), pas par entrée |
| Les capteurs n'ont pas de pièce dans deCONZ ; les groupes ne couvrent que les lumières | Pièce déduite d'une table de correspondance versionnée (nom → pièce) |
| Appareils à surveiller dès aujourd'hui : *Interrupteur Bébé* (injoignable, batterie 1 %, vu en janv. 2024), *Interrupteur Nous* (injoignable, batterie 25 %, vu en mars 2024), *Capteur Chambre bébé* (injoignable, batterie 38 %, muet depuis le 15 nov.), lumières *Cuisine* et *Salon* (injoignables, probablement coupées à l'interrupteur mural) | Cas d'essai réels pour les règles d'alerte ; prévoir un statut « retiré / hors service » pour ne pas alerter indéfiniment sur les deux interrupteurs |

### Exigence : rapprocher chaque appareil de son item Domoticz (2026-12-11)

Les alertes et la carte doivent afficher le **libellé tel que déclaré dans Domoticz** (le nom que voit l'utilisateur dans l'app et dans les notifications), et non le nom deCONZ. Exemples de décalage possibles : trois entrées deCONZ « Capteur Cuisine » pour un seul appareil.

- **Clé de jointure :** `uniqueid` deCONZ, retrouvé dans l'identifiant de device du plugin côté Domoticz. Le script de relevé le remplace par un hachage par défaut : relancer avec `KEEP_IDS=1`. À vérifier : format exact de l'`DeviceID` créé par le plugin `Domoticz-deCONZ`.
- **Source côté Domoticz :** API JSON (`getdevices`) pour lire `idx`, `Name`, `HardwareName`, `DeviceID`, batterie et dernière mise à jour.
- **Repli :** correspondance par nom normalisé, puis table d'exceptions versionnée seulement si nécessaire (non requise d'après la mesure ci-dessous).
- **Contrôle :** liste des appareils sans correspondance dans les deux sens (deCONZ sans item Domoticz, item Domoticz sans appareil deCONZ).
- **Bénéfice annexe :** remplacer les identifiants codés en dur de `Supervision_IoT_devices.lua` (`devicesNoDataAllowed`) par des libellés.

### Rapprochement mesuré (relevé et exports Domoticz du 2026-12-11)

**27 des 27** éléments deCONZ (20 capteurs et 7 lumières ou prises) sont retrouvés dans Domoticz par `uniqueid` (champ `ID` des devices du plugin). Aucun nom n'est nécessaire pour la jointure.

- **Capteurs Aqara :** le plugin crée des devices « jumeaux » *Température - X* et *Humidité - X* (avec la batterie) ; `Devices_TempHumidity.lua` alimente ensuite les virtuels *Temp+H - X*, qui sont le libellé vu par l'utilisateur. Le libellé d'affichage d'un capteur est donc celui du *Temp+H* de sa pièce.
- **Pièces :** elles viennent des *Plans* Domoticz (premier plan hors « Appartement », préfixe « Tech - » retiré). Aucune table manuelle n'est nécessaire, sauf exceptions (devices sans plan : pression).
- **Libellés Domoticz erronés détectés grâce à la jointure :** *Pression - Chambre Nous* (idx 93) est en réalité la pression du capteur du **Salon**, et *Pression - Salle de Bain* (idx 99) celle du capteur de la **Cuisine**.
- **Orphelins côté Domoticz :** *Interrupteur Bébé* (idx 143, batterie 1 %) et *Interrupteur Nous* (idx 144, 25 %), supprimés de deCONZ mais restés dans Domoticz (non utilisés, mais lus par la supervision de batterie qui itère tous les devices), et 6 groupes `GROUP_*`.
- **`LastUpdate` des devices du plugin non fiable pour détecter un capteur muet :** le plugin les rafraîchit en bloc (ex. 08:09:13). Exemple : *Température - Chambre Bébé* indique le 11 déc. alors que le capteur est muet depuis le 15 nov. (seul le virtuel *Temp+H - Chambre Bébé* est resté au 15 nov.). La santé doit donc se lire dans deCONZ (`reachable`, `lastseen`) et s'afficher avec le libellé Domoticz.
- **Alerte existante silencieuse :** *DeconZ - Status* (idx 157) affiche « Device is not reachable », notifications désactivées.

**Décision :** pas de `zigbee_labels.yml` par défaut ; le script de correspondance lit l'API `getdevices` et `getplans` de Domoticz. Une table d'exceptions n'est créée que si le contrôle d'orphelins en révèle.

---

## 🌐 Exposition de la carte

La carte est une page HTML statique sans donnée sensible. Le point d'attention est l'**accès** : l'Apache `httpd-proxy` délègue l'authentification à Domoticz et proxifie tout `/`. Une page servie directement par Apache (alias statique) **contournerait cette authentification** sur l'accès externe.

| Option | Principe | Avantages | Limites |
|---|---|---|---|
| E1 · Page personnalisée Domoticz | Fichier posé dans `www/templates/` de Domoticz, visible dans le menu *Custom* (comme le plugin deCONZ) | Dans Domoticz, authentification gérée par Domoticz, aucun changement Apache | Nécessite un volume ou une copie dans l'image ; mécanisme exact à confirmer en Phase 0 |
| E2 · Alias Apache, LAN seulement | Alias statique sur le vhost local `:8280` uniquement | Simple, isolé de Domoticz | Pas d'accès externe, pas d'authentification |
| E3 · Dans l'app mobile | Écran de l'app (WebView sur la page, puis rendu natif possible) | Accès partout via l'auth existante, cohérent avec l'app maison | Travail côté `domotique-mobile` (plan séparé) |

**Recommandation 🟠 ARCos :** E1 d'abord (visible dans Domoticz, auth gérée), puis E3 dans un plan séparé. E2 en secours. Jamais d'alias statique sur le vhost externe.

**Générateur et hôtes :** deCONZ (Pi) et Domoticz (NAS) sont distincts. Le générateur tourne là où l'API deCONZ est joignable, puis dépose le fichier là où il est servi. À trancher en Phase 0.

**Décision 👤 (2026-12-11) : E1** (page personnalisée Domoticz). E3 (app mobile) reste un plan séparé ultérieur. Le mécanisme exact des pages *Custom* sur l'image Docker est à confirmer en Phase 0.

**👤 Gate #1 :** validation du plan complet.

---

## 🛠️ Phases

### Phase 0 — Spike en lecture seule — 📝 À faire
**Contexte :** mesurer ce que l'API deCONZ expose réellement, avant d'engager l'implémentation.
**Critères de réussite :**
- Rapport `017_reports/PHASE_0_...md` listant, par champ (`reachable`, `lastseen`, `battery`, parent/voisins, LQI), s'il est disponible et sur quels types d'appareils.
- Décision A / B / C proposée avec preuves.
- Aucune écriture sur deCONZ ni sur Domoticz.

#### T0.1 — Relever l'API deCONZ
- **Agent :** 🔵 DEVon, avec 👤 (exécution sur l'instance réelle, clé API fournie hors dépôt)
- **Fichier(s) :** `deCONZ/tools/probe_deconz.py` (nouveau, GET uniquement, clé en variable d'environnement)
- **Implémenter :** export JSON anonymisé de `/api/<key>/sensors`, `/lights`, `/config` ; liste des champs présents.

#### T0.3 — Rapprochement avec Domoticz
- **Agent :** 🔵 DEVon + 👤
- **Implémenter :** relancer le relevé avec `KEEP_IDS=1` ; export `getdevices` de Domoticz ; mesurer le taux de correspondance par `uniqueid` puis par nom.

#### T0.2 — Évaluer la topologie
- **Agent :** 🟠 ARCos
- **Implémenter :** vérifier la présence du voisinage/LQI (API, WebSocket, `zll.db` en copie) ; stabilité du format entre versions deCONZ.

**👤 Gate #0 :** choix A / B / C + validation de l'ADR 014.

---

### Phase 1 — Alertes de santé Zigbee (dzVents) — 📝 À faire
**Critères de réussite :**
- Nouveau script `Zigbee_health.lua` (ou extension de `Supervision_IoT_devices.lua`, à trancher à la Phase 0) sans modifier les autres scripts.
- Alerte unique par appareil et par jour (pas de rafale) via `domoticz.helpers.notify`.
- Seuils dans `data` (comme `seuilBattery`), liste d'exclusion explicite.
- Aucune globale implicite (contrôle du socle plan 014).

#### T1.2 — Retrait de `Supervision_IoT_devices.lua` — ✅ (décision 👤 du 2026-12-11)
- Ses deux contrôles font double emploi : la batterie est reprise par `Zigbee_health.lua`, la fraîcheur des données des équipements Zigbee aussi (lue dans deCONZ, plus fiable que le `LastUpdate` du plugin) ; les équipements non Zigbee sont couverts par `Health_check_dzVents.lua` (Tydom, Freebox, Phase, Linky).
- Elle notifiait un message par appareil et reposait sur une liste d'identifiants Domoticz codés en dur (`devicesNoDataAllowed`).
- **À faire par 👤 :** supprimer aussi la copie du script dans l'éditeur dzVents de Domoticz (le dépôt ne supprime pas les scripts de l'instance).

#### T1.1 — Règles d'alerte — ✅ (`Zigbee_health.lua`, `ZIGBEE_DEVICES`, `zigbee_inventory.py` ; 21 tests busted et 5 tests Python)
- **Agent :** 🔵 DEVon
- **Règles proposées :**
  | Règle | Seuil par défaut |
  |---|---|
  | Batterie faible | < 20 % (existant, repris) |
  | Muet | pas de donnée depuis 24 h pour un capteur périodique (différent des 7 j actuels, par type) |
  | Injoignable | `reachable = false` (si exposé) |
  | Lien faible | LQI < seuil (si option B/C) |
- **Point d'attention :** les capteurs d'ouverture n'émettent qu'au changement ; ils gardent le seuil long (liste existante `devicesNoDataAllowed`).

**À faire par 👤 avant mise en service :** créer les variables utilisateur Domoticz `deconz_host` et `deconz_apikey`, vérifier que Domoticz (NAS) joint l'API deCONZ (Pi), lancer `Zigbee Health Refresh` une fois en test.

**👤 Gate #2.**

---

### Phase 2 — Génération de la cartographie — 🔄 T2.1 et T2.2 faits, T2.3 (exposition) codée, à valider sur instance
**Critères de réussite :**
- `python deCONZ/tools/zigbee_map.py` produit `docs/diagrams/zigbee-map.mmd` et `zigbee-map.html` à partir d'un export JSON (mode hors ligne) ou de l'API (mode en ligne).
- Rendu conforme aux principes de lisibilité ci-dessus, vérifié visuellement sur écran large et téléphone.
- Pièces lues depuis les noms/groupes deCONZ ; appareils sans pièce regroupés dans « Non classé ».
- Aucune donnée sensible (clé API, adresse MAC complète) dans les sorties.

#### T2.1 — Générateur — ✅ (`deCONZ/tools/zigbee_map.py`, HTML autonome sans CDN ; Mermaid par pièce)
- **Agent :** 🔵 DEVon
- **Fichier(s) :** `deCONZ/tools/zigbee_map.py`, `deCONZ/tools/tests/`
- **Implémenter :** modèle d'appareil → graphe → Mermaid ; HTML autonome (thème sombre, légende, filtre « problèmes seulement »).

#### T2.2 — Jeu de données de référence — ✅ (`deCONZ/tools/tests/data/`, 7 tests Python)
- **Agent :** 🟢 QALvin
- **Implémenter :** export JSON fictif couvrant tous les états (OK, batterie faible, muet, injoignable, sans pièce).

#### T2.3 — Exposition de la carte (voir section dédiée) — ✅ code (`Zigbee_map.lua`, image Docker) ; 👤 à valider : la page apparaît dans le menu Custom
- **Agent :** 🔵 DEVon
- **Implémenter :** publication de `zigbee-map.html` selon l'option retenue au Gate #1 ; régénération planifiée (cron ou tâche conteneur).

**👤 Gate #2 (carte validée visuellement par le développeur).**

---

### Phase 3 — Tests — 📝 À faire
- **Agent :** 🟢 QALvin
- Tests busted du script dzVents (faux `domoticz`, plan 014) : chaque règle, absence d'alerte en double, exclusions.
- Tests Python du générateur : golden file `.mmd`, états, entrées incomplètes.
- Intégration dans la CI existante, sans seuil de couverture nouveau.

**👤 Gate #3.**

---

### Phase 4 — Documentation et clôture — 📝 À faire
- **Agent :** 🟣 DOCly
- `docs/ARCHITECTURE.md` § 5.4 et § 6 (supervision) ; `deCONZ/README.md` (outil de carte, clé API) ; ADR 014 passée `Acceptée` ; index des plans.

**👤 Gate #4 — clôture.**

---

## ⚠️ Risques

| Risque | Mitigation |
|---|---|
| Topologie non exposée par l'API | Option A livrable seule ; B optionnelle |
| Clé API deCONZ exposée | Variable d'environnement, jamais dans le dépôt ni les sorties |
| API deCONZ inaccessible depuis Domoticz (hôtes distincts) | Vérifié en Phase 0 ; sinon la supervision s'appuie sur les devices Domoticz seuls |
| Faux positifs (capteurs peu bavards) | Seuils par type + exclusions |
| Format deCONZ modifié par une mise à jour | Mode hors ligne testé sur export figé |

## 📋 Journal des gates

| Gate | Statut |
|---|---|
| #0 Choix solution (A / B / C) | ✅ A + B si faisable (2026-12-11) ; B abandonnée le 2026-12-13 (`/map` absent de deCONZ officiel), repli sur A |
| #1 Validation du plan | ✅ GO (2026-12-11) |
| #2 Code | — |
| #3 Tests | — |
| #4 Documentation | — |
