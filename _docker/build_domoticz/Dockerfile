FROM domoticz/domoticz:latest
# Construit à partir de domoticz/domoticz:latest

LABEL vzwingma.domatic.domoticz.image.authors="vincent.zwingmann@github.com"

RUN apt-get update && \
	apt-get upgrade -y && \
	apt-get install -y python3-dev && \
	apt-get install -y curl && \
	apt-get clean

# Scripts dzVents : copie de référence du dépôt (NON chargée par Domoticz).
# generated_scripts est une SORTIE régénérée depuis la base à chaque rechargement des événements :
# tout fichier déposé là est supprimé. Les scripts sont chargés dans l'éditeur par
# `docker exec domoticz dzvents_sync import` (voir README, ADR 013).
RUN mkdir -p /opt/domoticz/userdata/scripts/dzVents/data/
RUN mkdir -p /opt/domoticz/userdata/scripts/dzVents/generated_scripts
COPY *.lua /opt/domoticz/dzvents-repo/
COPY dzvents_sync.py /usr/local/bin/dzvents_sync
RUN chmod +x /usr/local/bin/dzvents_sync
# Lien dans le répertoire d'arrivée d'un shell root (/opt/domoticz) : `./dzvents_sync diff`
RUN ln -s /usr/local/bin/dzvents_sync /opt/domoticz/dzvents_sync

# Carte du réseau Zigbee : générateur lancé par Zigbee_map.lua, sortie dans www/templates (page Custom)
RUN mkdir -p /opt/domoticz/zigbee-map
COPY zigbee_map.py /opt/domoticz/zigbee-map/zigbee_map.py

# Intégration du plugin Linky
RUN mkdir -p /opt/domoticz/userdata/plugins/DomoticzLinky
COPY linky/plugin.py /opt/domoticz/userdata/plugins/DomoticzLinky
RUN chmod +x /opt/domoticz/userdata/plugins/DomoticzLinky/plugin.py

# Intégration du plugin deCONZ
RUN mkdir -p /opt/domoticz/userdata/plugins/Domoticz-deCONZ
COPY deconz/*.py /opt/domoticz/userdata/plugins/Domoticz-deCONZ
RUN chmod +x /opt/domoticz/userdata/plugins/Domoticz-deCONZ/plugin.py