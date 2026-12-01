// Calcul des scores du Farkle.
//
// Barème :
//   - 1 seul : 100 pts, 5 seul : 50 pts
//   - brelan (3 dés identiques) : 1000 pour les 1, sinon face × 100
//   - chaque dé identique au-delà de 3 double la valeur du brelan
//   - petite suite 1-2-3-4-5 : 500 pts ; petite suite 2-3-4-5-6 : 750 pts
//   - grande suite 1-2-3-4-5-6 : 1500 pts
//
// Un même lancer peut se compter de plusieurs façons (par exemple
// 1-2-3-4-5-5 : petite suite + un 5 = 550, ou un 1 et deux 5 = 200). On
// retient toujours la façon qui rapporte le plus.
//
// Même barème côté serveur : functions/src/rules.ts (cas de test communs
// dans test/vectors.json).

/// Une suite et ce qu'elle rapporte.
class Straight {
  const Straight(this.faces, this.points, this.label);
  final List<int> faces;
  final int points;
  final String label;
}

const straights = [
  Straight([1, 2, 3, 4, 5, 6], 1500, 'Grande suite (1 à 6)'),
  Straight([2, 3, 4, 5, 6], 750, 'Petite suite (2 à 6)'),
  Straight([1, 2, 3, 4, 5], 500, 'Petite suite (1 à 5)'),
];

List<int> _counts(List<int> dice) {
  final counts = List<int>.filled(7, 0);
  for (final v in dice) {
    if (v < 1 || v > 6) {
      throw ArgumentError.value(v, 'dice', 'une face doit être entre 1 et 6');
    }
    counts[v]++;
  }
  return counts;
}

int _faceScore(int face, int count) {
  if (count >= 3) {
    final base = face == 1 ? 1000 : face * 100;
    return base << (count - 3);
  }
  if (face == 1) return count * 100;
  if (face == 5) return count * 50;
  return 0;
}

/// Une façon de compter des dés : une suite éventuelle, puis les dés
/// restants comptés face par face.
class _Option {
  _Option(this.straight, this.rest);
  final Straight? straight;
  final List<int> rest; // nombre de dés restants par face (index 1 à 6)

  int get score {
    var s = straight?.points ?? 0;
    for (var f = 1; f <= 6; f++) {
      s += _faceScore(f, rest[f]);
    }
    return s;
  }

  /// Vrai si chaque dé compte (aucun dé « mort »).
  bool get usesAllDice {
    for (var f = 1; f <= 6; f++) {
      final c = rest[f];
      if (c > 0 && _faceScore(f, c) <= _faceScore(f, c - 1)) return false;
    }
    return true;
  }
}

List<_Option> _options(List<int> counts) {
  final options = [_Option(null, counts)];
  for (final s in straights) {
    if (s.faces.every((f) => counts[f] >= 1)) {
      final rest = [...counts];
      for (final f in s.faces) {
        rest[f]--;
      }
      options.add(_Option(s, rest));
    }
  }
  return options;
}

_Option _best(List<int> dice) =>
    _options(_counts(dice)).reduce((a, b) => b.score > a.score ? b : a);

/// Points rapportés par un ensemble de dés (meilleure façon de compter).
int scoreForDice(List<int> dice) => _best(dice).score;

/// Vrai si au moins un dé du lancer rapporte des points (sinon : bust).
/// Toute suite contient un 5 : elles n'ajoutent pas de cas.
bool hasScoringDie(List<int> dice) {
  final counts = _counts(dice);
  if (counts[1] > 0 || counts[5] > 0) return true;
  return counts.any((c) => c >= 3);
}

/// Vrai si la sélection peut être mise de côté : elle rapporte des points et
/// **chaque** dé sélectionné y contribue (pas de « 2 » glissé avec un « 1 »,
/// sauf s'il fait partie d'une suite).
///
/// Sert de garde-fou dans tous les modes. Elle ne dit pas *pourquoi* une
/// sélection est refusée : en mode strict, l'appli affiche un message neutre.
bool isValidSelection(List<int> selected) {
  if (selected.isEmpty) return false;
  return _options(_counts(selected)).any((o) => o.usesAllDice && o.score > 0);
}

/// Indices des dés qui peuvent marquer dans un lancer (1, 5, brelans et
/// suites). Réservé au mode didactique (mise en évidence).
Set<int> scoringDiceIndices(List<int> dice) {
  final counts = _counts(dice);
  final result = <int>{};
  for (var i = 0; i < dice.length; i++) {
    final v = dice[i];
    if (v == 1 || v == 5 || counts[v] >= 3) result.add(i);
  }
  for (final s in straights) {
    if (!s.faces.every((f) => counts[f] >= 1)) continue;
    for (final f in s.faces) {
      result.add(dice.indexOf(f)); // un dé de chaque face de la suite
    }
  }
  return result;
}

/// Description lisible des combinaisons d'un lancer (meilleure façon de
/// compter). Réservé au mode didactique.
String describeScore(List<int> dice) {
  if (dice.isEmpty) return '';
  final best = _best(dice);
  final parts = <String>[
    if (best.straight case final s?) '${s.label} = ${s.points} pts',
  ];
  const labels = {3: 'Brelan', 4: 'Carré', 5: 'Quinte', 6: 'Sixte'};
  for (var face = 1; face <= 6; face++) {
    final c = best.rest[face];
    if (c >= 3) {
      parts.add('${labels[c]} de $face = ${_faceScore(face, c)} pts');
    } else if (face == 1 && c > 0) {
      parts.add('${c}x As = ${c * 100} pts');
    } else if (face == 5 && c > 0) {
      parts.add('${c}x Cinq = ${c * 50} pts');
    }
  }
  return parts.isEmpty ? 'Aucun point' : parts.join('  /  ');
}
