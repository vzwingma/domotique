'use strict';

module.exports = {
    testEnvironment: 'node',
    setupFiles: ['./tests/setup.js'],
    // Le mock tydom-client ne se propage pas aux workers Jest isolés, et les
    // open handles (morgan-body, listeners SIGINT/SIGTERM) font bloquer Jest
    // indéfiniment en mode multi-workers. On désactive les workers via le
    // flag --runInBand passé dans le script npm test.

    // Couverture (activée par `npm run test:coverage` uniquement) : périmètre
    // limité à app.js, sans seuil bloquant ni rapport HTML.
    collectCoverageFrom: ['app.js'],
    coverageDirectory: 'coverage',
    coverageReporters: ['text-summary', 'lcovonly', 'json-summary'],
};
