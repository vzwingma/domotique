'use strict';

// Fixture : mêmes seuils que `tydom`, mais la couverture des lignes (90,91 %) est sous le seuil (93).
module.exports = {
  collectCoverageFrom: ['app.js'],
  coverageThreshold: {
    global: { branches: 93, functions: 84, lines: 93, statements: 93 },
  },
};
