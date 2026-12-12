import { describe, expect, it } from 'vitest';
import { LAST_HAND_LEVEL, difficulty, features, levelDef, validateLevel } from '../../../games/tidepool-pals/levels.js';

describe('tidepool pals: level 37, octopus pool with bubbled pals', () => {
  const def = levelDef(37);
  it('is valid and is a hand-built level', () => {
    expect(def.n).toBe(37);
    expect(LAST_HAND_LEVEL).toBeGreaterThanOrEqual(37);
    expect(validateLevel(def)).toEqual([]);
  });
  it('has rock pools in the arm tips, two bubbled pals, a sand goal and an upward low tide', () => {
    const f = features(def);
    expect(f.rock).toBe(4);
    expect(f.rescue).toBe(2);
    expect(def.layout[3]![2]).toBe('B');
    expect(def.layout[3]![4]).toBe('B');
    expect(def.goals.map((g: { t: string }) => g.t)).toEqual(['rescue', 'sand']);
    expect(def.tide?.dir).toBe('up');
  });
  it('sits at about 1.05 difficulty', () => {
    expect(difficulty(def)).toBeGreaterThan(0.99);
    expect(difficulty(def)).toBeLessThan(1.15);
  });
});
