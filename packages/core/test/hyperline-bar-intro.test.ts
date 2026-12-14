import { describe, expect, it } from 'vitest';
import { createCourse, extendCourse } from '../../../games/hyperline/lib/course.js';
import { SECTOR_LEN } from '../../../games/hyperline/lib/world.js';

describe('hyperline bar intro', () => {
  it('ends in a spike field right after the slab', () => {
    const c = createCourse(7);
    extendCourse(c, SECTOR_LEN * 2);
    const bar = c.objs.find((o: any) => o.t === 'bar')!;
    const g = c.objs.filter((o: any) => o.g === bar.g);
    const spikes = g.filter((o: any) => o.t === 'spike');
    expect(spikes.length).toBeGreaterThanOrEqual(3);
    expect(spikes[0]!.x).toBeGreaterThan(bar.x + (bar.w ?? 0) - 3);
    expect(spikes.every((s: any) => s.p === 'bar')).toBe(true);
  });
});
