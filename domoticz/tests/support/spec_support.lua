-- Utilitaires partagés par les specs de la Phase 2 (hors contrat du faux domoticz).
--
-- Contenu :
--   * seedRandom()      : initialise math.randomseed de façon fixe (déterminisme de helpers.uuid()).
--   * isUuidShape(s)    : UUID v4 en hexadécimale minuscule `xxxxxxxx-xxxx-4xxx-[89ab]xxx-xxxxxxxxxxxx`
--                         (version 4 et variante 8..b, plan 014 T2b.4 ; ADR 011, Q3 corrigée).
--   * findUuid(text)    : première sous-chaîne de forme UUID v4 d'un texte (ou nil).
--   * isValidTimer(s)   : validateur des formats `timer` dzVents acceptés (grammaire de la documentation
--                         dzVents ; rejette `at HH:MM on N/M` et `at HH:MM on N`, voir .claude/REGLES_PROJET.md).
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

-- v4 : 3e groupe = '4' + 3 chiffres hexadécimaux ; 4e groupe = variante [89ab] + 3 chiffres hexadécimaux.
local UUID_BODY = hex(8) .. '%-' .. hex(4) .. '%-4' .. hex(3) .. '%-[89ab]' .. hex(3) .. '%-' .. hex(12)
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

local function isSunEvent(name)
  return name == 'sunrise' or name == 'sunset' or name == 'solarnoon'
end

--- Borne d'un `between` : HH:MM | sunrise|sunset|solarnoon | N minutes before|after sunrise|...
local function validBound(bound)
  local hh, mm = bound:match('^(%d%d?):(%d%d)$')
  if hh then return validClock(hh, mm) end
  if isSunEvent(bound) then return true end
  local direction, sun = bound:match('^%d+ minutes? (%a+) (%a+)$')
  return (direction == 'before' or direction == 'after') and isSunEvent(sun)
end

--- Règle de base (sans suffixe `between` ni `on`), hors forme `between` nue.
local function validBaseRule(text)
  if text == 'every minute' or text == 'every hour' then return true end
  if text:match('^every %d+ minutes?$') or text:match('^every %d+ hours?$') then return true end
  local parity, unit = text:match('^every (%a+) (%a+)$')
  if parity ~= nil then
    return (parity == 'other' or parity == 'odd' or parity == 'even')
      and (unit == 'minute' or unit == 'hour')
  end
  local direction, sun = text:match('^%d+ minutes? (%a+) (%a+)$')
  if direction ~= nil then
    return (direction == 'before' or direction == 'after') and isSunEvent(sun)
  end

  local when = text:match('^at (.+)$')
  if when == nil then return false end
  if when == 'daytime' or when == 'nighttime' or when == 'civildaytime' or when == 'civilnighttime'
    or isSunEvent(when) then
    return true
  end
  local hh, mm = when:match('^(%d%d?):(%d%d)$')
  if hh then return validClock(hh, mm) end
  local hh1, mm1, hh2, mm2 = when:match('^(%d%d?):(%d%d)%-(%d%d?):(%d%d)$')
  if hh1 then return validClock(hh1, mm1) and validClock(hh2, mm2) end
  local hhOnly = when:match('^(%d%d?):%*$')
  if hhOnly then return tonumber(hhOnly) <= 23 end
  local mmOnly = when:match('^%*:(%d%d)$')
  if mmOnly then return tonumber(mmOnly) <= 59 end
  return false
end

--- Vrai si `timer` est un format accepté. Une fonction (timer calculé) est acceptée.
-- Grammaire acceptée (documentation dzVents, règles de timer) :
--   règle [ between X and Y ] [ on <jours> ]   ou   between X and Y [ on <jours> ]
-- * règle : every minute | every N minutes | every hour | every N hours | every other|odd|even
--   minute|hour | N minutes after|before sunrise|sunset|solarnoon | at HH:MM[-HH:MM] | at HH:* |
--   at *:MM | at sunrise|sunset|solarnoon | at daytime|nighttime|civildaytime|civilnighttime ;
-- * between X and Y : X, Y = HH:MM ou sunrise|sunset|solarnoon, éventuellement `N minutes
--   before|after` ; réservé aux règles `every ...` ou employé seul ;
-- * on <jours> : suffixe valable pour toutes les règles ; jours = weekdays | weekends | liste de
--   mon..sun séparés par des virgules. Tout autre jour (`on 1/1`, `on 1`, `on 15`) est rejeté.
function S.isValidTimer(timer)
  if type(timer) == 'function' then return true end
  if type(timer) ~= 'string' then return false end
  local text = timer:lower()

  -- Suffixe ` on <jours>` (toutes règles).
  local rest, days = text:match('^(.-) on (.+)$')
  if rest == nil then rest = text else
    if not validDayList(days) then return false end
  end

  -- Suffixe ` between X and Y`, ou règle `between X and Y` seule.
  local base, range = rest:match('^(.-) between (.+)$')
  if base == nil then
    range = rest:match('^between (.+)$')
    if range ~= nil then base = '' else base = rest end
  end
  if range ~= nil then
    local from, to = range:match('^(.-) and (.+)$')
    if from == nil or not validBound(from) or not validBound(to) then return false end
    if base == '' then return true end
    return base:match('^every ') ~= nil and validBaseRule(base)
  end

  return validBaseRule(base)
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
