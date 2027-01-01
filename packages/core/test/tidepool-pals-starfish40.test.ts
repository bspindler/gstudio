import { describe, expect, it } from 'vitest';
import { LAST_HAND_LEVEL, features, levelDef, validateLevel } from '../../../games/tidepool-pals/levels.js';

describe('tidepool pals: level 40, starfish pool with nets and sandy legs', () => {
  const def = levelDef(40);
  it('is valid and is a hand-built level', () => {
    expect(def.n).toBe(40);
    expect(LAST_HAND_LEVEL).toBeGreaterThanOrEqual(40);
    expect(validateLevel(def)).toEqual([]);
  });
  it('has three nets and sand, a leftward tide, no litter and no rescue', () => {
    const f = features(def);
    expect(def.goals.map((g) => g.t).sort()).toEqual(['ice', 'sand']);
    expect(f.ice).toBe(3);
    expect(f.sand).toBeGreaterThan(0);
    expect(f.litter).toBe(0);
    expect(f.rescue).toBe(0);
    expect(def.tide?.dir).toBe('left');
  });
  it('has rock pools at the two leg tips', () => {
    expect(def.layout[7]![0]).toBe('o');
    expect(def.layout[7]![6]).toBe('o');
    expect(features(def).rock).toBe(2);
  });
});
