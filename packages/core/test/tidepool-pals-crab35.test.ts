import { describe, expect, it } from 'vitest';
import { LAST_HAND_LEVEL, difficulty, features, levelDef, validateLevel } from '../../../games/tidepool-pals/levels.js';

describe('tidepool pals: level 35, crab pool', () => {
  const def = levelDef(35);
  it('is valid and is a hand-built level', () => {
    expect(def.n).toBe(35);
    expect(LAST_HAND_LEVEL).toBeGreaterThanOrEqual(35);
    expect(validateLevel(def)).toEqual([]);
  });
  it('has litter in the claws, a bubbled pal, no sand and no tide', () => {
    const f = features(def);
    expect(f.litter).toBe(6);
    expect(f.sand).toBe(0);
    expect(f.rescue).toBe(1);
    expect(def.tide).toBeUndefined();
    expect(def.goals.map((g: { t: string }) => g.t)).toEqual(['rescue', 'litter']);
  });
  it('keeps the 31-45 difficulty window above the 21-30 one', () => {
    expect(difficulty(def)).toBeGreaterThan(1.04);
  });
});
