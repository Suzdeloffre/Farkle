/// Parties en ligne : l'état vient du serveur, l'appli envoie seulement les
/// choix du joueur (lancer, garder, banquer, abandonner).
library;

import 'package:farkle_rules/farkle_rules.dart';

import 'turn_log.dart';

export 'turn_log.dart';

enum OnlinePhase { awaitingRoll, choosing }

class OnlineTurn {
  const OnlineTurn({
    required this.dice,
    required this.locked,
    required this.turnScore,
    required this.phase,
    required this.isFirstRoll,
  });

  final List<int> dice;
  final Set<int> locked;
  final int turnScore;
  final OnlinePhase phase;
  final bool isFirstRoll;

  bool get rolled => phase == OnlinePhase.choosing;

  List<int> get activeIndices => [
    for (var i = 0; i < numDice; i++)
      if (!locked.contains(i)) i,
  ];

  /// Même règle maison que le serveur : premier lancer sans aucun point.
  bool get canRerollAll =>
      rolled && isFirstRoll && turnScore == 0 && !hasScoringDie(dice);
}

/// Dernier événement marquant (bust, mise en banque, victoire…).
class GameEventInfo {
  const GameEventInfo({
    required this.type,
    required this.by,
    this.points,
    this.dice,
    this.rolled,
  });
  final String type;
  final String by;
  final int? points;
  final List<int>? dice;

  /// Bust: values of the dice rolled by the losing throw (null on old games).
  final List<int>? rolled;
}

enum OnlineStatus { active, finished, abandoned }

class OnlineGame {
  const OnlineGame({
    required this.id,
    required this.players,
    required this.pseudos,
    required this.didactic,
    required this.scores,
    required this.turns,
    required this.current,
    required this.round,
    required this.turn,
    required this.status,
    this.winner,
    this.lastEvent,
    this.turnStartedAt,
    this.isGroup = false,
    this.host,
    this.tableId,
    this.removed = const [],
    this.turnLimitSec = 86400,
    this.finalRoundBy,
    this.askHostRemove,
    this.log = const [],
  });

  /// Finished turns, oldest first (empty before the server kept them).
  final List<TurnLogEntry> log;

  /// Délai d'un duel (24 h) ; un groupe a 3 min (voir [turnLimitSec]).
  static const turnLimit = Duration(hours: 24);

  /// Partie en groupe (2 à 6 joueurs) ; faux pour les anciens duels.
  final bool isGroup;
  final String? host;
  final String? tableId;

  /// Joueurs retirés : ils ne jouent plus mais restent au classement.
  final List<String> removed;

  /// Durée d'un tour en secondes (86 400 en duel, 180 en groupe).
  final int turnLimitSec;

  /// Joueur qui a atteint 4 000 points et déclenché le dernier tour.
  final String? finalRoundBy;

  /// Joueur dont le tour a expiré : l'hôte doit le retirer ou le garder.
  final String? askHostRemove;

  Duration get turnDuration => Duration(seconds: turnLimitSec);

  /// Joueurs encore en jeu, dans l'ordre de jeu.
  List<String> get activePlayers => [
    for (final p in players)
      if (!removed.contains(p)) p,
  ];

  final String id;
  final List<String> players;
  final Map<String, String> pseudos;
  final Map<String, bool> didactic;
  final Map<String, int> scores;
  final Map<String, List<int>> turns;
  final String current;
  final int round;
  final OnlineTurn turn;
  final OnlineStatus status;
  final String? winner;
  final GameEventInfo? lastEvent;

  /// Début du tour en cours (null juste après l'écriture, avant confirmation).
  final DateTime? turnStartedAt;

  /// Temps restant au joueur dont c'est le tour.
  Duration? get timeLeft =>
      turnStartedAt?.add(turnDuration).difference(DateTime.now());

  String opponentOf(String uid) => players.firstWhere((p) => p != uid);
  bool get isOver => status != OnlineStatus.active;

  /// Lecture du document Firestore `games/{id}` (écrit par le serveur).
  factory OnlineGame.fromMap(String id, Map<String, dynamic> d) {
    final t = Map<String, dynamic>.from(d['turn'] as Map);
    final e = d['lastEvent'] == null
        ? null
        : Map<String, dynamic>.from(d['lastEvent'] as Map);
    Map<String, V> map<V>(Object? m, V Function(Object?) f) =>
        (m as Map).map((k, v) => MapEntry(k as String, f(v)));
    List<int> ints(Object? l) =>
        (l as List).map((x) => (x as num).toInt()).toList();
    return OnlineGame(
      id: id,
      players: List<String>.from(d['players'] as List),
      pseudos: map(d['pseudos'], (v) => (v as String?) ?? 'Joueur'),
      didactic: map(d['didactic'], (v) => v as bool? ?? true),
      scores: map(d['scores'], (v) => (v as num).toInt()),
      turns: map(d['turns'], ints),
      current: d['current'] as String,
      round: (d['round'] as num).toInt(),
      turn: OnlineTurn(
        dice: ints(t['dice']),
        locked: ints(t['locked']).toSet(),
        turnScore: (t['turnScore'] as num).toInt(),
        phase: t['phase'] == 'choosing'
            ? OnlinePhase.choosing
            : OnlinePhase.awaitingRoll,
        isFirstRoll: t['isFirstRoll'] as bool,
      ),
      status: OnlineStatus.values.byName(d['status'] as String),
      winner: d['winner'] as String?,
      turnStartedAt: _date(d['turnStartedAt']),
      isGroup: d['kind'] == 'group',
      host: d['host'] as String?,
      tableId: d['tableId'] as String?,
      removed: d['removed'] == null
          ? const []
          : List<String>.from(d['removed'] as List),
      turnLimitSec: (d['turnLimitSec'] as num?)?.toInt() ?? 86400,
      finalRoundBy: d['finalRound'] == null
          ? null
          : (d['finalRound'] as Map)['by'] as String?,
      askHostRemove: d['askHostRemove'] as String?,
      log: [
        for (final raw in (d['log'] as List? ?? const []))
          ?TurnLogEntry.tryParse(raw),
      ],
      lastEvent: e == null
          ? null
          : GameEventInfo(
              type: e['type'] as String,
              by: e['by'] as String,
              points: (e['points'] as num?)?.toInt(),
              dice: e['dice'] == null ? null : ints(e['dice']),
              rolled: e['rolled'] == null ? null : ints(e['rolled']),
            ),
    );
  }
}

/// Date Firestore (Timestamp) sans dépendre du paquet Firestore ici.
DateTime? _date(Object? v) {
  if (v == null) return null;
  try {
    return (v as dynamic).toDate() as DateTime;
  } on Object {
    return null;
  }
}

/// Partie terminée, telle qu'enregistrée dans l'historique du joueur.
class HistoryEntry {
  const HistoryEntry({
    required this.gameId,
    required this.opponentPseudo,
    required this.won,
    required this.myScore,
    required this.opponentScore,
    required this.myDidactic,
    required this.opponentDidactic,
    required this.abandoned,
    this.timeout = false,
    this.finishedAt,
    this.isGroup = false,
    this.rank,
    this.scores = const {},
    this.pseudos = const {},
    this.removed = const [],
  });

  /// Builds an entry from a `users/{uid}/history/{gameId}` document. Every
  /// field is optional: a duel stores `opponent*` fields, a group game stores
  /// `rank`, `scores` and `pseudos` instead.
  factory HistoryEntry.fromData(
    String gameId,
    Map<String, dynamic> data, {
    required String me,
    DateTime? finishedAt,
  }) {
    final rank = (data['rank'] as num?)?.toInt();
    final scores = <String, int>{
      for (final e in (data['scores'] as Map? ?? const {}).entries)
        e.key as String: (e.value as num).toInt(),
    };
    return HistoryEntry(
      gameId: gameId,
      opponentPseudo: data['opponentPseudo'] as String? ?? 'Joueur',
      won: data['won'] as bool? ?? rank == 1,
      myScore: (data['myScore'] as num?)?.toInt() ?? scores[me] ?? 0,
      opponentScore: (data['opponentScore'] as num?)?.toInt() ?? 0,
      myDidactic: data['myDidactic'] as bool? ?? true,
      opponentDidactic: data['opponentDidactic'] as bool? ?? true,
      abandoned: data['abandoned'] as bool? ?? false,
      timeout: data['timeout'] as bool? ?? false,
      finishedAt: finishedAt,
      isGroup: data['kind'] == 'group',
      rank: rank,
      scores: scores,
      pseudos: {
        for (final e in (data['pseudos'] as Map? ?? const {}).entries)
          e.key as String: (e.value as String?) ?? 'Joueur',
      },
      removed: List<String>.from(data['removed'] as List? ?? const []),
    );
  }

  /// Partie en groupe : rang, scores et pseudos de tous les joueurs.
  final bool isGroup;
  final int? rank;
  final Map<String, int> scores;
  final Map<String, String> pseudos;
  final List<String> removed;

  final String gameId;
  final String opponentPseudo;
  final bool won;
  final int myScore;
  final int opponentScore;
  final bool myDidactic;
  final bool opponentDidactic;
  final bool abandoned;

  /// Forfait pour délai de 24 h dépassé.
  final bool timeout;
  final DateTime? finishedAt;
}

/// Sélection du joueur actif, vue en direct par les autres joueurs.
class LiveSelection {
  const LiveSelection({required this.by, required this.selection});
  final String by;
  final Set<int> selection;
}

enum SeatStatus { invited, joined, declined, removed }

class Seat {
  const Seat({required this.status, this.didactic});
  final SeatStatus status;
  final bool? didactic;
}

enum TableStatus { lobby, started, cancelled }

/// Salon d'une partie en groupe (`tables/{id}`). La partie lancée porte le
/// même identifiant que le salon.
class OnlineTable {
  const OnlineTable({
    required this.id,
    required this.host,
    required this.members,
    required this.seats,
    required this.pseudos,
    required this.status,
    this.gameId,
    this.expiresAt,
  });

  final String id;
  final String host;
  final List<String> members;
  final Map<String, Seat> seats;
  final Map<String, String> pseudos;
  final TableStatus status;
  final String? gameId;
  final DateTime? expiresAt;

  bool get isExpired => expiresAt != null && DateTime.now().isAfter(expiresAt!);

  int get joinedCount =>
      seats.values.where((s) => s.status == SeatStatus.joined).length;

  factory OnlineTable.fromMap(String id, Map<String, dynamic> d) {
    final seats = <String, Seat>{};
    for (final e in (d['seats'] as Map? ?? {}).entries) {
      final m = Map<String, dynamic>.from(e.value as Map);
      seats[e.key as String] = Seat(
        status: SeatStatus.values.byName(m['status'] as String),
        didactic: m['didactic'] as bool?,
      );
    }
    return OnlineTable(
      id: id,
      host: d['host'] as String,
      members: List<String>.from(d['members'] as List? ?? const []),
      seats: seats,
      pseudos: (d['pseudos'] as Map? ?? {}).map(
        (k, v) => MapEntry(k as String, (v as String?) ?? 'Joueur'),
      ),
      status: TableStatus.values.byName(d['status'] as String? ?? 'lobby'),
      gameId: d['gameId'] as String?,
      expiresAt: _date(d['expiresAt']),
    );
  }
}

/// Coup refusé par le serveur. [code] : not-your-turn, wrong-phase,
/// invalid-die, invalid-selection, nothing-to-bank, game-over, network…
class OnlineMoveException implements Exception {
  const OnlineMoveException(this.code);
  final String code;

  @override
  String toString() => 'OnlineMoveException($code)';
}

abstract class OnlineService {
  /// Parties en cours du joueur connecté.
  Stream<List<OnlineGame>> activeGames();

  /// Suivi en direct d'une partie (null tant qu'elle n'existe pas).
  Stream<OnlineGame?> game(String id);

  Stream<List<HistoryEntry>> history();

  Future<void> roll(String gameId);
  Future<void> rerollAll(String gameId);
  Future<void> keepAndReroll(String gameId, Set<int> selection);
  Future<void> bank(String gameId, Set<int> selection);
  Future<void> abandon(String gameId);

  // ── Sélection en direct, réveil, présence ────────────────────────────────

  /// Publie la sélection du joueur actif (regroupée par l'appelant).
  Future<void> select(String gameId, Set<int> selection);

  /// Sélection du joueur actif, en direct (null tant qu'il n'y en a pas).
  Stream<LiveSelection?> liveSelection(String gameId);

  /// Réveille le serveur (`playMove` avec `warmup`) ; les erreurs sont ignorées.
  Future<void> warmup(String gameId);

  /// Me marque présent sur l'écran du salon ([table]) ou de la partie, jusqu'à
  /// [leavePresence] ou à la perte de connexion (retrait fait par le serveur
  /// Realtime Database, sans signal périodique).
  Future<void> enterPresence({required bool table, required String id});

  /// Retire ma présence (écran fermé ou appli en arrière-plan).
  Future<void> leavePresence({required bool table, required String id});

  /// Joueurs présents sur cet écran (uids).
  Stream<Set<String>> presence({required bool table, required String id});

  // ── Parties en groupe ────────────────────────────────────────────────────

  /// Salons ouverts auxquels je participe (invité ou hôte).
  Stream<List<OnlineTable>> myTables();
  Stream<OnlineTable?> table(String id);

  /// Crée un salon et invite [invitees] (1 à 5 amis) ; renvoie son id.
  Future<String> createTable({
    required List<String> invitees,
    required bool didactic,
  });
  Future<void> respondTable(
    String tableId, {
    required bool accept,
    bool? didactic,
  });

  /// Lance la partie ; renvoie l'id de la partie.
  Future<String> startTable(String tableId);
  Future<void> cancelTable(String tableId);
  Future<void> removeFromTable(String tableId, String uid);
  Future<void> removeFromGame(String gameId, String uid);
  Future<void> keepPlayer(String gameId, String uid);

  /// Demande au serveur de passer le tour d'un joueur trop lent.
  Future<void> claimTimeout(String gameId);
}
