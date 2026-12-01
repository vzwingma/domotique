-- Utilitaires partagés par les specs de la Phase 2 (hors contrat du faux domoticz).
--
-- Contenu :
--   * seedRandom()      : initialise math.randomseed de façon fixe (déterminisme de helpers.uuid()).
--   * isUuidShape(s)    : forme 8-4-4-4-12 hexadécimale minuscule (PAS la conformité v4 : écart connu,
--                         helpers.uuid() ne pose ni version 4 ni variante ; voir ADR 011, Q3).
--   * findUuid(text)    : première sous-chaîne de forme UUID d'un texte (ou nil).
--   * isValidTimer(s)   : validateur des formats `timer` dzVents acceptés (liste blanche prudente ;
--                         rejette `at HH:MM on N/M` et `at HH:MM on N`, voir copilot-instructions.md).
--   * readScript(name)  : contenu texte d'un script dzVents (garde statique).
--   * logsAtLevel(dz, level) / anyLogContains(dz, text) : lecture des journaux enregistrés par le faux.

local loader = require('loader')

local S = {}

local FIXED_SEED = 20260101

function S.seedRandom()
  math.randomseed(FIXED_SEED)
end

-- ---------------------------------------------------------------------------------------------
-- uuid
-- ---------------------------------------------------------------------------------------------

local function hex(n) return ('[0-9a-f]'):rep(n) end

local UUID_BODY = hex(8) .. '%-' .. hex(4) .. '%-' .. hex(4) .. '%-' .. hex(4) .. '%-' .. hex(12)
S.UUID_PATTERN = '^' .. UUID_BODY .. '$'

function S.isUuidShape(value)
  return type(value) == 'string' and value:match(S.UUID_PATTERN) ~= nil
end

function S.findUuid(text)
  return type(text) == 'string' and text:match(UUID_BODY) or nil
end

-- ---------------------------------------------------------------------------------------------
-- timers
-- ---------------------------------------------------------------------------------------------

local DAYS = { mon = true, tue = true, wed = true, thu = true, fri = true, sat = true, sun = true }

local function validDayList(list)
  if list == 'weekdays' or list == 'weekends' then return true end
  for day in list:gmatch('[^,]+') do
    if not DAYS[day] then return false end
  end
  return list ~= ''
end

local function validClock(hh, mm)
  return hh ~= nil and mm ~= nil and tonumber(hh) <= 23 and tonumber(mm) <= 59
end

--- Vrai si `timer` est un format accepté. Une fonction (timer calculé) est acceptée.
-- Accepté : every minute | every N minutes | every hour | every N hours | every other|odd|even
--   minute|hour | at HH:MM[-HH:MM] | at *:MM | N minutes after|before sunrise|sunset|solarnoon |
--   at daytime|nighttime|civildaytime|civilnighttime ; les formes `at ...` acceptent
--   ` on <weekdays|weekends|mon,tue,...>`. Tout autre suffixe `on` (`on 1/1`, `on 1`) est rejeté.
function S.isValidTimer(timer)
  if type(timer) == 'function' then return true end
  if type(timer) ~= 'string' then return false end
  local text = timer:lower()

  if text == 'every minute' or text == 'every hour' then return true end
  if text:match('^every %d+ minutes?$') or text:match('^every %d+ hours?$') then return true end
  local parity, unit = text:match('^every (%a+) (%a+)$')
  if parity ~= nil then
    return (parity == 'other' or parity == 'odd' or parity == 'even')
      and (unit == 'minute' or unit == 'hour')
  end
  local sunEvent = text:match('^%d+ minutes? after (%a+)$') or text:match('^%d+ minutes? before (%a+)$')
  if sunEvent ~= nil then
    return sunEvent == 'sunrise' or sunEvent == 'sunset' or sunEvent == 'solarnoon'
  end

  local when, onPart = text:match('^at (.-) on (.+)$')
  if when == nil then when = text:match('^at (.+)$') end
  if when == nil then return false end
  if onPart ~= nil and not validDayList(onPart) then return false end

  if when == 'daytime' or when == 'nighttime' or when == 'civildaytime' or when == 'civilnighttime' then
    return true
  end
  local hh, mm = when:match('^(%d%d?):(%d%d)$')
  if hh then return validClock(hh, mm) end
  local hh1, mm1, hh2, mm2 = when:match('^(%d%d?):(%d%d)%-(%d%d?):(%d%d)$')
  if hh1 then return validClock(hh1, mm1) and validClock(hh2, mm2) end
  local mmOnly = when:match('^%*:(%d%d)$')
  if mmOnly then return tonumber(mmOnly) <= 59 end
  return false
end

-- ---------------------------------------------------------------------------------------------
-- scripts et journaux
-- ---------------------------------------------------------------------------------------------

--- Contenu texte brut d'un script dzVents (sans l'exécuter).
function S.readScript(name)
  local path = loader.scriptsDir .. '/' .. name .. '.lua'
  local file = assert(io.open(path, 'rb'), 'script illisible : ' .. path)
  local content = file:read('a')
  file:close()
  return content
end

--- Entrées du journal du faux au niveau donné.
function S.logsAtLevel(dz, level)
  local found = {}
  for _, entry in ipairs(dz.fake.calls.log) do
    if entry.level == level then found[#found + 1] = entry end
  end
  return found
end

--- Vrai si au moins un message de journal contient `text` (recherche littérale).
function S.anyLogContains(dz, text)
  for _, entry in ipairs(dz.fake.calls.log) do
    if tostring(entry.message):find(text, 1, true) then return true end
  end
  return false
end

return S
