// Règles du Farkle côté serveur : portage de packages/farkle_rules
// (scoring.dart). Les deux versions sont vérifiées avec les mêmes cas de test
// (packages/farkle_rules/test/vectors.json).
//
// Barème : 1 = 100, 5 = 50, brelan = face × 100 (1000 pour les 1), chaque dé
// de plus double ; petite suite 1-5 = 500, petite suite 2-6 = 750, grande
// suite 1-6 = 1500. On retient la façon de compter qui rapporte le plus.

export const TARGET_SCORE = 4000;
export const NUM_DICE = 6;

const STRAIGHTS: { faces: number[]; points: number }[] = [
  { faces: [1, 2, 3, 4, 5, 6], points: 1500 },
  { faces: [2, 3, 4, 5, 6], points: 750 },
  { faces: [1, 2, 3, 4, 5], points: 500 },
];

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

type Option = { score: number; usesAllDice: boolean };

/** Façons de compter : sans suite, ou avec chaque suite présente. */
function options(c: number[]): Option[] {
  const evaluate = (rest: number[], bonus: number): Option => {
    let score = bonus;
    let usesAllDice = true;
    for (let f = 1; f <= 6; f++) {
      score += faceScore(f, rest[f]);
      if (rest[f] > 0 && faceScore(f, rest[f]) <= faceScore(f, rest[f] - 1)) {
        usesAllDice = false;
      }
    }
    return { score, usesAllDice };
  };
  const result = [evaluate(c, 0)];
  for (const s of STRAIGHTS) {
    if (s.faces.every((f) => c[f] >= 1)) {
      const rest = [...c];
      for (const f of s.faces) rest[f]--;
      result.push(evaluate(rest, s.points));
    }
  }
  return result;
}

/** Points rapportés par un ensemble de dés (meilleure façon de compter). */
export function scoreForDice(dice: readonly number[]): number {
  return Math.max(...options(counts(dice)).map((o) => o.score));
}

/** Vrai si au moins un dé marque (sinon : bust). Toute suite contient un 5. */
export function hasScoringDie(dice: readonly number[]): boolean {
  const c = counts(dice);
  return c[1] > 0 || c[5] > 0 || c.some((n) => n >= 3);
}

/** Vrai si la sélection rapporte des points et si chaque dé y contribue. */
export function isValidSelection(selected: readonly number[]): boolean {
  if (selected.length === 0) return false;
  return options(counts(selected)).some((o) => o.usesAllDice && o.score > 0);
}
