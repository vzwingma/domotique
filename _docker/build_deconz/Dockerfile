# deCONZ + plugin REST avec l'endpoint GET /api/<clé>/topology (voisins, LQI) — plan 018
# La version de l'image de base DOIT correspondre à celle du cœur deCONZ pour laquelle le plugin est compilé
# (voir DECONZ_VERSION dans .github/workflows/build-deconz.yml). Jamais `latest`.
ARG DECONZ_VERSION=2.33.2
FROM deconzcommunity/deconz:${DECONZ_VERSION}

LABEL vzwingma.domatic.deconz.image.authors="vincent.zwingmann@github.com"

# Plugin REST compilé par la CI depuis vzwingma/deCONZ-rest-plugin (SHA épinglé dans le workflow)
COPY --chmod=644 libde_rest_plugin.so /usr/share/deCONZ/plugins/libde_rest_plugin.so
