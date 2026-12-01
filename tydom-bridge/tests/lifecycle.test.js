/**
 * Tests du cycle de vie de tydom-bridge/app.js (chargement du module et arrêt propre)
 *
 * Stratégie :
 *   - app.js exécute du code dès son chargement (TLS par défaut, validation de l'environnement,
 *     enregistrement des listeners SIGINT/SIGTERM). Chaque scénario charge donc une instance
 *     ISOLÉE du module via jest.isolateModules : l'instance partagée de app.test.js n'est
 *     jamais arrêtée et les scénarios restent indépendants.
 *   - tydom-client est mocké : aucune connexion réelle au boîtier Tydom. La factory est
 *     ré-exécutée pour chaque instance isolée (chaque chargement a son propre createClient).
 *   - process.exit est espionné : jamais d'arrêt réel du processus Jest. Pour le cas
 *     « variable manquante », l'espion lève une exception afin d'interrompre l'exécution du
 *     module, comme le ferait un vrai exit. Ces tests sont instrumentés (contrairement aux
 *     tests spawnSync de app.test.js).
 *   - Le handler d'arrêt n'est pas exporté : il est récupéré en comparant les listeners SIGTERM
 *     avant/après le chargement isolé.
 *   - afterEach restaure process.env, retire les listeners SIGINT/SIGTERM ajoutés, restaure
 *     les espions et les vrais timers.
 *
 * Non couvert volontairement : bootstrap `require.main === module` (non exécutable sous Jest).
 */
'use strict';

// Hissé par Jest. Chaque instance isolée obtient son propre createClient et ses propres clients.
jest.mock('tydom-client', () => ({
    createClient: jest.fn(() => ({
        connect: jest.fn().mockResolvedValue(undefined),
        close:   jest.fn(),
        get:     jest.fn(),
        put:     jest.fn(),
        post:    jest.fn(),
        on:      jest.fn(),
    })),
}));

const SIGNALS      = ['SIGINT', 'SIGTERM'];
const REQUIRED_ENV = ['MAC', 'PASSWD', 'AUTHAPI', 'PASSWDAPI'];

let envBackup;
let listenersBackup;
let exitSpy;
let errorSpy;

/**
 * Charge une instance isolée de app.js.
 * Retourne le module, le createClient mocké de CETTE instance et le handler d'arrêt
 * (listener SIGTERM ajouté par le chargement).
 */
function loadIsolatedApp() {
    const before = process.listeners('SIGTERM');
    let loaded;
    jest.isolateModules(() => {
        loaded = {
            mod:          require('../app'),
            createClient: require('tydom-client').createClient,
        };
    });
    const added = process.listeners('SIGTERM').filter(listener => !before.includes(listener));
    return { ...loaded, shutdown: added[0], addedSigterm: added };
}

beforeEach(() => {
    envBackup       = { ...process.env };
    listenersBackup = Object.fromEntries(SIGNALS.map(signal => [signal, process.listeners(signal)]));

    exitSpy  = jest.spyOn(process, 'exit').mockImplementation(() => undefined);
    errorSpy = jest.spyOn(console, 'error').mockImplementation(() => undefined);
    jest.spyOn(console, 'log').mockImplementation(() => undefined);
});

afterEach(() => {
    // process.env : retire les clés ajoutées puis restaure les valeurs d'origine
    for (const key of Object.keys(process.env)) {
        if (!(key in envBackup)) delete process.env[key];
    }
    Object.assign(process.env, envBackup);

    // Listeners de signaux : retire ceux ajoutés par les chargements isolés
    for (const signal of SIGNALS) {
        for (const listener of process.listeners(signal)) {
            if (!listenersBackup[signal].includes(listener)) {
                process.removeListener(signal, listener);
            }
        }
    }

    jest.clearAllTimers();
    jest.useRealTimers();
    jest.restoreAllMocks();
});

// ===========================================================================
// A. Chargement du module — TLS et configuration
// ===========================================================================
describe('A. Chargement du module — TLS et configuration', () => {
    test('NODE_TLS_REJECT_UNAUTHORIZED absent → défini à "0" par défaut', () => {
        delete process.env.NODE_TLS_REJECT_UNAUTHORIZED;

        loadIsolatedApp();

        expect(process.env.NODE_TLS_REJECT_UNAUTHORIZED).toBe('0');
        expect(exitSpy).not.toHaveBeenCalled();
    });

    test('NODE_TLS_REJECT_UNAUTHORIZED déjà défini → valeur conservée', () => {
        process.env.NODE_TLS_REJECT_UNAUTHORIZED = '1';

        loadIsolatedApp();

        expect(process.env.NODE_TLS_REJECT_UNAUTHORIZED).toBe('1');
    });

    test('HOST personnalisé → HOST transmis à createClient, module exporté', async () => {
        process.env.HOST = 'tydom.example.test';

        const { mod, createClient } = loadIsolatedApp();
        await mod.connectTydom();

        expect(createClient).toHaveBeenCalledWith({
            username: 'AA:BB:CC:DD:EE:FF',
            password: 'testpassword',
            hostname: 'tydom.example.test',
        });
        expect(mod.backendState.status).toBe('connected');
    });

    test('HOST absent → hôte par défaut mediation.tydom.com', async () => {
        delete process.env.HOST;

        const { mod, createClient } = loadIsolatedApp();
        await mod.connectTydom();

        expect(createClient).toHaveBeenCalledWith(
            expect.objectContaining({ hostname: 'mediation.tydom.com' })
        );
    });
});

// ===========================================================================
// B. Chargement du module — variables d'environnement requises
// ===========================================================================
describe('B. Variables d\'environnement requises manquantes', () => {
    beforeEach(() => {
        // Interrompt l'exécution du module comme le ferait un vrai process.exit
        exitSpy.mockImplementation(code => {
            throw new Error('process.exit(' + code + ')');
        });
    });

    test.each(REQUIRED_ENV)('%s manquante → [FATAL] puis process.exit(1)', variable => {
        process.env[variable] = '';

        expect(() => loadIsolatedApp()).toThrow('process.exit(1)');

        expect(errorSpy).toHaveBeenCalledWith(
            '[FATAL] Variables d\'environnement manquantes : ' + variable
        );
        expect(exitSpy).toHaveBeenCalledTimes(1);
        expect(exitSpy).toHaveBeenCalledWith(1);
    });

    test('plusieurs variables manquantes → toutes listées dans le message [FATAL]', () => {
        delete process.env.MAC;
        delete process.env.PASSWDAPI;

        expect(() => loadIsolatedApp()).toThrow('process.exit(1)');

        expect(errorSpy).toHaveBeenCalledWith(
            '[FATAL] Variables d\'environnement manquantes : MAC, PASSWDAPI'
        );
    });

    test('environnement incomplet → aucun listener de signal enregistré', () => {
        delete process.env.AUTHAPI;
        const sigtermBefore = process.listeners('SIGTERM').length;

        expect(() => loadIsolatedApp()).toThrow('process.exit(1)');

        expect(process.listeners('SIGTERM')).toHaveLength(sigtermBefore);
    });
});

// ===========================================================================
// C. Arrêt propre (shutdown via les listeners de signaux)
// ===========================================================================
describe('C. Arrêt propre (shutdown)', () => {
    test('le même handler est enregistré sur SIGINT et SIGTERM', () => {
        const sigintBefore = process.listeners('SIGINT');

        const { shutdown, addedSigterm } = loadIsolatedApp();
        const sigintAdded = process.listeners('SIGINT').filter(l => !sigintBefore.includes(l));

        expect(addedSigterm).toHaveLength(1);
        expect(sigintAdded).toEqual([shutdown]);
    });

    test('avec client connecté → état disconnected, client fermé puis libéré, exit(0) après 500 ms', async () => {
        const { mod, createClient, shutdown } = loadIsolatedApp();
        await mod.connectTydom();
        const client = createClient.mock.results[0].value;
        expect(mod.backendState.status).toBe('connected');
        jest.useFakeTimers();

        shutdown();

        expect(mod.backendState.status).toBe('disconnected');
        expect(mod.backendState.lastError).toBeNull();
        expect(client.close).toHaveBeenCalledTimes(1);

        // exit(0) différé de 500 ms pour laisser finir les requêtes en cours
        jest.advanceTimersByTime(499);
        expect(exitSpy).not.toHaveBeenCalled();
        jest.advanceTimersByTime(1);
        expect(exitSpy).toHaveBeenCalledTimes(1);
        expect(exitSpy).toHaveBeenCalledWith(0);

        // Le client a été remis à null : un second arrêt ne le ferme pas une deuxième fois
        shutdown();
        expect(client.close).toHaveBeenCalledTimes(1);
    });

    test('client.close() lève une exception → erreur journalisée, client libéré, exit(0) quand même', async () => {
        const closeError = new Error('close KO');
        const { mod, createClient, shutdown } = loadIsolatedApp();
        createClient.mockImplementationOnce(() => ({
            connect: jest.fn().mockResolvedValue(undefined),
            close:   jest.fn(() => { throw closeError; }),
        }));
        await mod.connectTydom();
        const client = createClient.mock.results[0].value;
        jest.useFakeTimers();

        expect(() => shutdown()).not.toThrow();

        expect(errorSpy).toHaveBeenCalledWith(
            '[bridge] Erreur lors de la fermeture du client :', closeError
        );
        expect(mod.backendState.status).toBe('disconnected');

        jest.advanceTimersByTime(500);
        expect(exitSpy).toHaveBeenCalledWith(0);

        // Client remis à null malgré l'erreur : pas de nouvelle tentative de fermeture
        shutdown();
        expect(client.close).toHaveBeenCalledTimes(1);
    });

    test('sans client (jamais connecté) → état disconnected, aucune erreur, exit(0) après 500 ms', () => {
        const { mod, createClient, shutdown } = loadIsolatedApp();
        jest.useFakeTimers();

        expect(() => shutdown()).not.toThrow();

        expect(createClient).not.toHaveBeenCalled();
        expect(mod.backendState.status).toBe('disconnected');
        expect(errorSpy).not.toHaveBeenCalled();

        jest.advanceTimersByTime(499);
        expect(exitSpy).not.toHaveBeenCalled();
        jest.advanceTimersByTime(1);
        expect(exitSpy).toHaveBeenCalledWith(0);
    });
});
