-- T2.4 — Health_check_dzVents.lua (DEV-5 : 6 indicateurs de santé, notification unique).
-- Seuils lus dans le script (valeurs réelles, strictement supérieures) :
--   Phase  > 25 * 60 = 1500 min   Freebox > 10 min   Tydom > 90 min   Linky > 36 * 60 = 2160 min
-- Les bornes sont testées au seuil (nominal) et au seuil + 1 (anomalie).
-- Effets vérifiés : notifications (dz.notify), emitEvent, niveaux de journal ; jamais le texte des logs
-- (hors présence d'un uuid et absence de l'identifiant Linky complet).
local loader = require('loader')
local fake = require('fake_domoticz')
local support = require('spec_support')

local SCRIPT = 'Health_check_dzVents'

-- Seuils du script (en minutes) : réf. .github/copilot-instructions.md (Phase < 25h, Freebox < 10 min,
-- Tydom < 90 min, Linky 36h) — le script utilise `>` : la valeur du seuil elle-même est nominale.
local PHASE_MAX, FREEBOX_MAX, TYDOM_MAX, LINKY_MAX = 25 * 60, 10, 90, 36 * 60

describe('T2.4 — Health_check_dzVents.lua', function()
  local script, dz, helpers

  --- Contexte nominal : tous les indicateurs sains ; `overrides` ajuste des minutesAgo / données.
  -- overrides : phaseMin, freeboxMin, tydomMin, linky (liste de specs, [] = aucun), scenePhase, joursFeries
  local function setup(overrides)
    overrides = overrides or {}
    script = loader.load(SCRIPT)
    dz = fake.new{ script = script }
    helpers = dz.helpers
    dz.globalData.scenePhase = overrides.scenePhase or 'Nuit'
    if overrides.joursFeries ~= nil then
      dz.globalData.joursFeries = overrides.joursFeries
    else
      dz.globalData.joursFeries = { ['2026-01-01'] = true }
    end
    if overrides.phaseMin ~= false then
      dz.fake.addDevice(helpers.DEVICE_STATUT_PHASE, { minutesAgo = overrides.phaseMin or 60 })
    end
    if overrides.freeboxMin ~= false then
      dz.fake.addDevice(helpers.DEVICE_STATUT_FREEBOX, { minutesAgo = overrides.freeboxMin or 1 })
    end
    if overrides.tydomMin ~= false then
      dz.fake.addDevice(helpers.DEVICE_TYDOM_TEMPERATURE, { minutesAgo = overrides.tydomMin or 30 })
    end
    for i, spec in ipairs(overrides.linky or { { minutesAgo = 5, timedOut = false } }) do
      local linky = { idx = 100 + i, minutesAgo = spec.minutesAgo, timedOut = spec.timedOut }
      dz.fake.addDevice(spec.name or (helpers.DEVICE_LINKY_PREFIX .. ' ' .. i), linky)
    end
  end

  local function run()
    script.execute(dz, fake.timer('at 08:00'))
  end

  local function notifications() return dz.fake.calls.notify end

  --- Nombre d'anomalies annoncé dans la notification unique (nil si aucune notification).
  local function announcedAnomalies()
    local first = notifications()[1]
    return first and tonumber(first.message:match(': (%d+) indicateur'))
  end

  before_each(function()
    support.seedRandom()
    setup()
  end)

  describe('déclencheur', function()
    it('timer quotidien à 08:00', function()
      assert.are.same({ 'at 08:00' }, script.on.timer)
    end)

    -- B4 (plan 014 T2b.2) : la clé `uuid` inutilisée a été retirée de `logging`.
    it('logging ne contient que level (INFO) et marker', function()
      local keys = {}
      for key in pairs(script.logging) do keys[#keys + 1] = key end
      table.sort(keys)
      assert.are.same({ 'level', 'marker' }, keys, 'clés de logging inattendues')
      assert.are.equal(loader.constants().LOG_INFO, script.logging.level)
      assert.are.equal('[HEALTH CHECK] ', script.logging.marker)
      assert.is_nil(script.logging.uuid)
    end)
  end)

  describe('cas nominal', function()
    it('aucune notification ni événement émis', function()
      run()
      assert.are.equal(0, #notifications())
      assert.are.equal(0, #dz.fake.calls.emitEvent)
    end)

    it('aucun journal LOG_ERROR ; résumé au niveau INFO avec uuid', function()
      run()
      assert.are.equal(0, #support.logsAtLevel(dz, dz.LOG_ERROR))
      local infos = support.logsAtLevel(dz, dz.LOG_INFO)
      assert.is_true(#infos >= 1, 'un LOG_INFO de synthèse était attendu')
      assert.is_not_nil(support.findUuid(infos[#infos].message), 'uuid absent du résumé INFO')
    end)

    it('ne commande aucun device (lecture seule)', function()
      run()
      assert.are.equal(0, #dz.fake.calls.commands)
    end)
  end)

  describe('indicateur 2 — device Phase (seuil 25 h = 1500 min)', function()
    it('1500 min -> nominal', function()
      setup{ phaseMin = PHASE_MAX }
      run()
      assert.are.equal(0, #notifications())
    end)

    it('1501 min -> anomalie, notification unique', function()
      setup{ phaseMin = PHASE_MAX + 1 }
      run()
      assert.are.equal(1, #notifications())
      assert.are.equal(1, announcedAnomalies())
    end)

    it('device Phase absent -> anomalie (accès impossible), pas de plantage', function()
      setup{ phaseMin = false }
      assert.has_no.errors(run)
      assert.are.equal(1, #notifications())
      assert.are.equal(1, announcedAnomalies())
    end)
  end)

  describe('indicateur 3 — Freebox (seuil 10 min)', function()
    it('10 min -> nominal', function()
      setup{ freeboxMin = FREEBOX_MAX }
      run()
      assert.are.equal(0, #notifications())
    end)

    it('11 min -> anomalie', function()
      setup{ freeboxMin = FREEBOX_MAX + 1 }
      run()
      assert.are.equal(1, #notifications())
      assert.are.equal(1, announcedAnomalies())
    end)

    it('device Freebox absent -> anomalie, pas de plantage', function()
      setup{ freeboxMin = false }
      assert.has_no.errors(run)
      assert.are.equal(1, announcedAnomalies())
    end)
  end)

  describe('indicateur 4 — Tydom température (seuil 90 min)', function()
    it('90 min -> nominal', function()
      setup{ tydomMin = TYDOM_MAX }
      run()
      assert.are.equal(0, #notifications())
    end)

    it('91 min -> anomalie', function()
      setup{ tydomMin = TYDOM_MAX + 1 }
      run()
      assert.are.equal(1, #notifications())
      assert.are.equal(1, announcedAnomalies())
    end)

    it('device Tydom Temperature absent -> anomalie, pas de plantage', function()
      setup{ tydomMin = false }
      assert.has_no.errors(run)
      assert.are.equal(1, announcedAnomalies())
    end)
  end)

  describe('indicateur 6 — plugin Linky (seuil 36 h = 2160 min, puis timedOut)', function()
    it('2160 min, non timedOut -> nominal', function()
      setup{ linky = { { minutesAgo = LINKY_MAX, timedOut = false } } }
      run()
      assert.are.equal(0, #notifications())
    end)

    it('2161 min -> plugin inactif : anomalie', function()
      setup{ linky = { { minutesAgo = LINKY_MAX + 1, timedOut = false } } }
      run()
      assert.are.equal(1, #notifications())
      assert.are.equal(1, announcedAnomalies())
    end)

    it('timedOut vrai alors que le plugin est actif -> anomalie (aucune donnée Enedis)', function()
      setup{ linky = { { minutesAgo = 5, timedOut = true } } }
      run()
      assert.are.equal(1, #notifications())
      assert.are.equal(1, announcedAnomalies())
    end)

    it('timedOut à la limite du seuil (2160 min) -> anomalie', function()
      setup{ linky = { { minutesAgo = LINKY_MAX, timedOut = true } } }
      run()
      assert.are.equal(1, announcedAnomalies())
    end)

    it('plugin inactif ET timedOut -> une seule anomalie pour ce device', function()
      setup{ linky = { { minutesAgo = LINKY_MAX + 1, timedOut = true } } }
      run()
      assert.are.equal(1, announcedAnomalies())
    end)

    it('aucun device Linky -> anomalie', function()
      setup{ linky = {} }
      run()
      assert.are.equal(1, #notifications())
      assert.are.equal(1, announcedAnomalies())
    end)

    it('deux devices Linky dont un en anomalie -> une anomalie', function()
      setup{ linky = { { minutesAgo = 5, timedOut = false }, { minutesAgo = LINKY_MAX + 1, timedOut = false } } }
      run()
      assert.are.equal(1, announcedAnomalies())
    end)

    it('deux devices Linky en anomalie -> deux anomalies, toujours une seule notification', function()
      setup{ linky = { { minutesAgo = LINKY_MAX + 1 }, { minutesAgo = 5, timedOut = true } } }
      run()
      assert.are.equal(1, #notifications())
      assert.are.equal(2, announcedAnomalies())
    end)

    it('énumération des devices impossible -> anomalie « Linky inaccessible », pas de plantage', function()
      local realDevices = dz.devices
      -- Seule l'énumération (appel sans argument) échoue ; les accès par nom restent fonctionnels.
      dz.devices = function(name)
        if name == nil then error('énumération impossible') end
        return realDevices(name)
      end
      assert.has_no.errors(run)
      assert.are.equal(1, #notifications())
      assert.are.equal(1, announcedAnomalies())
    end)

    it('les messages ne contiennent que l\'idx : ni le nom (PRM) du device, ni dans les logs ni dans la notification', function()
      local prm = '12345678901234'
      setup{ linky = { { name = 'Linky ' .. prm, minutesAgo = LINKY_MAX + 1 } } }
      run()
      assert.are.equal(1, #notifications())
      assert.is_false(support.anyLogContains(dz, prm), 'le PRM apparaît dans un journal')
      assert.is_nil(notifications()[1].message:find(prm, 1, true), 'le PRM apparaît dans la notification')
      assert.is_true(support.anyLogContains(dz, '101'), 'l\'idx du device (101) est attendu dans le journal')
    end)
  end)

  describe('indicateur 1 — scenePhase exploitable', function()
    it('Inconnue avec device Phase récent -> état transitoire : aucune notification', function()
      setup{ scenePhase = 'Inconnue', phaseMin = 60 }
      run()
      assert.are.equal(0, #notifications())
      assert.are.equal(0, #support.logsAtLevel(dz, dz.LOG_ERROR))
    end)

    it('nil avec device Phase récent -> état transitoire : aucune notification', function()
      setup{ phaseMin = 60 }
      dz.globalData.scenePhase = nil
      run()
      assert.are.equal(0, #notifications())
    end)

    it('Inconnue avec device Phase périmé (1501 min) -> 2 anomalies (phase + device)', function()
      setup{ scenePhase = 'Inconnue', phaseMin = PHASE_MAX + 1 }
      run()
      assert.are.equal(1, #notifications())
      assert.are.equal(2, announcedAnomalies())
    end)

    it('Inconnue avec device Phase à 1500 min -> encore transitoire (seuil non dépassé)', function()
      setup{ scenePhase = 'Inconnue', phaseMin = PHASE_MAX }
      run()
      assert.are.equal(0, #notifications())
    end)

    it('Inconnue avec device Phase absent -> 2 anomalies, pas de plantage', function()
      setup{ scenePhase = 'Inconnue', phaseMin = false }
      assert.has_no.errors(run)
      assert.are.equal(2, announcedAnomalies())
    end)

    it('phase valide (Nuit) -> aucune anomalie', function()
      setup{ scenePhase = 'Nuit' }
      run()
      assert.are.equal(0, #notifications())
    end)
  end)

  describe('indicateur 5 — jours fériés', function()
    it('liste vide -> émet JoursFeries Refresh et signale une anomalie', function()
      setup{ joursFeries = {} }
      run()
      assert.are.equal(1, #dz.fake.calls.emitEvent)
      assert.are.equal('JoursFeries Refresh', dz.fake.calls.emitEvent[1].event)
      assert.are.equal(1, #notifications())
      assert.are.equal(1, announcedAnomalies())
    end)

    it('liste nil -> émet JoursFeries Refresh', function()
      setup()
      dz.globalData.joursFeries = nil
      run()
      assert.are.equal(1, #dz.fake.calls.emitEvent)
      assert.are.equal('JoursFeries Refresh', dz.fake.calls.emitEvent[1].event)
    end)

    it('liste non vide -> aucun événement', function()
      setup{ joursFeries = { ['2026-05-01'] = true } }
      run()
      assert.are.equal(0, #dz.fake.calls.emitEvent)
    end)
  end)

  describe('synthèse et notification', function()
    it('tous les indicateurs dégradés -> 6 anomalies, une seule notification, un seul événement', function()
      setup{
        scenePhase = 'Inconnue', phaseMin = PHASE_MAX + 1, freeboxMin = FREEBOX_MAX + 1,
        tydomMin = TYDOM_MAX + 1, joursFeries = {}, linky = {},
      }
      run()
      assert.are.equal(1, #notifications())
      assert.are.equal(6, announcedAnomalies())
      assert.are.equal(1, #dz.fake.calls.emitEvent)
    end)

    it('la notification part vers Signal (NSS_HTTP) avec priorité normale', function()
      setup{ freeboxMin = FREEBOX_MAX + 1 }
      run()
      local sent = notifications()[1]
      assert.are.equal(dz.NSS_HTTP, sent.subsystem)
      assert.are.equal(dz.PRIORITY_NORMAL, sent.priority)
    end)

    it('le résumé d\'anomalies est journalisé au niveau ERROR avec un uuid', function()
      setup{ freeboxMin = FREEBOX_MAX + 1 }
      run()
      local errors = support.logsAtLevel(dz, dz.LOG_ERROR)
      assert.is_true(#errors >= 2, 'anomalie + résumé attendus au niveau ERROR')
      for _, entry in ipairs(errors) do
        assert.is_not_nil(support.findUuid(entry.message), 'uuid absent d\'un journal ERROR')
      end
    end)

    it('le même uuid est utilisé dans tous les journaux d\'une exécution', function()
      setup{ freeboxMin = FREEBOX_MAX + 1 }
      run()
      local expected = support.findUuid(dz.fake.calls.log[1].message)
      assert.is_true(support.isUuidShape(expected), 'uuid attendu dans le premier journal')
      for _, entry in ipairs(dz.fake.calls.log) do
        assert.is_true(entry.message:find(expected, 1, true) ~= nil, 'uuid différent ou absent dans un journal')
      end
    end)

    it('exécutions successives indépendantes : pas d\'état conservé entre deux passages', function()
      setup{ freeboxMin = FREEBOX_MAX + 1 }
      run()
      assert.are.equal(1, #notifications())
      dz.fake.reset()
      dz.devices(helpers.DEVICE_STATUT_FREEBOX).lastUpdate.minutesAgo = 1
      run()
      assert.are.equal(0, #notifications())
    end)
  end)
end)
