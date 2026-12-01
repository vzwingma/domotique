'use strict';

// Briques communes de rendu des résumés de couverture (paliers, badge shields.io, échappement
// Markdown, tableaux). Utilisées par tydom-summary.js et dashboard.js. Aucune dépendance.

const LEGEND = 'Statut : 🟢 ≥ 80 % · 🟡 50–79.99 % · 🟠 >0–49.99 % · ⚪ 0 % (non testé)';

const COLORS = { '🟢': 'brightgreen', '🟡': 'yellow', '🟠': 'orange', '⚪': 'lightgrey' };

const BADGE_LABELS = { dzvents: 'dzVents · lignes', 'tydom-bridge': 'tydom-bridge · lignes' };

const METRICS = [
  ['lines', 'Lignes'],
  ['branches', 'Branches'],
  ['functions', 'Fonctions'],
  ['statements', 'Instructions'],
];

const ENTITIES = {
  '&': '&amp;', '<': '&lt;', '>': '&gt;', '|': '&#124;', '`': '&#96;',
  '\\': '&#92;', '*': '&#42;', '_': '&#95;', '[': '&#91;', ']': '&#93;',
  '~': '&#126;', '#': '&#35;', '!': '&#33;',
};

const isNumber = (value) => typeof value === 'number' && Number.isFinite(value);

/** Palier d'un taux : 🟢 ≥ 80 · 🟡 50–79.99 · 🟠 >0–49.99 · ⚪ 0 ; null si le taux n'est pas un nombre. */
function statusOf(pct) {
  if (!isNumber(pct)) return null;
  if (pct >= 80) return '🟢';
  if (pct >= 50) return '🟡';
  if (pct > 0) return '🟠';
  return '⚪';
}

function colorOf(pct) {
  return COLORS[statusOf(pct)] || 'lightgrey';
}

/** Encode un libellé/une valeur de badge statique : '-' → '--', '_' → '__', le reste hors [A-Za-z0-9.~] en %XX. */
function encodeBadgePart(text) {
  const doubled = String(text).replace(/-/g, '--').replace(/_/g, '__');
  return Array.from(Buffer.from(doubled, 'utf8'))
    .map((byte) => {
      const char = String.fromCharCode(byte);
      return /[A-Za-z0-9.~\-_]/.test(char) ? char : '%' + byte.toString(16).toUpperCase().padStart(2, '0');
    })
    .join('');
}

function badgeUrl(label, value, color) {
  return 'https://img.shields.io/badge/' + [label, value, color].map(encodeBadgePart).join('-');
}

function fmtPct(pct) {
  return isNumber(pct) ? pct.toFixed(2) + ' %' : '—';
}

const fmtCount = (value) => (isNumber(value) ? String(value) : '?');

/** Texte libre → Markdown inerte (entités HTML pour & < > | ` et les caractères Markdown). */
function escapeText(text) {
  return String(text).replace(/[\r\n]+/g, ' ').replace(/[&<>|`\\*_[\]~#!]/g, (char) => ENTITIES[char]);
}

/** Nom de fichier pour une cellule de tableau : `nom` si sûr, sinon <code> avec entités. */
function formatName(name) {
  const clean = String(name).replace(/[\r\n]+/g, ' ');
  if (!/[&<>|`\\*]/.test(clean)) return '`' + clean + '`';
  return '<code>' + escapeText(clean) + '</code>';
}

/** Libellé et Markdown du badge « <composant> · lignes » ; chaîne vide si le taux est inconnu. */
function badgeMarkdown(component, pct) {
  if (!isNumber(pct)) return '';
  const label = BADGE_LABELS[component] || String(component).replace(/[\r\n]+/g, ' ') + ' · lignes';
  const alt = label.replace(/[[\]()<>]/g, '');
  return '![' + alt + '](' + badgeUrl(label, fmtPct(pct), colorOf(pct)) + ')';
}

/** Tableau « Fichier | Lignes couvertes | Manquées | Couverture | Statut » + ligne Total (Markdown, lignes). */
function renderFilesTable(files, lines) {
  const rows = ['| Fichier | Lignes couvertes | Manquées | Couverture | Statut |', '|---|---:|---:|---:|:---:|'];
  for (const file of files) {
    rows.push('| ' + formatName(file.path) + ' | ' + fmtCount(file.covered) + ' | ' + fmtCount(file.missed)
      + ' | ' + fmtPct(file.pct) + ' | ' + (statusOf(file.pct) || '—') + ' |');
  }
  if (lines) {
    const missed = isNumber(lines.total) && isNumber(lines.covered) ? lines.total - lines.covered : null;
    rows.push('| **Total** | **' + fmtCount(lines.covered) + '** | **' + fmtCount(missed) + '** | **'
      + fmtPct(lines.pct) + '** | ' + (statusOf(lines.pct) || '—') + ' |');
  }
  return rows;
}

/** Tableau des métriques (lignes, branches, fonctions, instructions) avec seuil et marge si disponibles. */
function renderMetricsTable(coverage, thresholds) {
  const rows = [];
  for (const [key, label] of METRICS) {
    const metric = coverage && coverage[key];
    if (!metric) continue;
    const threshold = thresholds && isNumber(thresholds[key]) ? thresholds[key] : null;
    let margin = '—';
    if (threshold !== null && isNumber(metric.pct)) {
      const delta = metric.pct - threshold;
      margin = (delta >= 0 ? '+' : '−') + Math.abs(delta).toFixed(2) + ' pt' + (delta < 0 ? ' ❌' : '');
    }
    rows.push('| ' + label + ' | ' + fmtPct(metric.pct) + ' (' + fmtCount(metric.covered) + '/'
      + fmtCount(metric.total) + ') | ' + (threshold !== null ? threshold + ' %' : '—') + ' | ' + margin + ' |');
  }
  if (!rows.length) return [];
  return ['| Métrique | Couverture | Seuil | Marge |', '|---|---:|---:|---:|', ...rows];
}

/** Résumé des tests : { passed, failed, skipped, total } | null → ligne Markdown. */
function renderTestsLine(tests) {
  if (!tests) return '- Tests réussis : _résultats indisponibles_';
  const parts = ['- Tests réussis : **' + fmtCount(tests.passed) + ' / ' + fmtCount(tests.total) + '**'];
  if (isNumber(tests.skipped) && tests.skipped > 0) parts.push(', ignorés : ' + tests.skipped);
  if (isNumber(tests.failed) && tests.failed > 0) parts.push(', ❌ en échec : **' + tests.failed + '**');
  return parts.join('');
}

/**
 * Section Markdown d'un composant à partir d'un `component-summary.json` v1.
 * `level` : niveau du titre (3 = `###`).
 */
function renderComponent(summary, level = 3) {
  const pct = summary.coverage && summary.coverage.lines ? summary.coverage.lines.pct : null;
  const badge = badgeMarkdown(summary.component, pct);
  const out = ['#'.repeat(level) + ' Couverture : ' + escapeText(summary.label || summary.component) + (badge ? ' ' + badge : ''), ''];
  out.push(renderTestsLine(summary.tests));

  if (summary.coverage && summary.coverage.lines) {
    out.push('', ...renderFilesTable(Array.isArray(summary.files) ? summary.files : [], summary.coverage.lines),
      '', LEGEND);
    const metrics = Object.values(summary.coverage).filter(Boolean).length > 1 || summary.thresholds;
    if (metrics) out.push('', ...renderMetricsTable(summary.coverage, summary.thresholds));
  } else {
    out.push('- Couverture : _rapport indisponible_');
  }
  out.push('', 'Périmètre : ' + escapeText(summary.scope || 'non précisé')
    + '. Cette couverture ne s\'additionne pas à celle des autres composants.');
  return out;
}

module.exports = {
  LEGEND,
  statusOf,
  colorOf,
  encodeBadgePart,
  badgeUrl,
  badgeMarkdown,
  fmtPct,
  escapeText,
  formatName,
  renderFilesTable,
  renderMetricsTable,
  renderTestsLine,
  renderComponent,
};
