// Tests des règles Realtime Database (présence des joueurs), sur l'émulateur.
// Lancer depuis la racine du projet :
//   firebase emulators:exec --only database "node firestore-tests/database.rules.test.js"

import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { get, ref, remove, serverTimestamp, set } from 'firebase/database';

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-farkle',
    database: {
      host: '127.0.0.1',
      port: 9000,
      rules: readFileSync(new URL('../database.rules.json', import.meta.url), 'utf8'),
    },
  });
});
after(() => env.cleanup());
beforeEach(() => env.clearDatabase());

const db = (uid) => (uid ? env.authenticatedContext(uid) : env.unauthenticatedContext()).database();
const here = { at: serverTimestamp() };

describe('A-96 présence (Realtime Database)', () => {
  test('je me déclare présent, puis je me retire', async () => {
    await assertSucceeds(set(ref(db('bob'), 'presence/games/g1/bob'), here));
    await assertSucceeds(remove(ref(db('bob'), 'presence/games/g1/bob')));
    await assertSucceeds(set(ref(db('bob'), 'presence/tables/t1/bob'), here));
  });

  test('impossible de déclarer ou retirer un autre joueur', async () => {
    await env.withSecurityRulesDisabled((c) => set(ref(c.database(), 'presence/games/g1/alice'), { at: 1 }));
    await assertFails(set(ref(db('bob'), 'presence/games/g1/alice'), here));
    await assertFails(remove(ref(db('bob'), 'presence/games/g1/alice')));
  });

  test('format imposé : heure du serveur, aucun autre champ, chemins connus', async () => {
    await assertFails(set(ref(db('bob'), 'presence/games/g1/bob'), { at: 12345 }));
    await assertFails(set(ref(db('bob'), 'presence/games/g1/bob'), { at: serverTimestamp(), pseudo: 'x' }));
    await assertFails(set(ref(db('bob'), 'presence/games/g1/bob'), true));
    await assertFails(set(ref(db('bob'), 'presence/autre/g1/bob'), here));
    await assertFails(set(ref(db('bob'), `presence/games/${'x'.repeat(41)}/bob`), here));
    await assertFails(set(ref(db('bob'), 'ailleurs/bob'), here));
  });

  test('lecture : joueurs connectés seulement, et seulement une partie précise', async () => {
    await env.withSecurityRulesDisabled((c) => set(ref(c.database(), 'presence/games/g1/alice'), { at: 1 }));
    await assertSucceeds(get(ref(db('bob'), 'presence/games/g1')));
    await assertFails(get(ref(db(null), 'presence/games/g1')));
    await assertFails(get(ref(db('bob'), 'presence/games')));
    await assertFails(get(ref(db('bob'), 'presence')));
  });
});
