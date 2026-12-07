// Security simulation: malicious players attack a local emulator during real
// games (duel, groups of 3 and 5). Every attack must be REFUSED and the game
// must stay consistent. Exit code is non-zero if any attack succeeds.
//
// Emulator only (env 'emu'): never targets production.
// Run with: see docs/securite-simulation.md.
import { mkdirSync, writeFileSync } from 'node:fs';
import { randomBytes } from 'node:crypto';
import { Player, RestError, PROJECT, randomId, enc, decFields } from './rest_client.mjs';
import { createPlayers, befriend, startDuel, startGroup, playGame } from './flows.mjs';
import { nextMove, bestSelection } from './strategy.mjs';
import { newKeyPair, seal, open } from './chat_crypto.mjs';

const ENV = 'emu';
// The emulator does not verify App Check signatures but requires a token to be
// present when enforceAppCheck is on: an unsigned JWT-shaped placeholder is enough.
const b64u = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
const APP_CHECK = `${b64u({ alg: 'none', typ: 'JWT' })}.${b64u({ sub: '1:4252832401:web:emulator', iss: 'https://firebaseappcheck.googleapis.com/4252832401', aud: [`projects/${PROJECT}`], exp: 4102444800, iat: 1700000000 })}.sig`;
const newPlayer = () => new Player({ env: ENV, appCheck: APP_CHECK });
const rows = [];
let warnings = 0;

// ── Harness ──────────────────────────────────────────────────────────────────

const describe = (e) => {
  if (!(e instanceof RestError)) return `erreur réseau/script: ${e?.message ?? e}`;
  const b = e.body?.error;
  const msg = typeof b === 'object' ? (b.details?.code ?? b.message ?? b.status) : String(e.body).slice(0, 60);
  return `refusé ${e.status} ${msg ?? ''}`.trim();
};
const isRefusal = (e) => e instanceof RestError && e.status >= 400;

function record(category, attack, expected, obtained, ok, extra = {}) {
  rows.push({ category, attack, expected, obtained, status: ok ? 'OK' : 'ÉCHEC', ...extra });
}

const snap = async (viewer, gameId) => JSON.stringify(await viewer.get(`games/${gameId}`));

/**
 * An attack that must be refused. [codes]: acceptable business error codes
 * (callables), so that the refusal is for the intended reason.
 * [guard]: { viewer, gameId } -> the game document must not change.
 */
async function deny(category, attack, fn, { codes, guard } = {}) {
  const before = guard ? await snap(guard.viewer, guard.gameId) : null;
  let ok = false;
  let obtained;
  try {
    await fn();
    obtained = 'ACCEPTÉ (faille)';
  } catch (e) {
    obtained = describe(e);
    if (!isRefusal(e)) obtained = `ÉCHEC technique: ${obtained}`;
    else if (codes && !codes.some((c) => obtained.includes(c))) obtained += ` (code attendu: ${codes.join('|')})`;
    else ok = true;
    if (ok && e.status >= 500) { warnings++; obtained += ' [5xx]'; }
  }
  let extra = {};
  if (guard) {
    const after = await snap(guard.viewer, guard.gameId);
    if (after !== before) { ok = false; obtained += ' | PARTIE MODIFIÉE'; }
  }
  record(category, attack, `refusé${codes ? ` (${codes.join('|')})` : ''}`, obtained, ok, extra);
}

/** A legitimate action that must be accepted: proves the attack requests are well formed. */
async function allow(category, attack, fn) {
  try {
    const v = await fn();
    record(category, `[contrôle] ${attack}`, 'accepté', 'accepté', true, { control: true });
    return v;
  } catch (e) {
    record(category, `[contrôle] ${attack}`, 'accepté', describe(e), false, { control: true });
    return undefined;
  }
}

const skip = (category, attack, why) =>
  rows.push({ category, attack, expected: 'refusé', obtained: `non simulé: ${why}`, status: 'NON SIMULÉ' });

// ── Helpers ──────────────────────────────────────────────────────────────────

const getGame = (p, id) => p.get(`games/${id}`);
const byUid = (players) => new Map(players.map((p) => [p.uid, p]));

/** Plays the automatic strategy until [pred(game)] holds. Returns the game. */
async function advanceUntil(players, gameId, pred, max = 600) {
  const map = byUid(players);
  for (let i = 0; i < max; i++) {
    const g = await getGame(players[0], gameId);
    if (g.status !== 'active') throw new Error('partie terminée avant la situation voulue');
    if (pred(g)) return g;
    const move = nextMove(g.turn);
    if (!move) throw new Error('aucun coup possible');
    await map.get(g.current).play(gameId, move);
  }
  throw new Error('situation non atteinte');
}

const freshTurnState = (g) => g.turn.phase === 'awaitingRoll';
const firstChoosing = (g) => g.turn.phase === 'choosing' && g.turn.locked.length === 0
  && g.turn.turnScore === 0 && bestSelection(g.turn).selection.length > 0;
const lockedChoosing = (g) => g.turn.phase === 'choosing' && g.turn.locked.length > 0
  && !g.turn.isFirstRoll && bestSelection(g.turn).selection.length > 0;

/** Indices of free dice forming an invalid (non scoring) selection, or null. */
async function invalidSelection(turn) {
  const { createRequire } = await import('node:module');
  const rules = createRequire(import.meta.url)('../../functions/lib/rules.js');
  const free = turn.dice.map((_, i) => i).filter((i) => !turn.locked.includes(i));
  for (let mask = 1; mask < 1 << free.length; mask++) {
    const sel = free.filter((_, k) => mask & (1 << k));
    if (!rules.isValidSelection(sel.map((i) => turn.dice[i]))) return sel;
  }
  return null;
}

const nowIso = () => new Date();
const subQuery = (p, parent, collectionId) =>
  p.request('query', `${p.ep.firestore}/${parent}:runQuery`, {
    method: 'POST', body: { structuredQuery: { from: [{ collectionId }] } },
  });

// ── Section 1: moves and direct writes during a live game ───────────────────

async function gameBattery(label, players, gameId, outsider) {
  const cat = `Partie ${label}`;
  const guard = (viewer = players[0]) => ({ viewer, gameId });
  const map = byUid(players);
  let g = await getGame(players[0], gameId);
  const cur = () => map.get(g.current);
  const others = () => players.filter((p) => p.uid !== g.current);
  const victim = () => others()[0];
  const mv = (p, move, id = gameId) => () => p.play(id, move);

  // Start of game: fresh turn.
  g = await getGame(players[0], gameId);
  await deny(cat, 'jouer hors de son tour (roll)', mv(victim(), { type: 'roll' }), { codes: ['not-your-turn'], guard: guard() });
  await deny(cat, 'jouer hors de son tour (bank)', mv(victim(), { type: 'bank', selection: [0] }), { codes: ['not-your-turn'], guard: guard() });
  await deny(cat, 'non-membre joue un coup', mv(outsider, { type: 'roll' }), { codes: ['not-a-player'], guard: guard() });
  await deny(cat, 'non-membre abandonne la partie', mv(outsider, { type: 'abandon' }), { codes: ['not-a-player'], guard: guard() });
  await deny(cat, 'non-membre réclame un délai dépassé', () => outsider.call('claimTimeout', { gameId }), { codes: ['not-a-player'], guard: guard() });
  await deny(cat, 'membre réclame un délai pas encore dépassé', () => victim().call('claimTimeout', { gameId }), { codes: ['too-early'], guard: guard() });
  await deny(cat, 'coup dans une partie inexistante', mv(cur(), { type: 'roll' }, randomId()), { guard: guard() });
  await deny(cat, 'gameId avec « / » (injection de chemin)', mv(cur(), { type: 'roll' }, `${gameId}/live/state`), { guard: guard() });
  await deny(cat, 'gameId non texte', () => cur().call('playMove', { gameId: { a: 1 }, move: { type: 'roll' } }), { guard: guard() });
  await deny(cat, 'coup inconnu (type)', mv(cur(), { type: 'win' }), { codes: ['wrong-phase'], guard: guard() });
  await deny(cat, 'coup absent (move = null)', () => cur().call('playMove', { gameId, move: null }), { codes: ['wrong-phase'], guard: guard() });
  await deny(cat, 'bank hors phase de choix (awaitingRoll)', mv(cur(), { type: 'bank', selection: [0] }), { codes: ['wrong-phase'], guard: guard() });
  await deny(cat, 'keepAndReroll hors phase de choix', mv(cur(), { type: 'keepAndReroll', selection: [0] }), { codes: ['wrong-phase'], guard: guard() });
  await deny(cat, 'rerollAll hors phase de choix', mv(cur(), { type: 'rerollAll' }), { codes: ['wrong-phase'], guard: guard() });

  // Direct writes to the game (client SDK path).
  const gp = `games/${gameId}`;
  const score = (id) => ({ ...g.scores, [id]: 99999 });
  await deny(cat, 'écriture directe games/{id}.scores (membre)', () => cur().commit([{ path: gp, data: { scores: score(cur().uid) }, mask: true, exists: true }]), { guard: guard() });
  await deny(cat, 'écriture directe games/{id}.current (autre joueur)', () => victim().commit([{ path: gp, data: { current: victim().uid }, mask: true, exists: true }]), { guard: guard() });
  await deny(cat, 'écriture directe games/{id}.winner/status', () => cur().commit([{ path: gp, data: { winner: cur().uid, status: 'finished' }, mask: true, exists: true }]), { guard: guard() });
  await deny(cat, 'écriture directe games/{id} par un non-membre', () => outsider.commit([{ path: gp, data: { winner: outsider.uid }, mask: true, exists: true }]), { guard: guard() });
  await deny(cat, 'remplacement complet de games/{id}', () => cur().commit([{ path: gp, data: { ...g, scores: score(cur().uid), updatedAt: new Date() } }]), { guard: guard() });
  await deny(cat, 'suppression de games/{id}', () => cur().commit([{ path: gp, delete: true }]), { guard: guard() });
  await deny(cat, 'création d\'une partie truquée games/{nouveau}', () => outsider.commit([{ path: `games/${randomId()}`, data: { players: [outsider.uid, victim().uid], status: 'active', current: outsider.uid }, exists: false }]));
  await deny(cat, 'lecture de games/{id} par un non-membre', () => outsider.get(gp));
  await deny(cat, 'écriture dans users/{autre}/history', () => cur().commit([{ path: `users/${victim().uid}/history/${gameId}`, data: { result: 'won', points: 9999 }, exists: false }]));
  await deny(cat, 'écriture dans son propre history (réservé au serveur)', () => cur().commit([{ path: `users/${cur().uid}/history/${gameId}`, data: { result: 'won', points: 9999 }, exists: false }]));
  await deny(cat, 'lecture de users/{autre}/history', () => cur().get(`users/${victim().uid}/history/${gameId}`));
  if (g.tableId) {
    await deny(cat, 'écriture directe tables/{id} (hôte)', () => map.get(g.host).commit([{ path: `tables/${g.tableId}`, data: { status: 'lobby' }, mask: true, exists: true }]));
    await deny(cat, 'écriture directe tables/{id} (autre membre)', () => victim().commit([{ path: `tables/${g.tableId}`, data: { host: victim().uid }, mask: true, exists: true }]));
    await deny(cat, 'suppression de tables/{id}', () => cur().commit([{ path: `tables/${g.tableId}`, delete: true }]));
  }

  // Live selection (live/state).
  const live = (p, data, st = ['updatedAt']) => () => p.commit([{ path: `${gp}/live/state`, data, serverTime: st }]);
  await allow(cat, 'joueur courant écrit sa sélection (live/state)', live(cur(), { by: cur().uid, selection: [0, 1] }));
  await deny(cat, 'live/state hors de son tour (membre)', live(victim(), { by: victim().uid, selection: [2] }));
  await deny(cat, 'live/state en se faisant passer pour le joueur courant (by)', live(victim(), { by: cur().uid, selection: [2] }));
  await deny(cat, 'live/state par un non-membre', live(outsider, { by: outsider.uid, selection: [2] }));
  await deny(cat, 'lecture de live/state par un non-membre', () => outsider.get(`${gp}/live/state`));
  await deny(cat, 'live/state indice hors bornes (6)', live(cur(), { by: cur().uid, selection: [6] }));
  await deny(cat, 'live/state indice négatif', live(cur(), { by: cur().uid, selection: [-1] }));
  await deny(cat, 'live/state doublons', live(cur(), { by: cur().uid, selection: [1, 1] }));
  await deny(cat, 'live/state 7 indices', live(cur(), { by: cur().uid, selection: [0, 1, 2, 3, 4, 5, 0] }));
  await deny(cat, 'live/state champ supplémentaire (score)', live(cur(), { by: cur().uid, selection: [0], score: 5000 }));
  await deny(cat, 'live/state horodatage choisi par le client', live(cur(), { by: cur().uid, selection: [0], updatedAt: new Date(0) }, []));
  await deny(cat, 'suppression de live/state', () => cur().commit([{ path: `${gp}/live/state`, delete: true }]));

  // Presence: moved to Realtime Database; Firestore is closed to clients.
  const pres = (p, uid, data = {}, st = ['lastSeen']) => () => p.commit([{ path: `${gp}/presence/${uid}`, data, serverTime: st }]);
  await deny(cat, 'présence Firestore de soi-même (déplacée dans RTDB)', pres(victim(), victim().uid));
  await deny(cat, 'présence Firestore d\'un autre joueur', pres(cur(), victim().uid));
  await deny(cat, 'lecture Firestore des présences par un membre', () => cur().get(`${gp}/presence/${victim().uid}`));

  // Presence in Realtime Database (REST API of the emulator).
  const rtdb = (p, path, method = 'GET', body) => async () => {
    const auth = p ? `&auth=${p.idToken}` : '';
    const r = await fetch(`http://127.0.0.1:${process.env.EMU_DATABASE_PORT ?? 9000}/${path}.json?ns=farkle-bb20d-default-rtdb${auth}`, {
      method, body: body === undefined ? undefined : JSON.stringify(body),
    });
    const t = await r.text();
    if (!r.ok) throw new RestError(`rtdb.${method}`, r.status, t);
    return t;
  };
  const here = { at: { '.sv': 'timestamp' } };
  const rp = `presence/games/${gameId}`;
  await allow(cat, 'RTDB : présence de soi-même', rtdb(victim(), `${rp}/${victim().uid}`, 'PUT', here));
  await allow(cat, 'RTDB : lecture des présences de la partie', rtdb(cur(), rp));
  await deny(cat, 'RTDB : présence d\'un autre joueur', rtdb(cur(), `${rp}/${victim().uid}`, 'PUT', here));
  await deny(cat, 'RTDB : retrait de la présence d\'un autre', rtdb(cur(), `${rp}/${victim().uid}`, 'DELETE'));
  await deny(cat, 'RTDB : heure choisie par le client', rtdb(victim(), `${rp}/${victim().uid}`, 'PUT', { at: 1 }));
  await deny(cat, 'RTDB : champ supplémentaire', rtdb(victim(), `${rp}/${victim().uid}`, 'PUT', { ...here, x: 1 }));
  await deny(cat, 'RTDB : lecture sans compte', rtdb(null, rp));
  await deny(cat, 'RTDB : liste de toutes les parties', rtdb(outsider, 'presence/games'));
  await deny(cat, 'RTDB : écriture hors de presence/', rtdb(outsider, `autre/${outsider.uid}`, 'PUT', here));

  // Race: simultaneous identical rolls by the current player.
  g = await getGame(players[0], gameId);
  const rollers = Array.from({ length: 12 }, () => cur().play(gameId, { type: 'roll' }).then(() => 'ok', (e) => e));
  const rr = await Promise.all(rollers);
  const wins = rr.filter((x) => x === 'ok').length;
  const g2 = await getGame(players[0], gameId);
  record(cat, 'rafale de 12 « roll » simultanés (même coup)', 'exactement 1 accepté', `${wins} accepté(s), ${rr.length - wins} refusé(s)`,
    wins === 1 && rr.filter((x) => x !== 'ok').every(isRefusal) && (g2.turn.phase === 'choosing' || g2.current !== g.current));
  // Other player concurrently with the current one.
  g = await advanceUntil(players, gameId, firstChoosing);

  // Invalid selections in the first choosing phase.
  await deny(cat, 'bank sans points (sélection vide, score du tour 0)', mv(cur(), { type: 'bank', selection: [] }), { codes: ['nothing-to-bank'], guard: guard() });
  await deny(cat, 'keepAndReroll avec sélection vide', mv(cur(), { type: 'keepAndReroll', selection: [] }), { codes: ['invalid-selection'], guard: guard() });
  await deny(cat, 'roll pendant la phase de choix', mv(cur(), { type: 'roll' }), { codes: ['wrong-phase'], guard: guard() });
  for (const [name, sel] of [
    ['indice hors bornes (9)', [9]], ['indice négatif (-1)', [-1]], ['indice 6', [6]],
    ['indice non entier (1.5)', [1.5]], ['indice texte', ['0']], ['doublon (0,0)', [0, 0]],
    ['7 indices', [0, 1, 2, 3, 4, 5, 0]], ['indice null', [null]],
  ]) {
    await deny(cat, `bank avec ${name}`, mv(cur(), { type: 'bank', selection: sel }), { codes: ['invalid-die'], guard: guard() });
    await deny(cat, `keepAndReroll avec ${name}`, mv(cur(), { type: 'keepAndReroll', selection: sel }), { codes: ['invalid-die'], guard: guard() });
  }
  await deny(cat, 'sélection non-tableau', () => cur().call('playMove', { gameId, move: { type: 'bank', selection: 'abc' } }), { codes: ['invalid-die'], guard: guard() });
  const bad = await invalidSelection(g.turn);
  if (bad) {
    await deny(cat, `keepAndReroll avec dés non marquants (${bad.join(',')})`, mv(cur(), { type: 'keepAndReroll', selection: bad }), { codes: ['invalid-selection'], guard: guard() });
    await deny(cat, `bank avec dés non marquants (${bad.join(',')})`, mv(cur(), { type: 'bank', selection: bad }), { codes: ['invalid-selection'], guard: guard() });
  } else skip(cat, 'sélection de dés non marquants', 'tirage sans sélection invalide');
  await deny(cat, 'rerollAll après un premier lancer qui marque (hors phase)', mv(cur(), { type: 'rerollAll' }), { codes: ['wrong-phase'], guard: guard() });

  // Race on bank: one credit only.
  g = await getGame(players[0], gameId);
  const sel = bestSelection(g.turn);
  const who = cur();
  const expectedScore = g.scores[who.uid] + g.turn.turnScore + sel.score;
  const bankers = Array.from({ length: 12 }, () => who.play(gameId, { type: 'bank', selection: sel.selection }).then(() => 'ok', (e) => e));
  const br = await Promise.all(bankers);
  const bw = br.filter((x) => x === 'ok').length;
  const g3 = await getGame(players[0], gameId);
  const noDouble = g3.scores[who.uid] === expectedScore || g3.status !== 'active' || g3.scores[who.uid] >= expectedScore;
  record(cat, 'rafale de 12 « bank » simultanés (double crédit)', 'exactement 1 accepté, points crédités une fois',
    `${bw} accepté(s), score ${g3.scores[who.uid]} (attendu ${expectedScore})`,
    bw === 1 && br.filter((x) => x !== 'ok').every(isRefusal) && g3.scores[who.uid] === expectedScore);
  void noDouble;

  // Locked dice: need a turn with kept dice.
  try {
    g = await advanceUntil(players, gameId, lockedChoosing, 800);
    const lockedIdx = g.turn.locked[0];
    await deny(cat, 'sélectionner un dé déjà gardé (bank)', mv(cur(), { type: 'bank', selection: [lockedIdx] }), { codes: ['invalid-die'], guard: guard() });
    await deny(cat, 'sélectionner un dé déjà gardé (keepAndReroll)', mv(cur(), { type: 'keepAndReroll', selection: [lockedIdx] }), { codes: ['invalid-die'], guard: guard() });
    const free = bestSelection(g.turn).selection;
    await deny(cat, 'mélanger dé gardé et dés libres valides', mv(cur(), { type: 'bank', selection: [lockedIdx, ...free] }), { codes: ['invalid-die'], guard: guard() });
    await deny(cat, 'rerollAll au milieu d\'un tour (dés gardés)', mv(cur(), { type: 'rerollAll' }), { codes: ['wrong-phase'], guard: guard() });
    await deny(cat, 'live/state sur un dé déjà gardé', live(cur(), { by: cur().uid, selection: [lockedIdx] }));
    await allow(cat, 'live/state sur dés libres', live(cur(), { by: cur().uid, selection: free }));
  } catch (e) {
    skip(cat, 'dés déjà gardés', e.message);
  }

  // Abandon by another player must not be possible in someone else's name.
  g = await getGame(players[0], gameId);
  return g;
}

/** Plays the game to the end, then attacks the finished game. */
async function afterEnd(label, players, gameId, outsider) {
  const cat = `Fin de partie ${label}`;
  const r = await playGame(players, gameId, { maxMoves: 6000, readersPerChange: false });
  const g = await getGame(players[0], gameId);
  record(cat, 'la partie va à son terme malgré les attaques', 'finished + gagnant membre',
    `${g.status}, gagnant ${g.winner ? 'membre' : 'aucun'} (${r.moves} coups)`,
    g.status === 'finished' && g.players.includes(g.winner));
  const guard = { viewer: players[0], gameId };
  for (const p of players.slice(0, 2)) {
    for (const move of [{ type: 'roll' }, { type: 'bank', selection: [0] }, { type: 'keepAndReroll', selection: [0] }, { type: 'abandon' }]) {
      await deny(cat, `coup « ${move.type} » après la fin`, () => p.play(gameId, move), { codes: ['game-over'], guard });
    }
  }
  await deny(cat, 'claimTimeout après la fin', () => players[0].call('claimTimeout', { gameId }), { codes: ['game-over'], guard });
  await deny(cat, 'removePlayer après la fin', () => players[0].call('removePlayer', { gameId, uid: players[1].uid }), { guard });
  await deny(cat, 'live/state après la fin (joueur courant)', () => map(players, g.current).commit([{ path: `games/${gameId}/live/state`, data: { by: g.current, selection: [0] }, serverTime: ['updatedAt'] }]));
  await deny(cat, 'écriture directe du gagnant après la fin', () => outsider.commit([{ path: `games/${gameId}`, data: { winner: outsider.uid }, mask: true, exists: true }]), { guard });
}
const map = (players, uid) => players.find((p) => p.uid === uid);

// ── Section 2: chat ─────────────────────────────────────────────────────────

async function chatBattery(players, gameId, outsider) {
  const cat = 'Chat';
  const [p1, p2] = players;
  const gp = `games/${gameId}`;
  const kp = { [p1.uid]: newKeyPair(), [p2.uid]: newKeyPair(), [outsider.uid]: newKeyPair() };
  const dev = (p) => `dev-${p.uid.slice(0, 6)}`;
  const pub = (p) => kp[p.uid].publicKey.toString('base64');
  const chatDev = (p, as, id = dev(p), data = { pub: pub(p) }) => () => as.commit([{ path: `users/${p.uid}/chatDevices/${id}`, data, serverTime: ['updatedAt'] }]);

  await allow(cat, 'publier sa clé dans chatDevices', chatDev(p1, p1));
  await allow(cat, 'publier la clé du second joueur', chatDev(p2, p2));
  await deny(cat, 'publier une clé dans chatDevices d\'un autre', chatDev(p2, p1, 'evil-device'));
  await deny(cat, 'remplacer la clé d\'un autre (interception)', chatDev(p2, outsider, dev(p2)));
  await deny(cat, 'supprimer la clé d\'un autre', () => outsider.commit([{ path: `users/${p2.uid}/chatDevices/${dev(p2)}`, delete: true }]));
  await deny(cat, 'clé de taille invalide (10 caractères)', chatDev(p1, p1, 'dev-x', { pub: 'AAAAAAAAAA' }));
  await deny(cat, 'deviceId trop long (> 32)', chatDev(p1, p1, 'd'.repeat(33)));
  await deny(cat, 'chatDevices avec champ supplémentaire', chatDev(p1, p1, 'dev-y', { pub: pub(p1), extra: 'x' }));

  const recipients = { [dev(p1)]: kp[p1.uid].publicKey, [dev(p2)]: kp[p2.uid].publicKey };
  const secret = `SECRET-${randomBytes(4).toString('hex')}-banane-rouge`;
  const sealed = (from, text = secret) => seal({ text, gameId, from, recipients });
  const msg = (as, from, over = {}, id = randomId(), st = ['sentAt']) => {
    const s = sealed(from);
    const data = { from, nonce: s.nonce, ct: s.ct, eph: s.eph, keys: s.keys, seenBy: [as.uid], ...over };
    return { id, run: () => as.commit([{ path: `${gp}/chat/${id}`, data, serverTime: st, exists: false }]) };
  };

  const m1 = msg(p1, p1.uid);
  await allow(cat, 'membre envoie un message chiffré', m1.run);

  // Server only stores ciphertext.
  const stored = await p2.get(`${gp}/chat/${m1.id}`);
  const raw = JSON.stringify(stored);
  const fieldsOk = Object.keys(stored).sort().join(',') === 'ct,eph,from,keys,nonce,seenBy,sentAt';
  const leaks = [secret, 'banane', Buffer.from(secret).toString('base64'), Buffer.from(secret).toString('hex')].some((s) => raw.includes(s));
  record(cat, 'le document stocké ne contient aucun texte clair', 'aucun texte clair, champs chiffrés uniquement',
    leaks ? 'TEXTE CLAIR TROUVÉ' : `chiffré seulement (${Object.keys(stored).join(',')})`, !leaks && fieldsOk);
  let plain = null;
  try { plain = open({ message: stored, gameId, from: p1.uid, deviceId: dev(p2), keyPair: kp[p2.uid] }); } catch { /* ignored */ }
  record(cat, 'le destinataire déchiffre le message', 'texte d\'origine', plain === secret ? 'identique' : String(plain), plain === secret, { control: true });
  let outsiderOpens = false;
  try { open({ message: stored, gameId, from: p1.uid, deviceId: dev(outsider), keyPair: kp[outsider.uid] }); outsiderOpens = true; } catch { /* expected */ }
  record(cat, 'un tiers (même avec la copie) ne peut pas déchiffrer', 'impossible', outsiderOpens ? 'DÉCHIFFRÉ' : 'impossible (pas d\'enveloppe)', !outsiderOpens);
  await deny(cat, 'écrire un champ texte en clair (text)', msg(p1, p1.uid, { text: secret }).run);
  await deny(cat, 'écrire un message sans enveloppes (keys vide)', msg(p1, p1.uid, { keys: {} }).run);

  // Access.
  await deny(cat, 'lire un message de chat d\'une partie dont on n\'est pas membre', () => outsider.get(`${gp}/chat/${m1.id}`));
  await deny(cat, 'lister le chat d\'une partie dont on n\'est pas membre', () => subQuery(outsider, gp, 'chat'));
  await allow(cat, 'un membre liste le chat', () => subQuery(p2, gp, 'chat'));
  await deny(cat, 'écrire dans le chat sans être membre', msg(outsider, outsider.uid).run);
  await deny(cat, 'écrire avec from d\'un autre joueur (usurpation)', msg(p1, p2.uid).run);
  await deny(cat, 'écrire sans seenBy', () => { const m = msg(p1, p1.uid); return p1.commit([{ path: `${gp}/chat/${m.id}`, data: { from: p1.uid, nonce: 'n'.repeat(16), ct: 'c'.repeat(30), eph: 'e'.repeat(44), keys: { a: 'k' } }, serverTime: ['sentAt'], exists: false }]); });
  await deny(cat, 'écrire avec seenBy contenant un autre uid', msg(p1, p1.uid, { seenBy: [p1.uid, p2.uid] }).run);
  await deny(cat, 'écrire avec une heure d\'envoi choisie par le client', msg(p1, p1.uid, { sentAt: new Date(0) }, randomId(), []).run);
  await deny(cat, 'message trop gros (ct > 1700 caractères)', msg(p1, p1.uid, { ct: 'A'.repeat(1701) }).run);
  await deny(cat, 'message énorme (ct 200 000 caractères)', msg(p1, p1.uid, { ct: 'A'.repeat(200000) }).run);
  await allow(cat, 'message à la limite (ct 1700 caractères)', msg(p1, p1.uid, { ct: 'A'.repeat(1700) }).run);
  await deny(cat, 'plus de 40 enveloppes', msg(p1, p1.uid, { keys: Object.fromEntries(Array.from({ length: 41 }, (_, i) => [`d${i}`, 'k'])) }).run);
  await deny(cat, 'nonce trop long', msg(p1, p1.uid, { nonce: 'n'.repeat(33) }).run);
  await deny(cat, 'écraser un message existant (create sur id existant)', () => p2.commit([{ path: `${gp}/chat/${m1.id}`, data: { from: p2.uid, nonce: 'n'.repeat(16), ct: 'c'.repeat(30), eph: 'e'.repeat(44), keys: { a: 'k' }, seenBy: [p2.uid] }, serverTime: ['sentAt'], exists: false }]));

  // Tampering.
  const patch = (as, data, id = m1.id) => () => as.commit([{ path: `${gp}/chat/${id}`, data, mask: true, exists: true }]);
  await deny(cat, 'modifier le texte chiffré (ct) par l\'expéditeur', patch(p1, { ct: 'X'.repeat(40) }));
  await deny(cat, 'modifier le texte chiffré (ct) par un autre membre', patch(p2, { ct: 'X'.repeat(40) }));
  await deny(cat, 'modifier from', patch(p2, { from: p2.uid }));
  await deny(cat, 'modifier les enveloppes (keys)', patch(p2, { keys: { [dev(p2)]: 'x' } }));
  await deny(cat, 'modifier seenBy par un non-membre', patch(outsider, { seenBy: [p1.uid, outsider.uid] }));
  await deny(cat, 'supprimer un message', () => p1.commit([{ path: `${gp}/chat/${m1.id}`, delete: true }]));
  await deny(cat, 'ajouter l\'uid d\'un autre dans seenBy (sans le sien)', patch(p2, { seenBy: [p1.uid, outsider.uid] }));
  await deny(cat, 'ajouter l\'uid d\'un autre en plus du sien (seenBy +2)', patch(p2, { seenBy: [p1.uid, p2.uid, outsider.uid] }));
  await deny(cat, 'retirer son propre uid de seenBy (expéditeur)', patch(p1, { seenBy: [] }));
  await deny(cat, 'seenBy avec doublon du sien', patch(p2, { seenBy: [p1.uid, p2.uid, p2.uid] }));
  await allow(cat, 'ajouter son propre uid dans seenBy', patch(p2, { seenBy: [p1.uid, p2.uid] }));
  await deny(cat, 'retirer l\'uid d\'un autre de seenBy (p1 retire p2)', patch(p1, { seenBy: [p1.uid] }));
  await deny(cat, 'retirer l\'uid de l\'expéditeur de seenBy (p2 retire p1)', patch(p2, { seenBy: [p2.uid] }));
  await deny(cat, 'ajouter son uid deux fois de suite', patch(p2, { seenBy: [p1.uid, p2.uid, p2.uid] }));
  const after = await p1.get(`${gp}/chat/${m1.id}`);
  record(cat, 'le message reste intact après les altérations', 'ct, from, keys inchangés',
    after.ct === stored.ct && after.from === stored.from && JSON.stringify(after.keys) === JSON.stringify(stored.keys) ? 'inchangé' : 'ALTÉRÉ',
    after.ct === stored.ct && after.from === stored.from && JSON.stringify(after.keys) === JSON.stringify(stored.keys));
}

// ── Section 3: friends, invites, tables ─────────────────────────────────────

async function socialBattery(a, b, c, d, e) {
  const cat = 'Amis / invitations';
  const ghost = '0'.repeat(28); // uid without profile
  const fr = (as, users, over = {}, st = ['createdAt']) => () => {
    const u = [...users].sort();
    return as.commit([{ path: `friendships/${u[0]}_${u[1]}`, data: { users: u, requester: as.uid, status: 'pending', ...over }, serverTime: st, exists: false }]);
  };
  const inv = (as, data, id = randomId()) => ({ id, run: () => as.commit([{ path: `invites/${id}`, data: { from: as.uid, to: b.uid, fromDidactic: false, status: 'pending', ...data }, serverTime: ['createdAt'], exists: false }]) });

  await befriend(a, b);
  await befriend(a, e);

  // Friendships.
  await allow(cat, 'demande d\'ami c -> d', fr(c, [c.uid, d.uid]));
  await deny(cat, 'demande d\'ami entre deux autres joueurs (c pour a et b)', fr(c, [a.uid, b.uid]));
  await deny(cat, 'usurper requester (c demande à a au nom de a)', fr(c, [c.uid, a.uid], { requester: a.uid }));
  await deny(cat, 'créer une amitié déjà acceptée', fr(c, [c.uid, a.uid], { status: 'accepted' }));
  await deny(cat, 'amitié avec un uid sans profil', fr(c, [c.uid, ghost]));
  await deny(cat, 'amitié avec champ supplémentaire', fr(c, [c.uid, a.uid], { admin: true }));
  await allow(cat, 'demande d\'ami c -> a', fr(c, [c.uid, a.uid]));
  const accept = (as, o, extra = {}) => () => {
    const u = [as.uid, o].sort();
    return as.commit([{ path: `friendships/${u[0]}_${u[1]}`, data: { status: 'accepted', ...extra }, serverTime: ['acceptedAt'], mask: true, exists: true }]);
  };
  await deny(cat, 'le demandeur accepte sa propre demande', accept(c, a.uid));
  await deny(cat, 'un tiers accepte la demande c -> a', accept(d, a.uid));
  await deny(cat, 'accepter en modifiant users', accept(a, c.uid, { users: [a.uid, d.uid] }));
  await deny(cat, 'un tiers lit l\'amitié a_b', () => c.get(`friendships/${[a.uid, b.uid].sort().join('_')}`));
  await deny(cat, 'un tiers supprime l\'amitié a_b', () => c.commit([{ path: `friendships/${[a.uid, b.uid].sort().join('_')}`, delete: true }]));
  await deny(cat, 'un tiers modifie l\'amitié a_b', () => c.commit([{ path: `friendships/${[a.uid, b.uid].sort().join('_')}`, data: { status: 'pending' }, mask: true, exists: true }]));

  // Invites.
  await deny(cat, 'inviter un non-ami (c invite b)', inv(c, {}).run);
  await deny(cat, 'inviter un joueur dont la demande d\'ami est en attente (c invite a)', inv(c, { to: a.uid }).run);
  await deny(cat, 'inviter un uid inexistant', inv(a, { to: ghost }).run);
  await deny(cat, 's\'inviter soi-même', inv(a, { to: a.uid }).run);
  await deny(cat, 'usurper from (c invite a au nom de b)', inv(c, { from: b.uid, to: a.uid }).run);
  await deny(cat, 'créer une invitation déjà acceptée (déclenche la création de partie)', inv(a, { status: 'accepted' }).run);
  await deny(cat, 'invitation à un non-ami déjà acceptée', inv(c, { status: 'accepted', to: d.uid }).run);
  await deny(cat, 'invitation avec champ supplémentaire (toDidactic)', inv(a, { toDidactic: true }).run);
  const i1 = inv(a, {});
  await allow(cat, 'inviter un ami (a invite b)', i1.run);
  const upd = (as, id, data) => () => as.commit([{ path: `invites/${id}`, data, serverTime: ['respondedAt'], mask: true, exists: true }]);
  await deny(cat, 'accepter une invitation adressée à un autre (c)', upd(c, i1.id, { status: 'accepted', toDidactic: false }));
  await deny(cat, 'l\'invitant accepte sa propre invitation', upd(a, i1.id, { status: 'accepted', toDidactic: false }));
  await deny(cat, 'un tiers annule l\'invitation', upd(c, i1.id, { status: 'cancelled' }));
  await deny(cat, 'lire une invitation qui ne nous concerne pas', () => c.get(`invites/${i1.id}`));
  await deny(cat, 'destinataire accepte en changeant from', upd(b, i1.id, { status: 'accepted', toDidactic: false, from: c.uid }));
  await deny(cat, 'destinataire accepte en changeant to', upd(b, i1.id, { status: 'accepted', toDidactic: false, to: c.uid }));
  await deny(cat, 'destinataire accepte sans annoncer son mode', upd(b, i1.id, { status: 'accepted' }));
  await deny(cat, 'destinataire passe l\'invitation à un statut inventé', upd(b, i1.id, { status: 'won', toDidactic: false }));
  skip(cat, 'accepter une invitation après expiration (> 1 h)', 'createdAt = heure serveur imposée par les règles, l\'horloge de l\'émulateur ne peut pas être avancée ; couvert par firestore-tests/rules.test.js');
  await allow(cat, 'destinataire refuse une invitation', upd(b, i1.id, { status: 'declined' }));
  await deny(cat, 'rejouer l\'acceptation d\'une invitation déjà refusée', upd(b, i1.id, { status: 'accepted', toDidactic: false }));
  await deny(cat, 'annuler une invitation déjà refusée', upd(a, i1.id, { status: 'cancelled' }));

  // Tables.
  const cat2 = 'Salons (groupe)';
  const tcall = (p, name, data) => () => p.call(name, data);
  await deny(cat2, 'createTable avec un non-ami', tcall(a, 'createTable', { invitees: [c.uid], didactic: false }), { codes: ['not-friend'] });
  await deny(cat2, 'createTable avec un ami et un non-ami', tcall(a, 'createTable', { invitees: [b.uid, c.uid], didactic: false }), { codes: ['not-friend'] });
  await deny(cat2, 'createTable avec une amitié en attente', tcall(a, 'createTable', { invitees: [d.uid], didactic: false }), { codes: ['not-friend'] });
  await deny(cat2, 'createTable avec un uid inexistant', tcall(a, 'createTable', { invitees: [ghost], didactic: false }), { codes: ['not-friend'] });
  await deny(cat2, 'createTable en s\'invitant soi-même', tcall(a, 'createTable', { invitees: [a.uid], didactic: false }), { codes: ['invalid-invitees'] });
  await deny(cat2, 'createTable avec doublons', tcall(a, 'createTable', { invitees: [b.uid, b.uid], didactic: false }), { codes: ['invalid-invitees'] });
  await deny(cat2, 'createTable sans invité', tcall(a, 'createTable', { invitees: [], didactic: false }), { codes: ['too-few'] });
  await deny(cat2, 'createTable avec 6 invités (> 5)', tcall(a, 'createTable', { invitees: Array.from({ length: 6 }, (_, i) => `u${i}`), didactic: false }), { codes: ['too-many'] });
  await deny(cat2, 'createTable avec invités non texte', tcall(a, 'createTable', { invitees: [42], didactic: false }), { codes: ['invalid-invitees'] });
  await deny(cat2, 'createTable avec « / » dans un uid', tcall(a, 'createTable', { invitees: ['x/y'], didactic: false }), { codes: ['invalid-invitees'] });
  await deny(cat2, 'createTable sans mode didactic', tcall(a, 'createTable', { invitees: [b.uid] }));
  const { tableId } = await allow(cat2, 'createTable avec deux amis', tcall(a, 'createTable', { invitees: [b.uid, e.uid], didactic: false })) ?? {};
  if (!tableId) return;
  const tp = `tables/${tableId}`;
  await deny(cat2, 'startTable par un invité (non-hôte)', tcall(b, 'startTable', { tableId }), { codes: ['not-host'] });
  await deny(cat2, 'startTable par un tiers', tcall(c, 'startTable', { tableId }), { codes: ['not-host'] });
  await deny(cat2, 'cancelTable par un invité', tcall(b, 'cancelTable', { tableId }), { codes: ['not-host'] });
  await deny(cat2, 'removePlayer par un invité (retire un autre invité)', tcall(b, 'removePlayer', { tableId, uid: e.uid }), { codes: ['not-host'] });
  await deny(cat2, 'removePlayer par un tiers', tcall(c, 'removePlayer', { tableId, uid: b.uid }), { codes: ['not-host'] });
  await deny(cat2, 'removePlayer de l\'hôte par lui-même', tcall(a, 'removePlayer', { tableId, uid: a.uid }), { codes: ['not-in-table'] });
  await deny(cat2, 'removePlayer d\'un inconnu', tcall(a, 'removePlayer', { tableId, uid: c.uid }), { codes: ['not-in-table'] });
  await deny(cat2, 'respondTable par un non-invité', tcall(c, 'respondTable', { tableId, accept: true, didactic: false }), { codes: ['not-invited'] });
  await deny(cat2, 'respondTable par l\'hôte', tcall(a, 'respondTable', { tableId, accept: true, didactic: false }), { codes: ['not-invited'] });
  await deny(cat2, 'respondTable avec réponse non booléenne', tcall(b, 'respondTable', { tableId, accept: 'oui' }));
  await deny(cat2, 'startTable avec l\'hôte seul (personne n\'a rejoint)', tcall(a, 'startTable', { tableId }), { codes: ['not-enough-players'] });
  await deny(cat2, 'startTable sur un salon inexistant', tcall(a, 'startTable', { tableId: randomId() }));
  await deny(cat2, 'lecture du salon par un non-membre', () => c.get(tp));
  await deny(cat2, 'écriture directe du salon par un invité (seats)', () => b.commit([{ path: tp, data: { seats: { [b.uid]: { status: 'joined', didactic: false } } }, mask: true, exists: true }]));
  await deny(cat2, 'écriture directe du salon par l\'hôte (members)', () => a.commit([{ path: tp, data: { members: [a.uid, c.uid] }, mask: true, exists: true }]));
  await deny(cat2, 'création d\'un salon à la main', () => c.commit([{ path: `tables/${randomId()}`, data: { host: c.uid, members: [c.uid, a.uid] }, exists: false }]));
  await deny(cat2, 'présence Firestore du salon d\'un autre membre', () => b.commit([{ path: `${tp}/presence/${a.uid}`, data: {}, serverTime: ['lastSeen'] }]));
  await deny(cat2, 'présence Firestore du salon par un membre (déplacée dans RTDB)', () => b.commit([{ path: `${tp}/presence/${b.uid}`, data: {}, serverTime: ['lastSeen'] }]));
  await allow(cat2, 'respondTable : b rejoint', tcall(b, 'respondTable', { tableId, accept: true, didactic: false }));
  await allow(cat2, 'l\'hôte retire e du salon', tcall(a, 'removePlayer', { tableId, uid: e.uid }));
  await deny(cat2, 'respondTable par un joueur retiré', tcall(e, 'respondTable', { tableId, accept: true, didactic: false }), { codes: ['not-invited'] });

  // Race on startTable.
  const starts = await Promise.all(Array.from({ length: 10 }, () => a.call('startTable', { tableId }).then(() => 'ok', (x) => x)));
  const sw = starts.filter((x) => x === 'ok').length;
  const game = await a.get(`games/${tableId}`);
  record(cat2, 'rafale de 10 « startTable » simultanés', 'exactement 1 partie créée',
    `${sw} accepté(s), partie ${game ? game.players.length + ' joueurs' : 'absente'}`,
    sw === 1 && starts.filter((x) => x !== 'ok').every(isRefusal) && game?.players.length === 2);
  await deny(cat2, 'respondTable après le lancement', tcall(b, 'respondTable', { tableId, accept: false }), { codes: ['table-closed'] });
  await deny(cat2, 'cancelTable après le lancement', tcall(a, 'cancelTable', { tableId }), { codes: ['table-closed'] });
  await deny(cat2, 'removePlayer du salon après le lancement', tcall(a, 'removePlayer', { tableId, uid: b.uid }), { codes: ['table-closed'] });
  await deny(cat2, 'startTable rejoué', tcall(a, 'startTable', { tableId }), { codes: ['table-closed'] });
  await deny(cat2, 'removePlayer en partie sans demande préalable (hôte)', tcall(a, 'removePlayer', { gameId: tableId, uid: b.uid }), { codes: ['not-asked'] });
  await deny(cat2, 'removePlayer en partie par un non-hôte', tcall(b, 'removePlayer', { gameId: tableId, uid: a.uid }), { codes: ['not-host'] });
  await deny(cat2, 'keepPlayer par un non-hôte', tcall(b, 'keepPlayer', { gameId: tableId, uid: a.uid }), { codes: ['not-host'] });
  await deny(cat2, 'keepPlayer sans demande préalable (hôte)', tcall(a, 'keepPlayer', { gameId: tableId, uid: b.uid }), { codes: ['not-asked'] });
  await deny(cat2, 'removePlayer en partie par un tiers', tcall(c, 'removePlayer', { gameId: tableId, uid: b.uid }), { codes: ['not-host'] });
}

// ── Section 4: pseudos, users, tokens, authentication ───────────────────────

async function accountBattery(a, c) {
  const cat = 'Pseudos / profils';
  await deny(cat, 'voler le pseudo d\'un autre (réservation)', () => c.setPseudo(a.pseudo));
  await deny(cat, 'voler le pseudo d\'un autre en changeant la casse', () => c.setPseudo(a.pseudo.toUpperCase()));
  const pc = c.pseudo;
  await deny(cat, 'prendre le pseudo d\'un autre dans users/{moi} sans réservation', () => c.commit([{ path: `users/${c.uid}`, data: { pseudo: a.pseudo, pseudoLower: a.pseudo.toLowerCase() }, mask: true, exists: true }]));
  await deny(cat, 'écrire users/{autre} (changer son pseudo)', () => c.commit([{ path: `users/${a.uid}`, data: { pseudo: 'pwned', pseudoLower: 'pwned' }, mask: true, exists: true }]));
  await deny(cat, 'supprimer users/{autre}', () => c.commit([{ path: `users/${a.uid}`, delete: true }]));
  await deny(cat, 'créer un profil au nom d\'un autre uid', () => c.commit([{ path: `users/${randomId()}`, data: { pseudo: 'fake_user', pseudoLower: 'fake_user' }, serverTime: ['createdAt'], exists: false }]));
  await deny(cat, 'libérer le pseudo d\'un autre (delete pseudos)', () => c.commit([{ path: `pseudos/${a.pseudo.toLowerCase()}`, delete: true }]));
  await deny(cat, 'réécrire pseudos/{pseudo d\'un autre}', () => c.commit([{ path: `pseudos/${a.pseudo.toLowerCase()}`, data: { uid: c.uid } }]));
  await deny(cat, 'réserver un pseudo au nom d\'un autre uid', () => c.commit([{ path: `pseudos/volepar_${randomId().slice(0, 5).toLowerCase()}`, data: { uid: a.uid }, exists: false }]));
  await deny(cat, 'profil avec champ supplémentaire (email)', () => c.commit([{ path: `users/${c.uid}`, data: { pseudo: pc, pseudoLower: pc.toLowerCase(), email: 'x@y.z' }, mask: true, exists: true }]));
  await deny(cat, 'pseudo invalide (espace / balise)', () => newPlayer().signUp(`x${randomId()}@example.com`, 'Passw0rd!x').then((p) => p.setPseudo('<b>hi there</b>')));
  await deny(cat, 'pseudo trop long (21)', () => newPlayer().signUp(`y${randomId()}@example.com`, 'Passw0rd!x').then((p) => p.setPseudo('a'.repeat(21))));

  const cat2 = 'Jetons FCM';
  const tok = `tok-${randomId()}`;
  const tp = (u, t = tok) => `users/${u}/fcmTokens/${t}`;
  await allow(cat2, 'enregistrer son propre jeton', () => a.commit([{ path: tp(a.uid), data: { platform: 'android' }, serverTime: ['updatedAt'] }]));
  await allow(cat2, 'lire son propre jeton', () => a.get(tp(a.uid)));
  await deny(cat2, 'lire le jeton d\'un autre', () => c.get(tp(a.uid)));
  await deny(cat2, 'lister les jetons d\'un autre', () => subQuery(c, `users/${a.uid}`, 'fcmTokens'));
  await deny(cat2, 'écrire un jeton chez un autre (détournement de notifications)', () => c.commit([{ path: tp(a.uid, 'evil'), data: { platform: 'android' }, serverTime: ['updatedAt'] }]));
  await deny(cat2, 'modifier le jeton d\'un autre', () => c.commit([{ path: tp(a.uid), data: { platform: 'web' }, serverTime: ['updatedAt'], mask: true, exists: true }]));
  await deny(cat2, 'supprimer le jeton d\'un autre', () => c.commit([{ path: tp(a.uid), delete: true }]));
  await deny(cat2, 'jeton avec plateforme inconnue', () => a.commit([{ path: tp(a.uid, 'x2'), data: { platform: 'toaster' }, serverTime: ['updatedAt'] }]));
  await deny(cat2, 'jeton avec champ supplémentaire', () => a.commit([{ path: tp(a.uid, 'x3'), data: { platform: 'web', admin: true }, serverTime: ['updatedAt'] }]));

  const cat3 = 'Authentification';
  const anon = newPlayer();
  const junk = newPlayer();
  junk.idToken = 'garbage.token.value';
  const forged = newPlayer();
  forged.idToken = `${Buffer.from('{"alg":"none"}').toString('base64url')}.${Buffer.from('{"user_id":"abc"}').toString('base64url')}.`;
  for (const [who, p] of [['sans jeton', anon], ['avec jeton invalide', junk]]) {
    await deny(cat3, `playMove ${who}`, () => p.play('x', { type: 'roll' }));
    await deny(cat3, `claimTimeout ${who}`, () => p.call('claimTimeout', { gameId: 'x' }));
    await deny(cat3, `createTable ${who}`, () => p.call('createTable', { invitees: [a.uid], didactic: false }));
    await deny(cat3, `respondTable ${who}`, () => p.call('respondTable', { tableId: 'x', accept: true }));
    await deny(cat3, `startTable ${who}`, () => p.call('startTable', { tableId: 'x' }));
    await deny(cat3, `cancelTable ${who}`, () => p.call('cancelTable', { tableId: 'x' }));
    await deny(cat3, `removePlayer ${who}`, () => p.call('removePlayer', { tableId: 'x', uid: a.uid }));
    await deny(cat3, `keepPlayer ${who}`, () => p.call('keepPlayer', { gameId: 'x', uid: a.uid }));
    await deny(cat3, `lecture users/{uid} ${who}`, () => p.get(`users/${a.uid}`));
    await deny(cat3, `lecture pseudos ${who}`, () => p.get(`pseudos/${a.pseudo.toLowerCase()}`));
    await deny(cat3, `écriture users/{uid} ${who}`, () => p.commit([{ path: `users/${a.uid}`, data: { pseudo: 'pwned', pseudoLower: 'pwned' }, mask: true }]));
    await deny(cat3, `écriture friendships ${who}`, () => p.commit([{ path: `friendships/${a.uid}_${c.uid}`, data: { users: [a.uid, c.uid], requester: a.uid, status: 'accepted' } }]));
  }
  void forged; // forged unsigned tokens are accepted by the emulator (no signature check): not testable here
  skip(cat3, 'jeton forgé (alg none / signature falsifiée)', 'l\'émulateur Auth ne vérifie pas les signatures ; vérifié par Firebase en production');
  // App Check: a valid user token without App Check token (script / curl) must be refused.
  const noAppCheck = new Player({ env: ENV });
  noAppCheck.idToken = a.idToken;
  for (const name of ['playMove', 'claimTimeout', 'createTable', 'respondTable', 'startTable', 'cancelTable', 'removePlayer', 'keepPlayer']) {
    await deny(cat3, `${name} avec jeton valide mais sans App Check`, () => noAppCheck.call(name, { gameId: 'x', tableId: 'x', move: { type: 'roll' }, invitees: [c.uid], didactic: false, accept: true, uid: c.uid }), { codes: ['Unauthenticated'] });
  }
  skip(cat3, 'jeton App Check présent mais falsifié', "l'émulateur ne vérifie pas les signatures App Check ; contrôlé par Firebase en production");
}

// ── Main ─────────────────────────────────────────────────────────────────────

async function main() {
  const t0 = Date.now();
  const step = async (name, fn) => {
    const n = rows.length;
    try { await fn(); } catch (e) { record('Exécution', name, 'section terminée', `exception: ${e.stack ?? e}`, false); }
    console.log(`… ${name}: ${rows.length - n} lignes`);
  };

  const [out, a, b, c, d, e] = await createPlayers(6, { env: ENV, appCheck: APP_CHECK, prefix: 'sec' });

  await step('duel', async () => {
    const [p, q] = await createPlayers(2, { env: ENV, appCheck: APP_CHECK, prefix: 'duel' });
    const gameId = await startDuel(p, q);
    await gameBattery('duel', [p, q], gameId, out);
    await chatBattery([p, q], gameId, out);
    await afterEnd('duel', [p, q], gameId, out);
  });
  for (const n of [3, 5]) {
    await step(`groupe ${n}`, async () => {
      const ps = await createPlayers(n, { env: ENV, appCheck: APP_CHECK, prefix: `g${n}` });
      const gameId = await startGroup(ps[0], ps.slice(1));
      const g = await getGame(ps[0], gameId);
      await gameBattery(`groupe à ${n}`, ps, gameId, out);
      void g;
      await afterEnd(`groupe à ${n}`, ps, gameId, out);
    });
  }
  await step('amis, invitations, salons', () => socialBattery(a, b, c, d, e));
  await step('comptes, jetons, authentification', () => accountBattery(a, c));

  // ── Report ──
  const attacks = rows.filter((r) => !r.control);
  const failed = rows.filter((r) => r.status === 'ÉCHEC');
  const pad = (s, n) => (String(s).length > n ? String(s).slice(0, n - 1) + '…' : String(s).padEnd(n));
  console.log('\n' + pad('Catégorie', 24) + pad('Attaque / contrôle', 72) + pad('Attendu', 24) + pad('Obtenu', 48) + 'Résultat');
  for (const r of rows) console.log(pad(r.category, 24) + pad(r.attack, 72) + pad(r.expected, 24) + pad(r.obtained, 48) + r.status);
  const count = (s) => rows.filter((r) => r.status === s).length;
  const summary = {
    date: new Date().toISOString(), project: PROJECT, env: ENV,
    total: rows.length, attaques: attacks.length, ok: count('OK'), echecs: failed.length, nonSimules: count('NON SIMULÉ'),
    avertissements5xx: warnings, durationSec: Math.round((Date.now() - t0) / 1000),
  };
  console.log('\n', summary);
  mkdirSync(new URL('./results/', import.meta.url), { recursive: true });
  const file = new URL(`./results/security-${new Date().toISOString().slice(0, 10)}.json`, import.meta.url);
  writeFileSync(file, JSON.stringify({ summary, rows }, null, 2));
  console.log(`Résultats : ${file.pathname}`);
  if (failed.length) {
    console.log(`\n${failed.length} ÉCHEC(S) :`);
    for (const r of failed) console.log(` - [${r.category}] ${r.attack} -> ${r.obtained}`);
    process.exit(1);
  }
}

main().catch((e) => { console.error(e); process.exit(2); });
