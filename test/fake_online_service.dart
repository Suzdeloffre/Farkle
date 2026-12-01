import 'dart:async';

import 'package:farkle/online/online_service.dart';

/// Parties en ligne en mémoire. Les coups sont enregistrés (le serveur, lui,
/// est testé dans functions/) ; [refuseWith] simule un refus du serveur.
class FakeOnlineService implements OnlineService {
  final Map<String, OnlineGame> games = {};
  final List<HistoryEntry> entries = [];
  final List<String> moves = [];
  String? refuseWith;
  final _changes = StreamController<void>.broadcast();

  void put(OnlineGame g) {
    games[g.id] = g;
    _changes.add(null);
  }

  /// Valeur actuelle puis chaque changement (abonnement immédiat, pour ne
  /// manquer aucun changement).
  Stream<T> _watch<T>(T Function() read) {
    StreamSubscription<void>? sub;
    late final StreamController<T> c;
    c = StreamController<T>(
      onListen: () {
        c.add(read());
        sub = _changes.stream.listen((_) => c.add(read()));
      },
      onCancel: () => sub?.cancel(),
    );
    return c.stream;
  }

  @override
  Stream<List<OnlineGame>> activeGames() =>
      _watch(() => games.values.where((g) => !g.isOver).toList());

  @override
  Stream<OnlineGame?> game(String id) => _watch(() => games[id]);

  @override
  Stream<List<HistoryEntry>> history() => _watch(() => entries);

  Future<void> _record(String move) async {
    final refusal = refuseWith;
    if (refusal != null) throw OnlineMoveException(refusal);
    moves.add(move);
  }

  @override
  Future<void> roll(String gameId) => _record('roll');
  @override
  Future<void> rerollAll(String gameId) => _record('rerollAll');
  @override
  Future<void> keepAndReroll(String gameId, Set<int> selection) =>
      _record('keep ${(selection.toList()..sort()).join(',')}');
  @override
  Future<void> bank(String gameId, Set<int> selection) =>
      _record('bank ${(selection.toList()..sort()).join(',')}');
  @override
  Future<void> abandon(String gameId) => _record('abandon');
}

/// Partie de test entre [me] et « bob », au tour de [current].
OnlineGame sampleGame({
  required String me,
  String id = 'g1',
  String current = '',
  List<int> dice = const [1, 2, 3, 4, 6, 6],
  bool rolled = true,
  bool myDidactic = true,
  OnlineStatus status = OnlineStatus.active,
  String? winner,
}) => OnlineGame.fromMap(id, {
  'players': [me, 'bob'],
  'pseudos': {me: 'Moi', 'bob': 'Bob'},
  'didactic': {me: myDidactic, 'bob': false},
  'scores': {me: 300, 'bob': 450},
  'turns': {
    me: [300],
    'bob': [450],
  },
  'current': current.isEmpty ? me : current,
  'first': me,
  'round': 2,
  'turn': {
    'dice': dice,
    'locked': <int>[],
    'turnScore': 0,
    'phase': rolled ? 'choosing' : 'awaitingRoll',
    'isFirstRoll': true,
  },
  'status': status.name,
  'winner': winner,
  'lastEvent': {'type': 'banked', 'by': 'bob', 'points': 450},
});
