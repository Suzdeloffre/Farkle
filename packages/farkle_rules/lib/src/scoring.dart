// Calcul des scores du Farkle (portage de Scoring.kt).
//
// Barème :
//   - 1 seul : 100 pts, 5 seul : 50 pts
//   - brelan (3 dés identiques) : 1000 pour les 1, sinon face × 100
//   - chaque dé identique au-delà de 3 double la valeur du brelan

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

/// Points rapportés par un ensemble de dés.
int scoreForDice(List<int> dice) {
  final counts = _counts(dice);
  var score = 0;
  for (var face = 1; face <= 6; face++) {
    score += _faceScore(face, counts[face]);
  }
  return score;
}

/// Vrai si au moins un dé du lancer rapporte des points (sinon : bust).
bool hasScoringDie(List<int> dice) {
  final counts = _counts(dice);
  if (counts[1] > 0 || counts[5] > 0) return true;
  return counts.any((c) => c >= 3);
}

/// Vrai si la sélection peut être mise de côté : elle rapporte des points et
/// **chaque** dé sélectionné y contribue (pas de « 2 » glissé avec un « 1 »).
///
/// Sert de garde-fou dans tous les modes. Elle ne dit pas *pourquoi* une
/// sélection est refusée : en mode strict, l'appli affiche un message neutre.
bool isValidSelection(List<int> selected) {
  if (selected.isEmpty) return false;
  final counts = _counts(selected);
  for (var face = 1; face <= 6; face++) {
    final c = counts[face];
    if (c == 0) continue;
    // Retirer un dé de cette face doit faire baisser le score de cette face.
    if (_faceScore(face, c) <= _faceScore(face, c - 1)) return false;
  }
  return true;
}

/// Indices des dés qui peuvent marquer dans un lancer.
/// Réservé au mode didactique (mise en évidence).
Set<int> scoringDiceIndices(List<int> dice) {
  final counts = _counts(dice);
  final result = <int>{};
  for (var i = 0; i < dice.length; i++) {
    final v = dice[i];
    if (v == 1 || v == 5 || counts[v] >= 3) result.add(i);
  }
  return result;
}

/// Description lisible des combinaisons d'un lancer.
/// Réservé au mode didactique.
String describeScore(List<int> dice) {
  if (dice.isEmpty) return '';
  final counts = _counts(dice);
  final parts = <String>[];
  const labels = {3: 'Brelan', 4: 'Carré', 5: 'Quinte', 6: 'Sixte'};
  for (var face = 1; face <= 6; face++) {
    final c = counts[face];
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
