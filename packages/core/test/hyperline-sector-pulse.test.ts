import { describe, expect, it } from 'vitest';
import { SECTOR_PULSE, sectorPulse } from '../../../games/hyperline/render.js';
import { SECTOR_LEN, speedAt } from '../../../games/hyperline/lib/world.js';

const x0 = SECTOR_LEN * 2;
const objs = [
  { t: 'block', x: x0 + 20, w: 2, h: 1 },
  { t: 'spike', x: x0 + 40 },
  { t: 'bar', x: x0 + 70, w: 2, y: 2 },
  { t: 'spike', x: x0 + SECTOR_LEN + 30 },
];

describe('hyperline new-sector obstacle pulse', () => {
  it('picks the first magenta hazard of the sector the runner is in, never a block', () => {
    const v = speedAt(x0 + 40), reach = v * SECTOR_PULSE.secs;
    const p = sectorPulse(objs, x0 + 40 - reach / 2);
    expect(p?.o).toBe(objs[1]);
    expect(p!.a).toBeGreaterThan(0.9);
  });
  it('is silent far away, after passing, and for later hazards in the same sector', () => {
    expect(sectorPulse(objs, x0 + 1)).toBeNull();
    expect(sectorPulse(objs, x0 + 41)).toBeNull();
    expect(sectorPulse(objs, x0 + 70 - 3)).toBeNull();
  });
  it('is silent in sector 0', () => {
    expect(sectorPulse([{ t: 'spike', x: 30 }], 29)).toBeNull();
  });
  it('is one hump: rises and falls to 0 at both ends', () => {
    const v = speedAt(x0 + 40), reach = v * SECTOR_PULSE.secs;
    expect(sectorPulse(objs, x0 + 40 - reach + 0.001)?.a ?? 0).toBeLessThan(0.05);
    expect(sectorPulse(objs, x0 + 40 - 0.001)?.a ?? 0).toBeLessThan(0.05);
  });
});
