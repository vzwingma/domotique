# Phase 1 : Tests complémentaires et mesure

**Plan :** `docs/plans/013_couverture-seuils-tydom-bridge.plan.md`
**Responsable Agent :** 🟢 QALvin
**Date Début :** 2026-12-01
**Date Fin :** 2026-12-01
**Statut :** ✅ COMPLÉTÉE — validation 👤 en attente

---

## 📝 Tâches

### T1.1 - Tester `POST /reconnect`

**Statut :** ✅ DONE

**Fichiers créés / modifiés :** `tydom-bridge/tests/app.test.js` (section I, 5 tests).

**Résultats (preuves) :**
- Réponse `202 { resultat: 'Reconnexion en cours', status: 'connecting' }`, puis retour à `connected` (`await new Promise(setImmediate)`), `lastError` nul.
- L'ancien client (instance identifiable) est fermé une fois, `createClient` rappelé une fois, et le nouveau client est utilisé par `GET /info`.
- `createClient.mockReturnValueOnce(mockClient)` conserve la référence partagée ; un helper remet `mockClient` comme client interne après chaque test (la section H du fichier l'avait remplacé).
- Sans authentification : 401, aucune reconnexion.
- `close()` de l'ancien client qui lève : erreur journalisée (`[tydom] Erreur lors de la fermeture du client :`), reconnexion poursuivie (branche `catch` de `connectTydom`, non couverte avant).

### T1.2 - Tester le chargement du module

**Statut :** ✅ DONE

**Fichiers créés / modifiés :** `tydom-bridge/tests/lifecycle.test.js` (nouveau, sections A et B, 10 tests).

**Résultats (preuves) :**
- `NODE_TLS_REJECT_UNAUTHORIZED` absent → `'0'` ; défini à `'1'` → conservé.
- `HOST` personnalisé transmis à `createClient` ; `HOST` absent → `mediation.tydom.com` ; `PORT` n'est pas testé : il n'est lu que dans le bootstrap `require.main === module`, non observable sous Jest.
- `MAC`, `PASSWD`, `AUTHAPI`, `PASSWDAPI` manquantes : `[FATAL] Variables d'environnement manquantes : <var>` puis `process.exit(1)` (espion qui lève pour interrompre le module) ; plusieurs variables manquantes listées ; aucun listener de signal enregistré.
- Test instrumenté (contrairement aux `spawnSync` de la section A de `app.test.js`, conservés).
- `afterEach` : `process.env` restauré, listeners SIGINT/SIGTERM ajoutés retirés, `jest.restoreAllMocks()`, vrais timers.

### T1.3 - Tester l'arrêt propre

**Statut :** ✅ DONE

**Fichiers créés / modifiés :** `tydom-bridge/tests/lifecycle.test.js` (section C, 4 tests).

**Résultats (preuves) :**
- Handler récupéré par comparaison des listeners `SIGTERM` avant/après `jest.isolateModules` ; même handler enregistré sur `SIGINT`.
- Avec client : état `disconnected`, `close()` appelé une fois, `exit(0)` absent à 499 ms et présent à 500 ms (fake timers), client libéré (second arrêt sans nouvel appel à `close()`).
- `close()` qui lève : erreur journalisée (`[bridge] Erreur lors de la fermeture du client :`), pas d'exception, client libéré, `exit(0)` après 500 ms.
- Sans client : état `disconnected`, aucune erreur, `createClient` jamais appelé, `exit(0)` après 500 ms.
- L'instance partagée de `app.test.js` n'est jamais arrêtée (instances isolées, fichier de test distinct).

### T1.4 - Couvrir les branches d'erreur restantes

**Statut :** ✅ DONE

**Fichiers créés / modifiés :** `tydom-bridge/tests/app.test.js` (sections J et K, 12 tests).

**Résultats (preuves) :**
- `asyncRoute` : `client.get()` rejetant un objet sans `message`, une chaîne, `null`, `undefined` → 500 `Erreur interne` ; objet portant `message` → message conservé.
- `connectTydom` : `connect()` rejetant une chaîne, un objet, `null`, `undefined` → `lastError` = `String(err)` (`'Tydom injoignable'`, `'[object Object]'`, `'null'`, `'undefined'`), état `degraded`, puis retry à 5 s → `connected`.
- Branche `requireConnected` de `GET /_info` (503 pour `disconnected`, `connecting`, `degraded`) : seule branche restante hors démarrage direct/`webServer`, identifiée dans le rapport LCOV (`BRDA:208`).

### T1.5 - Mesurer et proposer les seuils

**Statut :** ✅ DONE

**Fichiers créés / modifiés :** ce rapport. `tydom-bridge/coverage/` supprimé après mesure.

**Résultats (preuves) :**

| Commande | Exécution 1 | Exécution 2 | Exécution 3 |
|---|---|---|---|
| `npm test --prefix tydom-bridge` | ✅ 64/64, sortie 0 | ✅ 64/64, sortie 0 | ✅ 64/64, sortie 0 |
| `npm run test:coverage --prefix tydom-bridge` | ✅ 64/64, sortie 0 | ✅ 64/64, sortie 0 | ✅ 64/64, sortie 0 |

Mesure Jest de `app.js` (identique sur les 3 exécutions) :

| Métrique | Base (plan 012) | Mesure | Seuil proposé (⌊mesure⌋ − 2) |
|---|---|---|---|
| Instructions (statements) | 81,25 % (117/144) | **95,13 %** (137/144) | **93** |
| Branches | 75,6 % (31/41) | **95,12 %** (39/41) | **93** |
| Fonctions | 75,86 % (22/29) | **86,2 %** (25/29) | **84** |
| Lignes | 83,33 % (110/132) | **95,45 %** (126/132) | **93** |

Tous les seuils proposés sont au-dessus de la base de départ. Par rapport aux valeurs provisoires de l'ADR 010 (93 / 93 / 90 / 84 pour lignes / instructions / branches / fonctions), seul le seuil de **branches passe de 90 à 93** (mesure 95,12 %).

Marge réelle (à garder en tête pour la revue des seuils) :
- Fonctions : 84 % ≈ 24,4/29 → perdre **une seule** fonction (82,76 %) fait échouer le seuil ; c'est le compromis déjà identifié dans l'ADR 010.
- Branches : 93 % impose 39/41 ; perdre **une** branche (92,68 %) fait échouer le seuil.
- Instructions et lignes : environ 3 instructions/lignes de marge.

Lignes, fonctions et branches restant non couvertes (accepté) :

| Élément | Raison |
|---|---|
| Lignes 311-312 (`webServer = app.listen(...)` et son callback), 316-317 (`.catch` du bootstrap) | Bootstrap `require.main === module` : sous Jest `require.main` n'est pas `app.js`, non exécutable sans modifier le code ; `.catch` inatteignable (`connectTydom` ne rejette jamais). |
| Branche `if (require.main === module)` (ligne 310) | Idem. |
| Lignes 286-287 (`webServer.close(...)` et son callback), branche `if (webServer)` (ligne 285) | `webServer` n'est affecté que dans le bootstrap : toujours `null` sous Jest. |
| Fonction ligne 217 (`.catch` de `/reconnect`) | Inatteignable : `connectTydom` ne rejette jamais, `tryConnect` attrape tout. |

Soit 6 lignes, 2 branches, 4 fonctions et 7 instructions non couvertes. Lignes 10, 19-20, 214-218 (hors `.catch` ligne 217) et 282-299 (hors `webServer`) sont désormais couvertes.

**Stabilité et hygiène :**
- ✅ Aucun `MaxListenersExceededWarning`, aucun avertissement ni dépréciation dans les sorties (recherche sur les 6 journaux).
- ✅ `npx jest --runInBand --detectOpenHandles` (sans `--forceExit`) : sortie 0, 64/64, aucun handle ouvert signalé, Jest se termine seul.
- ✅ 3 exécutions identiques (tests et métriques).

**Détection de régression (copie temporaire hors dépôt, `app.js` du dépôt intact) :**

| Mutation | Tests en échec |
|---|---|
| Suppression de `client = null` dans `shutdown` | 2 |
| Suppression de `process.exit(1)` | 10 |
| `/reconnect` : 202 → 200 | 2 |
| `'Erreur interne'` modifié | 4 |
| `setTimeout(..., 500)` → `0` | 2 |
| `/reconnect` : plus de fermeture de l'ancien client | 8 |
| `err?.message ?? String(err)` → `err?.message` | 4 |
| Valeur TLS par défaut `'0'` → `'1'` | 1 |

---

## 🔁 Retours de revue

Deux retours non bloquants appliqués (tests uniquement ; `app.js`, `jest.config.js`, `package.json`, `setup.js` intacts) :

1. **Isolation de l'ordre des tests** — `tydom-bridge/tests/app.test.js` : les sections H (`retryClient`) et J (`flakyClient`) laissaient leur client comme client interne du module (sans `get/put/post`). Leur `afterEach` appelle désormais `await restoreSharedMockClient()` après retour aux vrais timers (comme en section I). Écart au critère « diff en ajouts purs » : la ligne `afterEach(() => {` de H, préexistante, devient `afterEach(async () => {` (1 ligne modifiée, +201 / −1 au total).
2. **`PORT` non observable** — `tydom-bridge/tests/lifecycle.test.js` : `PORT` retiré du test et de son titre (devenu « HOST personnalisé → HOST transmis à `createClient`, module exporté ») ; `HOST` conservé. Mention corrigée en T1.2.

**Preuves :**
- `npx jest --runInBand --randomize --seed=<s>` depuis `tydom-bridge/` : seeds **1, 6, 2, 3, 42, 12345** → 2 suites, 64/64 verts à chaque fois.
- `npm test --prefix tydom-bridge` : 64/64, sortie 0.
- `npm run test:coverage --prefix tydom-bridge` : 64/64 ; **95,13 %** instructions (137/144), **95,12 %** branches (39/41), **86,2 %** fonctions (25/29), **95,45 %** lignes (126/132) — inchangé, aucun écart. `tydom-bridge/coverage/` supprimé.
- Nombre de tests inchangé (64).

**CI et SonarCloud (branche `test/tydom-coverage-phase1`) :**
- Run [46602623500](https://github.com/vzwingma/domotique/actions/runs/46602623500) : ✅ tests, ✅ SonarCloud, ✅ build/vérification image ARM64 ; publication `latest` ignorée hors `master`.
- API SonarCloud : couverture **95,4 %**, lignes 95,5 %, branches 95,1 %, 6 lignes non couvertes (contre 81,7 % et 22 sur `master`).

---

## 📊 Synthèse de Phase

**Tâches complétées :** 5/5
**Tests :** 64 (33 existants inchangés — `app.test.js` : +196 lignes, 0 suppression — + 31 nouveaux : 12 + 10 + 4 + 5 ; `lifecycle.test.js` : 14, `app.test.js` : 50). Aucun test ignoré ni désactivé.
**Critères de réussite :**
- ✅ Les 33 tests existants restent verts et inchangés (diff de `app.test.js` : ajouts + 1 ligne d'`afterEach` modifiée en section H, voir « Retours de revue »).
- ✅ `git diff` vide sur `tydom-bridge/app.js` (également `jest.config.js`, `package.json`, workflow) ; aucun `istanbul ignore` ; aucune dépendance ajoutée.
- ✅ Aucun avertissement de listeners ni handle ouvert.
- ✅ Résultats stables sur 3 exécutions consécutives.

**Bloqueurs :** Aucun
**❓ Questions pour 👤 (Gate #2) :**
1. Valider les seuils 93 / 93 / 93 / 84 (instructions / lignes / branches / fonctions), notamment le passage du seuil de branches de 90 (provisoire) à 93 selon la règle.
2. Accepter les lignes non couvertes listées ci-dessus (bootstrap, `webServer`, `.catch` inatteignable).

**Prochaine phase :** Phase 2 après validation 👤 (Gate #2)
