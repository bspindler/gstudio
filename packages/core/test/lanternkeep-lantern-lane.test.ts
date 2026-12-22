import { describe, it, expect } from 'vitest';
import { LEVELS } from '../../../games/lanternkeep/lib/levels.js';
import { isUnlocked } from '../../../games/lanternkeep/lib/save.js';

describe('lanternkeep night 22, Lantern Lane', () => {
  const lv = LEVELS[22 - 1]!;
  it('follows Twin Roads, in the last region, with the full set of plants', () => {
    expect(LEVELS[21 - 1]!.name).toBe('Twin Roads');
    expect(lv.name).toBe('Lantern Lane');
    expect(lv.region).toBe('ember');
    expect(lv.towers).toEqual(LEVELS[20]!.towers);
    expect(lv.intro.length).toBeGreaterThan(10);
    expect(lv.waves.length).toBeGreaterThan(0);
  });
  it('is one switchback road that ends on the lantern, with only creatures seen on earlier nights', () => {
    expect(lv.paths).toHaveLength(1);
    const seen = new Set<string>();
    for (const l of LEVELS.slice(0, 21)) for (const g of l.waves.flat()) seen.add(g[0] as string);
    for (const g of lv.waves.flat()) expect(seen.has(g[0] as string)).toBe(true);
  });
  it('unlocks once night 21 has a star', () => {
    expect(isUnlocked({ stars: Array(20).fill(1) } as never, 21)).toBe(false);
    expect(isUnlocked({ stars: Array(21).fill(1) } as never, 21)).toBe(true);
  });
});
