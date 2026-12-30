import { describe, expect, it } from 'vitest';

import { hintPulse, hintTexel } from '../../../games/lanternkeep/hinttile.js';

const alpha = (u: number, v: number) => hintTexel(u, v)[3]!;

describe('lanternkeep hint tile light', () => {
  it('falls off softly from the middle and never reaches the plane edge', () => {
    expect(alpha(0, 0)).toBeGreaterThan(0.7);
    expect(alpha(0.3, 0)).toBeLessThan(alpha(0, 0));
    expect(alpha(0.6, 0)).toBeLessThan(alpha(0.3, 0));
    for (let k = -1; k <= 1; k += 0.05) {
      for (const [u, v] of [[1, k], [-1, k], [k, 1], [k, -1]]) expect(alpha(u!, v!)).toBeLessThan(0.02);
    }
  });

  it('draws a faint rounded outline', () => {
    expect(alpha(0.84, 0)).toBeGreaterThan(alpha(0.66, 0));
    expect(alpha(0.84, 0)).toBeLessThan(alpha(0, 0));
    expect(alpha(0.84, 0.84)).toBeLessThan(0.02); // the corner is rounded away
  });

  it('has no hard steps between neighbouring texels', () => {
    for (let u = -1; u < 1; u += 2 / 128) expect(Math.abs(alpha(u + 2 / 128, 0.1) - alpha(u, 0.1))).toBeLessThan(0.12);
  });

  it('pulses slowly, stays findable, and holds steady under reduced motion', () => {
    for (let t = 0; t < 10; t += 0.05) {
      expect(hintPulse(t)).toBeGreaterThanOrEqual(0.4);
      expect(hintPulse(t)).toBeLessThanOrEqual(0.8);
    }
    expect(hintPulse(Math.PI / 8)).not.toBe(hintPulse((3 * Math.PI) / 8));
    expect(hintPulse(0.3, true)).toBe(hintPulse(7, true));
  });
});
