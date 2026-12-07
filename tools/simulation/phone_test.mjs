// Drives a test account against production to trigger the notifications on
// a real phone: friend request, game invite, « À vous de jouer ».
// Usage (Node 22): node tools/simulation/phone_test.mjs <setup|friend|invite|play|status|chat|chatread|cleanup> <pseudo> [texte]
// Secrets: ../cles/farkle-test.json (debug token, test account), outside the repo.
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { execSync } from 'node:child_process';
import { randomUUID, randomBytes } from 'node:crypto';
import { Player, appCheckToken, PROJECT, WEB_APP_ID, sleep } from './rest_client.mjs';
import { nextMove } from './strategy.mjs';
import { newKeyPair, seal, open } from './chat_crypto.mjs';

const SECRETS = new URL('../../../cles/farkle-test.json', import.meta.url).pathname;
const TEST_PSEUDO = 'testeur_claude';
const [cmd, target = 'suzette'] = process.argv.slice(2);

const gcloudToken = () =>
  execSync(`${process.env.HOME}/google-cloud-sdk/bin/gcloud auth print-access-token`).toString().trim();

async function admin(method, url, body) {
  const r = await fetch(url, {
    method,
    headers: { authorization: `Bearer ${gcloudToken()}`, 'x-goog-user-project': PROJECT, 'content-type': 'application/json' },
    body: body ? JSON.stringify(body) : undefined,
  });
  const j = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(`${method} ${url}: ${JSON.stringify(j)}`);
  return j;
}

const loadSecrets = () => (existsSync(SECRETS) ? JSON.parse(readFileSync(SECRETS, 'utf8')) : {});
const saveSecrets = (s) => writeFileSync(SECRETS, JSON.stringify(s, null, 2), { mode: 0o600 });

/** Registers an App Check debug token for the web app (owner credentials). */
export async function ensureDebugToken() {
  const s = loadSecrets();
  if (s.debugToken) return s;
  const token = randomUUID();
  const j = await admin('POST', `https://firebaseappcheck.googleapis.com/v1/projects/${PROJECT}/apps/${WEB_APP_ID}/debugTokens`, {
    displayName: 'tests Claude (à supprimer)', token,
  });
  Object.assign(s, { debugToken: token, debugTokenName: j.name });
  saveSecrets(s);
  return s;
}

async function testPlayer() {
  const s = loadSecrets();
  const p = new Player({ appCheck: await appCheckToken(s.debugToken) });
  await p.signIn(s.email, s.password);
  return p;
}

/** Test device key for the chat, published like the app does. */
async function chatDevice(p) {
  const s = loadSecrets();
  if (!s.chatKey) {
    const kp = newKeyPair();
    s.chatKey = { id: 'testeur-node', priv: kp.privateKey.toString('base64'), pub: kp.publicKey.toString('base64') };
    saveSecrets(s);
  }
  await p.commit([{ path: `users/${p.uid}/chatDevices/${s.chatKey.id}`, data: { pub: s.chatKey.pub }, serverTime: ['updatedAt'] }], 'firestore.chatDevice');
  return { id: s.chatKey.id, keyPair: { privateKey: Buffer.from(s.chatKey.priv, 'base64'), publicKey: Buffer.from(s.chatKey.pub, 'base64') } };
}

async function activeGameWith(p, other) {
  const games = await p.query({
    from: [{ collectionId: 'games' }],
    where: { fieldFilter: { field: { fieldPath: 'players' }, op: 'ARRAY_CONTAINS', value: { stringValue: p.uid } } },
  });
  const g = games.find((x) => x.status === 'active' && x.players.includes(other));
  if (!g) throw new Error('Aucune partie active avec ce joueur.');
  return g;
}

async function main() {
  if (cmd === 'setup') {
    const s = await ensureDebugToken();
    if (!s.email) {
      s.email = `farkle-test-${randomBytes(4).toString('hex')}@example.com`;
      s.password = randomBytes(18).toString('base64url');
      saveSecrets(s);
      const p = new Player({ appCheck: await appCheckToken(s.debugToken) });
      await p.signUp(s.email, s.password);
      await p.setPseudo(TEST_PSEUDO);
      s.uid = p.uid;
      saveSecrets(s);
    }
    console.log(`Compte de test prêt : ${TEST_PSEUDO} (${s.uid})`);
    return;
  }
  if (cmd === 'cleanup') {
    const s = loadSecrets();
    if (s.email) {
      const p = await testPlayer();
      const other = await p.uidOf(target);
      const writes = [{ path: `pseudos/${TEST_PSEUDO}`, delete: true }, { path: `users/${p.uid}`, delete: true }];
      if (other) {
        const users = [p.uid, other].sort();
        writes.push({ path: `friendships/${users[0]}_${users[1]}`, delete: true });
      }
      await p.commit(writes).catch((e) => console.log('Nettoyage partiel :', e.message));
      await p.deleteAccount();
      console.log('Compte de test supprimé.');
    }
    if (s.debugTokenName) {
      await admin('DELETE', `https://firebaseappcheck.googleapis.com/v1/${s.debugTokenName}`);
      console.log('Jeton de debug App Check supprimé.');
    }
    saveSecrets({});
    return;
  }

  const p = await testPlayer();
  const other = await p.uidOf(target);
  if (!other) throw new Error(`Pseudo inconnu : ${target}`);

  if (cmd === 'friend') {
    await p.requestFriend(other);
    console.log(`${new Date().toISOString()} demande d'ami envoyée à ${target}`);
  } else if (cmd === 'invite') {
    const id = await p.invite(other, false);
    console.log(`${new Date().toISOString()} invitation ${id} envoyée à ${target}`);
  } else if (cmd === 'status') {
    const games = await p.query({
      from: [{ collectionId: 'games' }],
      where: { fieldFilter: { field: { fieldPath: 'players' }, op: 'ARRAY_CONTAINS', value: { stringValue: p.uid } } },
    });
    for (const g of games) {
      console.log(g.id, g.status, 'à', g.current === p.uid ? TEST_PSEUDO : target, 'scores', JSON.stringify(g.scores));
    }
  } else if (cmd === 'play') {
    // Plays the test account's turn in the active game with the target.
    const games = await p.query({
      from: [{ collectionId: 'games' }],
      where: { fieldFilter: { field: { fieldPath: 'players' }, op: 'ARRAY_CONTAINS', value: { stringValue: p.uid } } },
    });
    const g = games.find((x) => x.status === 'active' && x.players.includes(other));
    if (!g) throw new Error('Aucune partie active avec ce joueur.');
    for (let i = 0; i < 30; i++) {
      const game = await p.get(`games/${g.id}`);
      if (game.current !== p.uid || game.status !== 'active') break;
      const move = nextMove(game.turn);
      if (!move) break;
      await p.play(g.id, move);
      console.log('coup', JSON.stringify(move));
      await sleep(400);
    }
    console.log(`${new Date().toISOString()} tour joué : c'est à ${target}`);
  } else if (cmd === 'chat') {
    const text = process.argv.slice(4).join(' ') || 'Bonjour de la taverne 🎲';
    const dev = await chatDevice(p);
    const g = await activeGameWith(p, other);
    const recipients = { [dev.id]: dev.keyPair.publicKey };
    // Parent-scoped listing of each player's devices.
    for (const uid of g.players) {
      const r = await p.request('firestore.chatDevices', `${p.ep.firestore}/users/${uid}/chatDevices?pageSize=5`);
      for (const d of r.documents ?? []) recipients[d.name.split('/').pop()] = Buffer.from(d.fields.pub.stringValue, 'base64');
    }
    const sealed = seal({ text, gameId: g.id, from: p.uid, recipients });
    await p.commit([{ path: `games/${g.id}/chat/${randomUUID().replaceAll('-', '').slice(0, 20)}`,
      data: { from: p.uid, ...sealed, seenBy: [p.uid] }, serverTime: ['sentAt'], exists: false }], 'firestore.chatSend');
    console.log(`${new Date().toISOString()} message chiffré envoyé (${Object.keys(recipients).length} appareils)`);
  } else if (cmd === 'chatread') {
    const dev = await chatDevice(p);
    const g = await activeGameWith(p, other);
    const r = await p.request('firestore.chatList', `${p.ep.firestore}/games/${g.id}/chat?orderBy=sentAt`);
    for (const d of r.documents ?? []) {
      const m = Object.fromEntries(Object.entries(d.fields).map(([k, v]) => [k, v.stringValue ?? v]));
      const keys = Object.fromEntries(Object.entries(d.fields.keys.mapValue.fields ?? {}).map(([k, v]) => [k, v.stringValue]));
      const seen = (d.fields.seenBy.arrayValue.values ?? []).map((v) => v.stringValue === p.uid ? 'moi' : 'elle');
      let text;
      try { text = open({ message: { ...m, keys }, gameId: g.id, from: m.from, deviceId: dev.id, keyPair: dev.keyPair }); } catch (e) { text = `(illisible : ${e.message})`; }
      console.log(m.from === p.uid ? '→' : '←', text, '| vu par', seen.join(','));
      const seenBy = (d.fields.seenBy.arrayValue.values ?? []).map((v) => v.stringValue);
      if (!seenBy.includes(p.uid)) {
        // Same write as the app: add only my own uid to seenBy.
        await p.commit([{ path: `games/${g.id}/chat/${d.name.split('/').pop()}`, data: { seenBy: [...seenBy, p.uid] }, mask: true }], 'firestore.chatSeen');
      }
    }
  } else {
    console.log('Commandes : setup | friend | invite | play | status | cleanup');
  }
}

main().catch((e) => { console.error(e.message); process.exit(1); });
