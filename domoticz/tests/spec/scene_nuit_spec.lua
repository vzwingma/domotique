-- T2.5 — Non-régression DEV-1 sur les scènes Nuit (Scene_4_Nuit.lua et Scene_4_Nuit_2.lua).
-- Règle : une scène ne doit JAMAIS écrire globalData.scenePhase ; elle émet l'événement `Scene Phase`
-- (seul Device_Label_Scene_Phase.lua met à jour la phase). Effets vérifiés : événements émis et
-- écritures dans globalData (détectées par un proxy), pas le texte des logs.
local loader = require('loader')
local fake = require('fake_domoticz')
local support = require('spec_support')

local SCENES = {
  { script = 'Scene_4_Nuit', scene = 'Nuit' },
  { script = 'Scene_4_Nuit_2', scene = 'Nuit 2' },
}

--- Remplace dz.globalData par un proxy qui journalise toute écriture (clé -> valeur) et laisse lire
-- les valeurs initiales. Retourne la liste des écritures.
local function trackGlobalDataWrites(dz)
  local backing = dz.globalData
  local writes = {}
  dz.globalData = setmetatable({}, {
    __index = backing,
    __newindex = function(_, key, value)
      writes[#writes + 1] = { key = key, value = value }
      backing[key] = value
    end,
  })
  return writes
end

--- Exécute la scène et retourne dz, la liste des écritures globalData.
local function runScene(entry, setup)
  support.seedRandom()
  local script = loader.load(entry.script)
  local dz = fake.new{ script = script }
  setup = setup or function() end
  setup(dz)
  local writes = trackGlobalDataWrites(dz)
  script.execute(dz, dz.fake.addScene(entry.scene, {}))
  return dz, writes
end

-- Environnement minimal de Scene_4_Nuit : présence, variables de température, thermostat.
local function nuitEnvironment(presence, tempNormal, tempAbs)
  return function(dz)
    local h = dz.helpers
    dz.fake.addDevice(h.DEVICE_PRESENCE, { levelName = presence })
    dz.fake.addDevice(h.DEVICE_TYDOM_THERMOSTAT, {})
    dz.fake.setVariable(h.VAR_TEMPERATURE_SOIR, tempNormal)
    dz.fake.setVariable(h.VAR_TEMPERATURE_SOIR .. '_abs', tempAbs)
  end
end

local function emitted(dz, eventName)
  local found = {}
  for _, entry in ipairs(dz.fake.calls.emitEvent) do
    if entry.event == eventName then found[#found + 1] = entry end
  end
  return found
end

describe('T2.5 — DEV-1 : scènes Nuit', function()

  describe('contrôle du contrôle : détection d\'une écriture directe de scenePhase', function()
    it('le proxy signale une scène qui écrit globalData.scenePhase', function()
      local dz = fake.new()
      local writes = trackGlobalDataWrites(dz)
      -- Scène fautive synthétique : régression DEV-1 (écriture directe au lieu de l'événement)
      local function badScene(domoticz, scene) domoticz.globalData.scenePhase = scene.name end
      badScene(dz, { name = 'Nuit 2' })
      assert.are.equal(1, #writes)
      assert.are.equal('scenePhase', writes[1].key)
    end)

    it('le garde statique repère l\'affectation sous ses deux écritures', function()
      local function assigns(source)
        return source:find('globalData%.scenePhase%s*=[^=]') ~= nil
          or source:find('globalData%[%s*[\'"]scenePhase[\'"]%s*%]%s*=[^=]') ~= nil
      end
      assert.is_true(assigns('domoticz.globalData.scenePhase = scene.name'))
      assert.is_true(assigns('domoticz.globalData["scenePhase"] = x'))
      assert.is_false(assigns('if domoticz.globalData.scenePhase == "Nuit" then'))
    end)
  end)

  for _, entry in ipairs(SCENES) do
    describe(entry.script .. '.lua', function()
      local setup = nuitEnvironment('Présents', 19, 16)

      it('écoute la scène [' .. entry.scene .. ']', function()
        local script = loader.load(entry.script)
        assert.are.same({ entry.scene }, script.on.scenes)
      end)

      it('émet Scene Phase avec idx 4, scene.name et un uuid de forme valide', function()
        local dz = runScene(entry, setup)
        local events = emitted(dz, 'Scene Phase')
        assert.are.equal(1, #events, 'un seul Scene Phase attendu')
        assert.are.equal(entry.scene, events[1].data.data)
        assert.are.equal(4, events[1].data.idx)
        assert.is_true(support.isUuidShape(events[1].data.uuid), 'uuid invalide : ' .. tostring(events[1].data.uuid))
      end)

      it('n\'écrit pas globalData.scenePhase (DEV-1) : aucune écriture dans globalData', function()
        local dz, writes = runScene(entry, function(d)
          setup(d)
          d.globalData.scenePhase = 'Journee' -- phase courante ; ne doit pas changer
        end)
        assert.are.same({}, writes, 'écritures globalData inattendues')
        assert.are.equal('Journee', dz.globalData.scenePhase)
      end)

      it('émet Scenario Nuit (extinction des lampes) avec le même uuid, après Scene Phase', function()
        local dz = runScene(entry, setup)
        local events = dz.fake.calls.emitEvent
        assert.are.equal('Scene Phase', events[1].event, 'Scene Phase doit être émis en premier')
        local nuit = emitted(dz, 'Scenario Nuit')
        assert.are.equal(1, #nuit)
        assert.is_false(nuit[1].data.data)
        assert.are.equal(events[1].data.uuid, nuit[1].data.uuid)
      end)

      it('conserve l\'uuid dans les données du script', function()
        local dz = runScene(entry, setup)
        assert.are.equal(dz.fake.calls.emitEvent[1].data.uuid, dz.data.uuid)
      end)

      it('deux exécutions successives produisent deux uuid distincts', function()
        support.seedRandom()
        local script = loader.load(entry.script)
        local dz = fake.new{ script = script }
        setup(dz)
        script.execute(dz, dz.fake.addScene(entry.scene, {}))
        script.execute(dz, dz.fake.addScene(entry.scene, {}))
        local events = emitted(dz, 'Scene Phase')
        assert.are.equal(2, #events)
        assert.are_not.equal(events[1].data.uuid, events[2].data.uuid)
      end)
    end)
  end

  describe('Scene_4_Nuit.lua — thermostat selon la présence', function()
    local nuit = SCENES[1]

    local function setPoints(dz)
      local calls = {}
      for _, command in ipairs(dz.fake.calls.commands) do
        if command.command == 'updateSetPoint' then calls[#calls + 1] = command end
      end
      return calls
    end

    it('présents : consigne de nuit normale sur le thermostat Tydom', function()
      local dz = runScene(nuit, nuitEnvironment('Présents', 19, 16))
      local calls = setPoints(dz)
      assert.are.equal(1, #calls)
      assert.are.equal(dz.helpers.DEVICE_TYDOM_THERMOSTAT, calls[1].target)
      assert.are.equal(19, calls[1].args[1])
    end)

    it('absents : consigne de nuit du mode absent (variable suffixée _abs)', function()
      local dz = runScene(nuit, nuitEnvironment('Absents', 19, 16))
      local calls = setPoints(dz)
      assert.are.equal(1, #calls)
      assert.are.equal(16, calls[1].args[1])
    end)

    it('journalise l\'activation avec l\'uuid au niveau INFO', function()
      local dz = runScene(nuit, nuitEnvironment('Présents', 19, 16))
      local uuid = dz.data.uuid
      local found = false
      for _, entry in ipairs(support.logsAtLevel(dz, dz.LOG_INFO)) do
        if entry.message:find(uuid, 1, true) then found = true end
      end
      assert.is_true(found, 'un LOG_INFO portant l\'uuid était attendu')
    end)
  end)

  describe('Scene_4_Nuit_2.lua — extinction sans effet de bord sur le chauffage', function()
    it('ne commande aucun device (uniquement des événements)', function()
      local dz = runScene(SCENES[2])
      assert.are.equal(0, #dz.fake.calls.commands)
      assert.are.equal(2, #dz.fake.calls.emitEvent)
    end)
  end)

  describe('garde statique : seul Device_Label_Scene_Phase.lua écrit scenePhase', function()
    local function assigns(source)
      return source:find('globalData%.scenePhase%s*=[^=]') ~= nil
        or source:find('globalData%[%s*[\'"]scenePhase[\'"]%s*%]%s*=[^=]') ~= nil
    end

    it('aucune affectation de globalData.scenePhase dans les autres scripts', function()
      local checked = 0
      for _, name in ipairs(loader.listScripts()) do
        if name ~= 'Device_Label_Scene_Phase' then
          checked = checked + 1
          assert.is_false(assigns(support.readScript(name)), name .. '.lua écrit globalData.scenePhase')
        end
      end
      assert.is_true(checked >= 31, 'scripts contrôlés : ' .. checked)
    end)

    it('Device_Label_Scene_Phase.lua est bien le propriétaire de la phase (contrôle du garde)', function()
      assert.is_true(assigns(support.readScript('Device_Label_Scene_Phase')))
    end)
  end)
end)
