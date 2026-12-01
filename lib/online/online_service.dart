/// Parties en ligne : l'état vient du serveur, l'appli envoie seulement les
/// choix du joueur (lancer, garder, banquer, abandonner).
library;

import 'package:farkle_rules/farkle_rules.dart';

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
  });
  final String type;
  final String by;
  final int? points;
  final List<int>? dice;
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
  });

  /// Délai pour jouer son tour ; au-delà, forfait (vérifié par le serveur).
  static const turnLimit = Duration(hours: 24);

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
      turnStartedAt?.add(turnLimit).difference(DateTime.now());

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
      lastEvent: e == null
          ? null
          : GameEventInfo(
              type: e['type'] as String,
              by: e['by'] as String,
              points: (e['points'] as num?)?.toInt(),
              dice: e['dice'] == null ? null : ints(e['dice']),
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
  });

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
}
