#!/usr/bin/env node
'use strict';

// Résumé « Couverture : tydom-bridge » (Markdown pour $GITHUB_STEP_SUMMARY) + component-summary.json v1.
//
// Usage (depuis la racine du dépôt) :
//   node .github/scripts/coverage/tydom-summary.js [--dir tydom-bridge] [--json <chemin>]
//   --dir   : dossier du composant (défaut : tydom-bridge) ; lit <dir>/coverage/coverage-summary.json,
//             <dir>/coverage/jest-results.json et <dir>/jest.config.js (coverageThreshold.global)
//   --json  : sortie JSON (défaut : <dir>/coverage/component-summary.json, dossier déjà uploadé en artefact)
//
// Un fichier absent ou illisible produit un message explicite et NE fait PAS échouer le script (code 0) :
// l'échec des tests ou des seuils est porté par l'étape Jest. Schéma v1 : voir dashboard.js.

const fs = require('fs');
const path = require('path');
const { renderComponent } = require('./lib');

const METRIC_KEYS = ['lines', 'branches', 'functions', 'statements'];

function readJson(file) {
  try {
    return JSON.parse(fs.readFileSync(file, 'utf8'));
  } catch (error) {
    return null;
  }
}

const isNumber = (value) => typeof value === 'number' && Number.isFinite(value);

/** Métrique Jest { total, covered, pct } → { covered, total, pct } ou null. */
function toMetric(metric) {
  if (!metric || !isNumber(metric.total) || !isNumber(metric.covered)) return null;
  return { covered: metric.covered, total: metric.total, pct: isNumber(metric.pct) ? metric.pct : null };
}

/** coverage-summary.json (Jest json-summary) → { coverage, files } ou null. Chemins relatifs à `baseDir`. */
function parseCoverageSummary(summary, baseDir) {
  if (!summary || typeof summary !== 'object' || !summary.total) return null;
  const coverage = {};
  for (const key of METRIC_KEYS) coverage[key] = toMetric(summary.total[key]);
  const files = [];
  for (const [file, metrics] of Object.entries(summary)) {
    if (file === 'total') continue;
    const lines = toMetric(metrics && metrics.lines);
    if (!lines) continue;
    const relative = path.isAbsolute(file) ? path.relative(baseDir, file) : file;
    files.push({
      path: relative.split(path.sep).join('/'),
      covered: lines.covered,
      missed: lines.total - lines.covered,
      pct: lines.pct,
    });
  }
  files.sort((a, b) => (a.path < b.path ? -1 : a.path > b.path ? 1 : 0));
  return { coverage, files };
}

/** jest-results.json (--json) → { passed, failed, skipped, total } ou null. */
function parseTests(results) {
  if (!results || !isNumber(results.numTotalTests)) return null;
  const count = (value) => (isNumber(value) ? value : 0);
  return {
    passed: count(results.numPassedTests),
    failed: count(results.numFailedTests),
    skipped: count(results.numPendingTests) + count(results.numTodoTests),
    total: results.numTotalTests,
  };
}

/** Seuils (coverageThreshold.global) et périmètre lus depuis jest.config.js ; null/valeur par défaut si illisible. */
function readJestConfig(configPath) {
  let config = null;
  try {
    config = require(path.resolve(configPath));
  } catch (error) {
    return { thresholds: null, collectCoverageFrom: null };
  }
  const global = config && config.coverageThreshold && config.coverageThreshold.global;
  let thresholds = null;
  if (global && typeof global === 'object') {
    thresholds = {};
    for (const key of METRIC_KEYS) thresholds[key] = isNumber(global[key]) ? global[key] : null;
  }
  const from = config && Array.isArray(config.collectCoverageFrom) ? config.collectCoverageFrom : null;
  return { thresholds, collectCoverageFrom: from };
}

function runInfo(env) {
  const { GITHUB_RUN_ID: id, GITHUB_SERVER_URL: server, GITHUB_REPOSITORY: repository } = env;
  return {
    id: id || null,
    url: id && server && repository ? server + '/' + repository + '/actions/runs/' + id : null,
  };
}

/** Construit le `component-summary.json` v1 de tydom-bridge. `now` injectable. */
function buildSummary({ dir = 'tydom-bridge', env = process.env, now = new Date() } = {}) {
  const coverageDir = path.join(dir, 'coverage');
  const parsed = parseCoverageSummary(readJson(path.join(coverageDir, 'coverage-summary.json')), dir);
  const { thresholds, collectCoverageFrom } = readJestConfig(path.join(dir, 'jest.config.js'));
  const scopeFiles = collectCoverageFrom || ['app.js'];
  return {
    schemaVersion: 1,
    component: 'tydom-bridge',
    label: 'tydom-bridge (Node.js)',
    scope: scopeFiles.map((file) => 'tydom-bridge/' + file).join(', ') + ' uniquement',
    tool: 'jest (istanbul)',
    tests: parseTests(readJson(path.join(coverageDir, 'jest-results.json'))),
    coverage: parsed
      ? parsed.coverage
      : { lines: null, branches: null, functions: null, statements: null },
    thresholds,
    files: parsed ? parsed.files : [],
    git: { sha: env.GITHUB_SHA || null, ref: env.GITHUB_REF || null },
    run: runInfo(env),
    generatedAt: now.toISOString(),
  };
}

function parseArgs(argv) {
  const options = { dir: 'tydom-bridge', json: null };
  for (let index = 0; index < argv.length; index++) {
    if (argv[index] === '--dir' && argv[index + 1]) options.dir = argv[++index];
    else if (argv[index] === '--json' && argv[index + 1]) options.json = argv[++index];
    else throw new Error('argument inconnu ou valeur manquante : ' + argv[index]);
  }
  return options;
}

function main(argv, env = process.env) {
  const options = parseArgs(argv);
  const summary = buildSummary({ dir: options.dir, env });
  const markdown = renderComponent(summary).join('\n') + '\n';
  if (env.GITHUB_STEP_SUMMARY) fs.appendFileSync(env.GITHUB_STEP_SUMMARY, markdown);
  else process.stdout.write(markdown);

  const jsonPath = options.json || path.join(options.dir, 'coverage', 'component-summary.json');
  try {
    fs.mkdirSync(path.dirname(jsonPath), { recursive: true });
    fs.writeFileSync(jsonPath, JSON.stringify(summary, null, 2) + '\n');
  } catch (error) {
    process.stderr.write('tydom-summary.js : JSON non écrit (' + error.message + ')\n');
  }
  return 0;
}

module.exports = { parseCoverageSummary, parseTests, readJestConfig, buildSummary, parseArgs, main };

if (require.main === module) {
  try {
    process.exitCode = main(process.argv.slice(2));
  } catch (error) {
    process.stderr.write('tydom-summary.js : ' + error.message + '\n');
    process.exitCode = 2;
  }
}
