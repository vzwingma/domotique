-- Faux contexte `domoticz` pour les tests des scripts dzVents (busted).
--
-- ============================================================================================
-- CONTRAT DU FAUX (dzVents 3.x, volontairement minimal ; tout ajout doit être tracé dans le
-- rapport de phase et ajouté ici)
-- ============================================================================================
-- Le faux n'est PAS le runtime dzVents : il reproduit seulement la surface que les scripts du
-- dépôt utilisent. Il n'a ni horloge réelle, ni réseau, ni aléatoire propre.
--
-- Création
--   local fake = require('fake_domoticz')
--   local dz = fake.new{ ... }        -- le `domoticz` passé à `execute(domoticz, item)`
--   Options (toutes facultatives) :
--     devices   = { ['Nom'] = spec }  -- spec : idx, state, level, levelName, text, timedOut,
--                                        minutesAgo, ... (champs libres recopiés sur l'objet)
--     groups    = { ['Nom'] = spec }, scenes = { ['Nom'] = spec }
--     variables = { ['nom'] = valeur }
--     time      = { year, month, day, wday, hour, minutes }  (voir « Temps »)
--     script    = table retournée par le script testé (sa section `data` initialise `dz.data`)
--     data, globalData = surcharges des valeurs initiales de `dz.data` / `dz.globalData`
--     globalDataModule = résultat de loader.load('global_data') (sinon chargé ici, frais à chaque
--                        appel, donc sans état partagé entre tests)
--
-- Constantes : `dz.LOG_*`, `dz.PRIORITY_*`, `dz.NSS_*`, `dz.SOUND_NONE`, `dz.ALERTLEVEL_*`, copiées
--   de loader.constants() (valeurs symboliques).
--
-- Contexte réel reproduit (comme global_data.lua dans dzVents)
--   dz.helpers    = global_data.helpers  (MÊME table ; les helpers reçoivent `domoticz` en paramètre)
--   dz.globalData = valeurs `initial` de global_data.data (copies profondes ; `scenePhase` = nil,
--                   `joursFeries` = {})
--   dz.data       = valeurs `initial` de la section `data` du script (copies profondes)
--
-- Collections `dz.devices`, `dz.groups`, `dz.scenes`, `dz.variables` (appelables)
--   dz.devices('Nom')  -> objet, ou nil si absent (comme dzVents) ; un nombre cherche par `idx`
--   dz.devices()       -> collection avec `forEach(fn)` (fn(objet, index, collection) ; `false`
--                         interrompt ; ordre = noms triés). `filter`, `reduce`, `find`... absents.
--   Les groupes Domoticz référencés comme devices par les scripts (ex. verifyGroupeFromItem)
--   doivent être ajoutés aussi dans `devices`.
--   Un objet device/groupe/scène expose : name, idx, isDevice/isGroup/isScene, lastUpdate.minutesAgo
--   (0 par défaut) et les champs de la spec. Une variable expose name, value, set(valeur).
--
-- Commandes (device/groupe/scène) : setLevel, switchOn, switchOff, open, close, setState,
--   updateText, updateSetPoint. Appelées avec un point (`dev.setLevel(50)`), elles sont ENREGISTRÉES
--   dans dz.fake.calls.commands et ne modifient PAS l'état du faux (pas de simulation asynchrone).
--   Elles renvoient un objet chaînable : `.silent()`, `.afterSec(n)`, `.checkFirst()` (les
--   modificateurs sont notés sur l'entrée : silent = true, afterSec = n, checkFirst = true).
--   Entrée : { kind = 'device'|'group'|'scene'|'variable', target, command, args = table.pack(...) }
--
-- Enregistrements (dz.fake.calls, listes dans l'ordre d'appel) :
--   emitEvent(event, data)            -> { event, data }               + .afterSec(n)
--   openURL(table | url)              -> copie de la requête (url, method, headers, postData,
--                                        callback) ; une chaîne devient { url = ... } + .afterSec(n)
--   executeShellCommand(table|string) -> copie (ou { command = ... })  + .afterSec(n)
--   notify(subject, message, priority, sound, extra, subsystem) -> même noms de champs
--   log(message, level)               -> { message, level } (level = LOG_INFO si omis, comme dzVents)
--   dz.fake.reset() vide ces listes (les tables restent les mêmes).
--
-- Temps : `dz.time` (year, month, day, wday, hour, minutes) est fixe : 2026-01-07 12:00 (mercredi,
--   wday = 4, 1 = dimanche). `dz.fake.setTime{...}` fusionne ; `wday` est recalculé depuis la date
--   si year/month/day sont fournis sans wday (os.time sur une date explicite, jamais l'heure réelle).
--   `lastUpdate.minutesAgo` se fixe via la spec (`minutesAgo`) ou en écrivant l'objet.
--
-- Déclencheurs (second argument de `execute`) : fabriques du module, tous les drapeaux `is*` valent
--   false sauf celui de la fabrique.
--   fake.timer(trigger)                 -> isTimer, trigger
--   fake.systemEvent(trigger)           -> isSystemEvent, trigger (ex. 'start')
--   fake.customEvent(name, data)        -> isCustomEvent, customEvent ; data table => isJSON + json
--                                          (copie) ; data chaîne => data (pas de décodage JSON)
--   fake.httpResponse{callback, statusCode, headers, json, data, statusText}
--                                       -> isHTTPResponse, ok (2xx), isJSON, ...
--   device/groupe/scène                 -> l'objet renvoyé par dz.fake.addDevice / addGroup / addScene
--                                          (isDevice / isGroup / isScene = true)
--
-- Ajout après création : dz.fake.addDevice(name, spec), addGroup, addScene, setVariable(name, value)
--
-- Hors contrat (absent, donc erreur explicite si un script l'utilise) : domoticz.utils, `fromJSON`
--   / `toJSON`, historique de `data`, `devices[...]` par indexation, `afterMin`, `forSec`, ...
-- ============================================================================================

local loader = require('loader')

local fake = {}

local DEFAULT_TIME = { year = 2026, month = 1, day = 7, wday = 4, hour = 12, minutes = 0 }

local function deepCopy(value)
  if type(value) ~= 'table' then return value end
  local copy = {}
  for k, v in pairs(value) do copy[deepCopy(k)] = deepCopy(v) end
  return copy
end

local function shallowCopy(value)
  local copy = {}
  for k, v in pairs(value) do copy[k] = v end
  return copy
end

--- Objet chaînable renvoyé par les commandes, emitEvent, openURL, executeShellCommand.
local function chain(entry)
  local c = {}
  c.silent = function() entry.silent = true; return c end
  c.afterSec = function(seconds) entry.afterSec = seconds; return c end
  c.checkFirst = function() entry.checkFirst = true; return c end
  return c
end

local COMMANDS = {
  'setLevel', 'switchOn', 'switchOff', 'open', 'close', 'setState', 'updateText', 'updateSetPoint',
}

local function newObject(kind, name, spec, calls)
  local object = {}
  for k, v in pairs(spec or {}) do
    if k ~= 'minutesAgo' then object[k] = deepCopy(v) end
  end
  object.name = name
  object.lastUpdate = { minutesAgo = (spec and spec.minutesAgo) or 0 }
  object.isDevice = (kind == 'device')
  object.isGroup = (kind == 'group')
  object.isScene = (kind == 'scene')
  for _, command in ipairs(COMMANDS) do
    object[command] = function(...)
      local entry = { kind = kind, target = name, command = command, args = table.pack(...) }
      calls.commands[#calls.commands + 1] = entry
      return chain(entry)
    end
  end
  return object
end

local function newVariable(name, value, calls)
  local variable = { name = name, value = value }
  variable.set = function(newValue)
    local entry = { kind = 'variable', target = name, command = 'set', args = table.pack(newValue) }
    calls.commands[#calls.commands + 1] = entry
    return chain(entry)
  end
  return variable
end

--- Registre appelable : reg('nom') / reg(idx) / reg() (collection avec forEach).
local function newRegistry()
  local byName, byIdx = {}, {}
  local collection = {}
  collection.forEach = function(callback)
    local names = {}
    for name in pairs(byName) do names[#names + 1] = name end
    table.sort(names)
    for index, name in ipairs(names) do
      if callback(byName[name], index, collection) == false then break end
    end
  end
  local registry = setmetatable({}, {
    __call = function(_, key)
      if key == nil then return collection end
      if type(key) == 'number' then return byIdx[key] end
      return byName[key]
    end,
  })
  local function add(name, object)
    byName[name] = object
    if object.idx ~= nil then byIdx[object.idx] = object end
    return object
  end
  return registry, add
end

local function initialValues(section)
  local values = {}
  for key, definition in pairs(section or {}) do
    if type(definition) == 'table' and definition.initial ~= nil then
      values[key] = deepCopy(definition.initial)
    end
  end
  return values
end

local function overlay(target, overrides)
  for key, value in pairs(overrides or {}) do target[key] = deepCopy(value) end
  return target
end

local function applyTime(time, newValues)
  for key, value in pairs(newValues or {}) do time[key] = value end
  local datePart = newValues and (newValues.year or newValues.month or newValues.day)
  if datePart ~= nil and newValues.wday == nil then
    time.wday = os.date('*t', os.time{ year = time.year, month = time.month, day = time.day, hour = 12 }).wday
  end
end

--- Crée le faux `domoticz` (voir le contrat en tête de fichier).
function fake.new(opts)
  opts = opts or {}
  local globalDataModule = opts.globalDataModule or loader.load('global_data')

  local calls = { emitEvent = {}, openURL = {}, executeShellCommand = {}, notify = {}, log = {}, commands = {} }
  local dz = loader.constants()

  dz.helpers = globalDataModule.helpers
  dz.globalData = overlay(initialValues(globalDataModule.data), opts.globalData)
  dz.data = overlay(initialValues(opts.script and opts.script.data), opts.data)
  dz.time = {}
  applyTime(dz.time, DEFAULT_TIME)
  applyTime(dz.time, opts.time)

  local devices, addDeviceEntry = newRegistry()
  local groups, addGroupEntry = newRegistry()
  local scenes, addSceneEntry = newRegistry()
  local variables, addVariableEntry = newRegistry()
  dz.devices, dz.groups, dz.scenes, dz.variables = devices, groups, scenes, variables

  dz.emitEvent = function(event, data)
    local entry = { event = event, data = data }
    calls.emitEvent[#calls.emitEvent + 1] = entry
    return chain(entry)
  end

  dz.openURL = function(request)
    local entry = type(request) == 'table' and shallowCopy(request) or { url = request }
    calls.openURL[#calls.openURL + 1] = entry
    return chain(entry)
  end

  dz.executeShellCommand = function(request)
    local entry = type(request) == 'table' and shallowCopy(request) or { command = request }
    calls.executeShellCommand[#calls.executeShellCommand + 1] = entry
    return chain(entry)
  end

  dz.notify = function(subject, message, priority, sound, extra, subsystem)
    calls.notify[#calls.notify + 1] = {
      subject = subject, message = message, priority = priority, sound = sound, extra = extra,
      subsystem = subsystem,
    }
  end

  dz.log = function(message, level)
    calls.log[#calls.log + 1] = { message = message, level = level or dz.LOG_INFO }
  end

  -- Pilotage du faux (hors API dzVents)
  dz.fake = { calls = calls }

  dz.fake.addDevice = function(name, spec)
    return addDeviceEntry(name, newObject('device', name, spec, calls))
  end
  dz.fake.addGroup = function(name, spec)
    return addGroupEntry(name, newObject('group', name, spec, calls))
  end
  dz.fake.addScene = function(name, spec)
    return addSceneEntry(name, newObject('scene', name, spec, calls))
  end
  dz.fake.setVariable = function(name, value)
    return addVariableEntry(name, newVariable(name, value, calls))
  end
  dz.fake.setTime = function(newValues)
    applyTime(dz.time, newValues)
  end
  dz.fake.reset = function()
    for _, list in pairs(calls) do
      for i = #list, 1, -1 do list[i] = nil end
    end
  end

  for name, spec in pairs(opts.devices or {}) do dz.fake.addDevice(name, spec) end
  for name, spec in pairs(opts.groups or {}) do dz.fake.addGroup(name, spec) end
  for name, spec in pairs(opts.scenes or {}) do dz.fake.addScene(name, spec) end
  for name, value in pairs(opts.variables or {}) do dz.fake.setVariable(name, value) end

  return dz
end

-- ---------------------------------------------------------------------------------------------
-- Fabriques de déclencheurs
-- ---------------------------------------------------------------------------------------------

local function newTrigger(overrides)
  local item = {
    isTimer = false, isDevice = false, isGroup = false, isScene = false, isVariable = false,
    isSystemEvent = false, isCustomEvent = false, isHTTPResponse = false,
    isShellCommandResponse = false, isJSON = false,
  }
  for k, v in pairs(overrides) do item[k] = v end
  return item
end

function fake.timer(trigger)
  return newTrigger{ isTimer = true, trigger = trigger or 'at 08:00' }
end

function fake.systemEvent(trigger)
  return newTrigger{ isSystemEvent = true, trigger = trigger or 'start' }
end

function fake.customEvent(name, data)
  local item = newTrigger{ isCustomEvent = true, customEvent = name }
  if type(data) == 'table' then
    item.isJSON = true
    item.json = deepCopy(data)
  else
    item.data = data
  end
  return item
end

function fake.httpResponse(spec)
  spec = spec or {}
  local statusCode = spec.statusCode or 200
  local item = newTrigger{
    isHTTPResponse = true,
    callback = spec.callback,
    statusCode = statusCode,
    statusText = spec.statusText,
    headers = deepCopy(spec.headers or {}),
    ok = statusCode >= 200 and statusCode <= 299,
    data = spec.data,
  }
  if spec.json ~= nil then
    item.isJSON = true
    item.json = deepCopy(spec.json)
  end
  return item
end

return fake
