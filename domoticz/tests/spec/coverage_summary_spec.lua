-- Tests du résumé de couverture dzVents (domoticz/tests/tools/coverage_summary.lua, plan 015 T2.1).
-- Le module est chargé comme bibliothèque (`require`) : le CLI ne s'exécute pas sous busted.
-- Aucun script dzVents n'est chargé ici : cette spec ne contribue donc pas à la couverture luacov
-- (périmètre = scripts/dzVents/ ; `tools/` et `spec/` sont exclus dans .luacov).
-- Fixtures : spec/fixtures/coverage_summary/ (rapport luacov réduit : `report.*.txt`, pas `luacov.*.out` qui est
-- ignoré par git ; TAP). Les chemins sont relatifs :
-- lancer busted depuis domoticz/tests/.
package.path = './?.lua;' .. package.path

local summary = require('tools.coverage_summary')
local json = require('dkjson') -- dépendance de busted : sert à vérifier que le JSON produit est valide

local FIXTURES = 'spec/fixtures/coverage_summary/'
local REPORT = FIXTURES .. 'report.nominal.txt'
local REPORT_SPECIAL = FIXTURES .. 'report.special.txt'
local TAP_OK = FIXTURES .. 'tap.ok.txt'
local TAP_MIXED = FIXTURES .. 'tap.mixed.txt'
local MISSING = FIXTURES .. 'inexistant.txt'

local function readLines(path)
  local file = assert(io.open(path, 'r'), 'fixture introuvable : ' .. path)
  local lines = {}
  for line in file:lines() do lines[#lines + 1] = (line:gsub('\r$', '')) end -- fixtures en LF ou CRLF selon le checkout
  file:close()
  return lines
end

local function readAll(path)
  local file = assert(io.open(path, 'r'))
  local text = file:read('a')
  file:close()
  return text
end

local function loadModel(tapPath, reportPath)
  local tapLines, reportLines = nil, nil
  local tapFile = io.open(tapPath, 'r')
  if tapFile then tapFile:close(); tapLines = readLines(tapPath) end
  local reportFile = io.open(reportPath, 'r')
  if reportFile then reportFile:close(); reportLines = readLines(reportPath) end
  return {
    tap = summary.parseTap(tapLines), report = summary.parseReport(reportLines),
    tapPath = tapPath, reportPath = reportPath,
  }
end

-- Rapport luacov minimal d'un seul fichier, pour tester un taux précis.
local function reportWithPct(pct)
  return summary.parseReport({
    'Summary', '====', '', 'File Hits Missed Coverage', '-----',
    '../scripts/dzVents/un.lua   1   1   ' .. pct .. '%',
    '-----',
    'Total   1   1   ' .. pct .. '%',
  })
end

local function rowOf(markdown, needle)
  for line in markdown:gmatch('[^\n]+') do
    if line:find(needle, 1, true) then return line end
  end
  return nil
end

-- Lance le CLI avec des sorties capturées ; renvoie code, sortie standard, sortie d'erreur.
local function runCli(args, getenv)
  local out, err = {}, {}
  local code = summary.run(args, {
    write = function(text) out[#out + 1] = text end,
    writeError = function(text) err[#err + 1] = text end,
    getenv = getenv or function() return nil end,
    now = 0,
  })
  return code, table.concat(out), table.concat(err)
end

describe('coverage_summary (résumé de couverture dzVents)', function()

  describe('paliers de statut (statusOf)', function()
    -- Bornes : 0 → ⚪ ; ]0 ; 50[ → 🟠 ; [50 ; 80[ → 🟡 ; ≥ 80 → 🟢
    local cases = {
      { 0, '⚪' }, { 0.01, '🟠' }, { 1, '🟠' }, { 49.99, '🟠' }, { 50, '🟡' },
      { 79.99, '🟡' }, { 80, '🟢' }, { 100, '🟢' },
    }
    for _, case in ipairs(cases) do
      local pct, expected = case[1], case[2]
      it('taux ' .. pct .. ' % → ' .. expected, function()
        assert.are.equal(expected, summary.statusOf(pct))
      end)
      it('taux « ' .. string.format('%.2f', pct) .. ' » (chaîne luacov) → ' .. expected, function()
        assert.are.equal(expected, summary.statusOf(string.format('%.2f', pct)))
      end)
    end

    it('renvoie nil pour un taux illisible ou absent', function()
      assert.is_nil(summary.statusOf('abc'))
      assert.is_nil(summary.statusOf(nil))
    end)

    it('associe une couleur de badge à chaque palier', function()
      assert.are.equal('brightgreen', summary.colorOf(80))
      assert.are.equal('yellow', summary.colorOf(79.99))
      assert.are.equal('orange', summary.colorOf(49.99))
      assert.are.equal('lightgrey', summary.colorOf(0))
    end)

    it('applique les paliers aux lignes du tableau et au Total rendus', function()
      local expected = { ['0.00'] = '⚪', ['0.01'] = '🟠', ['49.99'] = '🟠', ['50.00'] = '🟡',
        ['79.99'] = '🟡', ['80.00'] = '🟢', ['100.00'] = '🟢' }
      for pct, status in pairs(expected) do
        local markdown = summary.renderMarkdown({ report = reportWithPct(pct), tapPath = 't', reportPath = 'r' })
        assert.are.equal('| `scripts/dzVents/un.lua` | 1 | 1 | ' .. pct .. ' % | ' .. status .. ' |',
          rowOf(markdown, 'un.lua'), 'ligne fichier pour ' .. pct)
        assert.are.equal('| **Total** | **1** | **1** | **' .. pct .. ' %** | ' .. status .. ' |',
          rowOf(markdown, '**Total**'), 'ligne Total pour ' .. pct)
      end
    end)
  end)

  describe('cas nominal : rapport luacov + TAP', function()
    local model

    before_each(function()
      model = loadModel(TAP_OK, REPORT)
    end)

    it('lit la ligne Total de la section Summary (pas une ligne antérieure)', function()
      assert.are.same({ hits = 399, missed = 92, pct = '81.26' }, model.report.total)
    end)

    it('lit tous les fichiers, sans le préfixe ../ et triés par nom (comme luacov)', function()
      local names = {}
      for _, file in ipairs(model.report.files) do names[#names + 1] = file.name end
      assert.are.same({
        'scripts/dzVents/Config_check.lua', 'scripts/dzVents/Device_Label_Scene_Phase.lua',
        'scripts/dzVents/Health_check_dzVents.lua', 'scripts/dzVents/Scene_4_Nuit_2.lua',
        'scripts/dzVents/global_data.lua',
      }, names)
    end)

    it('le Total est la somme des fichiers (Hits et Missed)', function()
      local hits, missed = 0, 0
      for _, file in ipairs(model.report.files) do
        hits, missed = hits + file.hits, missed + file.missed
      end
      assert.are.equal(model.report.total.hits, hits)
      assert.are.equal(model.report.total.missed, missed)
    end)

    it('rend le tableau cible avec une ligne par fichier et la ligne Total du rapport', function()
      local markdown = summary.renderMarkdown(model)
      assert.is_truthy(markdown:find('### Couverture : dzVents (Lua) ![dzVents · lignes](', 1, true))
      assert.is_truthy(markdown:find('| Fichier | Lignes couvertes | Manquées | Couverture | Statut |\n'
        .. '|---|---:|---:|---:|:---:|\n', 1, true))
      assert.are.equal('| `scripts/dzVents/Config_check.lua` | 93 | 2 | 97.89 % | 🟢 |',
        rowOf(markdown, 'Config_check'))
      assert.are.equal('| `scripts/dzVents/Health_check_dzVents.lua` | 50 | 50 | 50.00 % | 🟡 |',
        rowOf(markdown, 'Health_check'))
      assert.are.equal('| `scripts/dzVents/Scene_4_Nuit_2.lua` | 0 | 40 | 0.00 % | ⚪ |',
        rowOf(markdown, 'Scene_4'))
      assert.are.equal('| **Total** | **399** | **92** | **81.26 %** | 🟢 |', rowOf(markdown, '**Total**'))
      assert.is_truthy(markdown:find('Statut : 🟢 ≥ 80 % · 🟡 50–79.99 % · 🟠 >0–49.99 % · ⚪ 0 % (non testé)', 1, true))
      assert.is_truthy(markdown:find('(5 scripts au dénominateur)', 1, true))
      assert.is_truthy(markdown:find('ne s\'additionne pas', 1, true))
    end)

    it('affiche les tests réussis', function()
      local markdown = summary.renderMarkdown(model)
      assert.is_truthy(markdown:find('- Tests réussis : **3 / 3**', 1, true))
      assert.is_nil(markdown:find('en échec', 1, true))
      assert.is_nil(markdown:find('ignorés', 1, true))
    end)

    it('tolère les fins de ligne CRLF du rapport et du TAP (lecture par run)', function()
      local function crlfCopy(path)
        local target = os.tmpname()
        local file = assert(io.open(target, 'wb'))
        for _, line in ipairs(readLines(path)) do file:write(line, '\r\n') end
        file:close()
        return target
      end
      local reportCopy, tapCopy = crlfCopy(REPORT), crlfCopy(TAP_MIXED)
      local code, out = runCli({ tapCopy, reportCopy })
      os.remove(reportCopy)
      os.remove(tapCopy)
      assert.are.equal(0, code)
      assert.is_truthy(out:find('| **Total** | **399** | **92** | **81.26 %** | 🟢 |', 1, true))
      assert.is_truthy(out:find('- Tests réussis : **2 / 5**', 1, true))
      assert.is_nil(out:find('\r', 1, true), 'aucun retour chariot dans le Markdown')
    end)

    it('tolère un nom de fichier contenant des espaces', function()
      local report = summary.parseReport({
        'Summary', '---', '../scripts/dzVents/mon script.lua   3   1   75.00%', '---', 'Total   3   1   75.00%',
      })
      assert.are.equal('scripts/dzVents/mon script.lua', report.files[1].name)
      assert.are.equal(3, report.files[1].hits)
    end)
  end)

  describe('badge shields.io', function()
    it('encode le libellé, la valeur et la couleur dans l\'URL', function()
      assert.are.equal('https://img.shields.io/badge/dzVents%20%C2%B7%20lignes-56.55%20%25-yellow',
        summary.badgeUrl('dzVents · lignes', '56.55 %', 'yellow'))
    end)

    it('double les tirets et les soulignés, encode les caractères spéciaux', function()
      assert.are.equal('a--b__c', summary.encodeBadgePart('a-b_c'))
      assert.are.equal('%2F%3F%23%26%3D', summary.encodeBadgePart('/?#&='))
      assert.are.equal('100.00%20%25', summary.encodeBadgePart('100.00 %'))
    end)

    it('place le badge du Total (couleur du palier) dans le titre', function()
      local markdown = summary.renderMarkdown(loadModel(TAP_OK, REPORT))
      assert.is_truthy(markdown:find(
        '![dzVents · lignes](https://img.shields.io/badge/dzVents%20%C2%B7%20lignes-81.26%20%25-brightgreen)',
        1, true))
    end)

    it('n\'affiche pas de badge sans rapport', function()
      local markdown = summary.renderMarkdown({ report = nil, tapPath = 't', reportPath = 'r' })
      assert.is_nil(markdown:find('img.shields.io', 1, true))
    end)
  end)

  describe('rapport luacov absent ou invalide', function()
    it('parseReport renvoie nil sans lignes, sans section Summary ou sans Total', function()
      assert.is_nil(summary.parseReport(nil))
      assert.is_nil(summary.parseReport({ 'rien d\'utile', 'Total 1 1 50.00%' }))
      assert.is_nil(summary.parseReport({ 'Summary', '---', 'a.lua 1 1 50.00%' }))
      assert.is_nil(summary.parseReport({ 'Summary', '---', 'Total 1 1 50.00%' }))
    end)

    it('affiche un message explicite, sans erreur ni tableau', function()
      local markdown
      assert.has_no.errors(function()
        markdown = summary.renderMarkdown(loadModel(TAP_OK, MISSING))
      end)
      assert.is_truthy(markdown:find('rapport indisponible (`' .. MISSING .. '` absent, vide ou illisible)', 1, true))
      assert.is_nil(markdown:find('| Fichier |', 1, true))
      assert.is_nil(markdown:find('**Total**', 1, true))
    end)

    it('le CLI sort avec le code 0 (l\'échec des tests est porté par l\'étape busted)', function()
      local code, out, err = runCli({ MISSING, MISSING })
      assert.are.equal(0, code)
      assert.is_truthy(out:find('rapport indisponible', 1, true))
      assert.is_truthy(out:find('résultats indisponibles', 1, true))
      assert.are.equal('', err)
    end)
  end)

  describe('TAP busted', function()
    it('compte réussis, échecs et ignorés (SKIP / TODO)', function()
      local tap = summary.parseTap(readLines(TAP_MIXED))
      assert.are.equal(2, tap.passed)
      assert.are.equal(1, tap.failed)
      assert.are.equal(2, tap.skipped)
      assert.are.equal(5, tap.total)
      assert.are.same({ 'test en échec avec | pipe et `backtick` et <b>' }, tap.failures)
    end)

    it('rend les échecs et les ignorés, avec la description échappée', function()
      local markdown = summary.renderMarkdown(loadModel(TAP_MIXED, REPORT))
      assert.is_truthy(markdown:find('- Tests réussis : **2 / 5**', 1, true))
      assert.is_truthy(markdown:find('- Tests ignorés (skip/todo) : 2', 1, true))
      assert.is_truthy(markdown:find('- ❌ Tests en échec : **1**', 1, true))
      assert.is_truthy(markdown:find(
        '  - test en échec avec &#124; pipe et &#96;backtick&#96; et &lt;b&gt;', 1, true))
    end)

    it('limite la liste des échecs à 20 et indique le reste', function()
      local lines = {}
      for index = 1, 23 do lines[#lines + 1] = 'not ok ' .. index .. ' - échec ' .. index end
      local markdown = summary.renderMarkdown({ tap = summary.parseTap(lines), tapPath = 't', reportPath = 'r' })
      assert.is_truthy(markdown:find('- ❌ Tests en échec : **23**', 1, true))
      assert.is_truthy(markdown:find('  - échec 20', 1, true))
      assert.is_nil(markdown:find('  - échec 21', 1, true))
      assert.is_truthy(markdown:find('  - … 3 autre(s)', 1, true))
    end)

    it('renvoie nil pour un TAP absent ou sans résultat, et le résumé le signale', function()
      assert.is_nil(summary.parseTap(nil))
      assert.is_nil(summary.parseTap({}))
      assert.is_nil(summary.parseTap({ '1..0' }))
      local markdown = summary.renderMarkdown({ tap = nil, tapPath = MISSING, reportPath = 'r' })
      assert.is_truthy(markdown:find('résultats indisponibles (`' .. MISSING .. '` absent, vide ou illisible)',
        1, true))
    end)
  end)

  describe('noms de fichiers à caractères spéciaux', function()
    it('laisse un nom sûr en code Markdown', function()
      assert.are.equal('`scripts/dzVents/global_data.lua`', summary.formatName('scripts/dzVents/global_data.lua'))
    end)

    it('échappe le pipe (ne casse pas le tableau)', function()
      assert.are.equal('<code>a&#124;b.lua</code>', summary.formatName('a|b.lua'))
    end)

    it('échappe < > et &', function()
      assert.are.equal('<code>a&lt;b&gt;&amp;c.lua</code>', summary.formatName('a<b>&c.lua'))
    end)

    it('échappe le backtick (ne referme pas le code)', function()
      assert.are.equal('<code>a&#96;b.lua</code>', summary.formatName('a`b.lua'))
    end)

    it('échappe aussi les caractères Markdown quand le nom est rendu en <code>', function()
      assert.are.equal('<code>a&#42;b&#95;c&#91;d&#93;&#92;.lua</code>', summary.formatName('a*b_c[d]\\.lua'))
    end)

    it('remplace les retours à la ligne par une espace', function()
      assert.are.equal('`a b.lua`', summary.formatName('a\nb.lua'))
    end)

    it('aucune cellule du tableau ne contient de pipe parasite pour un nom avec |', function()
      local markdown = summary.renderMarkdown(loadModel(MISSING, REPORT_SPECIAL))
      local row = rowOf(markdown, 'pipe')
      assert.are.equal('| <code>scripts/dzVents/pipe&#124;name.lua</code> | 10 | 0 | 100.00 % | 🟢 |', row)
      -- 5 colonnes = 6 séparateurs « | » exactement
      local _, separators = row:gsub('|', '')
      assert.are.equal(6, separators)
      assert.are.equal('| <code>scripts/dzVents/lt&lt;gt&gt;name.lua</code> | 5 | 5 | 50.00 % | 🟡 |',
        rowOf(markdown, 'lt&lt;'))
      assert.are.equal('| <code>scripts/dzVents/back&#96;tick.lua</code> | 1 | 9 | 10.00 % | 🟠 |',
        rowOf(markdown, 'back&#96;'))
      -- un souligné seul ne justifie pas <code> : le nom reste en code Markdown
      assert.are.equal('| `scripts/dzVents/plain_name.lua` | 0 | 4 | 0.00 % | ⚪ |', rowOf(markdown, 'plain'))
      assert.is_nil(markdown:find('<name', 1, true), 'aucune balise brute issue d\'un nom de fichier')
    end)
  end)

  describe('JSON component-summary v1', function()
    local ENV = {
      GITHUB_SHA = 'abc123def456', GITHUB_REF = 'refs/heads/master', GITHUB_RUN_ID = '987654',
      GITHUB_SERVER_URL = 'https://github.com', GITHUB_REPOSITORY = 'vzwingma/domotique',
    }
    local function getenv(name) return ENV[name] end
    local function encode(model, env)
      return summary.encodeJson(summary.buildSummary(model, env or getenv, 1764590400))
    end

    it('produit un JSON valide avec toutes les clés du schéma v1, dans l\'ordre', function()
      local text = encode(loadModel(TAP_OK, REPORT))
      local decoded, _, problem = json.decode(text, 1, json.null)
      assert.is_nil(problem)
      assert.are.equal(1, decoded.schemaVersion)
      local previous = 0
      for _, key in ipairs({ 'schemaVersion', 'component', 'label', 'scope', 'tool', 'tests', 'coverage',
        'thresholds', 'files', 'git', 'run', 'generatedAt' }) do
        local position = text:find('\n  "' .. key .. '":', 1, true)
        assert.is_truthy(position, 'clé racine manquante : ' .. key)
        assert.is_true(position > previous, 'clé hors ordre : ' .. key)
        previous = position
      end
      assert.are.equal('dzvents', decoded.component)
      assert.are.equal('dzVents (Lua)', decoded.label)
      assert.are.equal('busted + luacov', decoded.tool)
    end)

    it('écrit les totaux et les fichiers comme des nombres', function()
      local decoded = json.decode(encode(loadModel(TAP_OK, REPORT)), 1, json.null)
      local lines = decoded.coverage.lines
      assert.are.same({ covered = 399, total = 491, pct = 81.26 }, lines)
      assert.are.equal('number', type(lines.covered))
      assert.are.equal(5, #decoded.files)
      assert.are.same({ path = 'scripts/dzVents/Config_check.lua', covered = 93, missed = 2, pct = 97.89 },
        decoded.files[1])
      assert.are.same({ passed = 3, failed = 0, skipped = 0, total = 3 }, decoded.tests)
    end)

    it('écrit un pourcentage à 2 décimales (100 → 100.00, 0 → 0.00)', function()
      local text = encode(loadModel(TAP_OK, REPORT))
      assert.is_truthy(text:find('"pct": 100.00', 1, true))
      assert.is_truthy(text:find('"pct": 0.00', 1, true))
    end)

    it('écrit null pour branches, functions, statements et thresholds (dzVents : lignes seulement)', function()
      local text = encode(loadModel(TAP_OK, REPORT))
      assert.is_truthy(text:find('"branches": null', 1, true))
      assert.is_truthy(text:find('"functions": null', 1, true))
      assert.is_truthy(text:find('"statements": null', 1, true))
      assert.is_truthy(text:find('"thresholds": null', 1, true))
      local decoded = json.decode(text, 1, json.null)
      assert.are.equal(json.null, decoded.thresholds)
      assert.are.equal(json.null, decoded.coverage.branches)
    end)

    it('renseigne git et run depuis l\'environnement GitHub', function()
      local decoded = json.decode(encode(loadModel(TAP_OK, REPORT)), 1, json.null)
      assert.are.same({ sha = 'abc123def456', ref = 'refs/heads/master' }, decoded.git)
      -- l'identifiant du run est une chaîne (convention du schéma)
      assert.are.same({ id = '987654', url = 'https://github.com/vzwingma/domotique/actions/runs/987654' },
        decoded.run)
    end)

    it('écrit null pour git et run hors CI (variables absentes ou vides)', function()
      local text = encode(loadModel(TAP_OK, REPORT), function(name)
        if name == 'GITHUB_SHA' then return '' end
        return nil
      end)
      local decoded = json.decode(text, 1, json.null)
      assert.are.equal(json.null, decoded.git.sha)
      assert.are.equal(json.null, decoded.git.ref)
      assert.are.equal(json.null, decoded.run.id)
      assert.are.equal(json.null, decoded.run.url)
    end)

    it('n\'écrit pas d\'URL de run si le dépôt ou le serveur manque', function()
      local text = encode(loadModel(TAP_OK, REPORT), function(name)
        if name == 'GITHUB_RUN_ID' then return '42' end
        return nil
      end)
      local decoded = json.decode(text, 1, json.null)
      assert.are.equal('42', decoded.run.id)
      assert.are.equal(json.null, decoded.run.url)
    end)

    it('horodate en ISO 8601 UTC', function()
      assert.are.equal('2025-12-01T12:00:00Z',
        json.decode(encode(loadModel(TAP_OK, REPORT)), 1, json.null).generatedAt)
    end)

    it('tests = null sans TAP ; coverage.lines = null et files = [] sans rapport', function()
      local text = encode(loadModel(MISSING, MISSING))
      local decoded, _, problem = json.decode(text, 1, json.null)
      assert.is_nil(problem)
      assert.are.equal(json.null, decoded.tests)
      assert.are.equal(json.null, decoded.coverage.lines)
      assert.are.same({}, decoded.files)
      assert.is_truthy(text:find('"files": []', 1, true))
    end)

    it('échappe les chaînes : guillemet, antislash, tabulation, contrôle, nom avec |', function()
      local model = {
        report = summary.parseReport({
          'Summary', '---', '../scripts/dzVents/a"b\\c\td|e.lua   2   0   100.00%', '---',
          'Total   2   0   100.00%',
        }),
      }
      local text = encode(model)
      assert.is_truthy(text:find('"path": "scripts/dzVents/a\\"b\\\\c\\td|e.lua"', 1, true))
      local decoded, _, problem = json.decode(text, 1, json.null)
      assert.is_nil(problem)
      assert.are.equal('scripts/dzVents/a"b\\c\td|e.lua', decoded.files[1].path)
    end)

    it('jsonString échappe les caractères de contrôle en \\u00XX et garde l\'UTF-8', function()
      assert.are.equal('"a\\u0001b"', summary.jsonString('a\1b'))
      assert.are.equal('"\\n\\r\\b\\f"', summary.jsonString('\n\r\b\f'))
      assert.are.equal('"dzVents · é"', summary.jsonString('dzVents · é'))
    end)

    it('encodeJson : valeurs scalaires, tableaux et objets vides', function()
      assert.are.equal('null', summary.encodeJson(nil))
      assert.are.equal('true', summary.encodeJson(true))
      assert.are.equal('12', summary.encodeJson(12))
      assert.are.equal('1.50', summary.encodeJson(1.5))
      assert.are.equal('[]', summary.encodeJson({}))
      assert.are.equal('{}', summary.encodeJson(summary.jsonObject({})))
      assert.are.equal('{\n  "a": 1,\n  "b": [\n    "x"\n  ]\n}',
        summary.encodeJson(summary.jsonObject({ { 'a', 1 }, { 'b', { 'x' } } })))
    end)
  end)

  describe('analyse des arguments et CLI (run)', function()
    it('utilise les chemins par défaut sans argument', function()
      assert.are.same({ tapPath = 'coverage/tap.txt', reportPath = 'coverage/luacov.report.out' },
        summary.parseArgs({}))
    end)

    it('lit les chemins positionnels et --json', function()
      local options = summary.parseArgs({ 't.txt', '--json', 'out.json', 'r.out' })
      assert.are.same({ tapPath = 't.txt', reportPath = 'r.out', jsonPath = 'out.json' }, options)
    end)

    it('refuse --json sans chemin (erreur d\'usage, code 2)', function()
      local options, problem = summary.parseArgs({ '--json' })
      assert.is_nil(options)
      assert.is_truthy(problem:find('--json', 1, true))
      local code, out, err = runCli({ '--json' })
      assert.are.equal(2, code)
      assert.are.equal('', out)
      assert.is_truthy(err:find('chemin manquant', 1, true))
    end)

    it('écrit le Markdown puis le JSON demandé (fichier lisible, valide)', function()
      local target = os.tmpname()
      local code, out, err = runCli({ TAP_MIXED, REPORT, '--json', target }, function(name)
        if name == 'GITHUB_SHA' then return 'deadbeef' end
      end)
      local text = readAll(target)
      os.remove(target)
      assert.are.equal(0, code)
      assert.are.equal('', err)
      assert.is_truthy(out:find('| **Total** | **399** | **92** | **81.26 %** | 🟢 |', 1, true))
      local decoded, _, problem = json.decode(text, 1, json.null)
      assert.is_nil(problem)
      assert.are.equal('deadbeef', decoded.git.sha)
      assert.are.same({ passed = 2, failed = 1, skipped = 2, total = 5 }, decoded.tests)
      assert.are.equal(81.26, decoded.coverage.lines.pct)
    end)

    it('rapport absent avec --json : code 0 et JSON écrit avec coverage.lines = null', function()
      local target = os.tmpname()
      local code = runCli({ MISSING, MISSING, '--json', target })
      local decoded = json.decode(readAll(target), 1, json.null)
      os.remove(target)
      assert.are.equal(0, code)
      assert.are.equal(json.null, decoded.coverage.lines)
    end)

    it('JSON non inscriptible : message sur la sortie d\'erreur, code 0, Markdown écrit', function()
      local code, out, err = runCli({ TAP_OK, REPORT, '--json', FIXTURES .. 'dossier-inexistant/x.json' })
      assert.are.equal(0, code)
      assert.is_truthy(out:find('**Total**', 1, true))
      assert.is_truthy(err:find('JSON non écrit', 1, true))
    end)

    it('lit l\'environnement réel quand getenv n\'est pas injecté (os.getenv)', function()
      local target = os.tmpname()
      local out = {}
      local code = summary.run({ TAP_OK, REPORT, '--json', target }, { write = function(t) out[#out + 1] = t end })
      local decoded = json.decode(readAll(target), 1, json.null)
      os.remove(target)
      assert.are.equal(0, code)
      assert.are.equal(1, decoded.schemaVersion)
    end)
  end)
end)
