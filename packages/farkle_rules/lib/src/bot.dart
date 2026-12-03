// Henris le fou du roi : bot pour jouer seul contre l'appli (jeu local).
//
// CONTRAT partagé (étape 0) : la signature ci-dessous est utilisée par
// l'écran de jeu. La logique est écrite par l'agent « Bot ».
// Règles de décision : voir docs/tests/ACCEPTATION.md (A-01 à A-09).

import 'dart:math';

import 'turn.dart';

/// Nom affiché du bot.
const String henrisName = 'Henris le fou du roi';

/// Probabilité de « folie » à chaque occasion (≤ 2 dés restants) : environ
/// une folie par partie (voir README).
const double henrisFollyChance = 0.25;

/// Geste choisi par le bot quand son tour est en phase `choosing`.
sealed class BotAction {
  const BotAction();
}

/// Règle maison : relance gratuite des 6 dés (premier lancer sans points).
class BotRerollAll extends BotAction {
  const BotRerollAll();
}

/// Garde [selection] (indices de dés) et relance les autres.
class BotKeepAndReroll extends BotAction {
  const BotKeepAndReroll(this.selection, {this.folly = false});
  final Set<int> selection;

  /// Vrai si c'est une folie (relance avec 2 dés ou moins).
  final bool folly;
}

/// Banque, avec [selection] (tous les dés qui marquent, pour le maximum).
class BotBank extends BotAction {
  const BotBank(this.selection);
  final Set<int> selection;
}

class HenrisBot {
  HenrisBot({Random? random, this.follyChance = henrisFollyChance})
      : _random = random ?? Random();

  final Random _random;
  final double follyChance;

  /// Décide le geste du bot. [turn] doit être en phase `choosing`.
  /// [myTotal] : score du bot avant ce tour (pour banquer s'il gagne).
  BotAction decide(TurnState turn, {required int myTotal}) {
    throw UnimplementedError('à écrire par l\'agent Bot');
  }
}

/// Phrases de bouffon dites lors d'une folie (choisies au hasard).
const List<String> henrisQuips = [
  'Le roi m\'a dit de tenter ma chance !',
];
