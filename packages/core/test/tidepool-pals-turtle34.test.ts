import { describe, expect, it } from 'vitest';
import { difficulty, features, levelDef, validateLevel, withoutTides } from '../../../games/tidepool-pals/levels.js';

describe('tidepool pals: level 34, sea-turtle pool', () => {
  const def = levelDef(34);
  it('is valid with tides on and off', () => {
    expect(def.n).toBe(34);
    expect(validateLevel(def)).toEqual([]);
    expect(validateLevel(withoutTides(def))).toEqual([]);
  });
  it('is hard enough to keep the 31-45 difficulty window above the 21-30 one', () => {
    expect(difficulty(def)).toBeGreaterThan(0.98);
  });
  it('has sand trails, a kelp goal and a sideways tide', () => {
    const f = features(def);
    expect(f.sand).toBe(8);
    expect(f.ice).toBe(0);
    expect(def.tide?.dir).toBe('right');
    expect(def.goals.map((g: { t: string }) => g.t)).toEqual(['sand', 'collect']);
  });
});
