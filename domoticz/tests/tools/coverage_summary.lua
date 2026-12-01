-- Résumé Markdown « Tests et couverture : dzVents (Lua) » pour $GITHUB_STEP_SUMMARY.
--
-- Usage (depuis domoticz/tests/) :
--   lua5.3 tools/coverage_summary.lua [tap] [rapport_luacov] >> "$GITHUB_STEP_SUMMARY"
--   tap             : sortie `busted -o TAP` redirigée (défaut : coverage/tap.txt)
--   rapport_luacov  : rapport texte de `luacov` (défaut : coverage/luacov.report.out)
--
-- Le Markdown est écrit sur la sortie standard. Un fichier absent ou illisible produit un message
-- explicite dans le résumé et NE fait PAS échouer le script (code de sortie 0) : l'échec des tests
-- est porté par l'étape busted, le résumé ne doit ni le masquer ni le remplacer.

local tapPath = arg and arg[1] or 'coverage/tap.txt'
local reportPath = arg and arg[2] or 'coverage/luacov.report.out'

local function readLines(path)
  local file = io.open(path, 'r')
  if not file then return nil end
  local lines = {}
  for line in file:lines() do lines[#lines + 1] = (line:gsub('\r$', '')) end
  file:close()
  return lines
end

--- Lit le TAP de busted : renvoie { passed, failed, skipped, total, failures = {...} } ou nil.
local function parseTap(lines)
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

--- Lit la section « Summary » du rapport luacov : { files = { {name, hits, missed, pct} }, total }.
local function parseReport(lines)
  if not lines then return nil end
  local inSummary = false
  local report = { files = {} }
  for _, line in ipairs(lines) do
    if line == 'Summary' then
      inSummary = true
    elseif inSummary then
      local name, hits, missed, pct = line:match('^(%S+)%s+(%d+)%s+(%d+)%s+([%d%.]+)%%%s*$')
      if name == 'Total' then
        report.total = { hits = tonumber(hits), missed = tonumber(missed), pct = pct }
      elseif name then
        report.files[#report.files + 1] = {
          name = (name:gsub('^%.%.?/', '')),
          hits = tonumber(hits), missed = tonumber(missed), pct = pct,
        }
      end
    end
  end
  if not report.total or #report.files == 0 then return nil end
  return report
end

local function escapeCell(text)
  return (text:gsub('|', '\\|'))
end

local out = { '### Tests et couverture : dzVents (Lua)', '' }

-- Tests
local tap = parseTap(readLines(tapPath))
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
      out[#out + 1] = '  - ' .. escapeCell(description)
    end
  end
else
  out[#out + 1] = '- Tests réussis : _résultats indisponibles (`' .. tapPath .. '` absent, vide ou illisible)_'
end

-- Couverture
local report = parseReport(readLines(reportPath))
if report then
  out[#out + 1] = ''
  out[#out + 1] = '| Fichier | Lignes couvertes | Lignes manquées | Couverture |'
  out[#out + 1] = '|---|---:|---:|---:|'
  for _, file in ipairs(report.files) do
    out[#out + 1] = '| `' .. file.name .. '` | ' .. file.hits .. ' | ' .. file.missed .. ' | ' .. file.pct .. ' % |'
  end
  local executable = report.total.hits + report.total.missed
  out[#out + 1] = '| **Total** | **' .. report.total.hits .. '** | **' .. report.total.missed
    .. '** | **' .. report.total.pct .. ' %** |'
  out[#out + 1] = ''
  out[#out + 1] = '- Total lignes : **' .. report.total.hits .. ' / ' .. executable .. '** ('
    .. report.total.pct .. ' %)'
else
  out[#out + 1] = '- Couverture : _rapport indisponible (`' .. reportPath .. '` absent, vide ou illisible)_'
end

out[#out + 1] = ''
out[#out + 1] = 'Composant dzVents, lignes uniquement, sans seuil : périmètre `domoticz/scripts/dzVents/` '
  .. '(les 32 scripts au dénominateur). Cette couverture ne s\'additionne pas à celle de `tydom-bridge`.'

io.write(table.concat(out, '\n'), '\n')
