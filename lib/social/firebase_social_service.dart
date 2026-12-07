import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../online/shared_stream.dart';
import 'social_service.dart';

/// Amis et invitations dans Firestore.
///
/// - `friendships/{uidA_uidB}` : { users: [uidA, uidB] triés, requester,
///   status: pending | accepted, createdAt, acceptedAt } ;
/// - `invites/{id}` : { from, to, fromDidactic, toDidactic, status, createdAt,
///   respondedAt }. Une invitation expire [inviteLifetime] après createdAt
///   (vérifié aussi par les règles au moment d'accepter).
///
/// Les règles Firestore vérifient chaque écriture (on ne peut inviter qu'un
/// ami, seul le destinataire accepte, etc.).
class FirebaseSocialService implements SocialService {
  FirebaseSocialService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  // Pseudos are read once per session; concurrent reads share one request.
  final Map<String, Future<String>> _pseudoCache = {};

  /// One Firestore listener per piece of data, shared by every screen.
  final _shared = SharedStreams();

  /// Listeners opened so far (diagnostics and tests).
  int get openedListeners => _shared.opened;

  String get _me {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw const SocialException('Vous n’êtes pas connecté.');
    return uid;
  }

  Future<String> _pseudoOf(String uid) =>
      _pseudoCache.putIfAbsent(uid, () async {
        try {
          final snap = await _db.collection('users').doc(uid).get();
          return (snap.data()?['pseudo'] as String?) ?? 'Joueur supprimé';
        } on Object {
          _pseudoCache.remove(uid); // retry next time
          rethrow;
        }
      });

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseException catch (e) {
      throw SocialException(
        e.code == 'permission-denied'
            ? 'Action refusée.'
            : 'Erreur réseau ou serveur, réessayez.',
      );
    }
  }

  // ── Amis ──────────────────────────────────────────────────────────────────

  @override
  Stream<List<Friendship>> friendships() {
    final me = _me;
    return _shared.of('friends/$me', () => _friendships(me));
  }

  Stream<List<Friendship>> _friendships(String me) {
    return _db
        .collection('friendships')
        .where('users', arrayContains: me)
        .snapshots()
        .asyncMap(
          (snap) => Future.wait(
            snap.docs.map((d) async {
              final data = d.data();
              final users = List<String>.from(data['users'] as List);
              final other = users.firstWhere((u) => u != me);
              return Friendship(
                id: d.id,
                otherUid: other,
                otherPseudo: await _pseudoOf(other),
                status: data['status'] == 'accepted'
                    ? FriendshipStatus.accepted
                    : FriendshipStatus.pending,
                sentByMe: data['requester'] == me,
              );
            }),
          ),
        );
  }

  @override
  Future<void> sendFriendRequest(String pseudo) => _guard(() async {
    final me = _me;
    final lower = pseudo.trim().toLowerCase();
    final owner = await _db.collection('pseudos').doc(lower).get();
    final other = owner.data()?['uid'] as String?;
    if (other == null) {
      throw const SocialException('Aucun joueur ne porte ce pseudo.');
    }
    if (other == me) {
      throw const SocialException('C’est votre propre pseudo.');
    }
    final ref = _db.collection('friendships').doc(pairId(me, other));
    final existing = await ref.get();
    final data = existing.data();
    if (data != null) {
      if (data['status'] == 'accepted') {
        throw const SocialException('Vous êtes déjà amis.');
      }
      if (data['requester'] == me) {
        throw const SocialException('Demande déjà envoyée.');
      }
      // L'autre joueur m'avait déjà demandé : j'accepte.
      await _accept(ref);
      return;
    }
    final users = [me, other]..sort();
    await ref.set({
      'users': users,
      'requester': me,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
  });

  Future<void> _accept(DocumentReference<Map<String, dynamic>> ref) =>
      ref.update({
        'status': 'accepted',
        'acceptedAt': FieldValue.serverTimestamp(),
      });

  @override
  Future<void> acceptFriendRequest(String friendshipId) =>
      _guard(() => _accept(_db.collection('friendships').doc(friendshipId)));

  @override
  Future<void> removeFriendship(String friendshipId) =>
      _guard(() => _db.collection('friendships').doc(friendshipId).delete());

  // ── Invitations ───────────────────────────────────────────────────────────

  Invite _toInvite(
    String id,
    Map<String, dynamic> d,
    String me,
    String pseudo,
  ) => Invite(
    id: id,
    fromUid: d['from'] as String,
    toUid: d['to'] as String,
    otherPseudo: pseudo,
    fromDidactic: d['fromDidactic'] as bool,
    toDidactic: d['toDidactic'] as bool?,
    status: InviteStatus.values.byName(d['status'] as String),
    // createdAt est nul tant que l'écriture locale n'est pas confirmée.
    expiresAt: ((d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now()).add(
      inviteLifetime,
    ),
    sentByMe: d['from'] == me,
  );

  @override
  Stream<List<Invite>> pendingInvites() {
    final me = _me;
    return _shared.of('invites/$me', () => _pendingInvites(me));
  }

  Stream<List<Invite>> _pendingInvites(String me) {
    Stream<List<Invite>> query(String field, String otherField) => _db
        .collection('invites')
        .where(field, isEqualTo: me)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .asyncMap(
          (snap) => Future.wait(
            snap.docs.map(
              (d) async => _toInvite(
                d.id,
                d.data(),
                me,
                await _pseudoOf(d.data()[otherField] as String),
              ),
            ),
          ),
        );

    // Fusion des invitations reçues et envoyées.
    final controller = StreamController<List<Invite>>();
    var received = <Invite>[];
    var sent = <Invite>[];
    void emit() => controller.add(
      [...received, ...sent].where((i) => !i.isExpired).toList()
        ..sort((a, b) => b.expiresAt.compareTo(a.expiresAt)),
    );
    final subs = <StreamSubscription<List<Invite>>>[];
    controller
      ..onListen = () {
        subs
          ..add(
            query('to', 'from').listen((v) {
              received = v;
              emit();
            }, onError: controller.addError),
          )
          ..add(
            query('from', 'to').listen((v) {
              sent = v;
              emit();
            }, onError: controller.addError),
          );
      }
      ..onCancel = () async {
        for (final s in subs) {
          await s.cancel();
        }
      };
    return controller.stream;
  }

  @override
  Future<void> sendInvite(String friendUid, {required bool didactic}) =>
      _guard(() async {
        final me = _me;
        // Une seule invitation en attente à la fois vers le même ami.
        final already = await _db
            .collection('invites')
            .where('from', isEqualTo: me)
            .where('to', isEqualTo: friendUid)
            .where('status', isEqualTo: 'pending')
            .get();
        final stillValid = already.docs.any((d) {
          final created = (d.data()['createdAt'] as Timestamp?)?.toDate();
          return created == null ||
              created.add(inviteLifetime).isAfter(DateTime.now());
        });
        if (stillValid) {
          throw const SocialException('Une invitation est déjà en attente.');
        }
        await _db.collection('invites').add({
          'from': me,
          'to': friendUid,
          'fromDidactic': didactic,
          'status': 'pending',
          'createdAt': FieldValue.serverTimestamp(),
        });
      });

  Future<void> _respond(String id, Map<String, Object?> changes) => _guard(
    () => _db.collection('invites').doc(id).update({
      ...changes,
      'respondedAt': FieldValue.serverTimestamp(),
    }),
  );

  @override
  Future<void> acceptInvite(String inviteId, {required bool didactic}) =>
      _respond(inviteId, {'status': 'accepted', 'toDidactic': didactic});

  @override
  Future<void> declineInvite(String inviteId) =>
      _respond(inviteId, {'status': 'declined'});

  @override
  Future<void> cancelInvite(String inviteId) =>
      _respond(inviteId, {'status': 'cancelled'});
}
