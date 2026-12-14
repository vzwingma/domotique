-- ## Santé du réseau Zigbee (deCONZ) : appareil injoignable, muet ou batterie faible.
-- ## Source : API REST deCONZ (GET /sensors et /lights). Le `LastUpdate` des devices du plugin n'est pas
-- ## fiable (rafraîchi en bloc par le plugin) : l'état est lu directement dans deCONZ.
-- ## Libellés et pièces : domoticz.helpers.ZIGBEE_DEVICES (global_data.lua), clé = uniqueid deCONZ.
-- ## Configuration : variables utilisateur Domoticz `deconz_host` (ex. http://192.168.1.10:9102) et
-- ##   `deconz_apikey`. La clé API n'est jamais journalisée.
-- ## Déclencheurs : timer quotidien à 13:50, customEvent 'Zigbee Health Refresh' (à la demande).
-- ## Sortie : au plus une notification par réponse (capteurs, lumières) et par exécution, seulement
-- ##   s'il y a quelque chose à signaler.
return {
    on = {
        timer         = { 'at 13:50' },
        customEvents  = { 'Zigbee Health Refresh' },
        httpResponses = { 'zigbee_sensors_response', 'zigbee_lights_response', 'zigbee_topology_response' },
    },
    data = {
        corrId = { initial = '' }   -- uuid de la dernière exécution, relu à la réception des réponses
    },
    logging = {
        level  = domoticz.LOG_INFO,
        marker = '[Zigbee health] '
    },
    execute = function(domoticz, item)

        -- Seuils (minutes, sauf batterie en %)
        local SEUIL_BATTERIE   = 20
        local SEUIL_MUET_PERIODIQUE = 24 * 60      -- capteurs qui émettent régulièrement
        local SEUIL_MUET_EVENEMENT  = 7 * 24 * 60  -- contacts, boutons : n'émettent qu'au changement
        local SEUIL_LUMIERE_COUPEE  = 24 * 60      -- lumière hors réseau (hors lumières murales)
        local SEUIL_LQI_FAIBLE      = 100          -- maillage : meilleur lien d'un appareil sous ce LQI

        -- Types de capteurs qui émettent périodiquement
        local PERIODIQUES = { ZHATemperature = true, ZHAHumidity = true, ZHAPressure = true }
        -- Entrées internes de deCONZ, sans appareil physique
        local IGNORES = { Daylight = true, CLIPDaylightOffset = true, ['Configuration tool'] = true }

        -- Minutes écoulées depuis un horodatage deCONZ UTC (« 2026-12-11T14:43Z »).
        -- Les deux dates passent par os.time avec isdst = false : le décalage local s'annule.
        local function minutesDepuis(lastseen)
            if type(lastseen) ~= 'string' then return nil end
            local y, mo, d, h, mi = lastseen:match('^(%d+)-(%d+)-(%d+)T(%d+):(%d+)')
            if not y then return nil end
            local vu = os.time({ year = tonumber(y), month = tonumber(mo), day = tonumber(d),
                                 hour = tonumber(h), min = tonumber(mi), sec = 0, isdst = false })
            local maintenant = os.date('!*t')
            maintenant.isdst = false
            return math.floor((os.time(maintenant) - vu) / 60)
        end

        -- Durée lisible : 45 min, 5 h, 26 j
        local function duree(minutes)
            if minutes < 120 then return minutes .. ' min' end
            if minutes < 48 * 60 then return math.floor(minutes / 60) .. ' h' end
            return math.floor(minutes / 1440) .. ' j'
        end

        -- Anomalies d'une entrée deCONZ (liste de textes), compte tenu de son type.
        local function anomalies(entry, estLumiere, murale)
            local liste = {}
            local etat = estLumiere and (entry.state or {}) or (entry.config or {})
            local minutes = minutesDepuis(entry.lastseen)
            if etat.reachable == false then
                if murale then
                    -- Lumière coupée à l'interrupteur mural : état normal, pas d'alerte
                    domoticz.log('Lumière murale hors réseau (normal) : ' .. tostring(entry.name), domoticz.LOG_DEBUG)
                elseif estLumiere then
                    if minutes ~= nil and minutes > SEUIL_LUMIERE_COUPEE then
                        liste[#liste + 1] = 'hors réseau depuis ' .. duree(minutes)
                    end
                else
                    liste[#liste + 1] = 'injoignable' .. (minutes and (' (vu il y a ' .. duree(minutes) .. ')') or '')
                end
            elseif not estLumiere and minutes ~= nil then
                local seuil = PERIODIQUES[entry.type] and SEUIL_MUET_PERIODIQUE or SEUIL_MUET_EVENEMENT
                if minutes > seuil then
                    liste[#liste + 1] = 'muet depuis ' .. duree(minutes)
                end
            end
            local batterie = (entry.config or {}).battery
            if type(batterie) == 'number' and batterie < SEUIL_BATTERIE then
                liste[#liste + 1] = 'batterie ' .. batterie .. ' %'
            end
            return liste
        end

        -- Regroupe les anomalies par libellé Domoticz (un appareil physique = plusieurs entrées).
        -- Retourne une liste triée de { label, room, anomalies }.
        local function analyser(json, estLumiere, uuid)
            local inventaire = domoticz.helpers.ZIGBEE_DEVICES
            local murales = domoticz.helpers.ZIGBEE_LUMIERES_MURALES or {}
            local parLabel, ordre = {}, {}
            for _, entry in pairs(json) do
                if type(entry) == 'table' and not IGNORES[entry.type] then
                    local connu = inventaire[entry.uniqueid]
                    if not (connu and connu.ignore) then
                        local label = connu and connu.label or ((entry.name or '?') .. ' (hors inventaire)')
                        local groupe = parLabel[label]
                        if groupe == nil then
                            groupe = { label = label, room = connu and connu.room or '', anomalies = {}, vues = {} }
                            parLabel[label] = groupe
                            ordre[#ordre + 1] = label
                        end
                        for _, texte in ipairs(anomalies(entry, estLumiere, murales[entry.uniqueid] == true)) do
                            if not groupe.vues[texte] then
                                groupe.vues[texte] = true
                                groupe.anomalies[#groupe.anomalies + 1] = texte
                            end
                        end
                    end
                end
            end
            table.sort(ordre)
            local resultat = {}
            for _, label in ipairs(ordre) do
                local groupe = parLabel[label]
                if #groupe.anomalies > 0 then resultat[#resultat + 1] = groupe end
            end
            return resultat
        end

        -- Maillage (GET /topology, facultatif) : un appareil est signalé si son MEILLEUR lien, dans les deux
        -- sens, est sous SEUIL_LQI_FAIBLE. Un lien faible isolé n'est pas signalé (maillage normal des routeurs).
        -- Les appareils absents du maillage (lumière coupée au mur, capteur muet) sont traités ailleurs.
        local function analyserMaillage(json)
            local inventaire = domoticz.helpers.ZIGBEE_DEVICES
            local labelParEui = {}
            for uid, connu in pairs(inventaire) do
                if not connu.ignore then
                    labelParEui[(uid:match('^([^-]+)') or uid):lower()] = connu
                end
            end
            local meilleur = {}
            for _, lien in ipairs(json.links or {}) do
                if type(lien) == 'table' and type(lien.lqi) == 'number' then
                    for _, eui in ipairs({ tostring(lien.source):lower(), tostring(lien.target):lower() }) do
                        if meilleur[eui] == nil or lien.lqi > meilleur[eui] then meilleur[eui] = lien.lqi end
                    end
                end
            end
            local parLabel, ordre = {}, {}
            for eui, lqi in pairs(meilleur) do
                local connu = labelParEui[eui]
                if connu and lqi < SEUIL_LQI_FAIBLE then
                    local groupe = parLabel[connu.label]
                    if groupe == nil then
                        groupe = { label = connu.label, room = connu.room or '', anomalies = {}, lqi = lqi }
                        parLabel[connu.label] = groupe
                        ordre[#ordre + 1] = connu.label
                    end
                    if lqi < groupe.lqi then groupe.lqi = lqi end
                end
            end
            table.sort(ordre)
            local resultat = {}
            for _, label in ipairs(ordre) do
                local groupe = parLabel[label]
                groupe.anomalies[1] = 'maillage faible (meilleur LQI ' .. groupe.lqi .. ')'
                resultat[#resultat + 1] = groupe
            end
            return resultat
        end

        -- Appel GET d'une ressource deCONZ. La clé API ne figure pas dans les logs.
        local function appelerDeconz(ressource, callback, uuid)
            local host = domoticz.variables(domoticz.helpers.VAR_DECONZ_HOST)
            local cle  = domoticz.variables(domoticz.helpers.VAR_DECONZ_KEY)
            if host == nil or cle == nil or host.value == nil or cle.value == nil then
                domoticz.log('[' .. uuid .. '] Variables ' .. domoticz.helpers.VAR_DECONZ_HOST .. ' et '
                    .. domoticz.helpers.VAR_DECONZ_KEY .. ' à créer dans Domoticz — abandon', domoticz.LOG_ERROR)
                return
            end
            domoticz.log('[' .. uuid .. '] Appel deCONZ /' .. ressource, domoticz.LOG_INFO)
            domoticz.openURL({
                url      = host.value .. '/api/' .. cle.value .. '/' .. ressource,
                method   = 'GET',
                headers  = { ['X-CorrId'] = uuid },
                callback = callback
            })
        end

        -- ## Déclenchement (timer ou à la demande)
        if item.isTimer or (item.isCustomEvent and item.customEvent == 'Zigbee Health Refresh') then
            local uuid = domoticz.helpers.uuid()
            domoticz.data.corrId = uuid
            appelerDeconz('sensors', 'zigbee_sensors_response', uuid)
            appelerDeconz('lights', 'zigbee_lights_response', uuid)
            appelerDeconz('topology', 'zigbee_topology_response', uuid)

        -- ## Réponses deCONZ
        elseif item.isHTTPResponse and (item.callback == 'zigbee_sensors_response' or item.callback == 'zigbee_lights_response'
                                         or item.callback == 'zigbee_topology_response') then
            -- Les en-têtes d'une réponse sont ceux du serveur : l'uuid est relu depuis domoticz.data
            local corrId = (domoticz.data.corrId ~= nil and domoticz.data.corrId ~= '') and domoticz.data.corrId or 'n/a'
            local estLumiere = (item.callback == 'zigbee_lights_response')
            local maillage = (item.callback == 'zigbee_topology_response')

            if maillage and item.statusCode ~= 200 then
                -- facultatif : un deCONZ officiel n'a pas /topology
                domoticz.log('[' .. corrId .. '] Maillage indisponible (HTTP ' .. tostring(item.statusCode)
                    .. ') — contrôle de maillage ignoré', domoticz.LOG_INFO)
                return
            end
            if item.statusCode ~= 200 then
                domoticz.log('[' .. corrId .. '] Erreur HTTP ' .. tostring(item.statusCode)
                    .. ' deCONZ (' .. item.callback .. ') — abandon', domoticz.LOG_ERROR)
                return
            end
            if item.json == nil then
                domoticz.log('[' .. corrId .. '] Réponse deCONZ absente ou non JSON — abandon', domoticz.LOG_ERROR)
                return
            end

            local problemes = maillage and analyserMaillage(item.json) or analyser(item.json, estLumiere, corrId)
            if #problemes == 0 then
                domoticz.log('[' .. corrId .. '] Zigbee : aucun appareil à signaler ('
                    .. (maillage and 'maillage' or (estLumiere and 'lumières' or 'capteurs')) .. ')', domoticz.LOG_INFO)
                return
            end

            local lignes = { 'Zigbee : ' .. #problemes .. ' appareil(s) à vérifier' }
            for _, groupe in ipairs(problemes) do
                local piece = (groupe.room ~= '') and (' (' .. groupe.room .. ')') or ''
                lignes[#lignes + 1] = '- ' .. groupe.label .. piece .. ' : ' .. table.concat(groupe.anomalies, ', ')
            end
            domoticz.helpers.notify(table.concat(lignes, '\n'), corrId, domoticz)
        end
    end
}
