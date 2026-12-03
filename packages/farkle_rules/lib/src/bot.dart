// Henris le fou du roi : bot pour jouer seul contre l'appli (jeu local).
//
// CONTRAT partagé (étape 0) : la signature ci-dessous est utilisée par
// l'écran de jeu. La logique est écrite par l'agent « Bot ».
// Règles de décision : voir docs/tests/ACCEPTATION.md (A-01 à A-09).

import 'dart:math';

import 'constants.dart';
import 'scoring.dart';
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

  /// Dernière phrase de bouffon dite lors d'une folie (null sinon).
  /// Remise à null à chaque décision.
  String? lastQuip;

  /// Décide le geste du bot. [turn] doit être en phase `choosing`.
  /// [myTotal] : score du bot avant ce tour (pour banquer s'il gagne).
  BotAction decide(TurnState turn, {required int myTotal}) {
    lastQuip = null;
    if (turn.canRerollAll) return const BotRerollAll();

    final active = turn.activeIndices;
    final best = _bestSelection(turn, active);

    // 1. Banquer fait gagner : on banque.
    if (turn.turnScore + _score(turn, best) >= targetScore - myTotal) {
      return BotBank(best);
    }

    // 2. Choix des dés à garder.
    final keep = _chooseKeep(turn, active) ?? best;
    final t = turn.turnScore + _score(turn, keep);
    final r = active.length - keep.length;

    // 3. Relancer ou banquer.
    if (r == 0) return BotKeepAndReroll(keep); // dés chauds
    if (r <= 2) {
      if (_random.nextDouble() < follyChance) {
        lastQuip = henrisQuips[_random.nextInt(henrisQuips.length)];
        return BotKeepAndReroll(keep, folly: true);
      }
      return BotBank(best);
    }
    final limit = switch (r) {
      3 => 400,
      4 => 1000,
      _ => 2000,
    };
    if (t < limit) return BotKeepAndReroll(keep);
    return BotBank(best);
  }

  static int _score(TurnState turn, Set<int> sel) =>
      sel.isEmpty ? 0 : scoreForDice([for (final i in sel) turn.dice[i]]);

  /// Sélection valide la plus rentable parmi les dés en jeu (au plus 63
  /// sous-ensembles).
  static Set<int> _bestSelection(TurnState turn, List<int> active) {
    var bestScore = 0;
    var best = <int>{};
    for (var mask = 1; mask < (1 << active.length); mask++) {
      final sel = <int>{
        for (var k = 0; k < active.length; k++)
          if (mask & (1 << k) != 0) active[k],
      };
      final values = [for (final i in sel) turn.dice[i]];
      if (!isValidSelection(values)) continue;
      final sc = scoreForDice(values);
      if (sc > bestScore) {
        bestScore = sc;
        best = sel;
      }
    }
    return best;
  }

  /// Dés à garder selon les règles 2a à 2d ; null si rien ne convient.
  static Set<int>? _chooseKeep(TurnState turn, List<int> active) {
    final dice = turn.dice;
    List<int> valuesOf(Iterable<int> idx) => [for (final i in idx) dice[i]];

    // a. Tous les dés en jeu marquent : on les garde (dés chauds).
    if (isValidSelection(valuesOf(active))) return active.toSet();

    // b. Petite suite : un dé de chaque face.
    for (final faces in const [
      [1, 2, 3, 4, 5],
      [2, 3, 4, 5, 6],
    ]) {
      final picked = <int>{};
      for (final f in faces) {
        final i = active.where((k) => dice[k] == f);
        if (i.isNotEmpty) picked.add(i.first);
      }
      if (picked.length == 5) return picked;
    }

    // c. Brelan ou plus : la face la plus rentable.
    Set<int>? bestTriple;
    var bestValue = -1;
    for (var f = 1; f <= 6; f++) {
      final idx = active.where((k) => dice[k] == f).toSet();
      if (idx.length < 3) continue;
      final v = scoreForDice(valuesOf(idx));
      if (v > bestValue) {
        bestValue = v;
        bestTriple = idx;
      }
    }
    if (bestTriple != null) {
      final sel = {...bestTriple};
      if (bestValue >= 400) {
        final extras = active
            .where(
              (k) => !bestTriple!.contains(k) && (dice[k] == 1 || dice[k] == 5),
            )
            .toList();
        if (extras.length < 3) sel.addAll(extras);
      }
      if (isValidSelection(valuesOf(sel))) return sel;
      return bestTriple;
    }

    // d. Un seul dé : un 1, sinon un 5.
    for (final f in const [1, 5]) {
      final i = active.where((k) => dice[k] == f);
      if (i.isNotEmpty) return {i.first};
    }
    return null;
  }
}

/// Phrases de bouffon dites lors d'une folie (choisies au hasard).
const List<String> henrisQuips = [
  'Le roi m\'a dit de tenter ma chance !',
  'Par mes grelots, les dés me sourient !',
  'Qui ne risque rien n\'a ni gloire ni tarte !',
  'Sire, regardez : je jongle avec le destin !',
  'Mes bottes sont pointues, mon audace aussi !',
  'Un fou prudent ? Voilà qui n\'a jamais existé !',
  'Au diable la sagesse, vive la ripaille !',
  'Les dés ont soif, abreuvons-les !',
  'Ma marotte me l\'a soufflé : on relance !',
];
