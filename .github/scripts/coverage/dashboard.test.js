'use strict';

// Tests de dashboard.js (tableau de bord de couverture). `node --test`, sans dépendance ni réseau :
// `gh` est remplacé par une fonction injectée (`run`), les artefacts par des dossiers de fixtures ou temporaires.

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const dashboard = require('./dashboard');

const SCRIPT = path.join(__dirname, 'dashboard.js');
const FIXTURES = path.join(__dirname, 'fixtures', 'dashboard');
const NOW = new Date('2026-12-01T12:00:00Z');
const NOW_ISO = '2026-12-01T12:00:00Z';
const REPO = 'vzwingma/domotique';
const DAY = 24 * 60 * 60 * 1000;

const dzvents = dashboard.COMPONENTS.find((component) => component.key === 'dzvents');
const tydom = dashboard.COMPONENTS.find((component) => component.key === 'tydom-bridge');

const readFixture = (component) => fs.readFileSync(path.join(FIXTURES, component, 'component-summary.json'), 'utf8');
const ago = (ms) => new Date(NOW.getTime() - ms).toISOString();

const makeTmp = (t, prefix = 'dashboard-test-') => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), prefix));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  return dir;
};

// Capture la sortie d'erreur (messages de diagnostic de collectReference) sans polluer le rapport de tests.
const captureStderr = (t) => {
  const writes = [];
  t.mock.method(process.stderr, 'write', (chunk) => { writes.push(String(chunk)); return true; });
  return writes;
};

const runInfo = (databaseId, overrides = {}) => ({
  databaseId,
  headSha: 'abcdef1234567890abcdef1234567890abcdef12',
  conclusion: 'success',
  createdAt: ago(3 * 60 * 60 * 1000),
  url: `https://github.com/${REPO}/actions/runs/${databaseId}`,
  ...overrides,
});

/**
 * Faux `gh`. `workflows[<fichier>]` = { runs (tableau ou texte brut), listError, downloadError, artifact (contenu
 * du component-summary.json, null = artefact sans fichier) }. Enregistre les appels dans `calls`.
 */
const fakeGh = (workflows) => {
  const calls = [];
  const run = (args) => {
    calls.push(args);
    const workflow = args[args.indexOf('--workflow') + 1];
    const config = workflows[workflow] || {};
    if (args[1] === 'list') {
      if (config.listError) throw new Error(config.listError + '\nsecond line');
      return typeof config.runs === 'string' ? config.runs : JSON.stringify(config.runs ?? []);
    }
    // gh run download <id> --repo <repo> -n <artefact> -D <dossier> : retrouver le composant par l'artefact
    const artifact = args[args.indexOf('-n') + 1];
    const byArtifact = Object.values(workflows).find((item) => item.artifactName === artifact) || config;
    if (byArtifact.downloadError) throw new Error(byArtifact.downloadError);
    const target = args[args.indexOf('-D') + 1];
    fs.mkdirSync(target, { recursive: true });
    if (byArtifact.artifact !== null && byArtifact.artifact !== undefined) {
      fs.writeFileSync(path.join(target, 'component-summary.json'), byArtifact.artifact);
    }
    return '';
  };
  return { run, calls };
};

const bothWorkflows = (overrides = {}) => ({
  'build-domoticz.yml': {
    artifactName: 'dzvents-coverage', runs: [runInfo(42)], artifact: readFixture('dzvents'),
    ...(overrides.dzvents || {}),
  },
  'build-tydom.yml': {
    artifactName: 'tydom-bridge-coverage', runs: [runInfo(43)], artifact: readFixture('tydom-bridge'),
    ...(overrides.tydom || {}),
  },
});

const cleanEnv = () => {
  const env = { ...process.env };
  for (const key of ['GITHUB_STEP_SUMMARY', 'GITHUB_REPOSITORY', 'GITHUB_EVENT_NAME', 'GITHUB_HEAD_REF']) delete env[key];
  return env;
};

const globalSections = (markdown) => markdown.split('\n').filter((line) => line.startsWith('| **Total**'));

// ── Âge et dates ─────────────────────────────────────────────────────────────────────────────────

test.describe('ageInDays / formatAge / formatDate', () => {
  test('ageInDays : jours décimaux ; date invalide → null', () => {
    assert.equal(dashboard.ageInDays(ago(36 * 60 * 60 * 1000), NOW), 1.5);
    assert.equal(dashboard.ageInDays('pas une date', NOW), null);
  });

  const cases = [
    ['30 min', 30 * 60 * 1000, 'âge < 1 h'],
    ['5 h', 5 * 60 * 60 * 1000, 'âge 5 h'],
    ['47 h (< 2 j)', 47 * 60 * 60 * 1000, 'âge 47 h'],
    ['3 j', 3 * DAY, 'âge 3 j'],
    ['6 j 23 h', 7 * DAY - 60 * 60 * 1000, 'âge 6 j'],
    ['exactement 7 j (pas encore périmé)', 7 * DAY, 'âge 7 j'],
    ['7 j + 1 h (périmé)', 7 * DAY + 60 * 60 * 1000, 'âge 7 j ⚠️ données périmées (> 7 j)'],
    ['10 j (périmé)', 10 * DAY, 'âge 10 j ⚠️ données périmées (> 7 j)'],
  ];
  for (const [label, offset, expected] of cases) {
    test(`âge ${label}`, () => {
      assert.equal(dashboard.formatAge(ago(offset), NOW), expected);
    });
  }

  test('date dans le futur → 0 h ; date invalide → « âge inconnu »', () => {
    assert.equal(dashboard.formatAge(ago(-60 * 60 * 1000), NOW), 'âge 0 h');
    assert.equal(dashboard.formatAge('xx', NOW), 'âge inconnu');
  });

  test('formatDate : UTC à la minute ; invalide → « — »', () => {
    assert.equal(dashboard.formatDate('2026-12-01T09:05:59Z'), '2026-12-01 09:05 UTC');
    assert.equal(dashboard.formatDate('nope'), '—');
  });
});

// ── Validation du JSON v1 ────────────────────────────────────────────────────────────────────────

test.describe('validateSummary', () => {
  const valid = () => JSON.parse(readFixture('dzvents'));

  test('JSON v1 valide → null (y compris coverage.lines = null)', () => {
    assert.equal(dashboard.validateSummary(valid(), 'dzvents'), null);
    assert.equal(dashboard.validateSummary({ ...valid(), coverage: { lines: null }, tests: null, files: [] }, 'dzvents'), null);
  });

  const invalid = [
    ['null', () => null, /objet attendu/],
    ['tableau', () => [], /objet attendu/],
    ['chaîne', () => 'texte', /objet attendu/],
    ['schemaVersion inconnu', () => ({ ...valid(), schemaVersion: 2 }), /^schéma non supporté \(schemaVersion=2\)$/],
    ['schemaVersion absent', () => ({ ...valid(), schemaVersion: undefined }), /schemaVersion=undefined/],
    ['composant inattendu', () => ({ ...valid(), component: 'tydom-bridge' }), /composant inattendu/],
    ['coverage absent', () => ({ ...valid(), coverage: undefined }), /coverage absent/],
    ['coverage.lines de mauvais type', () => ({ ...valid(), coverage: { lines: 'x' } }), /coverage\.lines/],
    ['files non tableau', () => ({ ...valid(), files: {} }), /\(files\)/],
    ['files avec élément nul', () => ({ ...valid(), files: [null] }), /\(files\)/],
    ['tests de mauvais type', () => ({ ...valid(), tests: 'x' }), /\(tests\)/],
  ];
  for (const [label, make, pattern] of invalid) {
    test(`invalide : ${label}`, () => {
      assert.match(dashboard.validateSummary(make(), 'dzvents'), pattern);
    });
  }

  test('le motif d\'invalidité reprend la valeur échappée (donnée non fiable)', () => {
    assert.equal(
      dashboard.validateSummary({ ...valid(), schemaVersion: '<img>|x' }, 'dzvents'),
      'schéma non supporté (schemaVersion=&lt;img&gt;&#124;x)',
    );
  });
});

// ── Rendu ────────────────────────────────────────────────────────────────────────────────────────

test.describe('renderHeader / renderEntry', () => {
  const summaryOf = (component) => JSON.parse(readFixture(component));

  test('en-tête : référence, sha court, date, âge, conclusion, lien du run', () => {
    const header = dashboard.renderHeader({
      reference: 'master (dernier run push terminé)', run: runInfo(42, { createdAt: ago(3 * 60 * 60 * 1000) }),
      summary: summaryOf('dzvents'),
    }, NOW);
    assert.equal(
      header,
      '**master (dernier run push terminé)** · sha `abcdef1` · 2026-12-01 09:00 UTC, âge 3 h · conclusion ✅ success'
        + ` · [run #42](https://github.com/${REPO}/actions/runs/42)`,
    );
  });

  test('hors-ligne (sans run) : sha, date et lien repris du JSON du composant', () => {
    const header = dashboard.renderHeader({ reference: 'dossier local', run: null, summary: summaryOf('dzvents') }, NOW);
    assert.equal(
      header,
      '**dossier local** · sha `1234567` · 2026-12-01 10:00 UTC, âge 2 h'
        + ` · [run](https://github.com/${REPO}/actions/runs/111)`,
    );
  });

  test('conclusion inconnue échappée ; conclusions connues avec pictogramme', () => {
    const base = { reference: 'r', summary: {} };
    assert.match(dashboard.renderHeader({ ...base, run: { conclusion: 'failure' } }, NOW), /conclusion ❌ failure/);
    assert.match(dashboard.renderHeader({ ...base, run: { conclusion: 'cancelled' } }, NOW), /conclusion ⚪ cancelled/);
    assert.match(dashboard.renderHeader({ ...base, run: { conclusion: 'a|<b>' } }, NOW), /conclusion a&#124;&lt;b&gt;$/);
  });

  test('URL de run hors du motif https://github.com/<o>/<r>/actions/runs/<n> : lien omis', () => {
    const urls = [
      'javascript:alert(1)',
      'https://evil.example/o/r/actions/runs/1',
      `https://github.com/${REPO}/actions/runs/1) [x](http://evil`,
      `http://github.com/${REPO}/actions/runs/1`,
      42,
    ];
    for (const url of urls) {
      const header = dashboard.renderHeader({ reference: 'r', run: { url }, summary: {} }, NOW);
      assert.equal(header.includes('[run'), false, String(url));
      assert.equal(header.includes('evil'), false, String(url));
    }
  });

  test('référence et sha non fiables échappés', () => {
    const header = dashboard.renderHeader({
      reference: 'branche <x>|`y`', run: { headSha: '<b>abcdef0123' }, summary: {},
    }, NOW);
    assert.ok(header.includes('**branche &lt;x&gt;&#124;&#96;y&#96;**'));
    assert.ok(header.includes('sha `&lt;b&gt;abcd`'));
  });

  test('entrée disponible : section du composant (niveau ####), sans avertissement si run réussi', () => {
    const lines = dashboard.renderEntry({
      component: 'dzvents', reference: 'r', run: runInfo(42), summary: summaryOf('dzvents'),
    }, NOW).join('\n');
    assert.ok(lines.includes('#### Couverture : dzVents (Lua)'));
    assert.ok(lines.includes('| **Total** | **15** | **10** | **60.00 %** | 🟡 |'));
    assert.equal(lines.includes('Run non réussi'), false);
  });

  test('run en échec : conclusion ❌ visible et avertissement « chiffres incomplets »', () => {
    const lines = dashboard.renderEntry({
      component: 'dzvents', reference: 'r', run: runInfo(42, { conclusion: 'failure' }), summary: summaryOf('dzvents'),
    }, NOW).join('\n');
    assert.ok(lines.includes('conclusion ❌ failure'));
    assert.ok(lines.includes('> ⚠️ Run non réussi : les chiffres peuvent être incomplets.'));
  });

  test('entrée indisponible : message du motif, aucun tableau', () => {
    const lines = dashboard.renderEntry({ component: 'dzvents', reference: 'r', run: null, error: 'aucun run terminé trouvé' }, NOW);
    assert.equal(lines.at(-1), '> ⚠️ **indisponible** : aucun run terminé trouvé');
    assert.equal(lines.join('\n').includes('| Fichier |'), false);
  });

  test('résumé dont le rendu échoue → « rendu impossible », sans exception', () => {
    const summary = { get coverage() { throw new Error('boom'); } };
    const lines = dashboard.renderEntry({ component: 'dzvents', reference: 'r', run: null, summary }, NOW);
    assert.equal(lines.at(-1), '> ⚠️ **indisponible** : rendu impossible');
  });

  test('libellé et noms de fichiers non fiables : aucun HTML brut dans le rendu', () => {
    const hostile = {
      ...summaryOf('dzvents'),
      label: '<img src=x onerror=alert(1)>',
      files: [{ path: '<script>alert(1)</script>|x.lua', covered: 1, missed: 0, pct: 100 }],
    };
    const text = dashboard.renderEntry({ component: 'dzvents', reference: 'r', run: null, summary: hostile }, NOW).join('\n');
    assert.equal(text.includes('<img'), false);
    assert.equal(text.includes('<script>'), false);
  });
});

test.describe('renderDashboard : composants indépendants, aucun total global', () => {
  const entriesOf = () => dashboard.collectOffline(FIXTURES);

  test('deux composants : un titre et un tableau Total chacun, dans l\'ordre dzVents puis tydom-bridge', () => {
    const markdown = dashboard.renderDashboard(entriesOf(), NOW);
    assert.match(markdown, /^# Tableau de bord de couverture\n/);
    assert.ok(markdown.indexOf('## dzVents (Lua)') < markdown.indexOf('## tydom-bridge (Node.js)'));
    assert.deepEqual(globalSections(markdown), [
      '| **Total** | **15** | **10** | **60.00 %** | 🟡 |',
      '| **Total** | **126** | **6** | **95.45 %** | 🟢 |',
    ]);
    assert.ok(markdown.includes('| Lignes | 95.45 % (126/132) | 93 % | +2.45 pt |'));
    assert.ok(markdown.includes('| <code>scripts/dzVents/b&#124;c.lua</code> | 5 | 5 | 50.00 % | 🟡 |'));
    assert.ok(markdown.includes('_Généré le 2026-12-01 12:00 UTC._'));
  });

  test('aucun taux global : ni somme (15+126)/(25+132), ni moyenne, ni section « global »', () => {
    const markdown = dashboard.renderDashboard(entriesOf(), NOW);
    const sum = ((15 + 126) / (25 + 132) * 100).toFixed(2);
    const average = ((60 + 95.45) / 2).toFixed(2);
    assert.equal(markdown.includes(sum), false, `somme ${sum}`);
    assert.equal(markdown.includes(average), false, `moyenne ${average}`);
    assert.equal(markdown.includes('141'), false, 'somme des lignes couvertes');
    assert.equal(/^#+ .*global/im.test(markdown), false);
    assert.ok(markdown.includes('**Aucun taux global**'));
  });

  test('un composant indisponible : il est signalé, l\'autre est rendu normalement', () => {
    const entries = [
      { component: 'dzvents', reference: 'master', run: null, summary: JSON.parse(readFixture('dzvents')) },
      { component: 'tydom-bridge', reference: 'master', run: null, error: 'artefact `tydom-bridge-coverage` absent ou expiré' },
    ];
    const markdown = dashboard.renderDashboard(entries, NOW);
    assert.ok(markdown.includes('> ⚠️ **indisponible** : artefact `tydom-bridge-coverage` absent ou expiré'));
    assert.deepEqual(globalSections(markdown), ['| **Total** | **15** | **10** | **60.00 %** | 🟡 |']);
  });

  test('plusieurs références pour un composant (essai à blanc) : chacune sous le titre du composant', () => {
    const entries = [
      { component: 'dzvents', reference: 'master', run: null, error: 'aucun run terminé trouvé' },
      { component: 'dzvents', reference: 'essai à blanc', run: null, summary: JSON.parse(readFixture('dzvents')) },
    ];
    const markdown = dashboard.renderDashboard(entries, NOW);
    assert.ok(markdown.indexOf('**master**') < markdown.indexOf('**essai à blanc**'));
    assert.equal(markdown.match(/^## dzVents/gm).length, 1);
  });

  test('données périmées (> 7 j) : ⚠️ dans l\'en-tête ; pas d\'avertissement à 6 jours', () => {
    const entries = entriesOf(); // generatedAt 2026-12-01T10:00 / 10:05
    const stale = dashboard.renderDashboard(entries, new Date('2026-12-09T12:00:00Z'));
    assert.equal(stale.match(/⚠️ données périmées \(> 7 j\)/g).length, 2);
    const fresh = dashboard.renderDashboard(entries, new Date('2026-12-07T12:00:00Z'));
    assert.equal(fresh.includes('données périmées'), false);
    assert.ok(fresh.includes('âge 6 j'));
  });
});

test.describe('buildDashboardJson', () => {
  test('structure : composants, références, disponibilité ; aucune clé de total global', () => {
    const entries = [
      { component: 'dzvents', reference: 'master', run: runInfo(42), summary: JSON.parse(readFixture('dzvents')) },
      { component: 'tydom-bridge', reference: 'master', run: null, error: 'aucun run terminé trouvé' },
    ];
    const built = dashboard.buildDashboardJson(entries, NOW);
    assert.deepEqual(Object.keys(built), ['schemaVersion', 'generatedAt', 'components']);
    assert.equal(built.generatedAt, '2026-12-01T12:00:00.000Z');
    assert.deepEqual(built.components.map((item) => item.component), ['dzvents', 'tydom-bridge']);
    const [first, second] = built.components;
    assert.equal(first.workflow, 'build-domoticz.yml');
    assert.equal(first.artifact, 'dzvents-coverage');
    assert.equal(first.references[0].available, true);
    assert.equal(first.references[0].error, null);
    assert.equal(first.references[0].summary.coverage.lines.pct, 60);
    assert.equal(second.references[0].available, false);
    assert.equal(second.references[0].error, 'aucun run terminé trouvé');
    assert.equal(second.references[0].summary, null);
    assert.equal(second.references[0].run, null);
    // pas de clé de synthèse inter-composants (les « total » restent dans le résumé de chaque composant)
    assert.deepEqual(Object.keys(first), ['component', 'workflow', 'artifact', 'references']);
    assert.deepEqual(Object.keys(first.references[0]), ['reference', 'run', 'available', 'error', 'summary']);
  });
});

// ── Collecte hors-ligne ──────────────────────────────────────────────────────────────────────────

test.describe('collecte hors-ligne (readSummary / collectOffline)', () => {
  const offlineDir = (t, files) => {
    const dir = makeTmp(t);
    for (const [component, content] of Object.entries(files)) {
      fs.mkdirSync(path.join(dir, component), { recursive: true });
      if (content !== null) fs.writeFileSync(path.join(dir, component, 'component-summary.json'), content);
    }
    return dir;
  };

  test('deux composants valides', () => {
    const entries = dashboard.collectOffline(FIXTURES);
    assert.deepEqual(entries.map((entry) => [entry.component, entry.reference, Boolean(entry.summary)]), [
      ['dzvents', 'dossier local', true], ['tydom-bridge', 'dossier local', true],
    ]);
  });

  test('fichier absent → indisponible (run antérieur au format v1 ou artefact expiré)', (t) => {
    const dir = offlineDir(t, { dzvents: readFixture('dzvents'), 'tydom-bridge': null });
    const [first, second] = dashboard.collectOffline(dir);
    assert.ok(first.summary);
    assert.equal(second.summary, undefined);
    assert.match(second.error, /^`component-summary\.json` absent/);
  });

  test('dossier du composant inexistant → indisponible', (t) => {
    const dir = offlineDir(t, { dzvents: readFixture('dzvents') });
    assert.match(dashboard.collectOffline(dir)[1].error, /absent/);
  });

  test('JSON invalide, schemaVersion inconnu, composant inattendu → motifs distincts', (t) => {
    const unknownSchema = JSON.stringify({ ...JSON.parse(readFixture('dzvents')), schemaVersion: 2 });
    const wrongComponent = readFixture('tydom-bridge'); // placé dans le dossier dzvents
    const dirs = [
      offlineDir(t, { dzvents: '{ pas du json', 'tydom-bridge': readFixture('tydom-bridge') }),
      offlineDir(t, { dzvents: unknownSchema, 'tydom-bridge': readFixture('tydom-bridge') }),
      offlineDir(t, { dzvents: wrongComponent, 'tydom-bridge': readFixture('tydom-bridge') }),
    ];
    assert.equal(dashboard.collectOffline(dirs[0])[0].error, 'JSON illisible');
    assert.equal(dashboard.collectOffline(dirs[1])[0].error, 'schéma non supporté (schemaVersion=2)');
    assert.equal(dashboard.collectOffline(dirs[2])[0].error, 'composant inattendu dans le JSON');
    // l'autre composant n'est pas affecté
    assert.ok(dashboard.collectOffline(dirs[0])[1].summary);
  });

  test('JSON invalide dans le rendu : « indisponible » visible, pas d\'exception', (t) => {
    const dir = offlineDir(t, { dzvents: '[1, 2', 'tydom-bridge': readFixture('tydom-bridge') });
    const markdown = dashboard.renderDashboard(dashboard.collectOffline(dir), NOW);
    assert.ok(markdown.includes('> ⚠️ **indisponible** : JSON illisible'));
    assert.deepEqual(globalSections(markdown), ['| **Total** | **126** | **6** | **95.45 %** | 🟢 |']);
  });
});

// ── collectReference / collectOnline (gh injecté) ────────────────────────────────────────────────

test.describe('collectReference (run injectable)', () => {
  const collect = (t, workflows, overrides = {}) => {
    const workDir = makeTmp(t);
    const gh = fakeGh(workflows);
    const entry = dashboard.collectReference({
      repo: REPO, component: dzvents, branch: 'master', event: 'push', reference: 'master', workDir, run: gh.run,
      ...overrides,
    });
    return { entry, gh, workDir };
  };

  test('nominal : arguments exacts de gh (aucun shell), run et résumé renseignés', (t) => {
    captureStderr(t);
    const { entry, gh, workDir } = collect(t, bothWorkflows());
    assert.deepEqual(gh.calls[0], [
      'run', 'list', '--repo', REPO, '--workflow', 'build-domoticz.yml', '--branch=master', '--event', 'push',
      '--status', 'completed', '-L', '1', '--json', 'databaseId,headSha,conclusion,createdAt,url',
    ]);
    assert.deepEqual(gh.calls[1], [
      'run', 'download', '42', '--repo', REPO, '-n', 'dzvents-coverage', '-D', path.join(workDir, 'dzvents-42'),
    ]);
    assert.equal(entry.error, undefined);
    assert.equal(entry.summary.component, 'dzvents');
    assert.deepEqual(entry.run, {
      databaseId: 42, headSha: 'abcdef1234567890abcdef1234567890abcdef12', conclusion: 'success',
      createdAt: entry.run.createdAt, url: `https://github.com/${REPO}/actions/runs/42`,
    });
  });

  test('sans événement : pas d\'option --event', (t) => {
    const { gh } = collect(t, bothWorkflows(), { event: null });
    assert.equal(gh.calls[0].includes('--event'), false);
    assert.equal(gh.calls[0].includes('--branch=master'), true);
  });

  test('nom de branche hostile passé en un seul argument, jamais interprété', (t) => {
    const branch = 'feat/x; rm -rf / $(id) `id`';
    const { gh } = collect(t, bothWorkflows(), { branch });
    assert.equal(gh.calls[0][gh.calls[0].indexOf('--branch=' + branch)], '--branch=' + branch);
    assert.equal(gh.calls[0].filter((arg) => arg.includes('rm -rf')).length, 1);
  });

  test('run inexistant (liste vide) → « aucun run terminé trouvé », pas de téléchargement', (t) => {
    const { entry, gh } = collect(t, bothWorkflows({ dzvents: { runs: [] } }));
    assert.equal(entry.error, 'aucun run terminé trouvé');
    assert.equal(entry.run, null);
    assert.equal(gh.calls.length, 1);
  });

  test('réponse de liste qui n\'est pas un tableau (objet, null) → « aucun run terminé trouvé »', (t) => {
    for (const runs of ['{}', 'null']) {
      const { entry } = collect(t, bothWorkflows({ dzvents: { runs } }));
      assert.equal(entry.error, 'aucun run terminé trouvé', runs);
    }
  });

  test('gh run list en erreur → « liste des runs inaccessible » (première ligne du message en diagnostic)', (t) => {
    const stderr = captureStderr(t);
    const { entry, gh } = collect(t, bothWorkflows({ dzvents: { listError: 'HTTP 403 : rate limit' } }));
    assert.equal(entry.error, 'liste des runs inaccessible');
    assert.equal(entry.run, null);
    assert.equal(gh.calls.length, 1);
    assert.deepEqual(stderr, ['gh run list (build-domoticz.yml) : HTTP 403 : rate limit\n']);
  });

  test('réponse de liste non JSON → « liste des runs inaccessible »', (t) => {
    captureStderr(t);
    const { entry } = collect(t, bothWorkflows({ dzvents: { runs: 'pas du json' } }));
    assert.equal(entry.error, 'liste des runs inaccessible');
  });

  test('artefact absent ou expiré (téléchargement en échec) → indisponible, run conservé pour l\'en-tête', (t) => {
    const stderr = captureStderr(t);
    const { entry } = collect(t, bothWorkflows({ dzvents: { downloadError: 'no valid artifacts found to download' } }));
    assert.equal(entry.error, 'artefact `dzvents-coverage` absent ou expiré');
    assert.equal(entry.run.databaseId, 42);
    assert.equal(entry.summary, undefined);
    assert.deepEqual(stderr, ['gh run download (dzvents-coverage) : no valid artifacts found to download\n']);
  });

  test('artefact sans component-summary.json (run antérieur au format v1) → indisponible', (t) => {
    const { entry } = collect(t, bothWorkflows({ dzvents: { artifact: null } }));
    assert.match(entry.error, /^`component-summary\.json` absent/);
    assert.equal(entry.run.databaseId, 42);
  });

  test('artefact avec schemaVersion inconnu → indisponible avec le motif', (t) => {
    const artifact = JSON.stringify({ ...JSON.parse(readFixture('dzvents')), schemaVersion: 99 });
    const { entry } = collect(t, bothWorkflows({ dzvents: { artifact } }));
    assert.equal(entry.error, 'schéma non supporté (schemaVersion=99)');
  });

  test('run en échec : conclusion conservée, chiffres quand même lus', (t) => {
    const { entry } = collect(t, bothWorkflows({ dzvents: { runs: [runInfo(42, { conclusion: 'failure' })] } }));
    assert.equal(entry.run.conclusion, 'failure');
    assert.ok(entry.summary);
  });
});

test.describe('collectOnline', () => {
  test('une référence par composant ; la branche de la PR ajoute une référence par composant', (t) => {
    captureStderr(t);
    const gh = fakeGh(bothWorkflows());
    const workDir = makeTmp(t);
    const plain = dashboard.collectOnline({ repo: REPO, branch: 'master', alsoBranch: null, workDir, run: gh.run });
    assert.deepEqual(plain.map((entry) => [entry.component, entry.reference]), [
      ['dzvents', 'master (dernier run push terminé)'],
      ['tydom-bridge', 'master (dernier run push terminé)'],
    ]);
    const withPr = dashboard.collectOnline({ repo: REPO, branch: 'master', alsoBranch: 'docs/x', workDir, run: gh.run });
    assert.deepEqual(withPr.map((entry) => entry.reference), [
      'master (dernier run push terminé)', 'essai à blanc : branche docs/x (dernier run terminé)',
      'master (dernier run push terminé)', 'essai à blanc : branche docs/x (dernier run terminé)',
    ]);
    // la référence master filtre sur l'événement push, la branche de la PR non
    const listCalls = gh.calls.filter((args) => args[1] === 'list').slice(-4);
    assert.equal(listCalls[0].includes('--event'), true);
    assert.equal(listCalls[1].includes('--event'), false);
    assert.equal(listCalls[1].includes('--branch=docs/x'), true);
  });
});

// ── Arguments et main ────────────────────────────────────────────────────────────────────────────

test.describe('parseArgs', () => {
  test('valeurs par défaut (hors CI)', () => {
    assert.deepEqual(dashboard.parseArgs([], {}), {
      repo: null, branch: 'master', alsoBranch: null, artifactsDir: null, out: 'coverage-dashboard', now: null,
    });
  });

  test('dépôt depuis GITHUB_REPOSITORY ; branche de la PR seulement sur pull_request', () => {
    assert.equal(dashboard.parseArgs([], { GITHUB_REPOSITORY: REPO }).repo, REPO);
    const pr = { GITHUB_EVENT_NAME: 'pull_request', GITHUB_HEAD_REF: 'docs/plan-015' };
    assert.equal(dashboard.parseArgs([], pr).alsoBranch, 'docs/plan-015');
    assert.equal(dashboard.parseArgs([], { ...pr, GITHUB_EVENT_NAME: 'workflow_run' }).alsoBranch, null);
    assert.equal(dashboard.parseArgs([], { GITHUB_EVENT_NAME: 'pull_request' }).alsoBranch, null);
  });

  test('options explicites prioritaires', () => {
    const options = dashboard.parseArgs([
      '--repo', 'o/r', '--branch', 'main', '--also-branch', 'b', '--artifacts-dir', 'dir', '--out', 'o', '--now', NOW_ISO,
    ], { GITHUB_REPOSITORY: REPO });
    assert.deepEqual(options, {
      repo: 'o/r', branch: 'main', alsoBranch: 'b', artifactsDir: 'dir', out: 'o', now: NOW_ISO,
    });
  });

  test('option inconnue ou valeur manquante → erreur', () => {
    assert.throws(() => dashboard.parseArgs(['--bogus'], {}), /argument inconnu ou valeur manquante : --bogus/);
    assert.throws(() => dashboard.parseArgs(['--repo'], {}), /valeur manquante : --repo/);
  });
});

test.describe('main', () => {
  test('hors-ligne : écrit dashboard.md et dashboard.json, ajoute le Markdown à GITHUB_STEP_SUMMARY, code 0', (t) => {
    const out = path.join(makeTmp(t), 'sortie');
    const stepSummary = path.join(makeTmp(t), 'step.md');
    const code = dashboard.main(['--artifacts-dir', FIXTURES, '--now', NOW_ISO, '--out', out], { GITHUB_STEP_SUMMARY: stepSummary });
    assert.equal(code, 0);
    const markdown = fs.readFileSync(path.join(out, 'dashboard.md'), 'utf8');
    assert.equal(fs.readFileSync(stepSummary, 'utf8'), markdown);
    assert.deepEqual(globalSections(markdown).length, 2);
    const json = JSON.parse(fs.readFileSync(path.join(out, 'dashboard.json'), 'utf8'));
    assert.equal(json.generatedAt, '2026-12-01T12:00:00.000Z');
    assert.equal(json.components.every((item) => item.references[0].available), true);
  });

  test('en ligne (gh injecté) : deux composants, sha court, conclusion, lien ; dossier temporaire supprimé', (t) => {
    captureStderr(t);
    const out = path.join(makeTmp(t), 'sortie');
    const gh = fakeGh(bothWorkflows());
    const code = dashboard.main(['--now', NOW_ISO, '--out', out], { GITHUB_REPOSITORY: REPO, GITHUB_STEP_SUMMARY: path.join(makeTmp(t), 's.md') }, gh.run);
    assert.equal(code, 0);
    const markdown = fs.readFileSync(path.join(out, 'dashboard.md'), 'utf8');
    assert.ok(markdown.includes('sha `abcdef1` · 2026-12-01 09:00 UTC, âge 3 h · conclusion ✅ success'));
    assert.ok(markdown.includes(`[run #42](https://github.com/${REPO}/actions/runs/42)`));
    assert.ok(markdown.includes(`[run #43](https://github.com/${REPO}/actions/runs/43)`));
    assert.equal(globalSections(markdown).length, 2);
    const target = gh.calls.find((args) => args[1] === 'download');
    assert.equal(fs.existsSync(target[target.indexOf('-D') + 1]), false, 'dossier de téléchargement supprimé');
  });

  test('un composant sans run, l\'autre avec un run en échec et périmé : les deux cas sont visibles', (t) => {
    captureStderr(t);
    const out = path.join(makeTmp(t), 'sortie');
    const gh = fakeGh(bothWorkflows({
      dzvents: { runs: [] },
      tydom: { runs: [runInfo(43, { conclusion: 'failure', createdAt: ago(10 * DAY) })] },
    }));
    const code = dashboard.main(['--now', NOW_ISO, '--out', out], { GITHUB_REPOSITORY: REPO, GITHUB_STEP_SUMMARY: path.join(makeTmp(t), 's.md') }, gh.run);
    assert.equal(code, 0, 'un composant indisponible ne fait pas échouer le workflow');
    const markdown = fs.readFileSync(path.join(out, 'dashboard.md'), 'utf8');
    assert.ok(markdown.includes('> ⚠️ **indisponible** : aucun run terminé trouvé'));
    assert.ok(markdown.includes('conclusion ❌ failure'));
    assert.ok(markdown.includes('âge 10 j ⚠️ données périmées (> 7 j)'));
    assert.ok(markdown.includes('> ⚠️ Run non réussi'));
    assert.equal(globalSections(markdown).length, 1);
  });

  test('sur pull_request : la branche de la PR est ajoutée (essai à blanc)', (t) => {
    captureStderr(t);
    const out = path.join(makeTmp(t), 'sortie');
    const gh = fakeGh(bothWorkflows());
    const env = {
      GITHUB_REPOSITORY: REPO, GITHUB_EVENT_NAME: 'pull_request', GITHUB_HEAD_REF: 'docs/plan-015',
      GITHUB_STEP_SUMMARY: path.join(makeTmp(t), 's.md'),
    };
    assert.equal(dashboard.main(['--now', NOW_ISO, '--out', out], env, gh.run), 0);
    const markdown = fs.readFileSync(path.join(out, 'dashboard.md'), 'utf8');
    assert.equal(markdown.match(/essai à blanc : branche docs\/plan-015/g).length, 2);
    assert.equal(gh.calls.filter((args) => args[1] === 'list').length, 4);
  });

  test('dépôt inconnu sans --artifacts-dir → erreur explicite', () => {
    assert.throws(() => dashboard.main(['--out', os.tmpdir()], {}, () => ''), /dépôt inconnu/);
  });

  test('--now invalide → erreur explicite, rien d\'écrit', (t) => {
    const out = path.join(makeTmp(t), 'sortie');
    assert.throws(() => dashboard.main(['--now', 'hier', '--artifacts-dir', FIXTURES, '--out', out], {}), /--now : date invalide/);
    assert.equal(fs.existsSync(out), false);
  });
});

test.describe('CLI (processus réel)', () => {
  test('hors-ligne : Markdown sur la sortie standard, code 0, fichiers écrits', (t) => {
    const out = path.join(makeTmp(t), 'sortie');
    const result = spawnSync(process.execPath, [SCRIPT, '--artifacts-dir', FIXTURES, '--now', NOW_ISO, '--out', out], {
      encoding: 'utf8', env: cleanEnv(),
    });
    assert.equal(result.status, 0, result.stderr);
    assert.ok(result.stdout.startsWith('# Tableau de bord de couverture'));
    assert.equal(globalSections(result.stdout).length, 2);
    assert.ok(fs.existsSync(path.join(out, 'dashboard.md')));
    assert.ok(fs.existsSync(path.join(out, 'dashboard.json')));
  });

  test('dossier d\'artefacts vide : les deux composants « indisponibles », code 0', (t) => {
    const result = spawnSync(process.execPath, [
      SCRIPT, '--artifacts-dir', makeTmp(t), '--now', NOW_ISO, '--out', path.join(makeTmp(t), 'o'),
    ], { encoding: 'utf8', env: cleanEnv() });
    assert.equal(result.status, 0, result.stderr);
    assert.equal(result.stdout.match(/\*\*indisponible\*\*/g).length, 2);
  });

  test('erreurs d\'usage : code 2 et message préfixé sur la sortie d\'erreur', () => {
    const cases = [
      [['--now', 'hier', '--artifacts-dir', FIXTURES], /^dashboard\.js : --now : date invalide/],
      [['--bogus'], /^dashboard\.js : argument inconnu ou valeur manquante : --bogus/],
      [[], /^dashboard\.js : dépôt inconnu \(--repo ou GITHUB_REPOSITORY\)/],
    ];
    for (const [args, pattern] of cases) {
      const result = spawnSync(process.execPath, [SCRIPT, ...args], { encoding: 'utf8', env: cleanEnv() });
      assert.equal(result.status, 2, args.join(' '));
      assert.match(result.stderr, pattern);
    }
  });
});
