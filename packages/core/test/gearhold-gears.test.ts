import { describe, it, expect } from 'vitest';
// @ts-expect-error plain JS module without types
import { spawnGears, gearPose, stepGears, GEAR_LIFE, slump, SLUMP_TIME } from '../../../games/gearhold/gears.js';

describe('gearhold wreck gears', () => {
  it('is deterministic and does not use the game random stream', () => {
    const orig = Math.random;
    Math.random = () => { throw new Error('random used'); };
    try {
      expect(spawnGears(3.5, 7.2)).toEqual(spawnGears(3.5, 7.2));
    } finally { Math.random = orig; }
  });

  it('sheds a few gears, more from big machines', () => {
    expect(spawnGears(1, 1).length).toBe(4);
    expect(spawnGears(1, 1, true).length).toBeGreaterThan(4);
  });

  it('lasts about a second and is gone afterwards', () => {
    expect(GEAR_LIFE).toBeGreaterThanOrEqual(1);
    expect(GEAR_LIFE).toBeLessThanOrEqual(1.5);
    const g = spawnGears(2, 2)[0];
    expect(gearPose(g, 0.1)).not.toBeNull();
    expect(gearPose(g, GEAR_LIFE)).toBeNull();
  });

  it('hops up, then settles flat on the floor', () => {
    for (const g of spawnGears(4, 9)) {
      expect(gearPose(g, 0.1).z).toBeGreaterThan(0.1);
      const late = gearPose(g, GEAR_LIFE - 0.05);
      expect(late.z).toBeLessThan(0.05);
      expect(late.tilt).toBe(0);
    }
  });

  it('slump eases from upright to settled', () => {
    expect(slump(0)).toBe(0);
    expect(slump(SLUMP_TIME / 2)).toBeGreaterThan(0.5);
    expect(slump(SLUMP_TIME)).toBe(1);
    expect(slump(Infinity)).toBe(1);
    expect(slump(NaN)).toBe(1);
  });

  it('stepGears ages and drops finished gears', () => {
    let list = spawnGears(1, 1).map((g: unknown) => ({ g, age: 0 }));
    list = stepGears(list, 0.5);
    expect(list.length).toBe(4);
    list = stepGears(list, GEAR_LIFE);
    expect(list.length).toBe(0);
  });
});
