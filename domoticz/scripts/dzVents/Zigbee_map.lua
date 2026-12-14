-- ## Carte du réseau Zigbee (pages Custom de Domoticz, menu « Custom » > ZigbeeMap et ZigbeeMapTechnique).
-- ## Récupère /sensors et /lights de deCONZ (mêmes variables que Zigbee_health : `deconz_host`,
-- ##   `deconz_apikey`), écrit les réponses brutes dans /tmp, puis lance le générateur Python embarqué
-- ##   dans l'image (/opt/domoticz/zigbee-map/zigbee_map.py) qui écrit www/templates/ZigbeeMap.html (vue par pièce)
-- ##   et, si deCONZ expose GET /topology (image 2.33.2-topology), ZigbeeMapTechnique.html (maillage, LQI).
-- ##   La clé API n'apparaît ni dans la commande ni dans les logs (les réponses passent par des fichiers).
-- ## Déclencheurs : timer quotidien 13:55, customEvent 'Zigbee Map Refresh' (bouton « Actualiser » de la page).
return {
    on = {
        timer         = { 'at 13:55' },
        customEvents  = { 'Zigbee Map Refresh' },
        httpResponses = { 'zigbee_map_sensors', 'zigbee_map_lights', 'zigbee_map_topology' },
    },
    data = {
        corrId = { initial = '' }
    },
    logging = {
        level  = domoticz.LOG_INFO,
        marker = '[Zigbee map] '
    },
    execute = function(domoticz, item)

        local FICHIER_SENSORS = '/tmp/zigbee_map_sensors.json'
        local FICHIER_LIGHTS  = '/tmp/zigbee_map_lights.json'
        local FICHIER_TOPO    = '/tmp/zigbee_map_topology.json'   -- facultatif : GET /topology (deCONZ patché)
        local GENERATEUR      = '/opt/domoticz/zigbee-map/zigbee_map.py'
        local INVENTAIRE      = '/opt/domoticz/dzvents-repo/global_data.lua'
        local SORTIE          = '/opt/domoticz/www/templates/ZigbeeMap'

        local function existe(chemin)
            local f = io.open(chemin, 'r')
            if f then f:close() return true end
            return false
        end

        local function ecrire(chemin, contenu)
            local f, err = io.open(chemin, 'w')
            if not f then return false, err end
            f:write(contenu)
            f:close()
            return true
        end

        local function appeler(ressource, callback, uuid)
            local host = domoticz.variables(domoticz.helpers.VAR_DECONZ_HOST)
            local cle  = domoticz.variables(domoticz.helpers.VAR_DECONZ_KEY)
            if host == nil or cle == nil or host.value == nil or cle.value == nil then
                domoticz.log('[' .. uuid .. '] Variables ' .. domoticz.helpers.VAR_DECONZ_HOST .. ' et '
                    .. domoticz.helpers.VAR_DECONZ_KEY .. ' à créer dans Domoticz — abandon', domoticz.LOG_ERROR)
                return false
            end
            domoticz.log('[' .. uuid .. '] Appel deCONZ /' .. ressource, domoticz.LOG_INFO)
            domoticz.openURL({
                url      = host.value .. '/api/' .. cle.value .. '/' .. ressource,
                method   = 'GET',
                callback = callback
            })
            return true
        end

        -- ## Déclenchement (timer ou bouton de la page)
        if item.isTimer or (item.isCustomEvent and item.customEvent == 'Zigbee Map Refresh') then
            local uuid = domoticz.helpers.uuid()
            domoticz.data.corrId = uuid
            os.remove(FICHIER_SENSORS)
            os.remove(FICHIER_LIGHTS)
            os.remove(FICHIER_TOPO)
            if appeler('sensors', 'zigbee_map_sensors', uuid) then
                appeler('lights', 'zigbee_map_lights', uuid)
                appeler('topology', 'zigbee_map_topology', uuid)
            end

        -- ## Réponses deCONZ : fichier brut, puis génération quand les deux sont arrivés
        elseif item.isHTTPResponse then
            local corrId = (domoticz.data.corrId ~= nil and domoticz.data.corrId ~= '') and domoticz.data.corrId or 'n/a'
            local topologie = (item.callback == 'zigbee_map_topology')
            if topologie and item.statusCode ~= 200 then
                -- facultatif : un deCONZ officiel n'a pas /topology, la carte par pièce reste générée
                domoticz.log('[' .. corrId .. '] Topologie indisponible (HTTP ' .. tostring(item.statusCode)
                    .. ') — carte par pièce seulement', domoticz.LOG_INFO)
                return
            end
            if item.statusCode ~= 200 or type(item.data) ~= 'string' or item.data == '' then
                domoticz.log('[' .. corrId .. '] Erreur deCONZ (' .. item.callback .. ', HTTP '
                    .. tostring(item.statusCode) .. ') — carte non régénérée', domoticz.LOG_ERROR)
                return
            end
            local chemin = FICHIER_LIGHTS
            if item.callback == 'zigbee_map_sensors' then chemin = FICHIER_SENSORS
            elseif topologie then chemin = FICHIER_TOPO end
            local ok, err = ecrire(chemin, item.data)
            if not ok then
                domoticz.log('[' .. corrId .. '] Écriture ' .. chemin .. ' impossible : ' .. tostring(err), domoticz.LOG_ERROR)
                return
            end
            if existe(FICHIER_SENSORS) and existe(FICHIER_LIGHTS) then
                domoticz.log('[' .. corrId .. '] Génération de la carte Zigbee', domoticz.LOG_INFO)
                local commande = 'python3 ' .. GENERATEUR .. ' --sensors ' .. FICHIER_SENSORS
                    .. ' --lights ' .. FICHIER_LIGHTS .. ' --inventaire ' .. INVENTAIRE
                    .. ' --format fragment --sortie ' .. SORTIE
                if existe(FICHIER_TOPO) then
                    commande = commande .. ' --topologie ' .. FICHIER_TOPO   -- produit aussi ZigbeeMapTechnique.html
                end
                domoticz.executeShellCommand(commande)
            end
        end
    end
}
