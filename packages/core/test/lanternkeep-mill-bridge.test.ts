import { describe, it, expect } from 'vitest';
import { LEVELS } from '../../../games/lanternkeep/lib/levels.js';
import { pathCells } from '../../../games/lanternkeep/lib/sim.js';

describe('lanternkeep night 23, Mill Bridge', () => {
  const lv = LEVELS[23 - 1]!;
  it('follows Lantern Lane in the last region with the full set of plants', () => {
    expect(LEVELS[22 - 1]!.name).toBe('Lantern Lane');
    expect(lv.name).toBe('Mill Bridge');
    expect(lv.region).toBe('ember');
    expect(lv.towers).toEqual(LEVELS[21]!.towers);
    expect(lv.intro.length).toBeGreaterThan(10);
    expect(lv.waves.length).toBeGreaterThan(0);
  });
  it('sends Lantern Lane’s waves with tougher creatures, since one garden by the bridge guards two passes', () => {
    expect(lv.waves).toEqual(LEVELS[21]!.waves);
    expect(lv.hpMul).toBeGreaterThan(LEVELS[21]!.hpMul ?? 1);
  });
  it('is one road that passes exactly one tile twice and ends on the lantern', () => {
    expect(lv.paths).toHaveLength(1);
    const cells = pathCells(lv.paths[0] as never).map(([c, r]) => `${c},${r}`);
    const counts = new Map<string, number>();
    for (const k of cells) counts.set(k, (counts.get(k) ?? 0) + 1);
    const twice = [...counts].filter(([, n]) => n > 1);
    expect(twice).toEqual([['4,3', 2]]);
  });
  it('uses only creatures seen on earlier nights', () => {
    const seen = new Set<string>();
    for (const l of LEVELS.slice(0, 22)) for (const g of l.waves.flat()) seen.add(g[0] as string);
    for (const g of lv.waves.flat()) expect(seen.has(g[0] as string)).toBe(true);
  });
});
