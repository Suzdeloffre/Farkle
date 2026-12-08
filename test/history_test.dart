import 'package:farkle/online/online_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // A-105: a group game in the history (no `opponentDidactic`, no
  // `opponentPseudo`) must not prevent the history from loading.
  test('A-105 une partie en groupe sans champs de duel se lit', () {
    final e = HistoryEntry.fromData('g1', {
      'kind': 'group',
      'rank': 2,
      'scores': {'alice': 10000, 'me': 7350, 'carl': 4200},
      'pseudos': {'alice': 'Alice', 'me': 'Moi', 'carl': 'Carl'},
      'removed': ['carl'],
      'won': false,
      'myDidactic': false,
      'abandoned': false,
      'timeout': false,
    }, me: 'me');
    expect(e.isGroup, isTrue);
    expect(e.rank, 2);
    expect(e.myScore, 7350);
    expect(e.myDidactic, isFalse);
    expect(e.opponentDidactic, isTrue);
    expect(e.removed, ['carl']);
  });

  test('A-105 un duel se lit comme avant', () {
    final e = HistoryEntry.fromData('d1', {
      'opponentPseudo': 'Bob',
      'won': true,
      'myScore': 10050,
      'opponentScore': 8000,
      'myDidactic': true,
      'opponentDidactic': false,
      'abandoned': false,
      'timeout': true,
    }, me: 'me');
    expect(e.isGroup, isFalse);
    expect(e.won, isTrue);
    expect(e.opponentPseudo, 'Bob');
    expect(e.opponentScore, 8000);
    expect(e.opponentDidactic, isFalse);
    expect(e.timeout, isTrue);
  });

  test('A-105 une entrée presque vide prend des valeurs par défaut', () {
    final e = HistoryEntry.fromData('x', const {}, me: 'me');
    expect(e.opponentPseudo, 'Joueur');
    expect(e.won, isFalse);
    expect(e.myScore, 0);
  });
}
