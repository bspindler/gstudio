import { describe, it, expect } from 'vitest';
import { LEVELS } from '../../../games/lanternkeep/lib/levels.js';
import { pathCells } from '../../../games/lanternkeep/lib/sim.js';

describe('lanternkeep night 25, Crossed Roads', () => {
  const lv = LEVELS[25 - 1]!;
  const roads = lv.paths.map((p) => pathCells(p as never).map(([c, r]) => `${c},${r}`));

  it('follows Hedge Row in the last region with every plant', () => {
    expect(LEVELS[24 - 1]!.name).toBe('Hedge Row');
    expect(lv.name).toBe('Crossed Roads');
    expect(lv.region).toBe('ember');
    expect(lv.towers).toEqual(LEVELS[24 - 1]!.towers);
    expect(lv.intro.length).toBeGreaterThan(10);
  });

  it('crosses two roads once, then joins them just before the lantern', () => {
    expect(roads).toHaveLength(2);
    const shared = [...new Set(roads[0]!.filter((k) => roads[1]!.includes(k)))];
    expect(shared).toContain('4,4');
    expect(shared).toContain('4,9');
    // apart from the crossing, the roads only share the last stretch to the lantern
    expect(shared.filter((k) => Number(k.split(',')[1]) < 9)).toEqual(['4,4']);
  });

  it('sends eight waves with lampmoths in the fourth and twin wisps in the sixth', () => {
    expect(lv.waves).toHaveLength(8);
    expect(lv.waves[3]!.some((g) => (g[0] as string) === 'lampmoth')).toBe(true);
    expect(lv.waves[5]!.some((g) => (g[0] as string) === 'twinwisp')).toBe(true);
    for (const g of lv.waves.flat()) expect(g[4]).toBeUndefined(); // no lane: groups split across the roads
  });
});
