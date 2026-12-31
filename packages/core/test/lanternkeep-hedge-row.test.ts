import { describe, it, expect } from 'vitest';
import { LEVELS } from '../../../games/lanternkeep/lib/levels.js';
import { pathCells } from '../../../games/lanternkeep/lib/sim.js';

describe('lanternkeep night 24, Hedge Row', () => {
  const lv = LEVELS[24 - 1]!;
  const roads = lv.paths.map((p) => new Set(pathCells(p as never).map(([c, r]) => `${c},${r}`)));

  it('follows Mill Bridge in the last region with every plant', () => {
    expect(LEVELS[23 - 1]!.name).toBe('Mill Bridge');
    expect(lv.name).toBe('Hedge Row');
    expect(lv.region).toBe('ember');
    expect(lv.towers).toEqual(LEVELS[23 - 1]!.towers);
    expect(lv.intro.length).toBeGreaterThan(10);
  });

  it('runs two roads either side of a single column of garden', () => {
    expect(roads).toHaveLength(2);
    for (let r = 3; r <= 7; r++) {
      expect(roads[0]!.has(`3,${r}`)).toBe(true);
      expect(roads[1]!.has(`5,${r}`)).toBe(true);
      for (const road of roads) expect(road.has(`4,${r}`)).toBe(false);
    }
  });

  it('sends eight waves of existing creatures, alternating over both roads', () => {
    expect(lv.waves).toHaveLength(8);
    const seen = new Set(LEVELS.slice(0, 23).flatMap((l) => l.waves.flat().map((g) => g[0])));
    for (const g of lv.waves.flat()) {
      expect(seen.has(g[0])).toBe(true);
      expect(g[4]).toBeUndefined(); // no lane: the group splits across the roads
    }
  });
});
