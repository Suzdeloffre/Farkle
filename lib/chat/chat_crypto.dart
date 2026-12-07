import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Thrown when a message cannot be opened on this device.
class ChatCryptoException implements Exception {
  const ChatCryptoException(this.reason);

  /// 'no-envelope' (nothing wrapped for this device) or 'corrupted'.
  final String reason;

  @override
  String toString() => 'ChatCryptoException($reason)';
}

/// X25519 key pair of one device (the private key never leaves the device).
class ChatKeyPair {
  const ChatKeyPair({required this.privateKey, required this.publicKey});

  final Uint8List privateKey;
  final Uint8List publicKey;
}

/// Encrypted message, as stored in `games/{id}/chat/{msgId}` (base64 fields).
class SealedMessage {
  const SealedMessage({
    required this.nonce,
    required this.ct,
    required this.eph,
    required this.keys,
  });

  /// AES-GCM nonce of the text.
  final String nonce;

  /// Text encrypted with the message key (ciphertext + 16-byte tag).
  final String ct;

  /// Ephemeral X25519 public key used to wrap the message key.
  final String eph;

  /// deviceId -> message key wrapped for that device (nonce + ciphertext + tag).
  final Map<String, String> keys;
}

/// End-to-end encryption of chat messages.
///
/// One random AES-256-GCM key per message encrypts the text once. That key is
/// wrapped for every device of every player: X25519 with an ephemeral key,
/// HKDF-SHA256 (salt = ephemeral public key, info = protocol + deviceId),
/// then AES-256-GCM. The game id and the sender are authenticated data, so a
/// message cannot be replayed in another game or under another sender.
class ChatCrypto {
  ChatCrypto._();

  static final _x25519 = X25519();
  static final _aes = AesGcm.with256bits();
  static final _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
  static final _random = Random.secure();

  static const _protocol = 'farkle-chat-v1';

  static Uint8List _randomBytes(int n) =>
      Uint8List.fromList(List<int>.generate(n, (_) => _random.nextInt(256)));

  /// Random identifier of a device (96 bits, URL-safe).
  static String randomDeviceId() => base64Url.encode(_randomBytes(12));

  static String _b64(List<int> b) => base64Encode(b);
  static Uint8List _unb64(String s) {
    try {
      return base64Decode(s);
    } on FormatException {
      throw const ChatCryptoException('corrupted');
    }
  }

  static Future<ChatKeyPair> newKeyPair() async {
    final kp = await _x25519.newKeyPair();
    final pub = await kp.extractPublicKey();
    return ChatKeyPair(
      privateKey: Uint8List.fromList(await kp.extractPrivateKeyBytes()),
      publicKey: Uint8List.fromList(pub.bytes),
    );
  }

  static List<int> _aad(String gameId, String from) =>
      utf8.encode('$_protocol|$gameId|$from');

  static Future<SecretKey> _wrapKey(
    SecretKey shared,
    Uint8List eph,
    String deviceId,
  ) => _hkdf.deriveKey(
    secretKey: shared,
    nonce: eph,
    info: utf8.encode('$_protocol|wrap|$deviceId'),
  );

  /// Encrypts [text] for every device in [recipients] (deviceId -> public key).
  static Future<SealedMessage> seal({
    required String text,
    required String gameId,
    required String from,
    required Map<String, Uint8List> recipients,
  }) async {
    final messageKey = await _aes.newSecretKey();
    final box = await _aes.encrypt(
      utf8.encode(text),
      secretKey: messageKey,
      aad: _aad(gameId, from),
    );
    final keyBytes = await messageKey.extractBytes();

    final eph = await _x25519.newKeyPair();
    final ephPub = Uint8List.fromList((await eph.extractPublicKey()).bytes);
    final keys = <String, String>{};
    for (final entry in recipients.entries) {
      final shared = await _x25519.sharedSecretKey(
        keyPair: eph,
        remotePublicKey: SimplePublicKey(entry.value, type: KeyPairType.x25519),
      );
      final wrapKey = await _wrapKey(shared, ephPub, entry.key);
      final wrapped = await _aes.encrypt(
        keyBytes,
        secretKey: wrapKey,
        aad: utf8.encode('$_protocol|wrap|${entry.key}'),
      );
      keys[entry.key] = _b64(wrapped.concatenation());
    }
    return SealedMessage(
      nonce: _b64(box.nonce),
      ct: _b64([...box.cipherText, ...box.mac.bytes]),
      eph: _b64(ephPub),
      keys: keys,
    );
  }

  /// Decrypts a message on the device [deviceId] ; throws [ChatCryptoException]
  /// when no envelope exists for it or when anything was altered.
  static Future<String> open({
    required SealedMessage message,
    required String gameId,
    required String from,
    required String deviceId,
    required ChatKeyPair keyPair,
  }) async {
    final wrapped = message.keys[deviceId];
    if (wrapped == null) throw const ChatCryptoException('no-envelope');
    try {
      final eph = _unb64(message.eph);
      final mine = SimpleKeyPairData(
        keyPair.privateKey,
        publicKey: SimplePublicKey(keyPair.publicKey, type: KeyPairType.x25519),
        type: KeyPairType.x25519,
      );
      final shared = await _x25519.sharedSecretKey(
        keyPair: mine,
        remotePublicKey: SimplePublicKey(eph, type: KeyPairType.x25519),
      );
      final wrapKey = await _wrapKey(shared, eph, deviceId);
      final keyBytes = await _aes.decrypt(
        SecretBox.fromConcatenation(
          _unb64(wrapped),
          nonceLength: 12,
          macLength: 16,
        ),
        secretKey: wrapKey,
        aad: utf8.encode('$_protocol|wrap|$deviceId'),
      );
      final ct = _unb64(message.ct);
      if (ct.length < 16) throw const ChatCryptoException('corrupted');
      final clear = await _aes.decrypt(
        SecretBox(
          ct.sublist(0, ct.length - 16),
          nonce: _unb64(message.nonce),
          mac: Mac(ct.sublist(ct.length - 16)),
        ),
        secretKey: SecretKey(keyBytes),
        aad: _aad(gameId, from),
      );
      return utf8.decode(clear);
    } on ChatCryptoException {
      rethrow;
    } on Object {
      // Bad tag, bad length, bad UTF-8: all mean "altered or not for us".
      throw const ChatCryptoException('corrupted');
    }
  }
}
