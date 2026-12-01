-- T2.1 — Contrôle de forme des scripts dzVents (tous les `*.lua` de scripts/dzVents/, découverts
-- automatiquement : un nouveau script est couvert sans modifier cette spec).
--
-- Pour chaque script : (1) chargement sous Lua 5.3 en environnement isolé et forme dzVents,
-- (2) formats `timer` valides, (3) aucune globale écrite au chargement (liste blanche : la globale
-- `commandArray` de Config_check.lua).
local loader = require('loader')
local support = require('spec_support')

-- Globales tolérées au chargement, par script (règle DEV-1 : tout le reste est une fuite).
local ALLOWED_GLOBALS = {
  Config_check = { commandArray = true },
}

-- Clés valides de la section `on` d'un script dzVents.
local TRIGGER_KEYS = {
  devices = true, groups = true, scenes = true, variables = true, security = true, timer = true,
  system = true, httpResponses = true, shellCommandResponses = true, customEvents = true,
}

-- Charge un script une seule fois (au moment de la définition de la spec) ; une erreur de chargement
-- est mémorisée et rapportée par le test du script concerné (et non par un échec global de la spec).
local function loadOnce(name)
  local ok, script, writes = pcall(loader.load, name)
  if ok then return { script = script, writes = writes } end
  return { error = script }
end

--- Globales écrites hors liste blanche (liste triée).
local function unexpectedGlobals(name, writes)
  local allowed = ALLOWED_GLOBALS[name] or {}
  local unexpected = {}
  for key in pairs(writes) do
    if not allowed[key] then unexpected[#unexpected + 1] = tostring(key) end
  end
  table.sort(unexpected)
  return unexpected
end

--- Erreurs de timer d'un script (liste de textes).
local function invalidTimers(script)
  local errors = {}
  local timers = script.on and script.on.timer
  if timers == nil then return errors end
  if type(timers) ~= 'table' then return { 'on.timer doit être une liste' } end
  for _, timer in ipairs(timers) do
    if not support.isValidTimer(timer) then errors[#errors + 1] = tostring(timer) end
  end
  return errors
end

describe('T2.1 — contrôle de forme des scripts dzVents', function()

  local names = loader.listScripts()

  describe('découverte', function()
    it('trouve les 32 scripts du dépôt (garde-fou : dossier de scripts correct)', function()
      assert.is_true(#names >= 32, 'scripts trouvés : ' .. #names .. ' (attendu au moins 32)')
    end)

    it('inclut les scripts structurants', function()
      local present = {}
      for _, name in ipairs(names) do present[name] = true end
      for _, expected in ipairs({ 'global_data', 'Config_check', 'Device_Label_Scene_Phase',
                                  'Health_check_dzVents', 'Scene_4_Nuit', 'Scene_4_Nuit_2' }) do
        assert.is_true(present[expected], 'script absent : ' .. expected)
      end
    end)
  end)

  describe('validateur de timers (contrôle du contrôle)', function()
    it('accepte les formats dzVents utilisés et usuels', function()
      for _, timer in ipairs({
        'at 08:00', 'at 00:05', 'at 13:45', 'every minute', 'every hour', 'every 12 minutes',
        'every 30 minutes', '30 minutes after sunrise', '10 minutes before sunset', 'at 08:00 on weekdays',
        'at 08:00 on weekends', 'at 08:00 on mon,tue,wed,thu,fri', 'at *:15', 'at 06:00-08:00',
        'every other hour', 'at nighttime',
        -- formes nues sunrise/sunset/solarnoon, HH:*, suffixe `on <jours>` généralisé, between
        'at sunset', 'at sunrise', 'at solarnoon', 'at 15:*', 'at sunset on weekdays',
        'every 10 minutes on mon,tue', 'every minute on weekends', '10 minutes before sunset on sat,sun',
        'every 5 minutes between 08:00 and 12:00', 'every 5 minutes between sunset and sunrise',
        'between sunset and sunrise', 'between 08:00 and 12:00',
        'every 5 minutes between 2 minutes after sunset and 10 minutes before sunrise',
        'every hour between solarnoon and 18:00 on weekdays',
      }) do
        assert.is_true(support.isValidTimer(timer), 'devrait être valide : ' .. timer)
      end
      assert.is_true(support.isValidTimer(function() return true end), 'un timer calculé est accepté')
    end)

    it('rejette `on N/M` et `on N` (crash au chargement dans Domoticz), quelle que soit la règle', function()
      assert.is_false(support.isValidTimer('at 00:05 on 1/1'))
      assert.is_false(support.isValidTimer('at 00:10 on 1'))
      assert.is_false(support.isValidTimer('at 08:00 on 15'))
      assert.is_false(support.isValidTimer('every 10 minutes on 1'))
      assert.is_false(support.isValidTimer('at sunset on 1/1'))
      assert.is_false(support.isValidTimer('every 5 minutes between 08:00 and 12:00 on 15'))
    end)

    it('rejette les formats mal formés ou non textuels', function()
      for _, timer in ipairs({ '', 'at 25:00', 'at 08:60', 'at 8h00', 'every', 'every x minutes',
                               'at 08:00 on funday', 'at 08:00 on ', 'daily', 'every other week',
                               'at 24:*', 'at midnight', 'every 5 minutes on mon,funday',
                               'between 08:00', 'between 08:00 and', 'between 25:00 and 12:00',
                               'between sunset and noon', 'every 5 minutes between 08:00 and 12:60',
                               'between 2 minutes during sunset and sunrise',
                               'at 08:00 between 08:00 and 12:00' }) do
        assert.is_false(support.isValidTimer(timer), 'devrait être invalide : "' .. timer .. '"')
      end
      assert.is_false(support.isValidTimer(nil))
      assert.is_false(support.isValidTimer(42))
    end)
  end)

  describe('détection de globales (contrôle du contrôle)', function()
    it('signale une globale hors liste blanche', function()
      local _, writes = loader.load('spec/fixtures/writes_global.lua')
      assert.are.same({ 'leaked_global' }, unexpectedGlobals('writes_global', writes))
    end)

    it('tolère uniquement commandArray pour Config_check', function()
      assert.are.same({}, unexpectedGlobals('Config_check', { commandArray = {} }))
      assert.are.same({ 'autre' }, unexpectedGlobals('Config_check', { commandArray = {}, autre = 1 }))
      assert.are.same({ 'commandArray' }, unexpectedGlobals('Scene_4_Nuit', { commandArray = {} }))
    end)
  end)

  -- Un jeu de cas par script découvert (3 cas par script).
  for _, name in ipairs(names) do
    describe(name .. '.lua', function()
      local loaded = loadOnce(name)

      it('se charge sous Lua 5.3 avec la forme dzVents attendue', function()
        assert.is_nil(loaded.error, 'erreur de chargement : ' .. tostring(loaded.error))
        local script = loaded.script
        assert.is_table(script, 'le script doit retourner une table')

        if name == 'global_data' then
          -- Module de données partagé : helpers + data, pas de déclencheurs.
          assert.is_table(script.helpers, 'helpers manquant')
          assert.is_table(script.data, 'data manquant')
          assert.is_nil(script.execute, 'global_data ne doit pas avoir de execute')
          assert.is_nil(script.on, 'global_data ne doit pas avoir de on')
        else
          assert.is_table(script.on, 'section on manquante')
          assert.is_function(script.execute, 'execute manquant')
          local triggers = 0
          for key, value in pairs(script.on) do
            assert.is_true(TRIGGER_KEYS[key], 'déclencheur inconnu dans on : ' .. tostring(key))
            assert.is_table(value, 'on.' .. tostring(key) .. ' doit être une liste')
            triggers = triggers + 1
          end
          assert.is_true(triggers >= 1, 'aucun déclencheur dans on')
          if script.data ~= nil then assert.is_table(script.data, 'data doit être une table') end
          if script.logging ~= nil then
            assert.is_table(script.logging, 'logging doit être une table')
            assert.is_not_nil(script.logging.level, 'logging.level manquant')
          end
        end
      end)

      it('déclare uniquement des timers valides', function()
        assert.is_nil(loaded.error, 'erreur de chargement : ' .. tostring(loaded.error))
        local errors = invalidTimers(loaded.script)
        assert.are.same({}, errors, 'timers invalides : ' .. table.concat(errors, ' | '))
      end)

      it('n\'écrit aucune globale au chargement (hors liste blanche)', function()
        assert.is_nil(loaded.error, 'erreur de chargement : ' .. tostring(loaded.error))
        local unexpected = unexpectedGlobals(name, loaded.writes)
        assert.are.same({}, unexpected, 'globales écrites : ' .. table.concat(unexpected, ', '))
      end)
    end)
  end
end)
