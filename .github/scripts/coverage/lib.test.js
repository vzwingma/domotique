'use strict';

// Tests de lib.js (briques communes : paliers, badge, échappement, tableaux). `node --test`, sans dépendance.

const test = require('node:test');
const assert = require('node:assert/strict');
const lib = require('./lib');

test.describe('statusOf : paliers aux bornes', () => {
  // 0 → ⚪ ; ]0 ; 50[ → 🟠 ; [50 ; 80[ → 🟡 ; ≥ 80 → 🟢
  const cases = [
    [0, '⚪'], [0.01, '🟠'], [1, '🟠'], [49.99, '🟠'], [50, '🟡'], [79.99, '🟡'], [80, '🟢'], [100, '🟢'],
  ];
  for (const [pct, status] of cases) {
    test(`${pct} % → ${status}`, () => {
      assert.equal(lib.statusOf(pct), status);
    });
  }

  test('taux non numérique (null, undefined, chaîne, NaN, Infinity) → null', () => {
    for (const value of [null, undefined, '80', NaN, Infinity]) {
      assert.equal(lib.statusOf(value), null, String(value));
    }
  });

  test('couleur de badge par palier ; gris par défaut si le taux est inconnu', () => {
    assert.equal(lib.colorOf(80), 'brightgreen');
    assert.equal(lib.colorOf(79.99), 'yellow');
    assert.equal(lib.colorOf(49.99), 'orange');
    assert.equal(lib.colorOf(0), 'lightgrey');
    assert.equal(lib.colorOf(null), 'lightgrey');
  });
});

test.describe('badge shields.io', () => {
  test('encode libellé, valeur et couleur (espace, ·, %)', () => {
    assert.equal(
      lib.badgeUrl('tydom-bridge · lignes', '95.45 %', 'brightgreen'),
      'https://img.shields.io/badge/tydom--bridge%20%C2%B7%20lignes-95.45%20%25-brightgreen',
    );
  });

  test('double les tirets et les soulignés, encode les caractères réservés', () => {
    assert.equal(lib.encodeBadgePart('a-b_c'), 'a--b__c');
    assert.equal(lib.encodeBadgePart('/?#&='), '%2F%3F%23%26%3D');
  });

  test('badgeMarkdown : libellé propre au composant, couleur du palier, alt sans caractères Markdown', () => {
    assert.equal(
      lib.badgeMarkdown('dzvents', 56.55),
      '![dzVents · lignes](https://img.shields.io/badge/dzVents%20%C2%B7%20lignes-56.55%20%25-yellow)',
    );
    assert.match(lib.badgeMarkdown('tydom-bridge', 95.45), /^!\[tydom-bridge · lignes\]\(.*-brightgreen\)$/);
    // composant inconnu : libellé générique ; alt sans crochets/parenthèses ni retour à la ligne ; l'URL ne peut
    // pas refermer le lien Markdown (tout caractère réservé est encodé en %XX)
    assert.match(lib.badgeMarkdown('x](http://evil)\n', 10), /^!\[[^[\]()\n]*· lignes\]\(https:\/\/img\.shields\.io\/badge\/[^)\s]*\)$/);
  });

  test('badgeMarkdown : chaîne vide si le taux est inconnu', () => {
    assert.equal(lib.badgeMarkdown('dzvents', null), '');
    assert.equal(lib.badgeMarkdown('dzvents', 'abc'), '');
  });
});

test.describe('échappement', () => {
  test('escapeText : & < > | ` et caractères Markdown en entités ; retours à la ligne en espace', () => {
    assert.equal(lib.escapeText('a|b`c<d>&e'), 'a&#124;b&#96;c&lt;d&gt;&amp;e');
    assert.equal(lib.escapeText('*_[x]~#!\\'), '&#42;&#95;&#91;x&#93;&#126;&#35;&#33;&#92;');
    assert.equal(lib.escapeText('a\r\nb\nc'), 'a b c');
    assert.equal(lib.escapeText(42), '42');
  });

  test('formatName : nom sûr en code Markdown', () => {
    assert.equal(lib.formatName('scripts/dzVents/global_data.lua'), '`scripts/dzVents/global_data.lua`');
  });

  test('formatName : | < ` & * → <code> avec entités (le tableau reste intact)', () => {
    assert.equal(lib.formatName('a|b.js'), '<code>a&#124;b.js</code>');
    assert.equal(lib.formatName('a<b>.js'), '<code>a&lt;b&gt;.js</code>');
    assert.equal(lib.formatName('a`b.js'), '<code>a&#96;b.js</code>');
    assert.equal(lib.formatName('a&b.js'), '<code>a&amp;b.js</code>');
    assert.equal(lib.formatName('a*b_c.js'), '<code>a&#42;b&#95;c.js</code>');
    assert.equal(lib.formatName('a\nb.js'), '`a b.js`');
  });
});

test.describe('tableaux', () => {
  test('renderFilesTable : une ligne par fichier + ligne Total (manquées déduites)', () => {
    const rows = lib.renderFilesTable(
      [{ path: 'app.js', covered: 117, missed: 3, pct: 97.5 }, { path: 'z.js', covered: 0, missed: 4, pct: 0 }],
      { covered: 117, total: 124, pct: 94.35 },
    );
    assert.deepEqual(rows, [
      '| Fichier | Lignes couvertes | Manquées | Couverture | Statut |',
      '|---|---:|---:|---:|:---:|',
      '| `app.js` | 117 | 3 | 97.50 % | 🟢 |',
      '| `z.js` | 0 | 4 | 0.00 % | ⚪ |',
      '| **Total** | **117** | **7** | **94.35 %** | 🟢 |',
    ]);
  });

  test('renderFilesTable : valeurs inconnues → « ? » et « — », sans exception ; sans lignes pas de Total', () => {
    const rows = lib.renderFilesTable([{ path: 'x.js', covered: null, missed: 'n/a', pct: null }], null);
    assert.equal(rows.at(-1), '| `x.js` | ? | ? | — | — |');
    assert.equal(rows.some((row) => row.includes('**Total**')), false);
    const total = lib.renderFilesTable([], { covered: null, total: null, pct: null });
    assert.equal(total.at(-1), '| **Total** | **?** | **?** | **—** | — |');
  });

  test('renderMetricsTable : seuil et marge positive', () => {
    const rows = lib.renderMetricsTable(
      { lines: { covered: 126, total: 132, pct: 95.45 } },
      { lines: 93 },
    );
    assert.deepEqual(rows, [
      '| Métrique | Couverture | Seuil | Marge |',
      '|---|---:|---:|---:|',
      '| Lignes | 95.45 % (126/132) | 93 % | +2.45 pt |',
    ]);
  });

  test('renderMetricsTable : marge négative marquée ❌ (signe moins typographique)', () => {
    const rows = lib.renderMetricsTable({ lines: { covered: 120, total: 132, pct: 90.91 } }, { lines: 93 });
    assert.equal(rows.at(-1), '| Lignes | 90.91 % (120/132) | 93 % | −2.09 pt ❌ |');
  });

  test('renderMetricsTable : marge nulle = positive ; sans seuil → « — » ; métriques nulles ignorées', () => {
    const exact = lib.renderMetricsTable({ lines: { covered: 93, total: 100, pct: 93 } }, { lines: 93 });
    assert.equal(exact.at(-1), '| Lignes | 93.00 % (93/100) | 93 % | +0.00 pt |');
    const noThreshold = lib.renderMetricsTable({ lines: { covered: 1, total: 2, pct: 50 }, branches: null }, null);
    assert.equal(noThreshold.length, 3);
    assert.equal(noThreshold.at(-1), '| Lignes | 50.00 % (1/2) | — | — |');
    assert.deepEqual(lib.renderMetricsTable({ lines: null }, null), []);
    assert.deepEqual(lib.renderMetricsTable(null, null), []);
  });

  test('renderTestsLine : réussis, ignorés, échecs ; indisponible si null', () => {
    assert.equal(lib.renderTestsLine({ passed: 3, failed: 0, skipped: 0, total: 3 }), '- Tests réussis : **3 / 3**');
    assert.equal(
      lib.renderTestsLine({ passed: 61, failed: 2, skipped: 1, total: 64 }),
      '- Tests réussis : **61 / 64**, ignorés : 1, ❌ en échec : **2**',
    );
    assert.equal(lib.renderTestsLine(null), '- Tests réussis : _résultats indisponibles_');
  });

  test('fmtPct : 2 décimales, « — » si inconnu', () => {
    assert.equal(lib.fmtPct(56.5499), '56.55 %');
    assert.equal(lib.fmtPct(undefined), '—');
  });
});

test.describe('renderComponent', () => {
  const dzvents = {
    component: 'dzvents', label: 'dzVents (Lua)', scope: 'domoticz/scripts/dzVents/',
    tests: { passed: 3, failed: 0, skipped: 0, total: 3 },
    coverage: { lines: { covered: 15, total: 25, pct: 60 }, branches: null, functions: null, statements: null },
    thresholds: null,
    files: [{ path: 'scripts/dzVents/a.lua', covered: 15, missed: 10, pct: 60 }],
  };

  test('composant sans seuil : badge, tableau, légende, pas de tableau de métriques', () => {
    const text = lib.renderComponent(dzvents).join('\n');
    assert.match(text, /^### Couverture : dzVents \(Lua\) !\[dzVents · lignes\]/);
    assert.match(text, /\| \*\*Total\*\* \| \*\*15\*\* \| \*\*10\*\* \| \*\*60\.00 %\*\* \| 🟡 \|/);
    assert.ok(text.includes(lib.LEGEND));
    assert.equal(text.includes('| Métrique |'), false);
    assert.match(text, /ne s'additionne pas à celle des autres composants\.$/);
  });

  test('niveau de titre paramétrable', () => {
    assert.match(lib.renderComponent(dzvents, 4)[0], /^#### Couverture/);
  });

  test('composant avec seuils : tableau des métriques ajouté', () => {
    const summary = {
      ...dzvents,
      coverage: { ...dzvents.coverage, branches: { covered: 1, total: 2, pct: 50 } },
      thresholds: { lines: 50, branches: 60 },
    };
    const text = lib.renderComponent(summary).join('\n');
    assert.ok(text.includes('| Métrique | Couverture | Seuil | Marge |'));
    assert.ok(text.includes('| Branches | 50.00 % (1/2) | 60 % | −10.00 pt ❌ |'));
  });

  test('rapport indisponible (lines null) : message, pas de tableau ni de badge', () => {
    const text = lib.renderComponent({ ...dzvents, coverage: { lines: null }, files: [], tests: null }).join('\n');
    assert.ok(text.includes('- Couverture : _rapport indisponible_'));
    assert.ok(text.includes('- Tests réussis : _résultats indisponibles_'));
    assert.equal(text.includes('![') || text.includes('/badge/'), false, 'aucun badge attendu');
    assert.equal(text.includes('| Fichier |'), false);
  });

  test('libellé, périmètre et noms de fichiers non fiables sont échappés', () => {
    const text = lib.renderComponent({
      ...dzvents,
      label: '<img src=x onerror=alert(1)>',
      scope: '[lien](http://evil) | `x`',
      files: [{ path: '<script>|x.js', covered: 1, missed: 0, pct: 100 }],
    }).join('\n');
    assert.equal(text.includes('<img'), false, 'libellé brut');
    assert.equal(text.includes('<script>'), false, 'nom de fichier brut');
    assert.ok(text.includes('&lt;img src=x onerror=alert(1)&gt;'));
    assert.ok(text.includes('&#91;lien&#93;(http://evil) &#124; &#96;x&#96;'));
    assert.ok(text.includes('<code>&lt;script&gt;&#124;x.js</code>'));
  });

  test('périmètre absent → « non précisé » ; libellé absent → identifiant du composant', () => {
    const text = lib.renderComponent({ ...dzvents, label: undefined, scope: undefined }).join('\n');
    assert.match(text, /^### Couverture : dzvents/);
    assert.ok(text.includes('Périmètre : non précisé.'));
  });

  test('files absent (non tableau) toléré : seul le Total est rendu', () => {
    const text = lib.renderComponent({ ...dzvents, files: undefined }).join('\n');
    assert.ok(text.includes('| **Total** |'));
  });
});
