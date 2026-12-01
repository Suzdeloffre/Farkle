import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'online_service.dart';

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

  @override
  Stream<List<OnlineGame>> activeGames() => _db
      .collection('games')
      .where('players', arrayContains: _me)
      .where('status', isEqualTo: 'active')
      .snapshots()
      .map((s) => [for (final d in s.docs) OnlineGame.fromMap(d.id, d.data())]);

  @override
  Stream<OnlineGame?> game(String id) =>
      _db.collection('games').doc(id).snapshots().map((s) {
        final data = s.data();
        return data == null ? null : OnlineGame.fromMap(s.id, data);
      });

  @override
  Stream<List<HistoryEntry>> history() => _db
      .collection('users/$_me/history')
      .orderBy('finishedAt', descending: true)
      .limit(50)
      .snapshots()
      .map(
        (s) => [
          for (final d in s.docs)
            HistoryEntry(
              gameId: d.id,
              opponentPseudo: d['opponentPseudo'] as String? ?? 'Joueur',
              won: d['won'] as bool,
              myScore: (d['myScore'] as num).toInt(),
              opponentScore: (d['opponentScore'] as num).toInt(),
              myDidactic: d['myDidactic'] as bool? ?? true,
              opponentDidactic: d['opponentDidactic'] as bool? ?? true,
              abandoned: d['abandoned'] as bool? ?? false,
              timeout: d.data()['timeout'] as bool? ?? false,
              finishedAt: (d.data()['finishedAt'] as Timestamp?)?.toDate(),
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
}
