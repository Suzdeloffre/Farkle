// Minimal Farkle client over the public REST APIs (Auth, Firestore, callable
// functions), used by the phone test, the production latency probe and the
// emulator simulations. Same requests as the app: user ID token, Firestore
// security rules and App Check all apply.
//
// Secrets (App Check debug token, test passwords) are read from ../cles,
// never from the repository.

import { randomBytes } from 'node:crypto';

export const PROJECT = 'farkle-bb20d';
export const REGION = 'europe-west9';
export const WEB_APP_ID = '1:4252832401:web:23d1182f556cbbe60ce530';
export const API_KEY = 'AIzaSyAO9uRjkBx_5yCwAYbEgyP5pvs3gvKmR3o'; // public web key

/** Endpoints for production or for the local emulators. */
export function endpoints(env = 'prod') {
  if (env === 'emu') {
    // Ports can be overridden to run two emulator suites side by side.
    const e = process.env;
    return {
      auth: `http://127.0.0.1:${e.EMU_AUTH_PORT ?? 9099}/identitytoolkit.googleapis.com/v1`,
      firestore: `http://127.0.0.1:${e.EMU_FIRESTORE_PORT ?? 8080}/v1/projects/${PROJECT}/databases/(default)/documents`,
      functions: `http://127.0.0.1:${e.EMU_FUNCTIONS_PORT ?? 5001}/${PROJECT}/${REGION}`,
    };
  }
  return {
    auth: 'https://identitytoolkit.googleapis.com/v1',
    firestore: `https://firestore.googleapis.com/v1/projects/${PROJECT}/databases/(default)/documents`,
    functions: `https://${REGION}-${PROJECT}.cloudfunctions.net`,
  };
}

/** Records the latency of every request, by label. */
export class Metrics {
  constructor() {
    this.samples = new Map();
    this.errors = new Map();
  }
  add(label, ms) {
    if (!this.samples.has(label)) this.samples.set(label, []);
    this.samples.get(label).push(ms);
  }
  fail(label, code) {
    const key = `${label}:${code}`;
    this.errors.set(key, (this.errors.get(key) ?? 0) + 1);
  }
  summary() {
    const out = {};
    for (const [label, xs] of this.samples) {
      const s = [...xs].sort((a, b) => a - b);
      const q = (p) => s[Math.min(s.length - 1, Math.floor(p * s.length))];
      out[label] = {
        n: s.length,
        p50: Math.round(q(0.5)),
        p95: Math.round(q(0.95)),
        max: Math.round(s[s.length - 1]),
      };
    }
    return out;
  }
}

/** Firestore REST value encoding. */
export function enc(v) {
  if (v === null || v === undefined) return { nullValue: null };
  if (typeof v === 'boolean') return { booleanValue: v };
  if (typeof v === 'number') {
    return Number.isInteger(v) ? { integerValue: String(v) } : { doubleValue: v };
  }
  if (typeof v === 'string') return { stringValue: v };
  if (v instanceof Date) return { timestampValue: v.toISOString() };
  if (Array.isArray(v)) return { arrayValue: { values: v.map(enc) } };
  return { mapValue: { fields: Object.fromEntries(Object.entries(v).map(([k, x]) => [k, enc(x)])) } };
}

export function dec(v) {
  if (!v) return undefined;
  if ('nullValue' in v) return null;
  if ('booleanValue' in v) return v.booleanValue;
  if ('integerValue' in v) return Number(v.integerValue);
  if ('doubleValue' in v) return v.doubleValue;
  if ('stringValue' in v) return v.stringValue;
  if ('timestampValue' in v) return new Date(v.timestampValue);
  if ('arrayValue' in v) return (v.arrayValue.values ?? []).map(dec);
  if ('mapValue' in v) return decFields(v.mapValue.fields ?? {});
  return undefined;
}

export function decFields(fields) {
  return Object.fromEntries(Object.entries(fields ?? {}).map(([k, x]) => [k, dec(x)]));
}

export const randomId = () => randomBytes(15).toString('base64url').slice(0, 20);

/** Exchanges an App Check debug token for an App Check token (prod only). */
export async function appCheckToken(debugToken) {
  const r = await fetch(
    `https://firebaseappcheck.googleapis.com/v1/projects/${PROJECT}/apps/${WEB_APP_ID}:exchangeDebugToken?key=${API_KEY}`,
    { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ debugToken }) },
  );
  const j = await r.json();
  if (!r.ok) throw new Error(`App Check: ${JSON.stringify(j)}`);
  return j.token;
}

export class RestError extends Error {
  constructor(label, status, body) {
    super(`${label} -> ${status} ${typeof body === 'string' ? body : JSON.stringify(body)}`);
    this.status = status;
    this.body = body;
  }
}

/** One signed-in player. */
export class Player {
  constructor({ env = 'prod', appCheck = null, metrics = new Metrics() } = {}) {
    this.env = env;
    this.ep = endpoints(env);
    this.appCheck = appCheck;
    this.metrics = metrics;
    this.uid = null;
    this.idToken = null;
    this.pseudo = null;
  }

  headers(extra = {}) {
    const h = { 'content-type': 'application/json', ...extra };
    if (this.idToken) h.authorization = `Bearer ${this.idToken}`;
    if (this.appCheck) h['x-firebase-appcheck'] = this.appCheck;
    return h;
  }

  async request(label, url, { method = 'GET', body, auth = true } = {}) {
    const t0 = performance.now();
    const headers = auth ? this.headers() : { 'content-type': 'application/json', ...(this.appCheck ? { 'x-firebase-appcheck': this.appCheck } : {}) };
    const r = await fetch(url, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
    const text = await r.text();
    const ms = performance.now() - t0;
    let j;
    try { j = text ? JSON.parse(text) : {}; } catch { j = text; }
    if (!r.ok) {
      this.metrics.fail(label, r.status);
      throw new RestError(label, r.status, j);
    }
    this.metrics.add(label, ms);
    return j;
  }

  // ── Auth ──────────────────────────────────────────────────────────────────
  async _auth(path, email, password) {
    const j = await this.request(`auth.${path}`, `${this.ep.auth}/accounts:${path}?key=${API_KEY}`, {
      method: 'POST', body: { email, password, returnSecureToken: true }, auth: false,
    });
    this.uid = j.localId;
    this.idToken = j.idToken;
    return this;
  }
  signUp(email, password) { return this._auth('signUp', email, password); }
  signIn(email, password) { return this._auth('signInWithPassword', email, password); }
  async deleteAccount() {
    await this.request('auth.delete', `${this.ep.auth}/accounts:delete?key=${API_KEY}`, {
      method: 'POST', body: { idToken: this.idToken }, auth: false,
    });
  }

  // ── Firestore ─────────────────────────────────────────────────────────────
  docName(path) {
    return `projects/${PROJECT}/databases/(default)/documents/${path}`;
  }
  async get(path, label = 'firestore.get') {
    try {
      const j = await this.request(label, `${this.ep.firestore}/${path}`);
      return decFields(j.fields);
    } catch (e) {
      if (e.status === 404) return null;
      throw e;
    }
  }
  /** writes: [{path, data, serverTime: [field], exists: bool|undefined, mask: bool}] */
  async commit(writes, label = 'firestore.commit') {
    const body = {
      writes: writes.map((w) => {
        if (w.delete) return { delete: this.docName(w.path) };
        const out = {
          update: { name: this.docName(w.path), fields: Object.fromEntries(Object.entries(w.data).map(([k, v]) => [k, enc(v)])) },
        };
        if (w.mask) out.updateMask = { fieldPaths: Object.keys(w.data) };
        if (w.serverTime?.length) {
          out.updateTransforms = w.serverTime.map((f) => ({ fieldPath: f, setToServerValue: 'REQUEST_TIME' }));
          if (w.mask) out.updateMask.fieldPaths.push(...w.serverTime);
        }
        if (w.exists !== undefined) out.currentDocument = { exists: w.exists };
        return out;
      }),
    };
    return this.request(label, `${this.ep.firestore}:commit`, { method: 'POST', body });
  }
  async query(structuredQuery, label = 'firestore.query') {
    const j = await this.request(label, `${this.ep.firestore}:runQuery`, { method: 'POST', body: { structuredQuery } });
    return j.filter((x) => x.document).map((x) => ({ id: x.document.name.split('/').pop(), ...decFields(x.document.fields) }));
  }

  // ── Callable functions ────────────────────────────────────────────────────
  async call(name, data) {
    const j = await this.request(`call.${name}`, `${this.ep.functions}/${name}`, { method: 'POST', body: { data } });
    return j.result;
  }

  // ── App-level actions (same documents as the app) ─────────────────────────
  async setPseudo(pseudo) {
    const lower = pseudo.toLowerCase();
    await this.commit([
      { path: `pseudos/${lower}`, data: { uid: this.uid }, exists: false },
      { path: `users/${this.uid}`, data: { pseudo, pseudoLower: lower }, serverTime: ['createdAt'] },
    ], 'firestore.setPseudo');
    this.pseudo = pseudo;
  }
  async uidOf(pseudo) {
    return (await this.get(`pseudos/${pseudo.toLowerCase()}`))?.uid ?? null;
  }
  async requestFriend(otherUid) {
    const users = [this.uid, otherUid].sort();
    await this.commit([{
      path: `friendships/${users[0]}_${users[1]}`,
      data: { users, requester: this.uid, status: 'pending' },
      serverTime: ['createdAt'],
      exists: false,
    }], 'firestore.friendRequest');
  }
  async acceptFriend(otherUid) {
    const users = [this.uid, otherUid].sort();
    await this.commit([{
      path: `friendships/${users[0]}_${users[1]}`,
      data: { status: 'accepted' },
      serverTime: ['acceptedAt'],
      mask: true,
    }], 'firestore.friendAccept');
  }
  async invite(otherUid, didactic = false) {
    const id = randomId();
    await this.commit([{
      path: `invites/${id}`,
      data: { from: this.uid, to: otherUid, fromDidactic: didactic, status: 'pending' },
      serverTime: ['createdAt'],
      exists: false,
    }], 'firestore.invite');
    return id;
  }
  async acceptInvite(id, didactic = false) {
    await this.commit([{
      path: `invites/${id}`,
      data: { status: 'accepted', toDidactic: didactic },
      serverTime: ['respondedAt'],
      mask: true,
    }], 'firestore.inviteAccept');
  }
  play(gameId, move) { return this.call('playMove', { gameId, move }); }
}

export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
