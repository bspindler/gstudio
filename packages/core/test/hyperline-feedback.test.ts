// Playtest feedback (2026-11-30): dead stretches under low ceilings, cramped late-game spacing, spikes hidden behind
// blocks, revives too cheap to be a choice, and practice starts unlocked by practice itself.
import { describe, expect, it } from 'vitest';

import { createCourse, extendCourse, gapAt, LEE } from '../../../games/hyperline/lib/course.js';
import { farAfter, newRunStats, REVIVE_MIN, reviveCost, runCredits } from '../../../games/hyperline/lib/meta.js';
import { AIR, speedAt } from '../../../games/hyperline/lib/world.js';

type O = { t: string; x: number; w?: number; h?: number; y?: number; g: number; p: string; inv?: boolean; lee?: number; sl?: number };
const build = (seed: number, until: number) => { const c = createCourse(seed); extendCourse(c, until); return c.objs as unknown as O[]; };
const groups = (objs: O[]) => {
  const by = new Map<number, O[]>();
  for (const o of objs) if (o.t !== 'chip') { if (!by.has(o.g)) by.set(o.g, []); by.get(o.g)!.push(o); }
  return [...by.entries()].sort((a, b) => a[0] - b[0]).map(([, v]) => v);
};

describe('hyperline playtest: pacing', () => {
  it('two low-ceiling patterns never come back to back', () => {
    for (let s = 1; s <= 150; s++) {
      const gs = groups(build(s, 1000));
      for (let i = 1; i < gs.length; i++) {
        const still = (g: O[]) => g[0]!.p === 'bar' || g[0]!.p === 'spikeBar';
        expect(still(gs[i - 1]!) && still(gs[i]!)).toBe(false);
      }
    }
  });

  it('sector 2 never goes 3 seconds without something to jump', () => {
    for (let s = 1; s <= 200; s++) {
      const hz = build(s, 520).filter((o) => o.t !== 'chip' && o.t !== 'bar' && o.x > 250 && o.x < 500).map((o) => o.x);
      for (let i = 1; i < hz.length; i++) expect((hz[i]! - hz[i - 1]!) / speedAt(hz[i]!)).toBeLessThan(3);
    }
  });

  it('the gap between patterns grows with speed: past 1500m it is room to land and set up the next jump', () => {
    expect(gapAt(100, 0.1) / speedAt(100)).toBeGreaterThanOrEqual(0.4);
    expect(gapAt(1600, 1) / speedAt(1600)).toBeGreaterThanOrEqual(0.6);
    // land half a jump past the last obstacle, then at least a quarter second of track before the next
    for (let s = 1; s <= 60; s++) {
      const gs = groups(build(s, 2700)).filter((g) => g[0]!.x >= 1500);
      for (let i = 1; i < gs.length; i++) {
        const end = Math.max(...gs[i - 1]!.map((o) => o.x + (o.w ?? 0.8))), st = Math.min(...gs[i]!.map((o) => o.x));
        expect((st - end) / speedAt(end)).toBeGreaterThan(AIR / 2 + 0.25);
      }
    }
  });

  it('a lone slot gate leaves room after it for an early thread to land', () => {
    for (let s = 1; s <= 60; s++) {
      const gs = groups(build(s, 2400));
      for (let i = 0; i + 1 < gs.length; i++) {
        const g = gs[i]!;
        if (g[0]!.p !== 'gate' && g[0]!.p !== 'sweep') continue;
        const last = Math.max(...g.map((o) => o.x + (o.w ?? 0.8))), next = Math.min(...gs[i + 1]!.map((o) => o.x));
        expect((next - last) / speedAt(last)).toBeGreaterThan(AIR);
      }
    }
  });
});

describe('hyperline playtest: spikes hidden behind blocks', () => {
  it('a ground spike right behind a block is flagged for a marker; open-track spikes are not', () => {
    let flagged = 0;
    for (let s = 1; s <= 80; s++) {
      const objs = build(s, 1200);
      const blocks = objs.filter((o) => o.t === 'block' && !o.sl && (o.h ?? 0) >= 1 && (o.h ?? 0) < 3);
      for (const sp of objs.filter((o) => o.t === 'spike' && !o.inv && o.y === 0)) {
        const hid = blocks.some((b) => b.x < sp.x && sp.x >= b.x + b.w! - 0.01 && sp.x - (b.x + b.w!) < LEE);
        expect(!!sp.lee).toBe(hid);
        if (sp.lee) flagged++;
      }
    }
    expect(flagged).toBeGreaterThan(20);
  });
});

describe('hyperline playtest: revives cost what the run is worth', () => {
  it('never under the floor, and grows with what the run has earned', () => {
    const s = newRunStats('endless');
    expect(reviveCost(s)).toBe(REVIVE_MIN);
    const late = { ...s, dist: 1600, chipPts: 500, near: 20 };
    expect(runCredits(late)).toBeGreaterThan(REVIVE_MIN);
    expect(reviveCost(late)).toBeGreaterThanOrEqual(runCredits(late) * 0.75);
    expect(reviveCost(late) % 25).toBe(0);
    expect(reviveCost({ ...late, dist: 2600 })).toBeGreaterThan(reviveCost(late));
  });

  it('practice runs price on the distance actually run', () => {
    const p = { ...newRunStats('endless', 7), dist: 1520 };
    expect(reviveCost(p)).toBe(REVIVE_MIN);
  });
});

describe('hyperline playtest: practice unlocks come from full runs', () => {
  it('a full run from sector 1 raises the furthest sector; a practice run never does', () => {
    expect(farAfter(3, 5, 1)).toBe(5);
    expect(farAfter(6, 5, 1)).toBe(6);
    expect(farAfter(3, 5, 3)).toBe(3);
    expect(farAfter(3, 9, 2)).toBe(3);
  });
});
