-- T2.3 — Device_Label_Scene_Phase.lua (DEV-2 : boot de scenePhase, phase `Inconnue`).
-- Effets vérifiés : globalData.scenePhase, commandes envoyées au device Phase (updateText), uuid.
-- Invariant croisé DEV-2 : phases valides du boot = phases non nil de getMomentJournee =
-- scènes exigées par Config_check.lua = scènes écoutées par les scripts Scene_*. Les listes sont
-- LUES dans le code (sondage du comportement), jamais recopiées ici.
local loader = require('loader')
local fake = require('fake_domoticz')
local support = require('spec_support')

local SCRIPT = 'Device_Label_Scene_Phase'

--- Ensemble (set) -> liste triée.
local function sorted(set)
  local list = {}
  for key in pairs(set) do list[#list + 1] = key end
  table.sort(list)
  return list
end

--- Scènes exigées par Config_check.lua : on exécute le script avec un registre de scènes espion
-- (toutes absentes) et on relève les noms demandés.
local function requiredScenesFromConfigCheck()
  local script = loader.load('Config_check')
  local dz = fake.new{ script = script }
  local requested = {}
  dz.scenes = function(name)
    requested[name] = true
    return nil
  end
  script.execute(dz, fake.systemEvent('start'))
  return requested
end

--- Scènes écoutées par les scripts Scene_* (champ `on.scenes`).
local function scenesFromSceneScripts()
  local scenes = {}
  for _, name in ipairs(loader.listScripts()) do
    if name:match('^Scene_') then
      local script = loader.load(name)
      for _, scene in ipairs(script.on.scenes or {}) do scenes[scene] = true end
    end
  end
  return scenes
end

--- Boot (system start) avec le texte donné pour le device Phase ; `text == false` -> device absent.
local function boot(text)
  local script = loader.load(SCRIPT)
  local dz = fake.new{ script = script }
  if text ~= false then dz.fake.addDevice(dz.helpers.DEVICE_STATUT_PHASE, { text = text }) end
  script.execute(dz, fake.systemEvent('start'))
  return dz
end

--- Phases restaurées par le boot parmi `candidates` (sondage de validPhases).
local function validPhasesFromBoot(candidates)
  local valid = {}
  for candidate in pairs(candidates) do
    -- 'Inconnue' est aussi la valeur de repli : elle ne prouve pas une restauration.
    if candidate ~= 'Inconnue' and boot(candidate).globalData.scenePhase == candidate then
      valid[candidate] = true
    end
  end
  return valid
end

describe('T2.3 — Device_Label_Scene_Phase.lua', function()

  before_each(function()
    support.seedRandom()
  end)

  describe('déclencheurs (DEV-2)', function()
    it('écoute system start et le customEvent Scene Phase', function()
      local script = loader.load(SCRIPT)
      assert.are.same({ 'start' }, script.on.system)
      assert.are.same({ 'Scene Phase' }, script.on.customEvents)
    end)
  end)

  describe('boot : restauration depuis le device Phase', function()
    local phases = scenesFromSceneScripts()

    it('les 8 phases des scripts Scene_* sont toutes restaurées', function()
      local list = sorted(phases)
      assert.are.equal(8, #list, 'phases Scene_* : ' .. table.concat(list, ', '))
      for _, phase in ipairs(list) do
        local dz = boot(phase)
        assert.are.equal(phase, dz.globalData.scenePhase, 'phase non restaurée : ' .. phase)
      end
    end)

    it('la restauration n\'envoie aucune commande ni événement (lecture seule du device)', function()
      local dz = boot('Soiree')
      assert.are.equal(0, #dz.fake.calls.commands)
      assert.are.equal(0, #dz.fake.calls.emitEvent)
      assert.are.equal(0, #dz.fake.calls.notify)
    end)

    it('journalise la restauration au niveau INFO', function()
      local dz = boot('Nuit')
      local infos = support.logsAtLevel(dz, dz.LOG_INFO)
      assert.is_true(#infos >= 1, 'un LOG_INFO était attendu')
      assert.are.equal(0, #support.logsAtLevel(dz, dz.LOG_ERROR))
    end)

    it('device Phase absent -> Inconnue', function()
      assert.are.equal('Inconnue', boot(false).globalData.scenePhase)
    end)

    it('texte vide -> Inconnue', function()
      assert.are.equal('Inconnue', boot('').globalData.scenePhase)
    end)

    it('device sans texte (nil) -> Inconnue', function()
      assert.are.equal('Inconnue', boot(nil).globalData.scenePhase)
    end)

    it('texte inconnu ou de casse différente -> Inconnue', function()
      for _, text in ipairs({ 'Foo', 'nuit', 'Nuit 3', 'Inconnue', ' Nuit' }) do
        assert.are.equal('Inconnue', boot(text).globalData.scenePhase, 'texte : "' .. text .. '"')
      end
    end)

    it('un boot en repli Inconnue est toléré : getMomentJournee -> nil, sans erreur', function()
      local dz = boot('Foo')
      assert.is_nil(dz.helpers.getMomentJournee(dz))
    end)

    it('un boot réussi donne un moment de journée exploitable', function()
      local dz = boot('Nuit 2')
      assert.are.equal('soir', dz.helpers.getMomentJournee(dz))
    end)
  end)

  describe('événement Scene Phase', function()
    local script, dz

    local function receive(json)
      script.execute(dz, fake.customEvent('Scene Phase', json))
    end

    before_each(function()
      script = loader.load(SCRIPT)
      dz = fake.new{ script = script }
      dz.fake.addDevice(dz.helpers.DEVICE_STATUT_PHASE, { text = 'Journee' })
    end)

    it('met à jour globalData.scenePhase', function()
      receive({ idx = 4, data = 'Nuit', uuid = 'uuid-evt-1' })
      assert.are.equal('Nuit', dz.globalData.scenePhase)
    end)

    it('met à jour le texte du device Phase (une seule commande updateText)', function()
      receive({ idx = 4, data = 'Nuit', uuid = 'uuid-evt-1' })
      assert.are.equal(1, #dz.fake.calls.commands)
      local command = dz.fake.calls.commands[1]
      assert.are.equal(dz.helpers.DEVICE_STATUT_PHASE, command.target)
      assert.are.equal('updateText', command.command)
      assert.are.equal('Nuit', command.args[1])
    end)

    it('conserve l\'uuid de l\'événement et le journalise', function()
      receive({ idx = 4, data = 'Nuit', uuid = 'uuid-evt-1' })
      assert.are.equal('uuid-evt-1', dz.data.uuid)
      assert.is_true(support.anyLogContains(dz, 'uuid-evt-1'), 'uuid absent des journaux')
    end)

    it('journalise au niveau DEBUG sans erreur (donnée nil tolérée dans le message)', function()
      receive({ idx = nil, data = 'Reveil', uuid = 'u' })
      assert.are.equal(0, #support.logsAtLevel(dz, dz.LOG_ERROR))
      assert.is_true(#support.logsAtLevel(dz, dz.LOG_DEBUG) >= 1)
    end)

    it('chaque phase reçue donne un moment de journée exploitable (cohérence DEV-2)', function()
      for _, phase in ipairs(sorted(scenesFromSceneScripts())) do
        receive({ idx = 0, data = phase, uuid = 'u' })
        assert.are.equal(phase, dz.globalData.scenePhase)
        assert.is_not_nil(dz.helpers.getMomentJournee(dz), 'getMomentJournee nil pour ' .. phase)
      end
    end)
  end)

  describe('invariant DEV-2 : validPhases = getMomentJournee = Config_check = scripts Scene_*', function()
    local requiredScenes = requiredScenesFromConfigCheck()
    local scenePhases = scenesFromSceneScripts()

    -- Univers sondé : scènes connues + leurres (une phase absente de toutes les listes doit
    -- rester rejetée par le boot comme par getMomentJournee).
    local function universe()
      local all = { ['Inconnue'] = true, ['Nuit 3'] = true, ['nuit'] = true, ['Journee Hiver'] = true }
      for name in pairs(requiredScenes) do all[name] = true end
      for name in pairs(scenePhases) do all[name] = true end
      return all
    end

    it('Config_check exige 8 scènes', function()
      assert.are.equal(8, #sorted(requiredScenes), table.concat(sorted(requiredScenes), ', '))
    end)

    it('validPhases du boot = scènes exigées par Config_check', function()
      assert.are.same(sorted(requiredScenes), sorted(validPhasesFromBoot(universe())))
    end)

    it('phases à moment non nil dans getMomentJournee = scènes exigées par Config_check', function()
      local dz = fake.new()
      local withMoment = {}
      for candidate in pairs(universe()) do
        dz.globalData.scenePhase = candidate
        if dz.helpers.getMomentJournee(dz) ~= nil then withMoment[candidate] = true end
      end
      assert.are.same(sorted(requiredScenes), sorted(withMoment))
    end)

    it('validPhases du boot = phases non nil de getMomentJournee', function()
      local dz = fake.new()
      local withMoment = {}
      for candidate in pairs(universe()) do
        dz.globalData.scenePhase = candidate
        if dz.helpers.getMomentJournee(dz) ~= nil then withMoment[candidate] = true end
      end
      assert.are.same(sorted(withMoment), sorted(validPhasesFromBoot(universe())))
    end)

    it('scènes écoutées par les scripts Scene_* = scènes exigées par Config_check', function()
      assert.are.same(sorted(requiredScenes), sorted(scenePhases))
    end)

    it('Inconnue est hors des phases valides et hors des scènes exigées', function()
      assert.is_nil(requiredScenes['Inconnue'])
      assert.is_nil(validPhasesFromBoot({ ['Inconnue'] = true, ['Nuit'] = true })['Inconnue'])
    end)

    it('le sondage détecte une phase retirée de validPhases (contrôle du contrôle)', function()
      -- Variante synthétique du script sans la phase 'Nuit 2' : l'invariant doit être rompu.
      local path = os.tmpname()
      local source = support.readScript(SCRIPT):gsub("%['Nuit 2'%] = true", "['Nuit 2'] = false")
      local file = assert(io.open(path, 'wb'))
      file:write(source)
      file:close()

      local script = loader.load(path)
      local dz = fake.new{ script = script }
      dz.fake.addDevice(dz.helpers.DEVICE_STATUT_PHASE, { text = 'Nuit 2' })
      script.execute(dz, fake.systemEvent('start'))
      os.remove(path)

      assert.are.equal('Inconnue', dz.globalData.scenePhase,
        'la variante sans Nuit 2 doit retomber sur Inconnue (le sondage voit l\'écart)')
    end)
  end)
end)
