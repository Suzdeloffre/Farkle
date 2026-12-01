// Déroulement d'un tour, sous forme d'états immuables.
//
// Chaque action renvoie un nouvel état ou lève une [FarkleRuleException] si
// elle est interdite. C'est ce qui permet le mode strict : rien n'est
// suggéré, mais rien d'interdit ne passe.

import 'constants.dart';
import 'scoring.dart';

/// Fournit la valeur d'un dé (1 à 6). Injecté pour pouvoir tester, et pour
/// que le serveur utilise sa propre source d'aléatoire.
typedef DieRoller = int Function();

enum TurnPhase {
  /// Le tour commence, rien n'a encore été lancé.
  awaitingRoll,

  /// Le joueur choisit quoi garder, puis relance ou met en banque.
  choosing,

  /// Aucun dé ne marque : les points du tour sont perdus.
  busted,

  /// Le joueur a mis ses points en banque.
  banked,
}

enum RuleViolation {
  /// L'action n'est pas possible à ce moment du tour.
  wrongPhase,

  /// Indice de dé inexistant, en double ou déjà mis de côté.
  invalidDie,

  /// La sélection ne rapporte rien ou contient un dé qui ne marque pas.
  invalidSelection,

  /// Il n'y a aucun point à mettre en banque.
  nothingToBank,
}

class FarkleRuleException implements Exception {
  const FarkleRuleException(this.violation);
  final RuleViolation violation;

  @override
  String toString() => 'FarkleRuleException(${violation.name})';
}

class TurnState {
  const TurnState._({
    required this.dice,
    required this.locked,
    required this.turnScore,
    required this.phase,
    required this.isFirstRoll,
  });

  /// Début de tour.
  factory TurnState.start() => TurnState._(
        dice: List.unmodifiable(List.filled(numDice, 1)),
        locked: const {},
        turnScore: 0,
        phase: TurnPhase.awaitingRoll,
        isFirstRoll: true,
      );

  /// Valeurs des 6 dés (y compris ceux mis de côté).
  final List<int> dice;

  /// Indices des dés mis de côté lors des lancers précédents de ce tour.
  final Set<int> locked;

  /// Points accumulés ce tour, hors sélection en cours.
  final int turnScore;

  final TurnPhase phase;

  /// Vrai tant que le lancer affiché est le premier lancer de 6 dés du tour.
  final bool isFirstRoll;

  bool get isOver => phase == TurnPhase.busted || phase == TurnPhase.banked;

  /// Indices des dés encore en jeu.
  List<int> get activeIndices => [
        for (var i = 0; i < numDice; i++)
          if (!locked.contains(i)) i
      ];

  /// Règle maison reprise de la version Android : si le tout premier lancer
  /// du tour ne marque rien, on relance les 6 dés sans pénalité.
  bool get canRerollAll =>
      phase == TurnPhase.choosing &&
      isFirstRoll &&
      turnScore == 0 &&
      !hasScoringDie(dice);

  TurnState _copy({
    List<int>? dice,
    Set<int>? locked,
    int? turnScore,
    TurnPhase? phase,
    bool? isFirstRoll,
  }) =>
      TurnState._(
        dice: dice != null ? List.unmodifiable(dice) : this.dice,
        locked: locked != null ? Set.unmodifiable(locked) : this.locked,
        turnScore: turnScore ?? this.turnScore,
        phase: phase ?? this.phase,
        isFirstRoll: isFirstRoll ?? this.isFirstRoll,
      );

  static int _checkedRoll(DieRoller roll) {
    final v = roll();
    if (v < 1 || v > 6) throw StateError('valeur de dé invalide : $v');
    return v;
  }

  /// Premier lancer du tour.
  TurnState roll(DieRoller rollDie) {
    if (phase != TurnPhase.awaitingRoll) {
      throw const FarkleRuleException(RuleViolation.wrongPhase);
    }
    return _copy(
      dice: List.generate(numDice, (_) => _checkedRoll(rollDie)),
      phase: TurnPhase.choosing,
      isFirstRoll: true,
    );
  }

  /// Relance gratuite des 6 dés (voir [canRerollAll]).
  TurnState rerollAll(DieRoller rollDie) {
    if (!canRerollAll) {
      throw const FarkleRuleException(RuleViolation.wrongPhase);
    }
    return _copy(dice: List.generate(numDice, (_) => _checkedRoll(rollDie)));
  }

  /// Vérifie une sélection d'indices et renvoie les points qu'elle rapporte.
  int _scoreSelection(Set<int> selection) {
    for (final i in selection) {
      if (i < 0 || i >= numDice || locked.contains(i)) {
        throw const FarkleRuleException(RuleViolation.invalidDie);
      }
    }
    final values = [for (final i in selection) dice[i]];
    if (!isValidSelection(values)) {
      throw const FarkleRuleException(RuleViolation.invalidSelection);
    }
    return scoreForDice(values);
  }

  /// Met [selection] de côté et relance les autres dés.
  /// Si les 6 dés sont de côté, on relance les 6 (« dés brûlants »).
  TurnState keepAndReroll(Set<int> selection, DieRoller rollDie) {
    if (phase != TurnPhase.choosing) {
      throw const FarkleRuleException(RuleViolation.wrongPhase);
    }
    final gained = _scoreSelection(selection);
    final newScore = turnScore + gained;
    var newLocked = {...locked, ...selection};
    if (newLocked.length == numDice) newLocked = {};

    final newDice = [
      for (var i = 0; i < numDice; i++)
        newLocked.contains(i) ? dice[i] : _checkedRoll(rollDie),
    ];
    final rolledValues = [
      for (var i = 0; i < numDice; i++)
        if (!newLocked.contains(i)) newDice[i],
    ];
    final busted = !hasScoringDie(rolledValues);

    return _copy(
      dice: newDice,
      locked: newLocked,
      turnScore: busted ? 0 : newScore,
      phase: busted ? TurnPhase.busted : TurnPhase.choosing,
      isFirstRoll: false,
    );
  }

  /// Met en banque les points du tour, plus ceux de [selection] (facultative).
  TurnState bank([Set<int> selection = const {}]) {
    if (phase != TurnPhase.choosing) {
      throw const FarkleRuleException(RuleViolation.wrongPhase);
    }
    final gained = selection.isEmpty ? 0 : _scoreSelection(selection);
    final total = turnScore + gained;
    if (total <= 0) {
      throw const FarkleRuleException(RuleViolation.nothingToBank);
    }
    return _copy(
      locked: {...locked, ...selection},
      turnScore: total,
      phase: TurnPhase.banked,
    );
  }
}
