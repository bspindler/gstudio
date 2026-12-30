import { describe, expect, it } from 'vitest';
import { LAST_HAND_LEVEL, features, levelDef, validateLevel } from '../../../games/tidepool-pals/levels.js';

describe('tidepool pals: level 39, whale pool with litter and a kelp goal', () => {
  const def = levelDef(39);
  it('is valid and is a hand-built level', () => {
    expect(def.n).toBe(39);
    expect(LAST_HAND_LEVEL).toBeGreaterThanOrEqual(39);
    expect(validateLevel(def)).toEqual([]);
  });
  it('has litter and a kelp goal, an upward tide, no nets and no rescue', () => {
    const f = features(def);
    expect(f.litter).toBeGreaterThan(0);
    expect(def.goals.map((g) => g.t).sort()).toEqual(['collect', 'litter']);
    expect(def.goals.find((g) => g.t === 'collect')).toMatchObject({ c: 4 });
    expect(def.tide?.dir).toBe('up');
    expect(f.ice).toBe(0);
    expect(f.rescue).toBe(0);
    expect(f.holes).toBeLessThanOrEqual(56 - 36);
  });
  it('is shaped like a whale: round head, narrow waist and a two-lobed fluke', () => {
    const wet = (r: number) => [...def.layout[r]!].map((ch) => (ch === 'x' ? 'x' : '.')).join('');
    expect(wet(0)).toBe('xx...xx');
    expect(wet(2)).toBe('.......');
    expect(wet(5)).toBe('xx...xx');
    expect(wet(7)).toBe('..xxx..');
  });
});
