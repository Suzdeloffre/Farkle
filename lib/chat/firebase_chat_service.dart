import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_crypto.dart';
import 'chat_service.dart';

/// Chat over Firestore: only ciphertext is stored there.
class FirebaseChatService implements ChatService {
  FirebaseChatService({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// At most this many devices per player receive an envelope (the most
  /// recently connected ones), which also bounds the size of a message.
  static const maxDevicesPerUser = 5;

  ({String id, ChatKeyPair keys})? _identity;

  /// Device identity, created on first use and kept in local preferences.
  Future<({String id, ChatKeyPair keys})> _loadIdentity() async {
    final cached = _identity;
    if (cached != null) return cached;
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString('chat.deviceId');
    var priv = prefs.getString('chat.priv');
    var pub = prefs.getString('chat.pub');
    if (id == null || priv == null || pub == null) {
      final kp = await ChatCrypto.newKeyPair();
      id = ChatCrypto.randomDeviceId();
      priv = base64Encode(kp.privateKey);
      pub = base64Encode(kp.publicKey);
      await prefs.setString('chat.deviceId', id);
      await prefs.setString('chat.priv', priv);
      await prefs.setString('chat.pub', pub);
    }
    return _identity = (
      id: id,
      keys: ChatKeyPair(
        privateKey: base64Decode(priv),
        publicKey: base64Decode(pub),
      ),
    );
  }

  @override
  Future<void> registerDevice(String uid) async {
    final me = await _loadIdentity();
    await _db.doc('users/$uid/chatDevices/${me.id}').set({
      'pub': base64Encode(me.keys.publicKey),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Stream<List<ChatMessage>> messages(String gameId) {
    final cache = <String, String?>{};
    return _db
        .collection('games/$gameId/chat')
        .orderBy('sentAt')
        .snapshots()
        .asyncMap((snap) async {
          final me = await _loadIdentity();
          final out = <ChatMessage>[];
          for (final doc in snap.docs) {
            final d = doc.data();
            final from = d['from'] as String? ?? '';
            if (!cache.containsKey(doc.id)) {
              try {
                cache[doc.id] = await ChatCrypto.open(
                  message: SealedMessage(
                    nonce: d['nonce'] as String? ?? '',
                    ct: d['ct'] as String? ?? '',
                    eph: d['eph'] as String? ?? '',
                    keys: Map<String, String>.from(
                      (d['keys'] as Map?) ?? const {},
                    ),
                  ),
                  gameId: gameId,
                  from: from,
                  deviceId: me.id,
                  keyPair: me.keys,
                );
              } on ChatCryptoException {
                cache[doc.id] = null;
              }
            }
            out.add(
              ChatMessage(
                id: doc.id,
                from: from,
                sentAt: (d['sentAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
                text: cache[doc.id],
                seenBy: List<String>.from((d['seenBy'] as List?) ?? const []),
              ),
            );
          }
          return out;
        });
  }

  @override
  Future<void> send({
    required String gameId,
    required String me,
    required List<String> players,
    required String text,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || trimmed.runes.length > chatMaxLength) {
      throw ArgumentError('Message vide ou trop long');
    }
    final identity = await _loadIdentity();
    final recipients = <String, Uint8List>{
      identity.id: identity.keys.publicKey,
    };
    for (final uid in players) {
      final devices = await _db
          .collection('users/$uid/chatDevices')
          .orderBy('updatedAt', descending: true)
          .limit(maxDevicesPerUser)
          .get();
      for (final d in devices.docs) {
        final pub = d.data()['pub'];
        if (pub is String) recipients[d.id] = base64Decode(pub);
      }
    }
    final sealed = await ChatCrypto.seal(
      text: trimmed,
      gameId: gameId,
      from: me,
      recipients: recipients,
    );
    await _db.collection('games/$gameId/chat').add({
      'from': me,
      'sentAt': FieldValue.serverTimestamp(),
      'nonce': sealed.nonce,
      'ct': sealed.ct,
      'eph': sealed.eph,
      'keys': sealed.keys,
      'seenBy': [me],
    });
  }

  @override
  Future<void> markSeen({
    required String gameId,
    required String me,
    required List<String> messageIds,
  }) async {
    if (messageIds.isEmpty) return;
    final batch = _db.batch();
    for (final id in messageIds) {
      batch.update(_db.doc('games/$gameId/chat/$id'), {
        'seenBy': FieldValue.arrayUnion([me]),
      });
    }
    await batch.commit();
  }
}
