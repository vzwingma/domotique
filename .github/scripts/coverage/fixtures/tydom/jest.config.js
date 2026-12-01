'use strict';

// Fixture : configuration Jest réduite (lue par tydom-summary.js : seuils + périmètre).
module.exports = {
  collectCoverageFrom: ['app.js'],
  coverageThreshold: {
    global: { branches: 93, functions: 84, lines: 93, statements: 93 },
  },
};
