// Node implementation of the chat protocol (lib/chat/chat_crypto.dart,
// farkle-chat-v1): used to check interoperability with the app and to
// simulate chat traffic. X25519 + HKDF-SHA256 + AES-256-GCM.
import {
  createCipheriv, createDecipheriv, createPrivateKey, createPublicKey,
  diffieHellman, generateKeyPairSync, hkdfSync, randomBytes,
} from 'node:crypto';

const PROTOCOL = 'farkle-chat-v1';
const b64 = (b) => Buffer.from(b).toString('base64');
const unb64 = (s) => Buffer.from(s, 'base64');
const toUrl = (b) => Buffer.from(b).toString('base64url');

const pubKey = (raw) => createPublicKey({ key: { kty: 'OKP', crv: 'X25519', x: toUrl(raw) }, format: 'jwk' });

/** New device key pair, raw 32-byte keys (as the app stores them). */
export function newKeyPair() {
  const { privateKey, publicKey } = generateKeyPairSync('x25519');
  const jwk = privateKey.export({ format: 'jwk' });
  return { privateKey: Buffer.from(jwk.d, 'base64url'), publicKey: Buffer.from(jwk.x, 'base64url') };
}

const privKey = (kp) => createPrivateKey({
  key: { kty: 'OKP', crv: 'X25519', d: toUrl(kp.privateKey), x: toUrl(kp.publicKey) }, format: 'jwk',
});

function gcmEncrypt(key, plain, aad) {
  const nonce = randomBytes(12);
  const c = createCipheriv('aes-256-gcm', key, nonce);
  c.setAAD(aad);
  const ct = Buffer.concat([c.update(plain), c.final()]);
  return { nonce, ct, tag: c.getAuthTag() };
}

function gcmDecrypt(key, nonce, ct, tag, aad) {
  const d = createDecipheriv('aes-256-gcm', key, nonce);
  d.setAAD(aad);
  d.setAuthTag(tag);
  return Buffer.concat([d.update(ct), d.final()]);
}

const wrapInfo = (deviceId) => Buffer.from(`${PROTOCOL}|wrap|${deviceId}`);
const wrapKey = (shared, ephPub, deviceId) => Buffer.from(hkdfSync('sha256', shared, ephPub, wrapInfo(deviceId), 32));
const msgAad = (gameId, from) => Buffer.from(`${PROTOCOL}|${gameId}|${from}`);

/** recipients: { deviceId: rawPublicKey } -> { nonce, ct, eph, keys } (base64). */
export function seal({ text, gameId, from, recipients }) {
  const messageKey = randomBytes(32);
  const box = gcmEncrypt(messageKey, Buffer.from(text, 'utf8'), msgAad(gameId, from));
  const eph = generateKeyPairSync('x25519');
  const ephPub = Buffer.from(eph.publicKey.export({ format: 'jwk' }).x, 'base64url');
  const keys = {};
  for (const [deviceId, pub] of Object.entries(recipients)) {
    const shared = diffieHellman({ privateKey: eph.privateKey, publicKey: pubKey(pub) });
    const w = gcmEncrypt(wrapKey(shared, ephPub, deviceId), messageKey, wrapInfo(deviceId));
    keys[deviceId] = b64(Buffer.concat([w.nonce, w.ct, w.tag]));
  }
  return { nonce: b64(box.nonce), ct: b64(Buffer.concat([box.ct, box.tag])), eph: b64(ephPub), keys };
}

/** Opens a message on device [deviceId]; throws if absent or altered. */
export function open({ message, gameId, from, deviceId, keyPair }) {
  const wrapped = message.keys?.[deviceId];
  if (!wrapped) throw new Error('no-envelope');
  const ephPub = unb64(message.eph);
  const shared = diffieHellman({ privateKey: privKey(keyPair), publicKey: pubKey(ephPub) });
  const w = unb64(wrapped);
  const messageKey = gcmDecrypt(wrapKey(shared, ephPub, deviceId), w.subarray(0, 12), w.subarray(12, w.length - 16), w.subarray(w.length - 16), wrapInfo(deviceId));
  const ct = unb64(message.ct);
  return gcmDecrypt(messageKey, unb64(message.nonce), ct.subarray(0, ct.length - 16), ct.subarray(ct.length - 16), msgAad(gameId, from)).toString('utf8');
}
