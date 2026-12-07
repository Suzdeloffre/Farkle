// Simple automatic player for simulations: best-scoring valid selection,
// bank when the turn is worth enough or few dice remain.
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
// Server scoring rules (functions/lib is built by `npm run build`).
const rules = require('../../functions/lib/rules.js');

/** Best valid selection among the free dice: { selection, score }. */
export function bestSelection(turn) {
  const free = turn.dice.map((_, i) => i).filter((i) => !turn.locked.includes(i));
  let best = { selection: [], score: 0 };
  for (let mask = 1; mask < 1 << free.length; mask++) {
    const sel = free.filter((_, k) => mask & (1 << k));
    const faces = sel.map((i) => turn.dice[i]);
    if (!rules.isValidSelection(faces)) continue;
    const score = rules.scoreForDice(faces);
    if (score > best.score || (score === best.score && sel.length < best.selection.length)) {
      best = { selection: sel, score };
    }
  }
  return best;
}

/** Next move for the current turn, or null when nothing can be played. */
export function nextMove(turn, bankAt = 350) {
  if (turn.phase === 'awaitingRoll') return { type: 'roll' };
  const { selection, score } = bestSelection(turn);
  if (selection.length === 0) return turn.isFirstRoll ? { type: 'rerollAll' } : null;
  const left = turn.dice.length - turn.locked.length - selection.length;
  if (left === 0) return { type: 'keepAndReroll', selection }; // hot dice
  if (turn.turnScore + score >= bankAt || left <= 2) return { type: 'bank', selection };
  return { type: 'keepAndReroll', selection };
}
