import { describe, expect, it } from 'vitest';
import { LAST_HAND_LEVEL, features, levelDef, poolOf, validateLevel } from '../../../games/tidepool-pals/levels.js';

describe('tidepool pals: level 41, angelfish pool with littered fins and a bubbled pal', () => {
  const def = levelDef(41);
  it('is valid, hand-built and in the right reef pool', () => {
    expect(def.n).toBe(41);
    expect(def.pool).toBe(poolOf(41));
    expect(LAST_HAND_LEVEL).toBeGreaterThanOrEqual(41);
    expect(validateLevel(def)).toEqual([]);
  });
  it('rescues the bubbled pal and clears litter, with 5 colours and a rightward tide', () => {
    expect(def.goals).toEqual([{ t: 'rescue', n: 1 }, { t: 'litter' }]);
    expect(def.colors).toBe(5);
    expect(def.tide).toEqual({ high: 5, low: 3, dir: 'right' });
    expect(def.layout[3]![3]).toBe('B');
    expect(features(def).rescue).toBe(1);
  });
  it('keeps litter in the fin tips, and the tail on the right', () => {
    expect(features(def).litter).toBe(6);
    expect(def.layout[0]).toContain('l');
    expect(def.layout[7]).toContain('l');
    for (const r of [2, 3, 4, 5]) expect(def.layout[r]![6]).toBe('.');
  });
});
