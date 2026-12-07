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

  /// Nombre d'écoutes de `activeGames` en cours (test A-25).
  int activeGamesListeners = 0;

  @override
  Stream<List<OnlineGame>> activeGames() {
    final inner = _watch(() => games.values.where((g) => !g.isOver).toList());
    late final StreamController<List<OnlineGame>> c;
    StreamSubscription<List<OnlineGame>>? sub;
    c = StreamController<List<OnlineGame>>(
      onListen: () {
        activeGamesListeners++;
        sub = inner.listen(c.add);
      },
      onCancel: () {
        activeGamesListeners--;
        return sub?.cancel();
      },
    );
    return c.stream;
  }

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

  // ── Sélection en direct, réveil, présence ────────────────────────────────

  /// Sélections publiées par le joueur local, dans l'ordre.
  final List<String> selections = [];
  final List<String> warmups = [];
  /// Présences ouvertes par le joueur local (« table:t1 », « game:g1 »).
  final Set<String> presentOn = {};
  final List<String> presenceLog = [];
  LiveSelection? live;
  final Map<String, Set<String>> presences = {};

  /// Simule la sélection d'un autre joueur.
  void setLive(LiveSelection? l) {
    live = l;
    _changes.add(null);
  }

  void setPresence(String key, Set<String> m) {
    presences[key] = m;
    _changes.add(null);
  }

  @override
  Future<void> select(String gameId, Set<int> selection) async =>
      selections.add((selection.toList()..sort()).join(','));

  @override
  Stream<LiveSelection?> liveSelection(String gameId) => _watch(() => live);

  @override
  Future<void> warmup(String gameId) async => warmups.add(gameId);

  @override
  Future<void> enterPresence({required bool table, required String id}) async {
    final key = '${table ? 'table' : 'game'}:$id';
    presentOn.add(key);
    presenceLog.add('enter $key');
  }

  @override
  Future<void> leavePresence({required bool table, required String id}) async {
    final key = '${table ? 'table' : 'game'}:$id';
    presentOn.remove(key);
    presenceLog.add('leave $key');
  }

  @override
  Stream<Set<String>> presence({required bool table, required String id}) =>
      _watch(() => presences['${table ? 'table' : 'game'}:$id'] ?? <String>{});

  // ── Parties en groupe ────────────────────────────────────────────────────

  final Map<String, OnlineTable> tables = {};

  /// Appels de groupe, pour les vérifier : « create a,b », « start t1 »…
  final List<String> calls = [];

  void putTable(OnlineTable t) {
    tables[t.id] = t;
    _changes.add(null);
  }

  @override
  Stream<List<OnlineTable>> myTables() => _watch(
    () => tables.values.where((t) => t.status == TableStatus.lobby).toList(),
  );

  @override
  Stream<OnlineTable?> table(String id) => _watch(() => tables[id]);

  @override
  Future<String> createTable({
    required List<String> invitees,
    required bool didactic,
  }) async {
    calls.add(
      'create ${invitees.join(',')} ${didactic ? 'didactic' : 'strict'}',
    );
    return 't1';
  }

  @override
  Future<void> respondTable(
    String tableId, {
    required bool accept,
    bool? didactic,
  }) async => calls.add('respond $tableId ${accept ? 'yes' : 'no'}');

  @override
  Future<String> startTable(String tableId) async {
    calls.add('start $tableId');
    return tableId;
  }

  @override
  Future<void> cancelTable(String tableId) async =>
      calls.add('cancel $tableId');

  @override
  Future<void> removeFromTable(String tableId, String uid) async =>
      calls.add('removeTable $tableId $uid');

  @override
  Future<void> removeFromGame(String gameId, String uid) async =>
      calls.add('removeGame $gameId $uid');

  @override
  Future<void> keepPlayer(String gameId, String uid) async =>
      calls.add('keep $gameId $uid');

  @override
  Future<void> claimTimeout(String gameId) async => calls.add('claim $gameId');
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

/// Partie de groupe de test : [me], « bob » et « cat » (+ « dan » si [four]).
OnlineGame sampleGroupGame({
  required String me,
  String id = 't1',
  String? current,
  String host = '',
  List<String> removed = const [],
  String? askHostRemove,
  String? finalRoundBy,
  DateTime? turnStartedAt,
  OnlineStatus status = OnlineStatus.active,
  String? winner,
  GameEventInfo? lastEvent,
}) {
  final players = [me, 'bob', 'cat'];
  return OnlineGame(
    id: id,
    players: players,
    pseudos: {me: 'Moi', 'bob': 'Bob', 'cat': 'Cat'},
    didactic: {me: true, 'bob': false, 'cat': true},
    scores: {me: 300, 'bob': 450, 'cat': 1200},
    turns: {
      me: [300],
      'bob': [450],
      'cat': [1200],
    },
    current: current ?? me,
    round: 2,
    turn: const OnlineTurn(
      dice: [1, 2, 3, 4, 6, 6],
      locked: {},
      turnScore: 0,
      phase: OnlinePhase.choosing,
      isFirstRoll: true,
    ),
    status: status,
    winner: winner,
    lastEvent: lastEvent,
    turnStartedAt: turnStartedAt ?? DateTime.now(),
    isGroup: true,
    host: host.isEmpty ? me : host,
    tableId: id,
    removed: removed,
    turnLimitSec: 180,
    finalRoundBy: finalRoundBy,
    askHostRemove: askHostRemove,
  );
}
