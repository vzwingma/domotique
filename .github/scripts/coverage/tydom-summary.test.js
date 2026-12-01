'use strict';

// Tests de tydom-summary.js (résumé « Couverture : tydom-bridge » + component-summary.json v1).
// `node --test`, sans dépendance ni réseau. Fixtures : fixtures/tydom (au-dessus des seuils),
// fixtures/tydom-below (lignes sous le seuil). Les chemins absolus sont fabriqués dans des dossiers temporaires.

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const summary = require('./tydom-summary');

const SCRIPT = path.join(__dirname, 'tydom-summary.js');
const FIXTURE = path.join(__dirname, 'fixtures', 'tydom');
const FIXTURE_BELOW = path.join(__dirname, 'fixtures', 'tydom-below');
const NOW = new Date('2026-12-01T12:00:00Z');
const GITHUB_ENV = {
  GITHUB_SHA: 'abc123def4567890', GITHUB_REF: 'refs/heads/master', GITHUB_RUN_ID: '555',
  GITHUB_SERVER_URL: 'https://github.com', GITHUB_REPOSITORY: 'vzwingma/domotique',
};

const makeTmp = (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tydom-summary-test-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  return dir;
};

const metric = (total, covered, pct) => ({ total, covered, skipped: 0, pct });
const totals = {
  lines: metric(10, 9, 90), statements: metric(10, 9, 90), functions: metric(2, 2, 100), branches: metric(0, 0, 100),
};

test.describe('parseCoverageSummary', () => {
  test('nominal : 4 métriques globales, fichiers relatifs triés par chemin, manquées = total − couvertes', () => {
    const raw = JSON.parse(fs.readFileSync(path.join(FIXTURE, 'coverage', 'coverage-summary.json'), 'utf8'));
    const parsed = summary.parseCoverageSummary(raw, FIXTURE);
    assert.deepEqual(parsed.coverage.lines, { covered: 126, total: 132, pct: 95.45 });
    assert.deepEqual(parsed.coverage.branches, { covered: 39, total: 41, pct: 95.12 });
    assert.deepEqual(parsed.coverage.functions, { covered: 25, total: 29, pct: 86.21 });
    assert.deepEqual(parsed.coverage.statements, { covered: 149, total: 157, pct: 94.9 });
    // le fichier de fixture liste lib/b.js avant app.js : le tri est fait par le script
    assert.deepEqual(parsed.files, [
      { path: 'app.js', covered: 117, missed: 3, pct: 97.5 },
      { path: 'lib/b.js', covered: 9, missed: 3, pct: 75 },
    ]);
  });

  test('la somme des fichiers égale le total des lignes (cohérence du tableau)', () => {
    const raw = JSON.parse(fs.readFileSync(path.join(FIXTURE, 'coverage', 'coverage-summary.json'), 'utf8'));
    const { coverage, files } = summary.parseCoverageSummary(raw, FIXTURE);
    assert.equal(files.reduce((sum, file) => sum + file.covered, 0), coverage.lines.covered);
    assert.equal(files.reduce((sum, file) => sum + file.covered + file.missed, 0), coverage.lines.total);
  });

  test('chemins absolus ramenés au relatif (séparateurs normalisés en /)', () => {
    const base = path.resolve('tydom-bridge-fake');
    const raw = {
      total: totals,
      [path.join(base, 'app.js')]: { lines: metric(10, 9, 90) },
      [path.join(base, 'src', 'deep', 'x.js')]: { lines: metric(4, 4, 100) },
    };
    const parsed = summary.parseCoverageSummary(raw, base);
    assert.deepEqual(parsed.files.map((file) => file.path), ['app.js', 'src/deep/x.js']);
  });

  test('chemin relatif conservé tel quel', () => {
    const parsed = summary.parseCoverageSummary({ total: totals, 'app.js': { lines: metric(10, 9, 90) } }, 'x');
    assert.equal(parsed.files[0].path, 'app.js');
  });

  test('entrée invalide (null, non-objet, sans total) → null', () => {
    assert.equal(summary.parseCoverageSummary(null, '.'), null);
    assert.equal(summary.parseCoverageSummary('texte', '.'), null);
    assert.equal(summary.parseCoverageSummary({}, '.'), null);
  });

  test('métrique incomplète → null ; fichier sans lignes ignoré ; pct non numérique → null', () => {
    const parsed = summary.parseCoverageSummary({
      total: { lines: metric(10, 9, 90), branches: { total: 'x' }, functions: null },
      'a.js': { lines: { total: 5, covered: 5, pct: 'Unknown' } },
      'b.js': { functions: metric(1, 1, 100) },
      'c.js': null,
    }, '.');
    assert.equal(parsed.coverage.branches, null);
    assert.equal(parsed.coverage.functions, null);
    assert.equal(parsed.coverage.statements, null);
    assert.deepEqual(parsed.files, [{ path: 'a.js', covered: 5, missed: 0, pct: null }]);
  });
});

test.describe('parseTests', () => {
  test('nominal : ignorés = pending + todo', () => {
    assert.deepEqual(
      summary.parseTests({ numTotalTests: 10, numPassedTests: 6, numFailedTests: 1, numPendingTests: 2, numTodoTests: 1 }),
      { passed: 6, failed: 1, skipped: 3, total: 10 },
    );
  });

  test('compteurs absents → 0 ; total absent ou entrée nulle → null', () => {
    assert.deepEqual(summary.parseTests({ numTotalTests: 3 }), { passed: 0, failed: 0, skipped: 0, total: 3 });
    assert.equal(summary.parseTests({}), null);
    assert.equal(summary.parseTests(null), null);
  });
});

test.describe('readJestConfig', () => {
  test('lit les seuils globaux et le périmètre', () => {
    const config = summary.readJestConfig(path.join(FIXTURE, 'jest.config.js'));
    assert.deepEqual(config.thresholds, { lines: 93, branches: 93, functions: 84, statements: 93 });
    assert.deepEqual(config.collectCoverageFrom, ['app.js']);
  });

  test('fichier absent → seuils et périmètre nuls', () => {
    assert.deepEqual(
      summary.readJestConfig(path.join(FIXTURE, 'inexistant.config.js')),
      { thresholds: null, collectCoverageFrom: null },
    );
  });

  test('configuration sans seuil → null ; seuil non numérique → null pour cette métrique', (t) => {
    const dir = makeTmp(t);
    const empty = path.join(dir, 'empty.config.js');
    fs.writeFileSync(empty, 'module.exports = {};');
    assert.deepEqual(summary.readJestConfig(empty), { thresholds: null, collectCoverageFrom: null });
    const partial = path.join(dir, 'partial.config.js');
    fs.writeFileSync(partial, "module.exports = { coverageThreshold: { global: { lines: 90, branches: '93' } } };");
    assert.deepEqual(summary.readJestConfig(partial).thresholds, {
      lines: 90, branches: null, functions: null, statements: null,
    });
  });
});

test.describe('buildSummary (component-summary.json v1)', () => {
  test('nominal : clés du schéma v1 dans l\'ordre, valeurs de la fixture', () => {
    const built = summary.buildSummary({ dir: FIXTURE, env: GITHUB_ENV, now: NOW });
    assert.deepEqual(Object.keys(built), [
      'schemaVersion', 'component', 'label', 'scope', 'tool', 'tests', 'coverage', 'thresholds', 'files',
      'git', 'run', 'generatedAt',
    ]);
    assert.equal(built.schemaVersion, 1);
    assert.equal(built.component, 'tydom-bridge');
    assert.equal(built.scope, 'tydom-bridge/app.js uniquement');
    assert.deepEqual(built.tests, { passed: 63, failed: 0, skipped: 1, total: 64 });
    assert.equal(built.coverage.lines.pct, 95.45);
    assert.deepEqual(built.thresholds, { lines: 93, branches: 93, functions: 84, statements: 93 });
    assert.deepEqual(built.git, { sha: 'abc123def4567890', ref: 'refs/heads/master' });
    assert.deepEqual(built.run, { id: '555', url: 'https://github.com/vzwingma/domotique/actions/runs/555' });
    assert.equal(built.generatedAt, '2026-12-01T12:00:00.000Z');
  });

  test('hors CI : git et run valent null ; URL absente si dépôt ou serveur manque', () => {
    const local = summary.buildSummary({ dir: FIXTURE, env: {}, now: NOW });
    assert.deepEqual(local.git, { sha: null, ref: null });
    assert.deepEqual(local.run, { id: null, url: null });
    const partial = summary.buildSummary({ dir: FIXTURE, env: { GITHUB_RUN_ID: '7' }, now: NOW });
    assert.deepEqual(partial.run, { id: '7', url: null });
  });

  test('dossier sans rapport : couverture nulle, fichiers vides, tests et seuils nuls, périmètre par défaut', (t) => {
    const built = summary.buildSummary({ dir: path.join(makeTmp(t), 'absent'), env: {}, now: NOW });
    assert.deepEqual(built.coverage, { lines: null, branches: null, functions: null, statements: null });
    assert.deepEqual(built.files, []);
    assert.equal(built.tests, null);
    assert.equal(built.thresholds, null);
    assert.equal(built.scope, 'tydom-bridge/app.js uniquement');
  });

  test('coverage-summary.json illisible (JSON invalide) traité comme absent', (t) => {
    const dir = makeTmp(t);
    fs.mkdirSync(path.join(dir, 'coverage'));
    fs.writeFileSync(path.join(dir, 'coverage', 'coverage-summary.json'), '{ pas du json');
    const built = summary.buildSummary({ dir, env: {}, now: NOW });
    assert.equal(built.coverage.lines, null);
    assert.deepEqual(built.files, []);
  });
});

test.describe('parseArgs', () => {
  test('valeurs par défaut', () => {
    assert.deepEqual(summary.parseArgs([]), { dir: 'tydom-bridge', json: null });
  });

  test('--dir et --json', () => {
    assert.deepEqual(summary.parseArgs(['--dir', 'd', '--json', 'out.json']), { dir: 'd', json: 'out.json' });
  });

  test('argument inconnu ou valeur manquante → erreur', () => {
    assert.throws(() => summary.parseArgs(['--inconnu']), /argument inconnu ou valeur manquante : --inconnu/);
    assert.throws(() => summary.parseArgs(['--dir']), /valeur manquante : --dir/);
    assert.throws(() => summary.parseArgs(['--json']), /valeur manquante : --json/);
  });
});

test.describe('main : rendu Markdown et JSON', () => {
  const runMain = (t, argv, extraEnv = {}) => {
    const tmp = makeTmp(t);
    const stepSummary = path.join(tmp, 'step-summary.md');
    const code = summary.main(argv, { GITHUB_STEP_SUMMARY: stepSummary, ...extraEnv });
    return {
      code, tmp,
      markdown: fs.existsSync(stepSummary) ? fs.readFileSync(stepSummary, 'utf8') : null,
    };
  };

  test('nominal : tableau par fichier, Total, badge, métriques avec seuil et marge positive', (t) => {
    const jsonPath = path.join(makeTmp(t), 'out', 'component-summary.json');
    const { code, markdown } = runMain(t, ['--dir', FIXTURE, '--json', jsonPath]);
    assert.equal(code, 0);
    assert.match(markdown, /^### Couverture : tydom-bridge \(Node\.js\) !\[tydom-bridge · lignes\]\(https:\/\/img\.shields\.io\/badge\/tydom--bridge%20%C2%B7%20lignes-95\.45%20%25-brightgreen\)/);
    assert.ok(markdown.includes('- Tests réussis : **63 / 64**, ignorés : 1'));
    assert.ok(markdown.includes('| `app.js` | 117 | 3 | 97.50 % | 🟢 |'));
    assert.ok(markdown.includes('| `lib/b.js` | 9 | 3 | 75.00 % | 🟡 |'));
    assert.ok(markdown.includes('| **Total** | **126** | **6** | **95.45 %** | 🟢 |'));
    assert.ok(markdown.includes('| Métrique | Couverture | Seuil | Marge |'));
    assert.ok(markdown.includes('| Lignes | 95.45 % (126/132) | 93 % | +2.45 pt |'));
    assert.ok(markdown.includes('| Branches | 95.12 % (39/41) | 93 % | +2.12 pt |'));
    assert.ok(markdown.includes('| Fonctions | 86.21 % (25/29) | 84 % | +2.21 pt |'));
    assert.ok(markdown.includes('| Instructions | 94.90 % (149/157) | 93 % | +1.90 pt |'));
    assert.equal(markdown.includes('❌'), false, 'aucune marge négative');
    assert.equal(/dzVents/.test(markdown), false, 'aucune mention de la couverture dzVents');
    // JSON v1 écrit (dossier parent créé) et valide
    const written = JSON.parse(fs.readFileSync(jsonPath, 'utf8'));
    assert.equal(written.schemaVersion, 1);
    assert.equal(written.coverage.lines.covered, 126);
  });

  test('marge négative : ❌ et signe moins ; le Total reste celui du fichier', (t) => {
    const { code, markdown } = runMain(t, ['--dir', FIXTURE_BELOW, '--json', path.join(makeTmp(t), 'c.json')]);
    assert.equal(code, 0);
    assert.ok(markdown.includes('| Lignes | 90.91 % (120/132) | 93 % | −2.09 pt ❌ |'), markdown);
    assert.ok(markdown.includes('| Branches | 95.12 % (39/41) | 93 % | +2.12 pt |'));
    assert.ok(markdown.includes('| **Total** | **120** | **12** | **90.91 %** | 🟢 |'));
  });

  test('JSON par défaut : <dir>/coverage/component-summary.json', (t) => {
    const dir = makeTmp(t);
    fs.cpSync(FIXTURE, dir, { recursive: true });
    const { code } = runMain(t, ['--dir', dir]);
    assert.equal(code, 0);
    assert.equal(JSON.parse(fs.readFileSync(path.join(dir, 'coverage', 'component-summary.json'), 'utf8')).component, 'tydom-bridge');
  });

  test('fichiers absents : message « indisponible », code 0, JSON écrit avec des null', (t) => {
    const dir = path.join(makeTmp(t), 'absent');
    const { code, markdown } = runMain(t, ['--dir', dir]);
    assert.equal(code, 0);
    assert.ok(markdown.includes('- Couverture : _rapport indisponible_'));
    assert.ok(markdown.includes('- Tests réussis : _résultats indisponibles_'));
    assert.equal(markdown.includes('| Fichier |'), false);
    const written = JSON.parse(fs.readFileSync(path.join(dir, 'coverage', 'component-summary.json'), 'utf8'));
    assert.equal(written.coverage.lines, null);
    assert.deepEqual(written.files, []);
  });

  test('noms de fichiers à caractères spéciaux échappés (chemins absolus relativisés)', (t) => {
    const dir = makeTmp(t);
    fs.mkdirSync(path.join(dir, 'coverage'));
    const raw = {
      total: totals,
      [path.join(dir, 'a|b.js')]: { lines: metric(5, 5, 100) },
      [path.join(dir, 'c<d>`e.js')]: { lines: metric(5, 4, 80) },
    };
    fs.writeFileSync(path.join(dir, 'coverage', 'coverage-summary.json'), JSON.stringify(raw));
    const { markdown } = runMain(t, ['--dir', dir]);
    assert.ok(markdown.includes('| <code>a&#124;b.js</code> | 5 | 0 | 100.00 % | 🟢 |'));
    assert.ok(markdown.includes('| <code>c&lt;d&gt;&#96;e.js</code> | 4 | 1 | 80.00 % | 🟢 |'));
    assert.equal(markdown.includes('c<d>'), false);
    assert.equal(markdown.includes(dir), false, 'aucun chemin absolu dans le tableau');
  });

  test('sans GITHUB_STEP_SUMMARY le Markdown va sur la sortie standard (CLI) et le code est 0', (t) => {
    const jsonPath = path.join(makeTmp(t), 'c.json');
    const env = { ...process.env };
    delete env.GITHUB_STEP_SUMMARY;
    const result = spawnSync(process.execPath, [SCRIPT, '--dir', FIXTURE, '--json', jsonPath], { encoding: 'utf8', env });
    assert.equal(result.status, 0, result.stderr);
    assert.ok(result.stdout.includes('| **Total** | **126** | **6** | **95.45 %** | 🟢 |'));
    assert.equal(result.stderr, '');
  });

  test('CLI : argument inconnu → code 2 et message sur la sortie d\'erreur', () => {
    const result = spawnSync(process.execPath, [SCRIPT, '--bogus'], { encoding: 'utf8' });
    assert.equal(result.status, 2);
    assert.match(result.stderr, /^tydom-summary\.js : argument inconnu ou valeur manquante : --bogus/);
    assert.equal(result.stdout, '');
  });

  test('JSON non inscriptible : avertissement sur la sortie d\'erreur, code 0, Markdown quand même produit', (t) => {
    const tmp = makeTmp(t);
    const blocker = path.join(tmp, 'fichier');
    fs.writeFileSync(blocker, 'x'); // un fichier à la place d'un dossier : mkdir échoue
    const env = { ...process.env };
    delete env.GITHUB_STEP_SUMMARY;
    const result = spawnSync(
      process.execPath, [SCRIPT, '--dir', FIXTURE, '--json', path.join(blocker, 'sous', 'c.json')],
      { encoding: 'utf8', env },
    );
    assert.equal(result.status, 0);
    assert.match(result.stderr, /tydom-summary\.js : JSON non écrit \(/);
    assert.ok(result.stdout.includes('**Total**'));
  });
});
