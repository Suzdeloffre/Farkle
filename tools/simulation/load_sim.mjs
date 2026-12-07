// Load simulation: many concurrent games (2, 3 and 5 players) against the
// Firebase emulators (or production, with an App Check debug token).
//
//   node tools/simulation/load_sim.mjs --env emu --players 2,3,5 --games 1,10,50
//
// --env emu|prod    target (default emu). prod needs APPCHECK_DEBUG_TOKEN in the
//                   environment and is meant for small runs only.
// --players 2,3,5   game sizes, assigned round-robin to the simultaneous games
//                   (2 = duel by invite, 3+ = group by table).
// --games 1,10,50   steps: number of simultaneous games for each step.
// --max-moves N     safety cap on moves per game (default 2000).
// --no-warmup      skip the untimed warm-up games.
// --out FILE        result file (default results/<date>-<env>.json).
//
// App Check: the callables use enforceAppCheck: true, which rejects a request
// with no X-Firebase-AppCheck header (401) even in the emulator. The Functions
// emulator runs with skipTokenVerification (it only decodes tokens), so any
// JWT-shaped string is accepted: a fake unsigned token is sent. No change to
// functions/src is needed, and it cannot work against production.
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { Metrics, appCheckToken } from './rest_client.mjs';
import { createPlayers, befriend, waitFor, startGroup, playGame } from './flows.mjs';

const args = Object.fromEntries(
  process.argv.slice(2).reduce((acc, a, i, all) => {
    if (a.startsWith('--')) acc.push([a.slice(2), all[i + 1]?.startsWith('--') || all[i + 1] === undefined ? 'true' : all[i + 1]]);
    return acc;
  }, []),
);
const env = args.env ?? 'emu';
const sizes = (args.players ?? '2,3,5').split(',').map(Number);
const steps = (args.games ?? '1,10,50').split(',').map(Number);
const maxMoves = Number(args['max-moves'] ?? 2000);
const here = dirname(fileURLToPath(import.meta.url));
const date = new Date().toISOString().slice(0, 10);
const outFile = args.out ?? join(here, 'results', `${date}-${env}.json`);

if (sizes.some((n) => !(n >= 2 && n <= 6))) throw new Error('--players: sizes between 2 and 6');
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
const fakeAppCheck = `${b64({ alg: 'none', typ: 'JWT' })}.${b64({ sub: 'load-sim-app', aud: ['projects/farkle-bb20d'] })}.sig`;
const appCheck = env === 'prod' ? await appCheckToken(process.env.APPCHECK_DEBUG_TOKEN ?? '') : fakeAppCheck;

/** Same as flows.startDuel, with a longer wait for the trigger (it is slow when the emulator is saturated). */
async function startDuel(a, b) {
  await befriend(a, b);
  const id = await a.invite(b.uid, false);
  await b.acceptInvite(id, false);
  await waitFor(() => a.get(`games/${id}`, 'firestore.pollGame'), { label: 'trigger.inviteToGame', metrics: a.metrics, timeoutMs: 180000, everyMs: 250 });
  return id;
}

function stats(xs) {
  if (!xs.length) return null;
  const s = [...xs].sort((a, b) => a - b);
  const q = (p) => s[Math.min(s.length - 1, Math.floor(p * s.length))];
  return { n: s.length, p50: Math.round(q(0.5)), p95: Math.round(q(0.95)), max: Math.round(s[s.length - 1]), mean: Math.round(xs.reduce((a, b) => a + b, 0) / xs.length) };
}

async function runStep(count, mix = sizes) {
  const metrics = new Metrics();
  const games = Array.from({ length: count }, (_, i) => ({ size: mix[i % mix.length] }));
  const t0 = performance.now();
  let playStart = Infinity;
  let playEnd = 0;

  await Promise.all(games.map(async (g) => {
    try {
      const ts = performance.now();
      const players = await createPlayers(g.size, { env, appCheck, metrics });
      g.gameId = g.size === 2 ? await startDuel(players[0], players[1]) : await startGroup(players[0], players.slice(1));
      metrics.add('setup.game', performance.now() - ts);
      // Count the moves by type (the request model needs the share of moves with a selection).
      g.types = {};
      for (const p of players) {
        const play = p.play.bind(p);
        p.play = (id, move) => { g.types[move.type] = (g.types[move.type] ?? 0) + 1; return play(id, move); };
      }
      const tp = performance.now();
      playStart = Math.min(playStart, tp);
      const r = await playGame(players, g.gameId, { maxMoves, readersPerChange: false });
      g.ms = performance.now() - tp;
      const last = await players[0].get(`games/${g.gameId}`);
      g.turnsPlayed = Object.values(last?.turns ?? {}).reduce((a, t) => a + t.length, 0);
      playEnd = Math.max(playEnd, performance.now());
      Object.assign(g, r);
    } catch (e) {
      g.error = String(e.message ?? e).slice(0, 200);
    }
  }));

  const wall = performance.now() - t0;
  const summary = metrics.summary();
  const playWall = playEnd > playStart ? playEnd - playStart : 0;
  const done = games.filter((g) => !g.error);
  const bySize = {};
  for (const n of sizes) {
    const gs = done.filter((g) => g.size === n);
    if (!gs.length) continue;
    bySize[n] = {
      games: gs.length,
      finished: gs.filter((g) => g.status && g.status !== 'active').length,
      movesPerGame: stats(gs.map((g) => g.moves)),
      durationMs: stats(gs.map((g) => g.ms)),
      turnsPerGame: stats(gs.map((g) => g.turnsPlayed ?? 0)),
      movesByType: gs.reduce((a, g) => { for (const [k, v] of Object.entries(g.types ?? {})) a[k] = (a[k] ?? 0) + v; return a; }, {}),
    };
  }
  const moveCalls = summary['call.playMove']?.n ?? 0;
  const callErrors = [...metrics.errors].filter(([k]) => k.startsWith('call.')).reduce((a, [, v]) => a + v, 0);
  const callCount = Object.entries(summary).filter(([k]) => k.startsWith('call.')).reduce((a, [, v]) => a + v.n, 0);
  // 404 while polling for the trigger-created game is expected, not an error.
  const allErrors = Object.fromEntries([...metrics.errors].filter(([k]) => k !== 'firestore.pollGame:404'));
  const totalErrors = Object.values(allErrors).reduce((a, b) => a + b, 0);
  const totalReq = Object.values(summary).reduce((a, v) => a + v.n, 0) - (summary['setup.game']?.n ?? 0) - (summary['trigger.inviteToGame']?.n ?? 0);
  return {
    simultaneousGames: count,
    sizes: games.map((g) => g.size),
    wallMs: Math.round(wall),
    playWallMs: Math.round(playWall),
    movesTotal: done.reduce((a, g) => a + (g.moves ?? 0), 0),
    movesPerSecond: playWall ? +(moveCalls / (playWall / 1000)).toFixed(1) : null,
    gamesFailed: games.filter((g) => g.error).length,
    gameErrors: games.filter((g) => g.error).map((g) => g.error).slice(0, 5),
    errorRate: totalReq ? +((totalErrors) / (totalReq + totalErrors)).toFixed(4) : 0,
    callErrorRate: callCount ? +(callErrors / (callCount + callErrors)).toFixed(4) : 0,
    errors: allErrors,
    latenciesMs: summary,
    bySize,
  };
}

// Untimed warm-up: one game of each size, so that cold starts of the emulated
// functions (several seconds each) do not pollute the first step.
if (args['no-warmup'] !== 'true') {
  console.log('Préchauffage (résultats ignorés)...');
  await runStep(sizes.length, sizes);
}

const result = { env, date: new Date().toISOString(), sizes, maxMoves, node: process.version, steps: [] };
for (const n of steps) {
  console.log(`\n== ${n} partie(s) simultanée(s), tailles ${sizes.join('/')} ==`);
  const r = await runStep(n);
  result.steps.push(r);
  const L = r.latenciesMs;
  const line = (k) => (L[k] ? `${k.padEnd(26)} n=${String(L[k].n).padStart(6)}  p50=${String(L[k].p50).padStart(5)} ms  p95=${String(L[k].p95).padStart(5)} ms  max=${String(L[k].max).padStart(5)} ms` : null);
  for (const k of Object.keys(L).sort()) console.log('  ' + line(k));
  for (const [s, b] of Object.entries(r.bySize)) {
    console.log(`  parties à ${s}: ${b.finished}/${b.games} terminées, coups p50=${b.movesPerGame.p50} max=${b.movesPerGame.max}, durée p50=${(b.durationMs.p50 / 1000).toFixed(1)} s, tours moy.=${b.turnsPerGame.mean}, types=${JSON.stringify(b.movesByType)}`);
  }
  console.log(`  débit ${r.movesPerSecond} coups/s, ${r.movesTotal} coups, erreurs ${(r.errorRate * 100).toFixed(2)} % (${JSON.stringify(r.errors)}), parties en échec ${r.gamesFailed}`);
}
mkdirSync(dirname(outFile), { recursive: true });
writeFileSync(outFile, JSON.stringify(result, null, 2));
console.log(`\nRésultat : ${outFile}`);
