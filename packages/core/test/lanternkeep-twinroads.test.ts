import { describe, it, expect } from 'vitest';
import { LEVELS } from '../../../games/lanternkeep/lib/levels.js';

describe('lanternkeep night 21, Twin Roads', () => {
  const lv = LEVELS[21 - 1]!;
  it('follows Burrow Hollow and has two roads that join before the lantern', () => {
    expect(LEVELS[20 - 1]!.name).toBe('Burrow Hollow');
    expect(lv.name).toBe('Twin Roads');
    expect(lv.paths).toHaveLength(2);
    const [a, b] = lv.paths as number[][][];
    expect(a![0]).not.toEqual(b![0]);
    expect(a![a!.length - 1]).toEqual(b![b!.length - 1]); // same lantern
    const join = a!.slice(-2);
    expect(b!.slice(-2)).toEqual(join); // shared run just before the lantern
  });
  it('uses only creatures that already exist on earlier nights', () => {
    const seen = new Set<string>();
    for (const l of LEVELS.slice(0, 20)) for (const g of l.waves.flat()) seen.add(g[0] as string);
    for (const g of lv.waves.flat()) expect(seen.has(g[0] as string)).toBe(true);
    expect(lv.towers).toEqual(LEVELS[19]!.towers);
  });
});
