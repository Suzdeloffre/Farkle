// Light production probe: one real game with 2, 3 and 5 test players in
// europe-west9, to measure real latencies (callables, triggers, reads).
// Test accounts and every document they created are deleted at the end.
// Usage (Node 22): node tools/simulation/prod_probe.mjs [--max-moves 400]
// Needs ../cles/farkle-test.json (App Check debug token, see phone_test.mjs)
// and gcloud owner credentials for the final clean-up.
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { execSync } from 'node:child_process';
import { Metrics, appCheckToken, PROJECT } from './rest_client.mjs';
import { createPlayers, startDuel, startGroup, playGame } from './flows.mjs';

const SECRETS = new URL('../../../cles/farkle-test.json', import.meta.url).pathname;
const args = process.argv.slice(2);
const maxMoves = Number(args[args.indexOf('--max-moves') + 1] || 400);

const gcloudToken = () =>
  execSync(`${process.env.HOME}/google-cloud-sdk/bin/gcloud auth print-access-token`).toString().trim();
const FS = `https://firestore.googleapis.com/v1/projects/${PROJECT}/databases/(default)/documents`;

/** Owner-level delete of a document and its known sub-collections. */
async function adminDelete(path, subs = []) {
  const h = { authorization: `Bearer ${gcloudToken()}`, 'x-goog-user-project': PROJECT };
  for (const sub of subs) {
    const r = await fetch(`${FS}/${path}/${sub}?pageSize=300`, { headers: h }).then((x) => x.json());
    for (const d of r.documents ?? []) await fetch(`https://firestore.googleapis.com/v1/${d.name}`, { method: 'DELETE', headers: h });
  }
  await fetch(`${FS}/${path}`, { method: 'DELETE', headers: h });
}

async function main() {
  const { debugToken } = JSON.parse(readFileSync(SECRETS, 'utf8'));
  const appCheck = await appCheckToken(debugToken);
  const results = [];
  const created = { players: [], games: [], friendships: [], invites: [], tables: [] };

  try {
    for (const n of [2, 3, 5]) {
      const metrics = new Metrics();
      const t0 = performance.now();
      const players = await createPlayers(n, { env: 'prod', appCheck, metrics, prefix: `probe${n}` });
      created.players.push(...players);
      const tSetup = performance.now();
      const gameId = n === 2 ? await startDuel(players[0], players[1]) : await startGroup(players[0], players.slice(1));
      created.games.push(gameId);
      if (n > 2) created.tables.push(gameId);
      const tStart = performance.now();
      const game = await playGame(players, gameId, { maxMoves });
      const tEnd = performance.now();
      results.push({
        players: n, gameId, ...game,
        setupMs: Math.round(tSetup - t0), startMs: Math.round(tStart - tSetup), playMs: Math.round(tEnd - tStart),
        latencies: metrics.summary(), errors: Object.fromEntries(metrics.errors),
      });
      console.log(`${n} joueurs : ${game.moves} coups, ${game.status}, ${Math.round((tEnd - tStart) / 1000)} s`);
      console.table(metrics.summary());
    }
  } finally {
    // Clean-up: games (and sub-collections), tables, friendships, invites, profiles, accounts.
    for (const id of created.games) await adminDelete(`games/${id}`, ['live', 'presence', 'chat']).catch(() => {});
    for (const id of created.tables) await adminDelete(`tables/${id}`, ['presence']).catch(() => {});
    const uids = created.players.map((p) => p.uid);
    for (const a of uids) for (const b of uids) if (a < b) await adminDelete(`friendships/${a}_${b}`).catch(() => {});
    for (const p of created.players) {
      // Invites sent by the probe players.
      const inv = await p.query({ from: [{ collectionId: 'invites' }], where: { fieldFilter: { field: { fieldPath: 'from' }, op: 'EQUAL', value: { stringValue: p.uid } } } }).catch(() => []);
      for (const i of inv) await adminDelete(`invites/${i.id}`).catch(() => {});
      await adminDelete(`users/${p.uid}`, ['history', 'fcmTokens', 'chatDevices']).catch(() => {});
      await adminDelete(`pseudos/${p.pseudo.toLowerCase()}`).catch(() => {});
      await p.deleteAccount().catch(() => {});
    }
    console.log(`Nettoyage : ${created.players.length} comptes, ${created.games.length} parties supprimés.`);
  }
  mkdirSync(new URL('./results/', import.meta.url), { recursive: true });
  const file = new URL(`./results/${new Date().toISOString().slice(0, 16).replace(':', 'h')}-prod.json`, import.meta.url);
  writeFileSync(file, JSON.stringify(results, null, 2));
  console.log('Résultats :', file.pathname);
}

main().catch((e) => { console.error(e.message); process.exit(1); });
