// Shared flows for the simulations: players, friendships, duels (invite)
// and group games (table), then a full automatic game.
// Same documents and callables as the app (see docs/contrat-multijoueur.md).
import { randomBytes } from 'node:crypto';
import { Player, Metrics, sleep } from './rest_client.mjs';
import { nextMove } from './strategy.mjs';

/** Creates [n] signed-up players with a pseudo. */
export async function createPlayers(n, { env = 'emu', appCheck = null, metrics = new Metrics(), prefix = 'sim' } = {}) {
  const run = randomBytes(3).toString('hex');
  return Promise.all(Array.from({ length: n }, async (_, i) => {
    const p = new Player({ env, appCheck, metrics });
    const pseudo = `${prefix}_${run}_${i}`.slice(0, 20);
    p.email = `${pseudo}@example.com`;
    p.password = randomBytes(12).toString('base64url');
    await p.signUp(p.email, p.password);
    await p.setPseudo(pseudo);
    return p;
  }));
}

export async function befriend(a, b) {
  await a.requestFriend(b.uid);
  await b.acceptFriend(a.uid);
}

/** Polls [fn] until it returns a truthy value; records the wait under [label]. */
export async function waitFor(fn, { label, metrics, timeoutMs = 30000, everyMs = 150 } = {}) {
  const t0 = performance.now();
  while (performance.now() - t0 < timeoutMs) {
    const v = await fn();
    if (v) {
      if (label && metrics) metrics.add(label, performance.now() - t0);
      return v;
    }
    await sleep(everyMs);
  }
  if (label && metrics) metrics.fail(label, 'timeout');
  throw new Error(`timeout: ${label ?? 'waitFor'}`);
}

/** Duel through an invite; returns the game id (created by a trigger). */
export async function startDuel(a, b) {
  await befriend(a, b);
  const id = await a.invite(b.uid, false);
  await b.acceptInvite(id, false);
  // The game is created by onInviteWritten: measures the trigger latency.
  await waitFor(() => a.get(`games/${id}`, 'firestore.pollGame'), { label: 'trigger.inviteToGame', metrics: a.metrics });
  return id;
}

/** Group game (3-6 players) through a table; returns the game id. */
export async function startGroup(host, others) {
  for (const o of others) await befriend(host, o);
  const { tableId } = await host.call('createTable', { invitees: others.map((o) => o.uid), didactic: false });
  for (const o of others) await o.call('respondTable', { tableId, accept: true, didactic: false });
  const { gameId } = await host.call('startTable', { tableId });
  return gameId;
}

/**
 * Plays a whole game with the automatic strategy. Every player reads the
 * game document after each move, like the app's listeners would (one read
 * per player per change), so the read count approximates real traffic.
 * Returns { turns, moves, status, reads, writes }.
 */
export async function playGame(players, gameId, { maxMoves = 2000, readersPerChange = true } = {}) {
  const byUid = new Map(players.map((p) => [p.uid, p]));
  let moves = 0;
  let reads = 0;
  let game = await players[0].get(`games/${gameId}`);
  while (game?.status === 'active' && moves < maxMoves) {
    const p = byUid.get(game.current);
    const move = nextMove(game.turn);
    if (!move) break;
    try {
      await p.play(gameId, move);
    } catch (e) {
      // Refused move: logged by the metrics; re-read and continue.
      if (e.status !== 400 && e.status !== 412) throw e;
    }
    moves++;
    if (readersPerChange) {
      const docs = await Promise.all(players.map((x) => x.get(`games/${gameId}`, 'firestore.gameRead')));
      reads += docs.length;
      game = docs[0];
    } else {
      game = await p.get(`games/${gameId}`, 'firestore.gameRead');
      reads++;
    }
  }
  return { moves, reads, status: game?.status, winner: game?.winner, round: game?.round };
}
