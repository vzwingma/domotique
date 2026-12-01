'use strict';

module.exports = {
    testEnvironment: 'node',
    setupFiles: ['./tests/setup.js'],
    // Le mock tydom-client ne se propage pas aux workers Jest isolés, et les
    // open handles (morgan-body, listeners SIGINT/SIGTERM) font bloquer Jest
    // indéfiniment en mode multi-workers. On désactive les workers via le
    // flag --runInBand passé dans le script npm test.

    // Couverture (activée par `npm run test:coverage` uniquement) : périmètre
    // limité à app.js, seuils bloquants à cliquet (mesure arrondie à l'entier
    // inférieur − 2 points, relevés à chaque lot, ADR 010), sans rapport HTML.
    collectCoverageFrom: ['app.js'],
    coverageDirectory: 'coverage',
    coverageReporters: ['text-summary', 'lcovonly', 'json-summary'],
    coverageThreshold: {
        global: { lines: 93, statements: 93, branches: 93, functions: 84 },
    },
};
