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
-- `scriptRef` : nom ou chemin du script (défaut : le script du dépôt ; une variante hors dépôt
-- sert aux contrôles du contrôle).
local function boot(text, scriptRef)
  local script = loader.load(scriptRef or SCRIPT)
  local dz = fake.new{ script = script }
  if text ~= false then dz.fake.addDevice(dz.helpers.DEVICE_STATUT_PHASE, { text = text }) end
  script.execute(dz, fake.systemEvent('start'))
  return dz
end

--- Phases restaurées par le boot parmi `candidates` (sondage de validPhases).
local function validPhasesFromBoot(candidates, scriptRef)
  local valid = {}
  for candidate in pairs(candidates) do
    -- 'Inconnue' est aussi la valeur de repli : elle ne prouve pas une restauration.
    if candidate ~= 'Inconnue' and boot(candidate, scriptRef).globalData.scenePhase == candidate then
      valid[candidate] = true
    end
  end
  return valid
end

--- Phases déclarées dans le CODE : clés `['…'] = true` du bloc `validPhases = { … }` du script
-- Device_Label_Scene_Phase (source passée) et littéraux `scenePhase == '…'` de global_data.lua.
-- Lecture textuelle : une phase AJOUTÉE dans le code entre ainsi dans l'univers sondé.
local function phasesDeclaredInCode(deviceLabelSource)
  local phases = {}
  local block = deviceLabelSource:match('validPhases%s*=%s*(%b{})')
  assert(block, 'bloc validPhases introuvable dans ' .. SCRIPT)
  for phase in block:gmatch("%['([^']+)'%]%s*=%s*true") do phases[phase] = true end
  for phase in support.readScript('global_data'):gmatch("scenePhase%s*==%s*'([^']+)'") do
    phases[phase] = true
  end
  return phases
end

--- Écrit `source` dans un fichier temporaire hors dépôt et renvoie son chemin.
local function writeTempScript(source)
  local path = os.tmpname()
  local file = assert(io.open(path, 'wb'))
  file:write(source)
  file:close()
  return path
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

    -- Univers sondé : scènes connues + TOUTES les phases présentes dans le code (validPhases de
    -- Device_Label_Scene_Phase, littéraux `scenePhase == '…'` de global_data) + leurres (une phase
    -- absente de toutes les listes doit rester rejetée par le boot comme par getMomentJournee).
    -- Ainsi une phase AJOUTÉE dans le code (et non seulement supprimée) rompt l'invariant.
    local function universe(deviceLabelSource)
      local all = { ['Inconnue'] = true, ['Nuit 3'] = true, ['nuit'] = true, ['Journee Hiver'] = true }
      for name in pairs(requiredScenes) do all[name] = true end
      for name in pairs(scenePhases) do all[name] = true end
      for name in pairs(phasesDeclaredInCode(deviceLabelSource or support.readScript(SCRIPT))) do
        all[name] = true
      end
      return all
    end

    it('Config_check exige 8 scènes', function()
      assert.are.equal(8, #sorted(requiredScenes), table.concat(sorted(requiredScenes), ', '))
    end)

    it('l\'univers sondé contient les phases lues dans le code (validPhases, global_data)', function()
      local declared = phasesDeclaredInCode(support.readScript(SCRIPT))
      assert.are.same(sorted(requiredScenes), sorted(declared),
        'phases lues dans le code : ' .. table.concat(sorted(declared), ', '))
      local known = universe()
      for name in pairs(declared) do
        assert.is_true(known[name], 'phase du code absente de l\'univers : ' .. name)
      end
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
      local source = support.readScript(SCRIPT):gsub("%['Nuit 2'%] = true", "['Nuit 2'] = false")
      local path = writeTempScript(source)

      local script = loader.load(path)
      local dz = fake.new{ script = script }
      dz.fake.addDevice(dz.helpers.DEVICE_STATUT_PHASE, { text = 'Nuit 2' })
      script.execute(dz, fake.systemEvent('start'))
      os.remove(path)

      assert.are.equal('Inconnue', dz.globalData.scenePhase,
        'la variante sans Nuit 2 doit retomber sur Inconnue (le sondage voit l\'écart)')
    end)

    it('le sondage détecte une phase AJOUTÉE à validPhases (contrôle du contrôle)', function()
      -- Variante synthétique avec la phase supplémentaire 'Matin' (absente de Config_check, de
      -- getMomentJournee et des scripts Scene_*) : l'univers lu dans le code l'inclut et le boot
      -- la restaure, donc l'égalité validPhases = scènes exigées doit être rompue.
      local source, replaced = support.readScript(SCRIPT):gsub("%['Nuit 2'%] = true",
        "['Nuit 2'] = true, ['Matin'] = true")
      assert.are.equal(1, replaced, 'variante non construite : motif [\'Nuit 2\'] = true introuvable')
      local path = writeTempScript(source)

      local all = universe(source)
      local restored = validPhasesFromBoot(all, path)
      os.remove(path)

      assert.is_true(all['Matin'], 'la phase ajoutée doit entrer dans l\'univers lu dans le code')
      assert.is_true(restored['Matin'], 'le boot de la variante doit restaurer Matin')
      assert.are_not.same(sorted(requiredScenes), sorted(restored),
        'l\'invariant validPhases = scènes exigées doit échouer quand une phase est ajoutée')
    end)
  end)
end)
