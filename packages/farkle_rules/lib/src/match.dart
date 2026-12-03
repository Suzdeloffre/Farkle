// Partie à plusieurs joueurs : scores cumulés, tours et vainqueur.

import 'constants.dart';
import 'turn.dart';

class PlayerScore {
  const PlayerScore({
    required this.name,
    this.didactic = true,
    this.total = 0,
    this.history = const [],
    this.isBot = false,
  });

  final String name;

  /// Vrai si le joueur a choisi l'aide didactique. Ce choix est fixé pour
  /// toute la partie et visible par les autres joueurs.
  final bool didactic;

  final int total;

  /// Points marqués à chaque tour (0 pour un bust).
  final List<int> history;

  /// Vrai pour un joueur joué par l'appli (Henris le fou du roi).
  final bool isBot;

  bool get bustedLastTurn => history.isNotEmpty && history.last == 0;

  PlayerScore _addTurn(int points) => PlayerScore(
        name: name,
        didactic: didactic,
        total: total + points,
        history: List.unmodifiable([...history, points]),
        isBot: isBot,
      );
}

class Match {
  const Match._(this.players, this.currentIndex, this.round);

  /// Nouvelle partie. Le nombre de joueurs doit être entre [minPlayers] et
  /// [maxPlayers].
  factory Match.start(List<PlayerScore> players) {
    if (players.length < minPlayers || players.length > maxPlayers) {
      throw ArgumentError.value(players.length, 'players',
          'il faut entre $minPlayers et $maxPlayers joueurs');
    }
    return Match._(List.unmodifiable(players), 0, 1);
  }

  final List<PlayerScore> players;
  final int currentIndex;

  /// Numéro du tour de table (commence à 1).
  final int round;

  PlayerScore get current => players[currentIndex];

  /// Premier joueur ayant atteint l'objectif, s'il y en a un.
  PlayerScore? get winner {
    for (final p in players) {
      if (p.total >= targetScore) return p;
    }
    return null;
  }

  bool get isOver => winner != null;

  /// Classement, du meilleur score au plus faible.
  List<PlayerScore> get ranking =>
      [...players]..sort((a, b) => b.total.compareTo(a.total));

  /// Enregistre le tour terminé du joueur courant, puis passe au suivant.
  /// La partie s'arrête dès qu'un joueur atteint l'objectif.
  Match endTurn(TurnState turn) {
    if (isOver) throw StateError('la partie est terminée');
    if (!turn.isOver) throw StateError("le tour n'est pas terminé");
    final points = turn.phase == TurnPhase.banked ? turn.turnScore : 0;
    final updated = [
      for (var i = 0; i < players.length; i++)
        i == currentIndex ? players[i]._addTurn(points) : players[i],
    ];
    final next = (currentIndex + 1) % players.length;
    return Match._(
      List.unmodifiable(updated),
      next,
      next == 0 ? round + 1 : round,
    );
  }
}
