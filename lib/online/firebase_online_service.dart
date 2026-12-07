import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'online_service.dart';
import 'shared_stream.dart';

/// Parties en ligne : lecture en direct dans Firestore, coups envoyés à la
/// Cloud Function `playMove` (région Paris), seule à pouvoir modifier une
/// partie.
class FirebaseOnlineService implements OnlineService {
  FirebaseOnlineService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    FirebaseFunctions? functions,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _db = firestore ?? FirebaseFirestore.instance,
       _functions =
           functions ?? FirebaseFunctions.instanceFor(region: 'europe-west9');

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  String get _me => _auth.currentUser!.uid;

  /// One Firestore listener per piece of data, shared by every screen.
  final _shared = SharedStreams();

  /// Listeners opened so far (diagnostics and tests).
  int get openedListeners => _shared.opened;

  @override
  Stream<List<OnlineGame>> activeGames() {
    final me = _me;
    return _shared.of(
      'active/$me',
      () => _db
          .collection('games')
          .where('players', arrayContains: me)
          .where('status', isEqualTo: 'active')
          .snapshots()
          .map(
            (s) => [for (final d in s.docs) OnlineGame.fromMap(d.id, d.data())],
          ),
    );
  }

  @override
  Stream<OnlineGame?> game(String id) => _shared.of(
    'game/$id',
    () => _db.collection('games').doc(id).snapshots().map((s) {
      final data = s.data();
      return data == null ? null : OnlineGame.fromMap(s.id, data);
    }),
  );

  @override
  Stream<List<HistoryEntry>> history() => _shared.of('history/$_me', _history);

  Stream<List<HistoryEntry>> _history() => _db
      .collection('users/$_me/history')
      .orderBy('finishedAt', descending: true)
      .limit(50)
      .snapshots()
      .map(
        (s) => [
          for (final d in s.docs)
            HistoryEntry(
              gameId: d.id,
              opponentPseudo: d.data()['opponentPseudo'] as String? ?? 'Joueur',
              won:
                  d.data()['won'] as bool? ??
                  ((d.data()['rank'] as num?)?.toInt() == 1),
              myScore:
                  (d.data()['myScore'] as num?)?.toInt() ??
                  ((d.data()['scores'] as Map?)?[_me] as num?)?.toInt() ??
                  0,
              opponentScore: (d.data()['opponentScore'] as num?)?.toInt() ?? 0,
              myDidactic: d['myDidactic'] as bool? ?? true,
              opponentDidactic: d['opponentDidactic'] as bool? ?? true,
              abandoned: d['abandoned'] as bool? ?? false,
              timeout: d.data()['timeout'] as bool? ?? false,
              finishedAt: (d.data()['finishedAt'] as Timestamp?)?.toDate(),
              isGroup: d.data()['kind'] == 'group',
              rank: (d.data()['rank'] as num?)?.toInt(),
              scores: {
                for (final e in (d.data()['scores'] as Map? ?? {}).entries)
                  e.key as String: (e.value as num).toInt(),
              },
              pseudos: {
                for (final e in (d.data()['pseudos'] as Map? ?? {}).entries)
                  e.key as String: (e.value as String?) ?? 'Joueur',
              },
              removed: List<String>.from(
                d.data()['removed'] as List? ?? const [],
              ),
            ),
        ],
      );

  Future<void> _play(String gameId, Map<String, Object> move) async {
    try {
      await _functions.httpsCallable('playMove').call<Object?>({
        'gameId': gameId,
        'move': move,
      });
    } on FirebaseFunctionsException catch (e) {
      final details = e.details;
      final code = details is Map && details['code'] is String
          ? details['code'] as String
          : e.code;
      throw OnlineMoveException(code);
    } on FirebaseException {
      throw const OnlineMoveException('network');
    }
  }

  @override
  Future<void> roll(String gameId) => _play(gameId, {'type': 'roll'});

  @override
  Future<void> rerollAll(String gameId) => _play(gameId, {'type': 'rerollAll'});

  @override
  Future<void> keepAndReroll(String gameId, Set<int> selection) => _play(
    gameId,
    {'type': 'keepAndReroll', 'selection': selection.toList()..sort()},
  );

  @override
  Future<void> bank(String gameId, Set<int> selection) =>
      _play(gameId, {'type': 'bank', 'selection': selection.toList()..sort()});

  @override
  Future<void> abandon(String gameId) => _play(gameId, {'type': 'abandon'});

  // ── Sélection en direct, réveil, présence ────────────────────────────────

  DocumentReference<Map<String, dynamic>> _live(String gameId) =>
      _db.doc('games/$gameId/live/state');

  @override
  Future<void> select(String gameId, Set<int> selection) async {
    try {
      await _live(gameId).set({
        'by': _me,
        'selection': selection.toList()..sort(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException {
      // La sélection en direct est un confort : une erreur est sans gravité.
    }
  }

  @override
  Stream<LiveSelection?> liveSelection(String gameId) =>
      _live(gameId).snapshots().map((s) {
        final d = s.data();
        if (d == null) return null;
        return LiveSelection(
          by: d['by'] as String,
          selection: {
            for (final i in (d['selection'] as List? ?? const []))
              (i as num).toInt(),
          },
        );
      });

  @override
  Future<void> warmup(String gameId) async {
    try {
      await _functions.httpsCallable('playMove').call<Object?>({
        'gameId': gameId,
        'warmup': true,
      });
    } on Object {
      // Simple réveil : on ignore tout échec.
    }
  }

  CollectionReference<Map<String, dynamic>> _presence(bool table, String id) =>
      _db.collection('${table ? 'tables' : 'games'}/$id/presence');

  @override
  Future<void> heartbeat({required bool table, required String id}) async {
    try {
      await _presence(
        table,
        id,
      ).doc(_me).set({'lastSeen': FieldValue.serverTimestamp()});
    } on FirebaseException {
      // Présence : sans gravité.
    }
  }

  @override
  Stream<Map<String, DateTime>> presence({
    required bool table,
    required String id,
  }) => _presence(table, id).snapshots().map((s) {
    final seen = <String, DateTime>{};
    for (final d in s.docs) {
      final t = (d.data()['lastSeen'] as Timestamp?)?.toDate();
      if (t != null) seen[d.id] = t;
    }
    return seen;
  });

  // ── Parties en groupe ────────────────────────────────────────────────────

  Future<T> _call<T>(String name, Map<String, Object?> data) async {
    try {
      final r = await _functions.httpsCallable(name).call<Object?>(data);
      return r.data as T;
    } on FirebaseFunctionsException catch (e) {
      final details = e.details;
      final code = details is Map && details['code'] is String
          ? details['code'] as String
          : e.code;
      throw OnlineMoveException(code);
    } on FirebaseException {
      throw const OnlineMoveException('network');
    }
  }

  @override
  Stream<List<OnlineTable>> myTables() {
    final me = _me;
    return _shared.of(
      'tables/$me',
      () => _db
          .collection('tables')
          .where('members', arrayContains: me)
          .snapshots()
          .map(
            (s) =>
                [for (final d in s.docs) OnlineTable.fromMap(d.id, d.data())]
                    .where((t) => t.status == TableStatus.lobby && !t.isExpired)
                    .toList(),
          ),
    );
  }

  @override
  Stream<OnlineTable?> table(String id) => _shared.of(
    'table/$id',
    () => _db.collection('tables').doc(id).snapshots().map((s) {
      final data = s.data();
      return data == null ? null : OnlineTable.fromMap(s.id, data);
    }),
  );

  @override
  Future<String> createTable({
    required List<String> invitees,
    required bool didactic,
  }) async {
    final r = await _call<Map<Object?, Object?>>('createTable', {
      'invitees': invitees,
      'didactic': didactic,
    });
    return r['tableId'] as String;
  }

  @override
  Future<void> respondTable(
    String tableId, {
    required bool accept,
    bool? didactic,
  }) => _call<Object?>('respondTable', {
    'tableId': tableId,
    'accept': accept,
    'didactic': ?didactic,
  });

  @override
  Future<String> startTable(String tableId) async {
    final r = await _call<Map<Object?, Object?>>('startTable', {
      'tableId': tableId,
    });
    return r['gameId'] as String;
  }

  @override
  Future<void> cancelTable(String tableId) =>
      _call<Object?>('cancelTable', {'tableId': tableId});

  @override
  Future<void> removeFromTable(String tableId, String uid) =>
      _call<Object?>('removePlayer', {'tableId': tableId, 'uid': uid});

  @override
  Future<void> removeFromGame(String gameId, String uid) =>
      _call<Object?>('removePlayer', {'gameId': gameId, 'uid': uid});

  @override
  Future<void> keepPlayer(String gameId, String uid) =>
      _call<Object?>('keepPlayer', {'gameId': gameId, 'uid': uid});

  @override
  Future<void> claimTimeout(String gameId) =>
      _call<Object?>('claimTimeout', {'gameId': gameId});
}
