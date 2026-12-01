import 'package:farkle_rules/farkle_rules.dart';
import 'package:test/test.dart';

DieRoller scripted(List<int> values) {
  final it = values.iterator;
  return () {
    if (!it.moveNext()) throw StateError('plus de valeurs prévues');
    return it.current;
  };
}

TurnState bankedTurn(List<int> roll, Set<int> keep) =>
    TurnState.start().roll(scripted(roll)).bank(keep);

TurnState bustedTurn() => TurnState.start()
    .roll(scripted([1, 2, 3, 4, 6, 6]))
    .keepAndReroll({0}, scripted([2, 3, 4, 6, 2]));

void main() {
  final alice = const PlayerScore(name: 'Alice');
  final bob = const PlayerScore(name: 'Bob', didactic: false);

  test('nombre de joueurs', () {
    expect(() => Match.start([alice]), throwsArgumentError);
    expect(() => Match.start(List.filled(11, alice)), throwsArgumentError);
    expect(Match.start([alice, bob]).current.name, 'Alice');
  });

  test('les tours alternent et le tour de table avance', () {
    var m = Match.start([alice, bob]);
    m = m.endTurn(bankedTurn([1, 2, 3, 4, 6, 6], {0}));
    expect(m.current.name, 'Bob');
    expect(m.round, 1);
    expect(m.players[0].total, 100);

    m = m.endTurn(bustedTurn());
    expect(m.current.name, 'Alice');
    expect(m.round, 2);
    expect(m.players[1].history, [0]);
    expect(m.players[1].bustedLastTurn, isTrue);
    expect(m.players[1].didactic, isFalse, reason: 'le mode est conservé');
  });

  test('la partie se termine dès que 4000 points sont atteints', () {
    var m = Match.start([
      const PlayerScore(name: 'Alice', total: 3500),
      bob,
    ]);
    m = m.endTurn(bankedTurn([5, 5, 5, 2, 3, 4], {0, 1, 2}));
    expect(m.winner?.name, 'Alice');
    expect(m.ranking.first.name, 'Alice');
    expect(() => m.endTurn(bustedTurn()), throwsStateError);
  });

  test("refuse un tour qui n'est pas terminé", () {
    final m = Match.start([alice, bob]);
    expect(() => m.endTurn(TurnState.start()), throwsStateError);
  });
}
