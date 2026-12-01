// Règles du Farkle côté serveur : portage de packages/farkle_rules
// (scoring.dart). Les deux versions sont vérifiées avec les mêmes cas de test
// (packages/farkle_rules/test/vectors.json).

export const TARGET_SCORE = 4000;
export const NUM_DICE = 6;

function counts(dice: readonly number[]): number[] {
  const c = new Array<number>(7).fill(0);
  for (const v of dice) {
    if (!Number.isInteger(v) || v < 1 || v > 6) {
      throw new RangeError(`face invalide : ${v}`);
    }
    c[v]++;
  }
  return c;
}

function faceScore(face: number, count: number): number {
  if (count >= 3) {
    const base = face === 1 ? 1000 : face * 100;
    return base * 2 ** (count - 3);
  }
  if (face === 1) return count * 100;
  if (face === 5) return count * 50;
  return 0;
}

/** Points rapportés par un ensemble de dés. */
export function scoreForDice(dice: readonly number[]): number {
  const c = counts(dice);
  let score = 0;
  for (let face = 1; face <= 6; face++) score += faceScore(face, c[face]);
  return score;
}

/** Vrai si au moins un dé marque (sinon : bust). */
export function hasScoringDie(dice: readonly number[]): boolean {
  const c = counts(dice);
  return c[1] > 0 || c[5] > 0 || c.some((n) => n >= 3);
}

/** Vrai si la sélection rapporte des points et si chaque dé y contribue. */
export function isValidSelection(selected: readonly number[]): boolean {
  if (selected.length === 0) return false;
  const c = counts(selected);
  for (let face = 1; face <= 6; face++) {
    if (c[face] === 0) continue;
    if (faceScore(face, c[face]) <= faceScore(face, c[face] - 1)) return false;
  }
  return true;
}
