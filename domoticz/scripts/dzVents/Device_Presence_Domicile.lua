return {
    on = {
        devices = { 'Présence' },
        -- Evénement poussé par le nombre de tels connectés
        customEvents = { 'Presence Domicile' },
    },
    data = {
        previousMode = { initial = '' },
        uuid = { initial = "" }
    },
    logging = {
        level = domoticz.LOG_INFO,        
        marker = "[Présence domicile] "
    },
    execute = function(domoticz, item)
        
        -- Replay de tous les scénarios jusqu'à la phase en cours, lors du changement de présence
        function replayScene(uuid, domoticz)
            local scenePhase = domoticz.globalData.scenePhase
            local scene = nil
            if scenePhase ~= nil and scenePhase ~= 'Inconnue' then
                scene = domoticz.scenes(scenePhase)
            end
            if scene ~= nil then
                domoticz.log("[" .. uuid .. "] Réactivation du scénario [" .. scenePhase .. "]", domoticz.LOG_DEBUG)
             --   domoticz.helpers.notify('[' .. scenePhase .. '] Réactivation du scénario', uuid, domoticz)
                scene.switchOn()
            else
                -- Phase non restaurée au boot ('Inconnue') ou scène absente : pas de rejeu
                domoticz.log("[" .. uuid .. "] Pas de rejeu de scénario : phase [" .. tostring(scenePhase) .. "] sans scène associée", domoticz.LOG_INFO)
            end
            -- Thermostat
            local presenceDomicile = domoticz.helpers.getPresenceDomicile(domoticz)
            local momentJournee = domoticz.helpers.getMomentJournee(domoticz)
            if(momentJournee ~= nil) then
                local tempJournee = domoticz.variables('param_temp_' .. momentJournee .. presenceDomicile).value
                domoticz.log("[" .. uuid .. "] Activation pour le " .. momentJournee .. " Temp=[" .. tempJournee .. "°]", domoticz.LOG_INFO)
                domoticz.devices(domoticz.helpers.DEVICE_TYDOM_THERMOSTAT).updateSetPoint(tempJournee)
            end
        end        
        
        -- Changement du mode de domicile suivant la Présence
        function updatePresenceDomicile(presenceTels, domoticz)
            
            local presenceDomicile = domoticz.helpers.getPresenceDomicile(domoticz)
            local presenceDomDevice = domoticz.devices(domoticz.helpers.DEVICE_PRESENCE)
            if(presenceDomDevice == nil) then
                domoticz.log("[" .. tostring(domoticz.data.uuid) .. "] Device Présence Domicile introuvable : " .. tostring(domoticz.helpers.DEVICE_PRESENCE) .. " -> aucun changement de mode", domoticz.LOG_ERROR)
                return
            end
            -- mode domicile = absent
            if(presenceDomicile == '' and presenceTels == false) then
                domoticz.log("[" .. tostring(domoticz.data.uuid) .. "] 0 présent -> Passage en mode Absent", domoticz.LOG_INFO)
                presenceDomDevice.setLevel('Absents')
            elseif(presenceDomicile == '_abs' and presenceTels) then
                domoticz.log("[" .. tostring(domoticz.data.uuid) .. "] Au moins un présent -> Retour au mode précédent Présent " .. tostring(presenceDomDevice.lastLevel), domoticz.LOG_INFO)
                presenceDomDevice.setLevel(presenceDomDevice.lastLevel)
            end
        end        
        
        -- Notification depuis ailleurs dans le système (nb de tels connectés)
        if(item.isCustomEvent) then
            domoticz.data.uuid = item.json.uuid
            domoticz.log("[" .. domoticz.data.uuid .. "] Réception de l'événement [" .. item.customEvent .. "] : " .. tostring(item.json.data), domoticz.LOG_DEBUG)
            updatePresenceDomicile(item.json.data, domoticz)
            
        elseif(item.isDevice) then
            domoticz.data.uuid = domoticz.helpers.uuid()
            -- Notification lors du changement de présence, si changement
            local presenceDomDevice = domoticz.devices(domoticz.helpers.DEVICE_PRESENCE)
            if(presenceDomDevice.levelName ~= domoticz.data.previousMode) then
                domoticz.log('[' .. domoticz.data.uuid .. '][' .. domoticz.globalData.scenePhase .. '] Changement Domicile : ' .. item.levelName, domoticz.LOG_INFO)
                domoticz.helpers.notify('[' .. domoticz.globalData.scenePhase .. '] Changement Domicile : ' .. item.levelName, domoticz.data.uuid, domoticz)
                replayScene(domoticz.data.uuid, domoticz)
            end
            domoticz.data.previousMode = presenceDomDevice.levelName
        end
    end
}