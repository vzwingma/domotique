-- Résumé Markdown « Couverture : dzVents (Lua) » pour $GITHUB_STEP_SUMMARY (+ JSON commun v1).
--
-- Usage (depuis domoticz/tests/) :
--   lua5.3 tools/coverage_summary.lua [tap] [rapport_luacov] [--json <chemin>] >> "$GITHUB_STEP_SUMMARY"
--   tap             : sortie `busted -o TAP` redirigée (défaut : coverage/tap.txt)
--   rapport_luacov  : rapport texte de `luacov` (défaut : coverage/luacov.report.out)
--   --json <chemin> : écrit en plus `component-summary.json` (schéma v1, voir
--                     .github/scripts/coverage/dashboard.js), ex. coverage/component-summary.json
--
-- Le Markdown est écrit sur la sortie standard. Un fichier absent ou illisible produit un message
-- explicite dans le résumé et NE fait PAS échouer le script (code de sortie 0) : l'échec des tests
-- est porté par l'étape busted, le résumé ne doit ni le masquer ni le remplacer.
--
-- Le fichier est aussi un module (`require('tools.coverage_summary')`, avec `./?.lua` dans package.path) :
-- les fonctions sont exposées et l'exécution CLI n'a lieu que lorsqu'il est lancé comme script.
-- Variables d'environnement lues pour le JSON : GITHUB_SHA, GITHUB_REF, GITHUB_RUN_ID,
-- GITHUB_SERVER_URL, GITHUB_REPOSITORY (null si absentes).

local M = {}

local DEFAULT_TAP = 'coverage/tap.txt'
local DEFAULT_REPORT = 'coverage/luacov.report.out'
local LEGEND = 'Statut : 🟢 ≥ 80 % · 🟡 50–79.99 % · 🟠 >0–49.99 % · ⚪ 0 % (non testé)'

local function readLines(path)
  local file = io.open(path, 'r')
  if not file then return nil end
  local lines = {}
  for line in file:lines() do lines[#lines + 1] = (line:gsub('\r$', '')) end
  file:close()
  return lines
end

--- Lit le TAP de busted : renvoie { passed, failed, skipped, total, failures = {...} } ou nil.
function M.parseTap(lines)
  if not lines then return nil end
  local result = { passed = 0, failed = 0, skipped = 0, failures = {} }
  for _, line in ipairs(lines) do
    local description = line:match('^not ok %d+%s*%-?%s*(.*)$')
    if description then
      result.failed = result.failed + 1
      result.failures[#result.failures + 1] = description
    elseif line:match('^ok %d+') then
      if line:find('# SKIP', 1, true) or line:find('# TODO', 1, true) then
        result.skipped = result.skipped + 1
      else
        result.passed = result.passed + 1
      end
    end
  end
  result.total = result.passed + result.failed + result.skipped
  if result.total == 0 then return nil end
  return result
end

--- Lit la section « Summary » du rapport luacov :
--- { files = { {name, hits, missed, pct} } triés par nom, total = {hits, missed, pct} } ou nil.
--- `pct` reste la chaîne affichée par luacov (2 décimales).
function M.parseReport(lines)
  if not lines then return nil end
  local inSummary = false
  local report = { files = {} }
  for _, line in ipairs(lines) do
    if line == 'Summary' then
      inSummary = true
    elseif inSummary then
      local name, hits, missed, pct = line:match('^(.-)%s+(%d+)%s+(%d+)%s+([%d%.]+)%%%s*$')
      if name == 'Total' then
        report.total = { hits = tonumber(hits), missed = tonumber(missed), pct = pct }
      elseif name and name ~= '' then
        report.files[#report.files + 1] = {
          name = (name:gsub('^%.%.?/', '')),
          hits = tonumber(hits), missed = tonumber(missed), pct = pct,
        }
      end
    end
  end
  if not report.total or #report.files == 0 then return nil end
  table.sort(report.files, function(a, b) return a.name < b.name end)
  return report
end

--- Palier d'un taux (nombre ou chaîne « 56.55 ») : 🟢 ≥ 80 · 🟡 50–79.99 · 🟠 >0–49.99 · ⚪ 0.
function M.statusOf(pct)
  local value = tonumber(pct)
  if not value then return nil end
  if value >= 80 then return '🟢' end
  if value >= 50 then return '🟡' end
  if value > 0 then return '🟠' end
  return '⚪'
end

local COLORS = { ['🟢'] = 'brightgreen', ['🟡'] = 'yellow', ['🟠'] = 'orange', ['⚪'] = 'lightgrey' }

--- Couleur shields.io du palier d'un taux.
function M.colorOf(pct)
  return COLORS[M.statusOf(pct)]
end

--- Encode un libellé/une valeur pour un chemin de badge shields.io statique :
--- '-' → '--', '_' → '__', tout octet hors [A-Za-z0-9.~-_] en %XX (espace → %20, % → %25).
function M.encodeBadgePart(text)
  local doubled = tostring(text):gsub('%-', '--'):gsub('_', '__')
  return (doubled:gsub('[^%w%.~%-_]', function(char) return string.format('%%%02X', char:byte()) end))
end

--- URL du badge statique `<libellé>-<valeur>-<couleur>`.
function M.badgeUrl(label, value, color)
  return 'https://img.shields.io/badge/' .. M.encodeBadgePart(label) .. '-' .. M.encodeBadgePart(value)
    .. '-' .. M.encodeBadgePart(color)
end

local ENTITIES = {
  ['&'] = '&amp;', ['<'] = '&lt;', ['>'] = '&gt;', ['|'] = '&#124;', ['`'] = '&#96;',
}
local NAME_ENTITIES = {
  ['&'] = '&amp;', ['<'] = '&lt;', ['>'] = '&gt;', ['|'] = '&#124;', ['`'] = '&#96;',
  ['\\'] = '&#92;', ['*'] = '&#42;', ['_'] = '&#95;', ['['] = '&#91;', [']'] = '&#93;',
  ['~'] = '&#126;', ['#'] = '&#35;', ['!'] = '&#33;',
}

--- Échappe un texte libre (description de test) : & < > | ` en entités HTML.
function M.escapeText(text)
  return (tostring(text):gsub('[\r\n]+', ' '):gsub('[&<>|`]', ENTITIES))
end

--- Rend un nom de fichier pour une cellule de tableau : `nom` (code) si sûr, sinon <code> avec entités
--- pour | ` < > & et les caractères Markdown (le contenu d'un nom ne doit jamais casser le tableau).
function M.formatName(name)
  local clean = tostring(name):gsub('[\r\n]+', ' ')
  if not clean:find('[&<>|`\\*]') then return '`' .. clean .. '`' end
  local escaped = clean:gsub('[&<>|`\\*_%[%]~#!]', NAME_ENTITIES)
  return '<code>' .. escaped .. '</code>'
end

local function percent(value)
  return string.format('%.2f', tonumber(value))
end

--- Markdown du composant. `model` = { tap, report, tapPath, reportPath }.
function M.renderMarkdown(model)
  local report, tap = model.report, model.tap
  local heading = '### Couverture : dzVents (Lua)'
  if report then
    local url = M.badgeUrl('dzVents · lignes', percent(report.total.pct) .. ' %', M.colorOf(report.total.pct))
    heading = heading .. ' ![dzVents · lignes](' .. url .. ')'
  end
  local out = { heading, '' }

  if tap then
    out[#out + 1] = '- Tests réussis : **' .. tap.passed .. ' / ' .. tap.total .. '**'
    if tap.skipped > 0 then
      out[#out + 1] = '- Tests ignorés (skip/todo) : ' .. tap.skipped
    end
    if tap.failed > 0 then
      out[#out + 1] = '- ❌ Tests en échec : **' .. tap.failed .. '**'
      for index, description in ipairs(tap.failures) do
        if index > 20 then
          out[#out + 1] = '  - … ' .. (#tap.failures - 20) .. ' autre(s)'
          break
        end
        out[#out + 1] = '  - ' .. M.escapeText(description)
      end
    end
  else
    out[#out + 1] = '- Tests réussis : _résultats indisponibles (`' .. model.tapPath
      .. '` absent, vide ou illisible)_'
  end

  if report then
    out[#out + 1] = ''
    out[#out + 1] = '| Fichier | Lignes couvertes | Manquées | Couverture | Statut |'
    out[#out + 1] = '|---|---:|---:|---:|:---:|'
    for _, file in ipairs(report.files) do
      out[#out + 1] = '| ' .. M.formatName(file.name) .. ' | ' .. file.hits .. ' | ' .. file.missed .. ' | '
        .. percent(file.pct) .. ' % | ' .. M.statusOf(file.pct) .. ' |'
    end
    out[#out + 1] = '| **Total** | **' .. report.total.hits .. '** | **' .. report.total.missed .. '** | **'
      .. percent(report.total.pct) .. ' %** | ' .. M.statusOf(report.total.pct) .. ' |'
    out[#out + 1] = ''
    out[#out + 1] = LEGEND
  else
    out[#out + 1] = '- Couverture : _rapport indisponible (`' .. model.reportPath
      .. '` absent, vide ou illisible)_'
  end

  out[#out + 1] = ''
  local scripts = report and (' (' .. #report.files .. ' scripts au dénominateur)') or ''
  out[#out + 1] = 'Composant dzVents, lignes uniquement, sans seuil : périmètre `domoticz/scripts/dzVents/`'
    .. scripts .. '. Cette couverture ne s\'additionne pas à celle de `tydom-bridge`.'
  return table.concat(out, '\n') .. '\n'
end

-- Sérialisation JSON à la main (sans dépendance). Objet à clés ordonnées : M.jsonObject({ {clé, valeur}, … }).
local ObjectMT = {}

function M.jsonObject(entries)
  return setmetatable({ entries = entries }, ObjectMT)
end

local JSON_ESCAPES = {
  ['"'] = '\\"', ['\\'] = '\\\\', ['\b'] = '\\b', ['\f'] = '\\f', ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t',
}

--- Chaîne JSON échappée (guillemet, antislash, caractères de contrôle).
function M.jsonString(text)
  local escaped = tostring(text):gsub('[%c"\\]', function(char)
    return JSON_ESCAPES[char] or string.format('\\u%04x', char:byte())
  end)
  return '"' .. escaped .. '"'
end

local function encode(value, indent)
  local kind = type(value)
  if value == nil then return 'null' end
  if kind == 'string' then return M.jsonString(value) end
  if kind == 'boolean' then return tostring(value) end
  if kind == 'number' then
    if math.type(value) == 'integer' then return tostring(value) end
    return string.format('%.2f', value)
  end
  local inner = indent .. '  '
  local parts = {}
  if getmetatable(value) == ObjectMT then
    for _, entry in ipairs(value.entries) do
      parts[#parts + 1] = inner .. M.jsonString(entry[1]) .. ': ' .. encode(entry[2], inner)
    end
    if #parts == 0 then return '{}' end
    return '{\n' .. table.concat(parts, ',\n') .. '\n' .. indent .. '}'
  end
  for _, item in ipairs(value) do parts[#parts + 1] = inner .. encode(item, inner) end
  if #parts == 0 then return '[]' end
  return '[\n' .. table.concat(parts, ',\n') .. '\n' .. indent .. ']'
end

--- Sérialise une valeur (nil/booléen/nombre/chaîne/tableau/M.jsonObject) en JSON indenté.
function M.encodeJson(value)
  return encode(value, '')
end

local function nonEmpty(value)
  if value == nil or value == '' then return nil end
  return value
end

local function metric(hits, missed, pct)
  return M.jsonObject({ { 'covered', hits }, { 'total', hits + missed }, { 'pct', tonumber(pct) + 0.0 } })
end

--- Objet `component-summary.json` v1. `getenv` et `now` sont injectables (tests).
function M.buildSummary(model, getenv, now)
  getenv = getenv or os.getenv
  local tap, report = model.tap, model.report
  local function env(name) return nonEmpty(getenv(name)) end

  local tests = nil
  if tap then
    tests = M.jsonObject({
      { 'passed', tap.passed }, { 'failed', tap.failed }, { 'skipped', tap.skipped }, { 'total', tap.total },
    })
  end

  local lines, files = nil, {}
  if report then
    lines = metric(report.total.hits, report.total.missed, report.total.pct)
    for _, file in ipairs(report.files) do
      files[#files + 1] = M.jsonObject({
        { 'path', file.name }, { 'covered', file.hits }, { 'missed', file.missed },
        { 'pct', tonumber(file.pct) + 0.0 },
      })
    end
  end

  local runId, server, repository = env('GITHUB_RUN_ID'), env('GITHUB_SERVER_URL'), env('GITHUB_REPOSITORY')
  local runUrl = nil
  if runId and server and repository then
    runUrl = server .. '/' .. repository .. '/actions/runs/' .. runId
  end

  return M.jsonObject({
    { 'schemaVersion', 1 },
    { 'component', 'dzvents' },
    { 'label', 'dzVents (Lua)' },
    { 'scope', 'domoticz/scripts/dzVents/ (tous les scripts au dénominateur)' },
    { 'tool', 'busted + luacov' },
    { 'tests', tests },
    { 'coverage', M.jsonObject({
      { 'lines', lines }, { 'branches', nil }, { 'functions', nil }, { 'statements', nil },
    }) },
    { 'thresholds', nil },
    { 'files', files },
    { 'git', M.jsonObject({ { 'sha', env('GITHUB_SHA') }, { 'ref', env('GITHUB_REF') } }) },
    { 'run', M.jsonObject({ { 'id', runId }, { 'url', runUrl } }) },
    { 'generatedAt', os.date('!%Y-%m-%dT%H:%M:%SZ', now or os.time()) },
  })
end

--- Analyse les arguments : { tapPath, reportPath, jsonPath } ou nil, message d'erreur.
function M.parseArgs(args)
  local options, positional, index = {}, {}, 1
  while index <= #args do
    local value = args[index]
    if value == '--json' then
      index = index + 1
      if not args[index] or args[index] == '' then return nil, 'option --json : chemin manquant' end
      options.jsonPath = args[index]
    else
      positional[#positional + 1] = value
    end
    index = index + 1
  end
  options.tapPath = positional[1] or DEFAULT_TAP
  options.reportPath = positional[2] or DEFAULT_REPORT
  return options
end

--- Exécution CLI : renvoie le code de sortie. `io_` = { write, writeError, getenv, now } (injectable).
function M.run(args, io_)
  io_ = io_ or {}
  local write = io_.write or function(text) io.write(text) end
  local writeError = io_.writeError or function(text) io.stderr:write(text) end
  local options, problem = M.parseArgs(args or {})
  if not options then
    writeError('coverage_summary.lua : ' .. problem .. '\n')
    return 2
  end

  local model = {
    tap = M.parseTap(readLines(options.tapPath)),
    report = M.parseReport(readLines(options.reportPath)),
    tapPath = options.tapPath,
    reportPath = options.reportPath,
  }
  write(M.renderMarkdown(model))

  if options.jsonPath then
    local file, reason = io.open(options.jsonPath, 'w')
    if file then
      file:write(M.encodeJson(M.buildSummary(model, io_.getenv, io_.now)), '\n')
      file:close()
    else
      writeError('coverage_summary.lua : JSON non écrit (' .. tostring(reason) .. ')\n')
    end
  end
  return 0
end

-- Exécution CLI seulement quand le fichier est lancé comme script (pas via require/loadfile sous busted).
if arg ~= nil and tostring(arg[0]):find('coverage_summary%.lua$') then
  os.exit(M.run(arg), true)
end

return M
