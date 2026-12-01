-- Spec témoin du socle de tests (Phase 1) : prouve le pipeline de bout en bout
-- (busted -> loader isolé -> global_data.lua -> faux domoticz -> helpers réels).
-- Les vrais tests des scripts viennent en Phase 2.
local loader = require('loader')
local fake = require('fake_domoticz')

describe('socle de tests dzVents', function()

  it('s\'exécute sous Lua 5.3 (runtime de production)', function()
    assert.are.equal('Lua 5.3', _VERSION)
  end)

  describe('loader', function()
    it('charge global_data.lua sans écrire de globale', function()
      local module, writes = loader.load('global_data')
      assert.is_table(module.helpers)
      assert.is_table(module.data)
      assert.is_nil(next(writes))
    end)

    it('fournit les constantes domoticz lues au chargement (Config_check.lua)', function()
      local script, writes = loader.load('Config_check')
      assert.are.equal(loader.constants().LOG_INFO, script.logging.level)
      assert.is_function(script.execute)
      -- Config_check écrit `commandArray` : tracé dans `writes`, sans fuite dans _G
      assert.is_table(writes.commandArray)
      assert.is_nil(_G.commandArray)
    end)

    it('détecte une globale écrite au chargement', function()
      local script, writes = loader.load('spec/fixtures/writes_global.lua')
      assert.is_function(script.execute)
      assert.are.equal(42, writes.leaked_global)
      assert.is_nil(_G.leaked_global)
    end)

    it('signale clairement un script introuvable', function()
      assert.has_error(function() loader.load('Script_inexistant') end)
    end)

    it('liste les scripts du dossier scripts/dzVents', function()
      local present = {}
      for _, name in ipairs(loader.listScripts()) do present[name] = true end
      assert.is_true(present['global_data'])
      assert.is_true(present['Config_check'])
    end)
  end)

  describe('faux domoticz', function()
    it('branche dz.helpers sur global_data.helpers et initialise dz.globalData', function()
      local module = loader.load('global_data')
      local dz = fake.new{ globalDataModule = module }

      assert.is_true(rawequal(module.helpers, dz.helpers))
      assert.is_nil(dz.globalData.scenePhase)
      assert.are.same({}, dz.globalData.joursFeries)
      -- copie profonde : modifier le faux ne touche pas le module chargé
      dz.globalData.joursFeries['2026-01-01'] = true
      assert.are.same({}, module.data.joursFeries.initial)
    end)

    it('initialise dz.data depuis la section data du script', function()
      local script = loader.load('Device_Label_Scene_Phase')
      local dz = fake.new{ script = script }
      assert.are.equal('', dz.data.uuid)
    end)

    it('renvoie nil pour un élément absent et itère la collection', function()
      local dz = fake.new{ devices = { B = { idx = 2 }, A = { idx = 1 } } }
      assert.is_nil(dz.devices('absent'))
      assert.are.equal('A', dz.devices(1).name)
      local seen = {}
      dz.devices().forEach(function(device) seen[#seen + 1] = device.name end)
      assert.are.same({ 'A', 'B' }, seen)
    end)

    it('fixe le temps sans horloge réelle', function()
      local dz = fake.new()
      assert.are.equal(4, dz.time.wday) -- 2026-01-07, mercredi
      dz.fake.setTime{ year = 2026, month = 1, day = 10 }
      assert.are.equal(7, dz.time.wday) -- samedi
    end)

    it('fabrique les déclencheurs', function()
      assert.is_true(fake.timer().isTimer)
      assert.is_true(fake.systemEvent('start').isSystemEvent)
      local custom = fake.customEvent('Scene Phase', { data = 'Nuit' })
      assert.is_true(custom.isCustomEvent)
      assert.are.equal('Nuit', custom.json.data)
      local http = fake.httpResponse{ statusCode = 404 }
      assert.is_true(http.isHTTPResponse)
      assert.is_false(http.ok)
      assert.is_true(fake.httpResponse{ json = {} }.ok)
      local dz = fake.new()
      assert.is_true(dz.fake.addDevice('Phase', {}).isDevice)
    end)
  end)

  describe('pipeline de bout en bout (helpers réels de global_data.lua)', function()
    it('construit l\'URI du thermostat à partir de TYDOM_DEVICES', function()
      local dz = fake.new()
      assert.are.equal('/device/1612171197/endpoints/1612171197', dz.helpers.getTydomHeatURI(dz))
    end)

    it('émet JoursFeries Refresh quand la liste des jours fériés est vide', function()
      local dz = fake.new()
      assert.is_false(dz.helpers.isJourFerie(dz))
      assert.are.equal(1, #dz.fake.calls.emitEvent)
      assert.are.equal('JoursFeries Refresh', dz.fake.calls.emitEvent[1].event)
    end)

    it('réaligne silencieusement un groupe via verifyGroupeFromItem', function()
      local dz = fake.new{
        devices = {
          ['Volet A'] = { state = 'On', level = 50 },
          ['Volet B'] = { state = 'On', level = 50 },
          ['[Grp] Volets'] = { state = 'On', level = 0 },
        },
      }
      dz.helpers.verifyGroupeFromItem('[Grp] Volets', { 'Volet A', 'Volet B' }, 'uuid-test', dz)

      assert.are.equal(1, #dz.fake.calls.commands)
      local command = dz.fake.calls.commands[1]
      assert.are.equal('[Grp] Volets', command.target)
      assert.are.equal('setLevel', command.command)
      assert.are.equal(50, command.args[1])
      assert.is_true(command.silent)
    end)
  end)
end)
