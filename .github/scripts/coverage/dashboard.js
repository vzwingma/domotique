#!/usr/bin/env node
'use strict';

/*
 * Tableau de bord de couverture (workflow coverage-dashboard.yml) : lit le `component-summary.json` du
 * dernier run `push` terminé sur master de chaque build, et affiche un tableau par composant.
 * Aucun taux global : chaque composant garde son périmètre et ses métriques.
 *
 * ── Schéma `component-summary.json` v1 ─────────────────────────────────────────────────────────────
 * Écrit à l'identique par `domoticz/tests/tools/coverage_summary.lua --json` (artefact `dzvents-coverage`)
 * et par `.github/scripts/coverage/tydom-summary.js` (artefact `tydom-bridge-coverage`) :
 *
 *   {
 *     "schemaVersion": 1,
 *     "component": "dzvents" | "tydom-bridge",
 *     "label": "dzVents (Lua)",                 // libellé affiché
 *     "scope": "domoticz/scripts/dzVents/ ...", // périmètre mesuré
 *     "tool": "busted + luacov" | "jest (istanbul)",
 *     "tests": { "passed": n, "failed": n, "skipped": n, "total": n } | null,
 *     "coverage": {                             // chaque entrée { covered, total, pct } | null ; pct sur 0–100
 *       "lines": ..., "branches": ..., "functions": ..., "statements": ...   // dzVents : lignes seulement
 *     },
 *     "thresholds": { "lines": n, "branches": n, "functions": n, "statements": n } | null,  // tydom : jest.config.js
 *     "files": [ { "path": "...", "covered": n, "missed": n, "pct": n } ],   // lignes, triés par chemin
 *     "git": { "sha": "..." | null, "ref": "..." | null },     // GITHUB_SHA / GITHUB_REF
 *     "run": { "id": "..." | null, "url": "..." | null },      // GITHUB_RUN_ID (chaîne) / URL du run
 *     "generatedAt": "2026-12-01T10:00:00Z"                    // ISO 8601 UTC
 *   }
 *
 * Le contenu des artefacts est une donnée NON FIABLE : il n'est lu que par JSON.parse ici, jamais
 * injecté dans `${{ }}` ni dans un shell ; les textes affichés passent par `escapeText`.
 *
 * Usage :
 *   node .github/scripts/coverage/dashboard.js [options]
 *     --repo <owner/repo>      dépôt (défaut : $GITHUB_REPOSITORY)
 *     --branch <nom>           branche de référence (défaut : master)
 *     --also-branch <nom>      en plus, dernier run terminé de cette branche (essai à blanc sur PR ;
 *                              défaut : $GITHUB_HEAD_REF si $GITHUB_EVENT_NAME = pull_request)
 *     --artifacts-dir <dossier> mode hors-ligne : lit <dossier>/<composant>/component-summary.json
 *     --out <dossier>          sortie dashboard.md + dashboard.json (défaut : coverage-dashboard)
 *     --now <ISO>              date de référence pour l'âge (tests)
 *   Le Markdown est aussi ajouté à $GITHUB_STEP_SUMMARY si défini. Artefact absent/expiré → ligne
 *   « indisponible », code de sortie 0.
 */

const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync } = require('child_process');
const { escapeText, renderComponent } = require('./lib');

const SUMMARY_FILE = 'component-summary.json';
const STALE_DAYS = 7;
const DAY_MS = 24 * 60 * 60 * 1000;

const COMPONENTS = [
  { key: 'dzvents', title: 'dzVents (Lua)', workflow: 'build-domoticz.yml', artifact: 'dzvents-coverage' },
  { key: 'tydom-bridge', title: 'tydom-bridge (Node.js)', workflow: 'build-tydom.yml', artifact: 'tydom-bridge-coverage' },
];

const CONCLUSIONS = {
  success: '✅ success',
  failure: '❌ failure',
  cancelled: '⚪ cancelled',
  skipped: '⚪ skipped',
  timed_out: '❌ timed_out',
};

// ── Fonctions pures ──────────────────────────────────────────────────────────────────────────────

/** Âge en jours (décimal) d'une date ISO à l'instant `now` ; null si la date est invalide. */
function ageInDays(isoDate, now) {
  const time = Date.parse(isoDate);
  if (Number.isNaN(time)) return null;
  return (now.getTime() - time) / DAY_MS;
}

/** « 3 h », « 5 j »… ; ⚠️ au-delà de 7 jours. */
function formatAge(isoDate, now) {
  const days = ageInDays(isoDate, now);
  if (days === null) return 'âge inconnu';
  let text;
  if (days < 0) text = '0 h';
  else if (days * 24 < 1) text = '< 1 h';
  else if (days < 2) text = Math.floor(days * 24) + ' h';
  else text = Math.floor(days) + ' j';
  return 'âge ' + text + (days > STALE_DAYS ? ' ⚠️ données périmées (> ' + STALE_DAYS + ' j)' : '');
}

function formatDate(isoDate) {
  const time = Date.parse(isoDate);
  if (Number.isNaN(time)) return '—';
  return new Date(time).toISOString().slice(0, 16).replace('T', ' ') + ' UTC';
}

/** Motif d'invalidité d'un objet `component-summary.json` v1 (null si valide). */
function validateSummary(summary, expectedComponent) {
  if (!summary || typeof summary !== 'object' || Array.isArray(summary)) return 'JSON invalide (objet attendu)';
  if (summary.schemaVersion !== 1) return 'schéma non supporté (schemaVersion=' + escapeText(String(summary.schemaVersion)) + ')';
  if (summary.component !== expectedComponent) return 'composant inattendu dans le JSON';
  if (!summary.coverage || typeof summary.coverage !== 'object') return 'JSON invalide (coverage absent)';
  if (summary.coverage.lines !== null && (typeof summary.coverage.lines !== 'object')) return 'JSON invalide (coverage.lines)';
  if (!Array.isArray(summary.files) || !summary.files.every((file) => file && typeof file === 'object')) {
    return 'JSON invalide (files)';
  }
  if (summary.tests !== null && (typeof summary.tests !== 'object')) return 'JSON invalide (tests)';
  return null;
}

/** Ligne d'en-tête d'une référence (sha court, date, conclusion, lien, âge). */
function renderHeader(entry, now) {
  const run = entry.run || {};
  const summary = entry.summary || {};
  const sha = run.headSha || (summary.git && summary.git.sha) || null;
  const date = run.createdAt || summary.generatedAt || null;
  const url = run.url || (summary.run && summary.run.url) || null;
  const parts = ['**' + escapeText(entry.reference) + '**'];
  if (sha) parts.push('sha `' + escapeText(String(sha).slice(0, 7)) + '`');
  if (date) parts.push(formatDate(date) + ', ' + formatAge(date, now));
  if (run.conclusion) parts.push('conclusion ' + (CONCLUSIONS[run.conclusion] || escapeText(run.conclusion)));
  if (typeof url === 'string' && /^https:\/\/github\.com\/[\w.-]+\/[\w.-]+\/actions\/runs\/\d+$/.test(url)) {
    parts.push('[run' + (run.databaseId ? ' #' + Number(run.databaseId) : '') + '](' + url + ')');
  }
  return parts.join(' · ');
}

/** Markdown d'une référence : en-tête + section du composant, ou « indisponible ». */
function renderEntry(entry, now) {
  const out = [renderHeader(entry, now), ''];
  if (entry.summary) {
    try {
      out.push(...renderComponent(entry.summary, 4));
      if (entry.run && entry.run.conclusion && entry.run.conclusion !== 'success') {
        out.push('', '> ⚠️ Run non réussi : les chiffres peuvent être incomplets.');
      }
      return out;
    } catch (error) {
      entry = { ...entry, error: 'rendu impossible' };
    }
  }
  out.push('> ⚠️ **indisponible** : ' + entry.error);
  return out;
}

/** Markdown complet du tableau de bord à partir des entrées collectées. Aucun total inter-composants. */
function renderDashboard(entries, now) {
  const out = [
    '# Tableau de bord de couverture',
    '',
    'Un tableau par composant, calculé sur son propre périmètre. **Aucun taux global** : les périmètres '
      + 'et les métriques diffèrent (ADR 012).',
  ];
  for (const component of COMPONENTS) {
    out.push('', '## ' + component.title);
    for (const entry of entries.filter((item) => item.component === component.key)) {
      out.push('', ...renderEntry(entry, now));
    }
  }
  out.push('', '_Généré le ' + formatDate(now.toISOString()) + '._');
  return out.join('\n') + '\n';
}

/** Objet `dashboard.json` (données collectées, sans calcul global). */
function buildDashboardJson(entries, now) {
  return {
    schemaVersion: 1,
    generatedAt: now.toISOString(),
    components: COMPONENTS.map((component) => ({
      component: component.key,
      workflow: component.workflow,
      artifact: component.artifact,
      references: entries
        .filter((entry) => entry.component === component.key)
        .map(({ reference, run, summary, error }) => ({
          reference, run: run || null, available: Boolean(summary), error: summary ? null : error, summary: summary || null,
        })),
    })),
  };
}

// ── Collecte (réseau via `gh`, ou dossier local) ─────────────────────────────────────────────────

function ghRunner(args) {
  return execFileSync('gh', args, {
    encoding: 'utf8',
    stdio: ['ignore', 'pipe', 'pipe'],
    timeout: 120000,
    env: process.env,
  });
}

/** Lit et valide `<dir>/component-summary.json` : { summary } ou { error }. */
function readSummary(dir, componentKey) {
  const file = path.join(dir, SUMMARY_FILE);
  let text;
  try {
    text = fs.readFileSync(file, 'utf8');
  } catch (error) {
    return { error: '`' + SUMMARY_FILE + '` absent (run antérieur au format v1 ou artefact expiré)' };
  }
  let summary;
  try {
    summary = JSON.parse(text);
  } catch (error) {
    return { error: 'JSON illisible' };
  }
  const problem = validateSummary(summary, componentKey);
  return problem ? { error: problem } : { summary };
}

/** Collecte hors-ligne : <artifactsDir>/<composant>/component-summary.json. */
function collectOffline(artifactsDir) {
  return COMPONENTS.map((component) => ({
    component: component.key,
    reference: 'dossier local',
    run: null,
    ...readSummary(path.join(artifactsDir, component.key), component.key),
  }));
}

/**
 * Dernier run terminé d'un workflow sur une branche (+ événement optionnel), puis téléchargement de l'artefact.
 * `run(args)` exécute `gh` (injectable). Toutes les valeurs passent en arguments (jamais par un shell).
 */
function collectReference({ repo, component, branch, event, reference, workDir, run = ghRunner }) {
  const entry = { component: component.key, reference, run: null };
  let latest;
  try {
    const args = ['run', 'list', '--repo', repo, '--workflow', component.workflow, '--branch=' + branch];
    if (event) args.push('--event', event);
    args.push('--status', 'completed', '-L', '1', '--json', 'databaseId,headSha,conclusion,createdAt,url');
    const runs = JSON.parse(run(args));
    latest = Array.isArray(runs) ? runs[0] : null;
  } catch (error) {
    process.stderr.write('gh run list (' + component.workflow + ') : ' + String(error.message).split('\n')[0] + '\n');
    return { ...entry, error: 'liste des runs inaccessible' };
  }
  if (!latest) return { ...entry, error: 'aucun run terminé trouvé' };
  entry.run = {
    databaseId: latest.databaseId,
    headSha: latest.headSha,
    conclusion: latest.conclusion,
    createdAt: latest.createdAt,
    url: latest.url,
  };

  const target = path.join(workDir, component.key + '-' + latest.databaseId);
  try {
    run(['run', 'download', String(latest.databaseId), '--repo', repo, '-n', component.artifact, '-D', target]);
  } catch (error) {
    process.stderr.write('gh run download (' + component.artifact + ') : ' + String(error.message).split('\n')[0] + '\n');
    return { ...entry, error: 'artefact `' + component.artifact + '` absent ou expiré' };
  }
  return { ...entry, ...readSummary(target, component.key) };
}

function collectOnline({ repo, branch, alsoBranch, workDir, run }) {
  const entries = [];
  for (const component of COMPONENTS) {
    entries.push(collectReference({
      repo, component, branch, event: 'push', workDir, run,
      reference: branch + ' (dernier run push terminé)',
    }));
    if (alsoBranch) {
      entries.push(collectReference({
        repo, component, branch: alsoBranch, event: null, workDir, run,
        reference: 'essai à blanc : branche ' + alsoBranch + ' (dernier run terminé)',
      }));
    }
  }
  return entries;
}

// ── CLI ──────────────────────────────────────────────────────────────────────────────────────────

const VALUE_OPTIONS = {
  '--repo': 'repo', '--branch': 'branch', '--also-branch': 'alsoBranch',
  '--artifacts-dir': 'artifactsDir', '--out': 'out', '--now': 'now',
};

function parseArgs(argv, env = process.env) {
  const options = {
    repo: env.GITHUB_REPOSITORY || null,
    branch: 'master',
    alsoBranch: env.GITHUB_EVENT_NAME === 'pull_request' && env.GITHUB_HEAD_REF ? env.GITHUB_HEAD_REF : null,
    artifactsDir: null,
    out: 'coverage-dashboard',
    now: null,
  };
  for (let index = 0; index < argv.length; index++) {
    const key = VALUE_OPTIONS[argv[index]];
    if (!key || index + 1 >= argv.length) throw new Error('argument inconnu ou valeur manquante : ' + argv[index]);
    options[key] = argv[++index];
  }
  return options;
}

function main(argv, env = process.env, run = ghRunner) {
  const options = parseArgs(argv, env);
  const now = options.now ? new Date(options.now) : new Date();
  if (Number.isNaN(now.getTime())) throw new Error('--now : date invalide');

  let entries;
  if (options.artifactsDir) {
    entries = collectOffline(options.artifactsDir);
  } else {
    if (!options.repo) throw new Error('dépôt inconnu (--repo ou GITHUB_REPOSITORY)');
    const workDir = fs.mkdtempSync(path.join(os.tmpdir(), 'coverage-dashboard-'));
    try {
      entries = collectOnline({ repo: options.repo, branch: options.branch, alsoBranch: options.alsoBranch, workDir, run });
    } finally {
      fs.rmSync(workDir, { recursive: true, force: true });
    }
  }

  const markdown = renderDashboard(entries, now);
  fs.mkdirSync(options.out, { recursive: true });
  fs.writeFileSync(path.join(options.out, 'dashboard.md'), markdown);
  fs.writeFileSync(path.join(options.out, 'dashboard.json'), JSON.stringify(buildDashboardJson(entries, now), null, 2) + '\n');
  if (env.GITHUB_STEP_SUMMARY) fs.appendFileSync(env.GITHUB_STEP_SUMMARY, markdown);
  else process.stdout.write(markdown);
  return 0;
}

module.exports = {
  COMPONENTS,
  ageInDays,
  formatAge,
  formatDate,
  validateSummary,
  renderHeader,
  renderEntry,
  renderDashboard,
  buildDashboardJson,
  readSummary,
  collectOffline,
  collectReference,
  collectOnline,
  parseArgs,
  main,
};

if (require.main === module) {
  try {
    process.exitCode = main(process.argv.slice(2));
  } catch (error) {
    process.stderr.write('dashboard.js : ' + error.message + '\n');
    process.exitCode = 2;
  }
}
