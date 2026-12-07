import { describe, expect, it } from 'vitest';
import { LAST_HAND_LEVEL, difficulty, features, levelDef, validateLevel } from '../../../games/tidepool-pals/levels.js';

describe('tidepool pals: level 36, manta-ray pool', () => {
  const def = levelDef(36);
  it('is valid and is a hand-built level', () => {
    expect(def.n).toBe(36);
    expect(LAST_HAND_LEVEL).toBeGreaterThanOrEqual(36);
    expect(validateLevel(def)).toEqual([]);
  });
  it('has nets on both wing tips, a stranded pal leaving by the tail and a tide pulling left', () => {
    expect(features(def).ice).toBe(4);
    for (const r of [2, 3]) expect([def.layout[r]![0], def.layout[r]![6]]).toEqual(['i', 'i']);
    expect(def.layout[4]![3]).toBe('P');
    expect(def.layout[7]).toBe('xxx.xxx');
    expect(def.exit).toBe('down');
    expect(def.tide?.dir).toBe('left');
    expect(def.goals.map((g: { t: string }) => g.t)).toEqual(['rescue', 'ice', 'collect']);
  });
  it('keeps the 31-45 difficulty window above the 21-30 one', () => {
    expect(difficulty(def)).toBeGreaterThan(0.99);
  });
});
