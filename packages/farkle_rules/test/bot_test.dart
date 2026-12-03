import 'dart:math';

import 'package:farkle_rules/farkle_rules.dart';
import 'package:test/test.dart';

DieRoller scripted(List<int> values) {
  final it = values.iterator;
  return () {
    if (!it.moveNext()) throw StateError('plus de valeurs prévues');
    return it.current;
  };
}

/// Tour au premier lancer [values].
TurnState firstRoll(List<int> values) =>
    TurnState.start().roll(scripted(values));

/// Bot sans folie (follyChance 0) : banque toujours avec 2 dés ou moins.
HenrisBot calm() => HenrisBot(random: Random(1), follyChance: 0);

/// Applique l'action du bot au tour ; lève une exception si elle est refusée.
TurnState apply(BotAction a, TurnState t, DieRoller roll) => switch (a) {
      BotRerollAll() => t.rerollAll(roll),
      BotKeepAndReroll(:final selection) => t.keepAndReroll(selection, roll),
      BotBank(:final selection) => t.bank(selection),
    };

void main() {
  test('A-01 tous les dés marquent : il les garde tous et relance les 6', () {
    for (final dice in [
      [1, 2, 3, 4, 5, 6],
      [1, 1, 1, 5, 5, 5],
      [1, 2, 3, 4, 5, 1],
    ]) {
      final a = calm().decide(firstRoll(dice), myTotal: 0);
      expect(a, isA<BotKeepAndReroll>(), reason: '$dice');
      expect((a as BotKeepAndReroll).selection, {0, 1, 2, 3, 4, 5});
      expect(a.folly, isFalse);
    }
  });

  test('A-02 petite suite : il la prend puis banque avec le dé restant', () {
    for (final dice in [
      [1, 2, 3, 4, 5, 2], // 1-5 + un 2 qui ne marque pas
      [2, 3, 4, 5, 6, 2],
    ]) {
      final t = firstRoll(dice);
      final a = calm().decide(t, myTotal: 0);
      expect(a, isA<BotBank>(), reason: '$dice');
      final sel = (a as BotBank).selection;
      expect(sel.length, 5);
      expect(sel.contains(5), isFalse); // le dé en trop reste de côté
      expect(t.bank(sel).phase, TurnPhase.banked);
    }
  });

  test('A-03 brelan < 400 : ne prend que le brelan', () {
    final a = calm().decide(firstRoll([3, 3, 2, 3, 4, 6]), myTotal: 0);
    expect(a, isA<BotKeepAndReroll>());
    expect((a as BotKeepAndReroll).selection, {0, 1, 3});
    expect(a.folly, isFalse);
  });

  test('A-04 brelan >= 400 : prend aussi les 1 et les 5 restants (moins de 3)',
      () {
    expect(scoreForDice([4, 4, 4]), greaterThanOrEqualTo(400));
    // Un 1 et un 5 en plus : r = 1, il banque avec les 5 dés.
    final a = calm().decide(firstRoll([4, 4, 1, 4, 5, 2]), myTotal: 0);
    expect((a as BotBank).selection, {0, 1, 2, 3, 4});
    // Un seul extra : r = 2, il banque avec le 1.
    final b = calm().decide(firstRoll([4, 4, 4, 1, 2, 6]), myTotal: 0);
    expect((b as BotBank).selection, {0, 1, 2, 3});
  });

  test('A-05 carré, 5 ou 6 dés identiques : garde tous les dés de la face', () {
    final four = calm().decide(firstRoll([2, 2, 3, 2, 2, 6]), myTotal: 0);
    expect((four as BotBank).selection, {0, 1, 3, 4});
    final five = calm().decide(firstRoll([3, 3, 3, 6, 3, 3]), myTotal: 0);
    expect((five as BotBank).selection, {0, 1, 2, 4, 5});
    final six = calm().decide(firstRoll([4, 4, 4, 4, 4, 4]), myTotal: 0);
    expect((six as BotKeepAndReroll).selection, {0, 1, 2, 3, 4, 5});
  });

  test('A-06 un seul dé : un 1 de préférence, sinon un 5', () {
    final one = calm().decide(firstRoll([5, 1, 2, 3, 6, 6]), myTotal: 0);
    expect((one as BotKeepAndReroll).selection, {1});
    final five = calm().decide(firstRoll([2, 3, 5, 2, 6, 6]), myTotal: 0);
    expect((five as BotKeepAndReroll).selection, {2});
  });

  test('A-07 seuils de banque : 2 dés ou moins, puis 400 / 1000 / 2000', () {
    // r = 2 : il banque avec le maximum de points.
    final two = calm().decide(firstRoll([4, 4, 4, 1, 5, 2]), myTotal: 0);
    expect((two as BotBank).selection, {0, 1, 2, 3, 4});

    // r = 3 : brelan de 4 (400) -> banque ; brelan de 3 (300) -> relance.
    expect(calm().decide(firstRoll([4, 4, 4, 2, 3, 6]), myTotal: 0),
        isA<BotBank>());
    expect(calm().decide(firstRoll([3, 3, 3, 2, 4, 6]), myTotal: 0),
        isA<BotKeepAndReroll>());

    // r = 4 : un 1 gardé après 1 500 points (dés chauds) = 1 600 -> banque.
    var t = firstRoll([1, 1, 1, 5, 5, 5])
        .keepAndReroll({0, 1, 2, 3, 4, 5}, scripted([1, 2, 3, 4, 6, 6]));
    expect(t.turnScore, 1500);
    t = t.keepAndReroll({0}, scripted([2, 3, 4, 6, 1]));
    expect(calm().decide(t, myTotal: 0), isA<BotBank>());

    // r = 4 sous 1 000 points : il relance.
    t = firstRoll([1, 2, 3, 4, 6, 6])
        .keepAndReroll({0}, scripted([5, 2, 3, 4, 6]));
    expect(calm().decide(t, myTotal: 0), isA<BotKeepAndReroll>());

    // r = 5 : sous 2 000 il relance, à partir de 2 000 il banque.
    t = firstRoll([1, 1, 1, 5, 5, 5])
        .keepAndReroll({0, 1, 2, 3, 4, 5}, scripted([1, 1, 1, 5, 5, 5]));
    t = t.keepAndReroll({0, 1, 2, 3, 4, 5}, scripted([1, 2, 3, 4, 6, 6]));
    expect(t.turnScore, 3000);
    expect(calm().decide(t, myTotal: 0), isA<BotBank>());
    t = firstRoll([1, 1, 1, 5, 5, 5])
        .keepAndReroll({0, 1, 2, 3, 4, 5}, scripted([1, 2, 3, 4, 6, 6]));
    expect(calm().decide(t, myTotal: 0), isA<BotKeepAndReroll>());
  });

  test('A-08 banque s\'il gagne ; premier lancer sans points : relance gratuite',
      () {
    final win = calm().decide(firstRoll([1, 2, 2, 3, 4, 6]), myTotal: 3900);
    expect(win, isA<BotBank>());
    expect((win as BotBank).selection, {0});
    // Sans cette victoire, il relancerait.
    expect(calm().decide(firstRoll([1, 2, 2, 3, 4, 6]), myTotal: 0),
        isA<BotKeepAndReroll>());
    final none = calm().decide(firstRoll([2, 2, 3, 3, 4, 6]), myTotal: 0);
    expect(none, isA<BotRerollAll>());
  });

  test('A-09 folie : jamais à 0, toujours à 1, avec une phrase de bouffon', () {
    final t = firstRoll([4, 4, 4, 1, 5, 2]); // r = 1
    final never = HenrisBot(random: Random(3), follyChance: 0);
    for (var i = 0; i < 50; i++) {
      expect(never.decide(t, myTotal: 0), isA<BotBank>());
      expect(never.lastQuip, isNull);
    }
    final always = HenrisBot(random: Random(3), follyChance: 1);
    final a = always.decide(t, myTotal: 0);
    expect(a, isA<BotKeepAndReroll>());
    expect((a as BotKeepAndReroll).folly, isTrue);
    expect(a.selection, {0, 1, 2, 3, 4});
    expect(henrisQuips, contains(always.lastQuip));
    expect(henrisQuips.length, inInclusiveRange(6, 9));
  });

  test('A-09 simulation : environ une folie par partie et par joueur', () {
    final rng = Random(42);
    int roll() => rng.nextInt(6) + 1;
    const games = 2000;
    var follies = 0, turns = 0;

    for (var g = 0; g < games; g++) {
      final bots = [HenrisBot(random: rng), HenrisBot(random: rng)];
      final totals = [0, 0];
      var p = 0;
      while (totals[0] < targetScore && totals[1] < targetScore) {
        turns++;
        var t = TurnState.start().roll(roll);
        while (!t.isOver) {
          // Toute action doit être acceptée par TurnState (sinon exception).
          final a = bots[p].decide(t, myTotal: totals[p]);
          if (a is BotKeepAndReroll && a.folly) follies++;
          t = apply(a, t, roll);
        }
        if (t.phase == TurnPhase.banked) totals[p] += t.turnScore;
        p = 1 - p;
      }
    }
    final perPlayer = follies / (games * 2);
    // ignore: avoid_print
    print('tours/partie/joueur : ${turns / (games * 2)}, '
        'folies/partie/joueur : $perPlayer');
    expect(perPlayer, inInclusiveRange(0.7, 1.4));
  });
}
