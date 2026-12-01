-- T2.2 — Helpers de global_data.lua (DEV-4 : Tydom, prérequis ; DEV-5 : groupes).
-- Chaque test repart d'un `global_data` frais (fake.new() recharge le module) : aucun état partagé.
-- L'aléatoire de helpers.uuid() est initialisé de façon fixe ; aucune horloge réelle (temps du faux).
local loader = require('loader')
local fake = require('fake_domoticz')
local support = require('spec_support')

describe('T2.2 — helpers de global_data.lua', function()
  local dz, helpers

  before_each(function()
    support.seedRandom()
    dz = fake.new()
    helpers = dz.helpers
  end)

  -- -------------------------------------------------------------------------------------------
  describe('uuid', function()
    -- T2b.4 (B1, B3) : uuid() renvoie UNE valeur (la chaîne, pas le compteur de string.gsub) et un
    -- UUID v4 : chiffre de version `4` au 3e groupe, variante 8..b au 4e groupe, hexadécimal minuscule.
    -- Motif écrit ici en clair (indépendant de support.isUuidShape) : `%x` accepte aussi les majuscules,
    -- d'où le contrôle de casse séparé.
    local V4_PATTERN = '^%x%x%x%x%x%x%x%x%-%x%x%x%x%-4%x%x%x%-[89ab]%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$'

    it('respecte la forme UUID v4 (8-4-4-4-12, version 4, variante 8..b, minuscules)', function()
      for i = 1, 50 do
        local value = helpers.uuid()
        assert.is_true(support.isUuidShape(value), 'forme invalide au tirage ' .. i .. ' : ' .. tostring(value))
        assert.are.equal(36, #value)
      end
    end)

    it('renvoie une seule valeur (pas le compteur de remplacements de string.gsub)', function()
      assert.are.equal(1, select('#', helpers.uuid()))
      assert.is_string((helpers.uuid()))
    end)

    it('200 tirages : tous conformes v4 (version 4, variante 8..b, minuscules)', function()
      for i = 1, 200 do
        local value = helpers.uuid()
        assert.is_true(value:match(V4_PATTERN) ~= nil, 'non v4 au tirage ' .. i .. ' : ' .. tostring(value))
        assert.are.equal(value:lower(), value, 'majuscules au tirage ' .. i)
        assert.is_true(support.isUuidShape(value), 'isUuidShape divergent au tirage ' .. i)
      end
    end)

    it('une valeur d\'ancien format (version 8, non v4) est rejetée par le validateur du support', function()
      assert.is_false(support.isUuidShape('bc10a3e7-b9c1-85ae-f968-f582b2a115fc'), 'version 8 acceptée')
      assert.is_false(support.isUuidShape('bc10a3e7-b9c1-45ae-c968-f582b2a115fc'), 'variante c acceptée')
      assert.is_false(support.isUuidShape('BC10A3E7-B9C1-45AE-B968-F582B2A115FC'), 'majuscules acceptées')
      assert.is_true(support.isUuidShape('bc10a3e7-b9c1-45ae-b968-f582b2a115fc'), 'v4 valide rejeté')
    end)

    it('produit des valeurs distinctes sur 1000 tirages', function()
      local seen, duplicates = {}, 0
      for _ = 1, 1000 do
        local value = helpers.uuid()
        if seen[value] then duplicates = duplicates + 1 end
        seen[value] = true
      end
      assert.are.equal(0, duplicates, 'doublons détectés sur 1000 tirages')
    end)
  end)

  -- -------------------------------------------------------------------------------------------
  describe('getMomentJournee', function()
    local EXPECTED = {
      { 'PreparationChauffage', 'matin' }, { 'Reveil', 'matin' }, { 'Journee', 'matin' },
      { 'Journee Ete', 'matin' }, { 'Journee Vacs', 'matin' },
      { 'Soiree', 'soir' }, { 'Nuit', 'soir' }, { 'Nuit 2', 'soir' },
    }
    for _, case in ipairs(EXPECTED) do
      it('phase [' .. case[1] .. '] -> ' .. case[2], function()
        dz.globalData.scenePhase = case[1]
        assert.are.equal(case[2], helpers.getMomentJournee(dz))
      end)
    end

    it('Inconnue -> nil (DEV-2)', function()
      dz.globalData.scenePhase = 'Inconnue'
      assert.is_nil(helpers.getMomentJournee(dz))
    end)

    it('scenePhase nil -> nil sans erreur', function()
      dz.globalData.scenePhase = nil
      assert.is_nil(helpers.getMomentJournee(dz))
    end)

    it('phase inconnue ou casse différente -> nil', function()
      for _, phase in ipairs({ 'Nuit 3', 'nuit', 'JOURNEE', '' }) do
        dz.globalData.scenePhase = phase
        assert.is_nil(helpers.getMomentJournee(dz), 'phase : "' .. phase .. '"')
      end
    end)
  end)

  -- -------------------------------------------------------------------------------------------
  describe('getModeDomicile / getPresenceDomicile', function()
    it('getModeDomicile : Normal -> "", Vacances -> _vacs, Summer -> _ete', function()
      local suffixes = { Normal = '', Vacances = '_vacs', Summer = '_ete' }
      for mode, suffix in pairs(suffixes) do
        dz.fake.addDevice(helpers.DEVICE_MODE_DOMICILE, { levelName = mode })
        assert.are.equal(suffix, helpers.getModeDomicile(dz), 'mode ' .. mode)
      end
    end)

    it('getModeDomicile : mode inconnu -> suffixe vide', function()
      dz.fake.addDevice(helpers.DEVICE_MODE_DOMICILE, { levelName = 'Autre' })
      assert.are.equal('', helpers.getModeDomicile(dz))
    end)

    it('getPresenceDomicile : Présents -> "", Absents -> _abs', function()
      dz.fake.addDevice(helpers.DEVICE_PRESENCE, { levelName = 'Présents' })
      assert.are.equal('', helpers.getPresenceDomicile(dz))
      dz.fake.addDevice(helpers.DEVICE_PRESENCE, { levelName = 'Absents' })
      assert.are.equal('_abs', helpers.getPresenceDomicile(dz))
    end)

    it('getPresenceDomicile : niveau inconnu -> suffixe vide', function()
      dz.fake.addDevice(helpers.DEVICE_PRESENCE, { levelName = 'Autre' })
      assert.are.equal('', helpers.getPresenceDomicile(dz))
    end)

    -- B2 (plan 014 T2b.1) : device absent -> suffixe par défaut '' (Présents / Normal) + LOG_ERROR
    -- portant le nom du device ; plus d'erreur Lua. Config_check signale aussi ce prérequis au boot.
    it('getPresenceDomicile : device Présence absent -> "" et LOG_ERROR avec le nom du device', function()
      assert.are.equal('', helpers.getPresenceDomicile(dz))
      local errors = support.logsAtLevel(dz, dz.LOG_ERROR)
      assert.are.equal(1, #errors, 'un seul LOG_ERROR attendu')
      assert.is_true(tostring(errors[1].message):find(helpers.DEVICE_PRESENCE, 1, true) ~= nil,
        'nom du device absent du message : ' .. tostring(errors[1].message))
    end)

    it('getModeDomicile : device Mode absent -> "" et LOG_ERROR avec le nom du device', function()
      assert.are.equal('', helpers.getModeDomicile(dz))
      local errors = support.logsAtLevel(dz, dz.LOG_ERROR)
      assert.are.equal(1, #errors, 'un seul LOG_ERROR attendu')
      assert.is_true(tostring(errors[1].message):find(helpers.DEVICE_MODE_DOMICILE, 1, true) ~= nil,
        'nom du device absent du message : ' .. tostring(errors[1].message))
    end)

    it('device présent : aucun LOG_ERROR (Présence et Mode)', function()
      dz.fake.addDevice(helpers.DEVICE_PRESENCE, { levelName = 'Absents' })
      dz.fake.addDevice(helpers.DEVICE_MODE_DOMICILE, { levelName = 'Vacances' })
      assert.are.equal('_abs', helpers.getPresenceDomicile(dz))
      assert.are.equal('_vacs', helpers.getModeDomicile(dz))
      assert.are.equal(0, #support.logsAtLevel(dz, dz.LOG_ERROR))
    end)

    it('levelName nil : suffixe vide sans erreur (tostring dans le log INFO)', function()
      dz.fake.addDevice(helpers.DEVICE_PRESENCE, {})
      dz.fake.addDevice(helpers.DEVICE_MODE_DOMICILE, {})
      assert.are.equal('', helpers.getPresenceDomicile(dz))
      assert.are.equal('', helpers.getModeDomicile(dz))
    end)
  end)

  -- -------------------------------------------------------------------------------------------
  describe('isWeekEnd', function()
    it('vrai le dimanche (1) et le samedi (7)', function()
      for _, wday in ipairs({ 1, 7 }) do
        dz.fake.setTime{ wday = wday }
        assert.is_true(helpers.isWeekEnd(dz), 'wday ' .. wday)
      end
    end)

    it('faux du lundi (2) au vendredi (6)', function()
      for wday = 2, 6 do
        dz.fake.setTime{ wday = wday }
        assert.is_false(helpers.isWeekEnd(dz), 'wday ' .. wday)
      end
    end)
  end)

  -- -------------------------------------------------------------------------------------------
  describe('isJourFerie', function()
    it('liste nil -> false et émet JoursFeries Refresh', function()
      dz.globalData.joursFeries = nil
      assert.is_false(helpers.isJourFerie(dz))
      assert.are.equal(1, #dz.fake.calls.emitEvent)
      assert.are.equal('JoursFeries Refresh', dz.fake.calls.emitEvent[1].event)
    end)

    it('liste vide -> false et émet JoursFeries Refresh', function()
      dz.globalData.joursFeries = {}
      assert.is_false(helpers.isJourFerie(dz))
      assert.are.equal(1, #dz.fake.calls.emitEvent)
      assert.are.equal('JoursFeries Refresh', dz.fake.calls.emitEvent[1].event)
    end)

    it('jour férié (clé YYYY-MM-DD du jour courant) -> true, sans événement', function()
      dz.fake.setTime{ year = 2026, month = 12, day = 25 }
      dz.globalData.joursFeries = { ['2026-12-25'] = true }
      assert.is_true(helpers.isJourFerie(dz))
      assert.are.equal(0, #dz.fake.calls.emitEvent)
    end)

    it('jour non férié -> false, sans événement', function()
      dz.globalData.joursFeries = { ['2026-12-25'] = true }
      assert.is_false(helpers.isJourFerie(dz)) -- temps par défaut : 2026-01-07
      assert.are.equal(0, #dz.fake.calls.emitEvent)
    end)

    it('clé avec mois et jour sur deux chiffres (zéros de tête)', function()
      dz.globalData.joursFeries = { ['2026-01-07'] = true }
      assert.is_true(helpers.isJourFerie(dz))
    end)

    it('une valeur autre que true ne compte pas comme jour férié', function()
      dz.globalData.joursFeries = { ['2026-01-07'] = false, ['2026-01-08'] = true }
      assert.is_false(helpers.isJourFerie(dz))
    end)
  end)

  -- -------------------------------------------------------------------------------------------
  describe('getLevelFromState', function()
    it('device nil -> nil', function()
      assert.is_nil(helpers.getLevelFromState(nil))
    end)

    it('On avec niveau -> niveau', function()
      assert.are.equal(35, helpers.getLevelFromState({ state = 'On', level = 35 }))
    end)

    it('On sans niveau (simple switch) -> 100', function()
      assert.are.equal(100, helpers.getLevelFromState({ state = 'On' }))
    end)

    it('Off -> 0, même avec un niveau mémorisé', function()
      assert.are.equal(0, helpers.getLevelFromState({ state = 'Off' }))
      assert.are.equal(0, helpers.getLevelFromState({ state = 'Off', level = 50 }))
    end)
  end)

  -- -------------------------------------------------------------------------------------------
  describe('httpErrorClass', function()
    local CLASSES = {
      { 'OK', { 200, 201, 204, 299 } },
      { 'TIMEOUT/CONNEXION', { 0 } },
      { 'ERREUR_CLIENT', { 400, 401, 404, 499 } },
      { 'ERREUR_SERVEUR', { 500, 503, 504, 599, 600 } },
      { 'INCONNU', { 100, 199, 300, 301, 399 } },
    }
    for _, case in ipairs(CLASSES) do
      it('classe ' .. case[1] .. ' : ' .. table.concat(case[2], ', '), function()
        for _, code in ipairs(case[2]) do
          assert.are.equal(case[1], helpers.httpErrorClass(code), 'code ' .. code)
        end
      end)
    end

    it('code nil -> TIMEOUT/CONNEXION', function()
      assert.are.equal('TIMEOUT/CONNEXION', helpers.httpErrorClass(nil))
    end)
  end)

  -- -------------------------------------------------------------------------------------------
  describe('tabContainsItem / getNodeFromJSonTreeByName', function()
    it('tabContainsItem : présent -> true, absent -> false, vide -> false', function()
      assert.is_true(helpers.tabContainsItem({ 'a', 'b' }, 'b', dz))
      assert.is_false(helpers.tabContainsItem({ 'a', 'b' }, 'c', dz))
      assert.is_false(helpers.tabContainsItem({}, 'a', dz))
    end)

    it('getNodeFromJSonTreeByName : trouve le node par son nom', function()
      local tree = { { name = 'a', v = 1 }, { name = 'b', v = 2 } }
      assert.are.equal(2, helpers.getNodeFromJSonTreeByName(tree, 'b').v)
    end)

    it('getNodeFromJSonTreeByName : nom absent ou arbre vide -> nil', function()
      assert.is_nil(helpers.getNodeFromJSonTreeByName({ { name = 'a' } }, 'z'))
      assert.is_nil(helpers.getNodeFromJSonTreeByName({}, 'a'))
    end)
  end)

  -- -------------------------------------------------------------------------------------------
  describe('getLinkyDevices', function()
    it('retourne les devices dont le nom commence par le préfixe Linky (ordre des noms)', function()
      dz.fake.addDevice('Linky 02', { idx = 12 })
      dz.fake.addDevice('Linky 01', { idx = 11 })
      dz.fake.addDevice('Linky', { idx = 10 })
      dz.fake.addDevice('Autre', { idx = 1 })
      local found = helpers.getLinkyDevices(dz)
      assert.are.equal(3, #found)
      assert.are.equal('Linky', found[1].name)
      assert.are.equal('Linky 01', found[2].name)
      assert.are.equal('Linky 02', found[3].name)
    end)

    it('ignore les noms qui ne commencent pas par le préfixe (préfixe sensible à la casse)', function()
      dz.fake.addDevice('Prise Linky', {})
      dz.fake.addDevice('linky 01', {})
      assert.are.same({}, helpers.getLinkyDevices(dz))
    end)

    it('aucun device -> liste vide', function()
      assert.are.same({}, helpers.getLinkyDevices(dz))
    end)
  end)

  -- -------------------------------------------------------------------------------------------
  describe('Tydom : TYDOM_DEVICES et mappings (DEV-4)', function()
    local function sortedKeys(set)
      local keys = {}
      for key in pairs(set) do keys[#keys + 1] = key end
      table.sort(keys)
      return keys
    end

    it('DEVICES_TOUS_VOLETS et TYDOM_DEVICES.volets désignent les mêmes volets', function()
      local fromList = {}
      for _, name in ipairs(helpers.DEVICES_TOUS_VOLETS) do fromList[name] = true end
      assert.are.same(sortedKeys(helpers.TYDOM_DEVICES.volets), sortedKeys(fromList))
    end)

    it('chaque constante DEVICE_VOLET_* est un volet connu de TYDOM_DEVICES', function()
      local count = 0
      for key, value in pairs(helpers) do
        if key:match('^DEVICE_VOLET_') then
          count = count + 1
          assert.is_table(helpers.TYDOM_DEVICES.volets[value], key .. ' absent de TYDOM_DEVICES.volets')
        end
      end
      assert.is_true(count >= 4, 'constantes DEVICE_VOLET_* trouvées : ' .. count)
    end)

    it('aller-retour : nom Domoticz -> ids Tydom -> nom Domoticz (ids en chaînes, comme les headers HTTP)', function()
      for _, name in ipairs(helpers.DEVICES_TOUS_VOLETS) do
        local ids = helpers.getTydomDeviceNumberFromDzItem(name, dz)
        assert.is_not_nil(ids.deviceId, name .. ' : deviceId manquant')
        assert.is_not_nil(ids.endpointId, name .. ' : endpointId manquant')
        local back = helpers.getDzItemFromTydomDeviceId(tostring(ids.deviceId), tostring(ids.endpointId), dz)
        assert.are.equal(name, back, 'aller-retour cassé pour ' .. name)
      end
    end)

    it('les couples (deviceId, endpointId) sont uniques entre volets', function()
      local seen = {}
      for name, ids in pairs(helpers.TYDOM_DEVICES.volets) do
        local key = tostring(ids.deviceId) .. '/' .. tostring(ids.endpointId)
        assert.is_nil(seen[key], name .. ' duplique le couple de ' .. tostring(seen[key]))
        seen[key] = name
      end
    end)

    it('nom Domoticz inconnu -> table vide ; ids inconnus -> nil', function()
      assert.are.same({}, helpers.getTydomDeviceNumberFromDzItem('Volet Fantome', dz))
      assert.is_nil(helpers.getDzItemFromTydomDeviceId('1', '2', dz))
    end)

    it('ids numériques non reconnus (seuls les ids en chaîne des headers HTTP le sont)', function()
      local ids = helpers.TYDOM_DEVICES.volets[helpers.DEVICE_VOLET_SALON_G]
      assert.is_nil(helpers.getDzItemFromTydomDeviceId(ids.deviceId, ids.endpointId, dz))
    end)

    it('getTydomHeatURI se calcule depuis TYDOM_DEVICES.thermostat (source unique)', function()
      local ids = helpers.TYDOM_DEVICES.thermostat
      assert.are.equal('/device/' .. ids.deviceId .. '/endpoints/' .. ids.endpointId, helpers.getTydomHeatURI(dz))
      ids.deviceId, ids.endpointId = 111, 222 -- remplacement matériel simulé : seule la table change
      assert.are.equal('/device/111/endpoints/222', helpers.getTydomHeatURI(dz))
    end)

    it('aucun script hors global_data ne code en dur un deviceId/endpointId Tydom', function()
      local needles = {}
      local function collect(ids)
        needles[tostring(ids.deviceId)] = true
        needles[tostring(ids.endpointId)] = true
      end
      collect(helpers.TYDOM_DEVICES.thermostat)
      for _, ids in pairs(helpers.TYDOM_DEVICES.volets) do collect(ids) end

      local checked = 0
      for _, name in ipairs(loader.listScripts()) do
        if name ~= 'global_data' then
          checked = checked + 1
          local source = support.readScript(name)
          for needle in pairs(needles) do
            assert.is_nil(source:find(needle, 1, true), name .. '.lua contient l\'id Tydom en dur : ' .. needle)
          end
        end
      end
      assert.is_true(checked >= 31, 'scripts contrôlés : ' .. checked)
    end)
  end)

  -- -------------------------------------------------------------------------------------------
  describe('verifyGroupeFromItem (DEV-5)', function()
    local GROUPE = '[Grp] Test'
    local ITEMS = { 'Item A', 'Item B' }

    local function commands() return dz.fake.calls.commands end
    local function errorLogs() return support.logsAtLevel(dz, dz.LOG_ERROR) end

    it('réaligne silencieusement le groupe quand tous les items partagent un niveau différent', function()
      dz.fake.addDevice('Item A', { state = 'On', level = 40 })
      dz.fake.addDevice('Item B', { state = 'On', level = 40 })
      dz.fake.addDevice(GROUPE, { state = 'On', level = 0 })

      helpers.verifyGroupeFromItem(GROUPE, ITEMS, 'uuid-test', dz)

      assert.are.equal(1, #commands())
      assert.are.equal(GROUPE, commands()[1].target)
      assert.are.equal('setLevel', commands()[1].command)
      assert.are.equal(40, commands()[1].args[1])
      assert.is_true(commands()[1].silent, 'le réalignement doit être silencieux (.silent())')
      assert.is_true(support.anyLogContains(dz, 'uuid-test'), 'uuid absent des journaux')
    end)

    it('tous les items Off et groupe On -> réaligne à 0', function()
      dz.fake.addDevice('Item A', { state = 'Off' })
      dz.fake.addDevice('Item B', { state = 'Off' })
      dz.fake.addDevice(GROUPE, { state = 'On', level = 80 })
      helpers.verifyGroupeFromItem(GROUPE, ITEMS, 'u', dz)
      assert.are.equal(1, #commands())
      assert.are.equal(0, commands()[1].args[1])
      assert.is_true(commands()[1].silent)
    end)

    it('items simples On/Off sans niveau (lampes) : On = 100', function()
      dz.fake.addDevice('Item A', { state = 'On' })
      dz.fake.addDevice('Item B', { state = 'On' })
      dz.fake.addDevice(GROUPE, { state = 'Off' })
      helpers.verifyGroupeFromItem(GROUPE, ITEMS, 'u', dz)
      assert.are.equal(100, commands()[1].args[1])
    end)

    it('aucune action si les niveaux des items diffèrent', function()
      dz.fake.addDevice('Item A', { state = 'On', level = 40 })
      dz.fake.addDevice('Item B', { state = 'On', level = 60 })
      dz.fake.addDevice(GROUPE, { state = 'On', level = 0 })
      helpers.verifyGroupeFromItem(GROUPE, ITEMS, 'u', dz)
      assert.are.equal(0, #commands())
    end)

    it('aucune action si le groupe est déjà aligné', function()
      dz.fake.addDevice('Item A', { state = 'On', level = 40 })
      dz.fake.addDevice('Item B', { state = 'On', level = 40 })
      dz.fake.addDevice(GROUPE, { state = 'On', level = 40 })
      helpers.verifyGroupeFromItem(GROUPE, ITEMS, 'u', dz)
      assert.are.equal(0, #commands())
    end)

    it('item manquant -> aucune action et journal LOG_ERROR', function()
      dz.fake.addDevice('Item A', { state = 'On', level = 40 })
      dz.fake.addDevice(GROUPE, { state = 'On', level = 0 })
      helpers.verifyGroupeFromItem(GROUPE, ITEMS, 'u', dz)
      assert.are.equal(0, #commands())
      assert.is_true(#errorLogs() >= 1, 'un LOG_ERROR était attendu')
    end)

    it('groupe manquant -> aucune action et journal LOG_ERROR', function()
      dz.fake.addDevice('Item A', { state = 'On', level = 40 })
      dz.fake.addDevice('Item B', { state = 'On', level = 40 })
      helpers.verifyGroupeFromItem(GROUPE, ITEMS, 'u', dz)
      assert.are.equal(0, #commands())
      assert.is_true(#errorLogs() >= 1, 'un LOG_ERROR était attendu')
    end)

    it('liste d\'items vide -> aucune action', function()
      dz.fake.addDevice(GROUPE, { state = 'On', level = 0 })
      helpers.verifyGroupeFromItem(GROUPE, {}, 'u', dz)
      assert.are.equal(0, #commands())
    end)

    it('une recherche de device qui lève une erreur est tolérée (aucune action, LOG_ERROR)', function()
      dz.devices = function() error('accès device impossible') end
      assert.has_no.errors(function() helpers.verifyGroupeFromItem(GROUPE, ITEMS, 'u', dz) end)
      assert.are.equal(0, #commands())
      assert.is_true(#errorLogs() >= 1, 'un LOG_ERROR était attendu')
    end)
  end)

  -- -------------------------------------------------------------------------------------------
  describe('appels HTTP (bridge Tydom et Freebox)', function()
    local function lastRequest()
      assert.are.equal(1, #dz.fake.calls.openURL, 'un seul openURL attendu')
      return dz.fake.calls.openURL[1]
    end

    before_each(function()
      dz.fake.setVariable(helpers.VAR_TYDOM_BRIDGE, 'tydom.local:3000')
      dz.fake.setVariable(helpers.VAR_TYDOM_BRIDGE_AUTH, 'Basic dGVzdA==')
      dz.fake.setVariable(helpers.VAR_FREEBOX_HOST, 'freebox.local')
    end)

    it('callTydomBridgeGET : URL, méthode, Authorization, X-CorrId, rappel par défaut', function()
      helpers.callTydomBridgeGET('/devices/data', 'corr-1', nil, dz)
      local request = lastRequest()
      assert.are.equal('http://tydom.local:3000/devices/data', request.url)
      assert.are.equal('GET', request.method)
      assert.are.equal('Basic dGVzdA==', request.headers['Authorization'])
      assert.are.equal('corr-1', request.headers['X-CorrId'])
      assert.are.equal('application/json', request.headers['Content-Type'])
      assert.are.equal('global_HTTP_response', request.callback)
      assert.is_nil(request.postData)
      assert.is_true(support.anyLogContains(dz, 'corr-1'), 'corrId absent des journaux')
    end)

    it('callTydomBridgeGET : rappel personnalisé conservé', function()
      helpers.callTydomBridgeGET('/x', 'c', 'mon_callback', dz)
      assert.are.equal('mon_callback', lastRequest().callback)
    end)

    it('callTydomBridgePOST : méthode POST, rappel par défaut, X-CorrId', function()
      helpers.callTydomBridgePOST('/refresh', 'corr-2', dz)
      local request = lastRequest()
      assert.are.equal('http://tydom.local:3000/refresh', request.url)
      assert.are.equal('POST', request.method)
      assert.are.equal('corr-2', request.headers['X-CorrId'])
      assert.are.equal('Basic dGVzdA==', request.headers['Authorization'])
      assert.are.equal('global_HTTP_response', request.callback)
    end)

    it('callTydomBridgePUT : méthode PUT, corps postData, rappel par défaut', function()
      helpers.callTydomBridgePUT('/device/1/endpoints/2', '[{"name":"position","value":"50"}]', 'corr-3', nil, dz)
      local request = lastRequest()
      assert.are.equal('http://tydom.local:3000/device/1/endpoints/2', request.url)
      assert.are.equal('PUT', request.method)
      assert.are.equal('[{"name":"position","value":"50"}]', request.postData)
      assert.are.equal('corr-3', request.headers['X-CorrId'])
      assert.are.equal('Basic dGVzdA==', request.headers['Authorization'])
      assert.are.equal('global_HTTP_response', request.callback)
    end)

    it('callTydomBridgePUT : rappel personnalisé conservé', function()
      helpers.callTydomBridgePUT('/x', '{}', 'c', 'cb_put', dz)
      assert.are.equal('cb_put', lastRequest().callback)
    end)

    it('callFreeboxGET : URL, méthode, jeton de session, X-CorrId, rappel par défaut', function()
      helpers.callFreeboxGET('/api/v8/lan/browser/pub', 'session-token', 'corr-4', nil, dz)
      local request = lastRequest()
      assert.are.equal('http://freebox.local/api/v8/lan/browser/pub', request.url)
      assert.are.equal('GET', request.method)
      assert.are.equal('session-token', request.headers['X-Fbx-App-Auth'])
      assert.are.equal('corr-4', request.headers['X-CorrId'])
      assert.are.equal('global_HTTP_response', request.callback)
    end)

    it('callFreeboxGET : rappel personnalisé conservé', function()
      helpers.callFreeboxGET('/x', 't', 'c', 'cb_fbx', dz)
      assert.are.equal('cb_fbx', lastRequest().callback)
    end)

    it('n\'effectue aucun appel réseau réel : seul le faux enregistre la requête', function()
      helpers.callTydomBridgeGET('/x', 'c', nil, dz)
      assert.are.equal(0, #dz.fake.calls.executeShellCommand)
      assert.are.equal(1, #dz.fake.calls.openURL)
    end)
  end)

  -- -------------------------------------------------------------------------------------------
  describe('notifications', function()
    it('notify -> notifySignal : sous-système HTTP (Signal), priorité normale, sans son', function()
      helpers.notify('message de test', 'uuid-n1', dz)
      assert.are.equal(1, #dz.fake.calls.notify)
      local sent = dz.fake.calls.notify[1]
      assert.are.equal('Domoticz', sent.subject)
      assert.are.equal('message de test', sent.message)
      assert.are.equal(dz.PRIORITY_NORMAL, sent.priority)
      assert.are.equal(dz.SOUND_NONE, sent.sound)
      assert.are.equal(dz.NSS_HTTP, sent.subsystem)
      assert.is_true(support.anyLogContains(dz, 'uuid-n1'), 'uuid absent des journaux')
    end)

    it('notifySMS : sous-système Clickatell', function()
      helpers.notifySMS('sms', 'u', dz)
      assert.are.equal(dz.NSS_CLICKATELL, dz.fake.calls.notify[1].subsystem)
    end)

    it('sendNotification : sous-système explicite, une seule notification', function()
      helpers.sendNotification('m', dz.NSS_TELEGRAM, 'u', dz)
      assert.are.equal(1, #dz.fake.calls.notify)
      assert.are.equal(dz.NSS_TELEGRAM, dz.fake.calls.notify[1].subsystem)
    end)
  end)
end)
