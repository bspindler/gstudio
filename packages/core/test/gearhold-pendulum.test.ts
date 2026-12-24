import { describe, expect, it } from 'vitest';

const { PENDULUM, pendulumSwing, pendulumBlocks } = (await import(new URL('../../../games/gearhold/pendulum.js', import.meta.url).href)) as {
  PENDULUM: { period: number; reach: number; radius: number };
  pendulumSwing: (t: number, x: number) => number;
  pendulumBlocks: (t: number, x: number, y: number, ax: number, ay: number, bx: number, by: number) => boolean;
};
const { LEVELS } = (await import(new URL('../../../games/gearhold/levels.js', import.meta.url).href)) as {
  LEVELS: { map: string[] }[];
};

describe('gearhold pendulums', () => {
  it('swing on a steady, repeating beat within their reach', () => {
    for (let t = 0; t < 12; t += 0.17) {
      expect(pendulumSwing(t, 3)).toBeCloseTo(pendulumSwing(t + PENDULUM.period, 3), 9);
      expect(Math.abs(pendulumSwing(t, 3))).toBeLessThanOrEqual(PENDULUM.reach + 1e-9);
    }
  });

  it('block a line across the pivot only for part of the swing', () => {
    let blocked = 0;
    const n = 600;
    for (let i = 0; i < n; i++) if (pendulumBlocks((i / n) * PENDULUM.period, 0, 5, 0.5, 0, 0.5, 10)) blocked++;
    expect(blocked / n).toBeGreaterThan(0.05);
    expect(blocked / n).toBeLessThan(0.5);
  });

  it('never block a line that stays far from the arc', () => {
    for (let t = 0; t < PENDULUM.period; t += 0.1) expect(pendulumBlocks(t, 0, 5, 0, 0, 10, 0)).toBe(false);
  });

  it('are only in Pendulum Hall (level 12)', () => {
    LEVELS.forEach((l, i) => {
      if (i === 11) expect(l.map.join('')).toContain('q');
      else expect(l.map.join('')).not.toContain('q');
    });
  });
});
