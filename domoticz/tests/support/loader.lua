-- Chargeur isolé des scripts dzVents (tests busted).
--
-- Un script dzVents est un fichier Lua qui `return`e une table (`on`, `execute`, ...). Au chargement,
-- certains scripts lisent déjà `domoticz` (ex. `logging = { level = domoticz.LOG_DEBUG }`) et
-- `Config_check.lua` écrit une globale (`commandArray = {}`). Ce chargeur :
--   * charge le script avec `loadfile(path, 't', env)` (mode texte, environnement dédié) ;
--   * fournit dans `env` un `domoticz` limité aux constantes (LOG_*, PRIORITY_*, NSS_*, ...) ;
--   * laisse lire les fonctions standard (`__index` sur `_G`) ;
--   * trace toute globale écrite par le script dans une table `writes`, sans toucher à `_G`
--     (détection des globales implicites, règle DEV-1).
--
-- Chemin des scripts : `../scripts/dzVents` (busted se lance depuis domoticz/tests/) ; surchargeable
-- par la variable d'environnement DZVENTS_SCRIPTS_DIR. Le nom de chunk (`@chemin`) reste celui du
-- fichier réel : luacov mesure donc bien les scripts chargés ainsi.

local loader = {}

loader.scriptsDir = os.getenv('DZVENTS_SCRIPTS_DIR') or '../scripts/dzVents'

-- Constantes exposées par `domoticz` (valeurs symboliques : les tests ne doivent pas dépendre des
-- valeurs numériques, seulement de leur identité). Extensible au besoin des scripts.
local CONSTANTS = {
  -- Niveaux de log
  LOG_ERROR = 1, LOG_INFO = 2, LOG_DEBUG = 3,
  -- Priorités et sons de notification
  PRIORITY_LOW = -2, PRIORITY_MODERATE = -1, PRIORITY_NORMAL = 0, PRIORITY_HIGH = 1,
  PRIORITY_EMERGENCY = 2,
  SOUND_NONE = 'none',
  -- Sous-systèmes de notification
  NSS_CLICKATELL = 'clickatell', NSS_HTTP = 'http', NSS_KODI = 'kodi', NSS_PROWL = 'prowl',
  NSS_PUSHBULLET = 'pushbullet', NSS_PUSHOVER = 'pushover', NSS_TELEGRAM = 'telegram',
  -- Niveaux d'alerte des devices
  ALERTLEVEL_GREY = 0, ALERTLEVEL_GREEN = 1, ALERTLEVEL_YELLOW = 2, ALERTLEVEL_ORANGE = 3,
  ALERTLEVEL_RED = 4,
}

--- Copie des constantes `domoticz` (nouvelle table à chaque appel).
function loader.constants()
  local copy = {}
  for k, v in pairs(CONSTANTS) do copy[k] = v end
  return copy
end

local function resolvePath(nameOrPath)
  if nameOrPath:find('/', 1, true) or nameOrPath:find('\\', 1, true) or nameOrPath:match('%.lua$') then
    return nameOrPath
  end
  return loader.scriptsDir .. '/' .. nameOrPath .. '.lua'
end

--- Liste triée (sans extension) des scripts dzVents présents dans `scriptsDir`.
function loader.listScripts()
  local lfs = require('lfs') -- dépendance de busted
  local names = {}
  for entry in lfs.dir(loader.scriptsDir) do
    local name = entry:match('^(.+)%.lua$')
    if name then names[#names + 1] = name end
  end
  table.sort(names)
  return names
end

--- Charge un script dzVents en environnement isolé.
-- @param nameOrPath nom sans extension (ex. 'global_data') ou chemin explicite (contenant `/` ou
--                   finissant par `.lua`)
-- @return valeur retournée par le script (la table dzVents), table `writes` des globales écrites
--         (clé = nom, valeur = dernière valeur écrite)
function loader.load(nameOrPath)
  local path = resolvePath(nameOrPath)
  local writes = {}
  local env = setmetatable({ domoticz = loader.constants() }, {
    __index = function(_, key)
      local written = rawget(writes, key)
      if written ~= nil then return written end
      return _G[key]
    end,
    __newindex = function(_, key, value)
      writes[key] = value
    end,
  })

  local chunk, loadErr = loadfile(path, 't', env)
  if not chunk then
    error('loader : impossible de charger "' .. path .. '" (lancer busted depuis domoticz/tests/ ?) : '
      .. tostring(loadErr), 2)
  end
  return chunk(), writes
end

return loader
