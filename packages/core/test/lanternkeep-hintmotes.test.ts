import { describe, expect, it } from 'vitest';

import { hintMotes } from '../../../games/lanternkeep/hintmotes.js';

describe('lanternkeep hint motes', () => {
  it('stays a few faint motes inside the tile', () => {
    for (let t = 0; t < 8; t += 0.1) {
      const motes = hintMotes(t);
      expect(motes.length).toBeLessThanOrEqual(6);
      for (const m of motes) {
        expect(Math.abs(m.dx)).toBeLessThanOrEqual(0.45);
        expect(Math.abs(m.dz)).toBeLessThanOrEqual(0.45);
        expect(m.up).toBeGreaterThanOrEqual(0);
        expect(m.up).toBeLessThan(1);
        expect(m.a).toBeGreaterThanOrEqual(0);
        expect(m.a).toBeLessThanOrEqual(1);
      }
    }
  });

  it('rises slowly and fades smoothly, never popping in or out', () => {
    for (const reduced of [false, true]) {
      let prev = hintMotes(0, reduced);
      for (let t = 1 / 60; t < 12; t += 1 / 60) {
        const next = hintMotes(t, reduced);
        next.forEach((m, i) => {
          const was = prev[i]!;
          expect(Math.abs(m.a - was.a)).toBeLessThan(0.03);
          // a mote only jumps back to the ground while it is invisible
          if (m.up < was.up) expect(Math.max(m.a, was.a)).toBeLessThan(0.03);
          else expect(m.up - was.up).toBeLessThan(0.01);
        });
        prev = next;
      }
    }
  });

  it('is calmer with reduced motion: fewer motes and no sway', () => {
    expect(hintMotes(1, true).length).toBeLessThan(hintMotes(1).length);
    // one full reduced-motion cycle apart or not, a mote keeps its column
    expect(hintMotes(0.7, true).map((m) => m.dx)).toEqual(hintMotes(2.9, true).map((m) => m.dx));
  });
});
