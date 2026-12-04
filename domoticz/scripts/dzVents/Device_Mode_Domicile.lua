return {
    on = {
        devices = { 'Mode' },
    },
    data = {
        previousMode = { initial = '' },
        uuid = { initial = "" }
    },
    logging = {
        level = domoticz.LOG_INFO,
        marker = "[Mode Domicile] "
    },
    execute = function(domoticz, device)

        -- Replay de tous les scénarios jusqu'à la phase en cours, mais en mode "Normal"
        function replaySceneInNormal(uuid, domoticz)
            local scenePhase = domoticz.globalData.scenePhase
            local scene = nil
            if scenePhase ~= nil and scenePhase ~= 'Inconnue' then
                scene = domoticz.scenes(scenePhase)
            end
            if scene ~= nil then
                domoticz.log("[" .. uuid .. "] Réactivation du scénario [" .. scenePhase .. "]", domoticz.LOG_DEBUG)
                scene.switchOn()
            else
                -- Phase non restaurée au boot ('Inconnue') ou scène absente : pas de rejeu
                domoticz.log("[" .. uuid .. "] Pas de rejeu de scénario : phase [" .. tostring(scenePhase) .. "] sans scène associée", domoticz.LOG_INFO)
            end
            -- Thermostat
            local tempMatin = domoticz.variables(domoticz.helpers.VAR_TEMPERATURE_MATIN).value
            domoticz.log("[" .. uuid .. "] Activation pour la journée Temp=[" .. tempMatin .. "°]", domoticz.LOG_DEBUG)
            domoticz.devices(domoticz.helpers.DEVICE_TYDOM_THERMOSTAT).updateSetPoint(tempMatin)
        end


        domoticz.data.uuid = domoticz.helpers.uuid()
        local modeDomicile = device.levelName
        
        -- Notification lors du changement de mode, si changement
        if(modeDomicile ~= domoticz.data.previousMode) then
            domoticz.helpers.notify('Changement Mode : ' .. device.levelName, domoticz.data.uuid, domoticz)
            -- Activation si passage en mode "Normal" , dans ce cas, on rejoue le scénario de la journée
            if(modeDomicile == 'Normal') then
               replaySceneInNormal(domoticz.data.uuid, domoticz)
            end
            -- Mise à jour de l'état précédent après traitement
            domoticz.data.previousMode = modeDomicile
            
        end
    end
}