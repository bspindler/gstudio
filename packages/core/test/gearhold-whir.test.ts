import { describe, it, expect } from 'vitest';
// @ts-expect-error plain JS module without types
import { whirState, WHIR_RANGE, WHIR_MAX } from '../../../games/gearhold/whir.js';

const bot = (x: number, y: number, more: object = {}) => ({ x, y, speed: 2, awake: true, dead: false, ...more });
// Player at the origin facing +x; +y is the player's right.
const P = { x: 0, y: 0, a: 0 };

describe('gearhold machine whir', () => {
  it('is silent with nothing in range', () => {
    expect(whirState([], P).gain).toBe(0);
    expect(whirState([bot(WHIR_RANGE + 1, 0)], P).gain).toBe(0);
  });
  it('grows as a machine closes in and stays faint', () => {
    const far = whirState([bot(6, 0)], P).gain;
    const near = whirState([bot(2, 0)], P).gain;
    expect(far).toBeGreaterThan(0);
    expect(near).toBeGreaterThan(far);
    expect(whirState([bot(0.1, 0)], P).gain).toBeLessThanOrEqual(WHIR_MAX);
    expect(WHIR_MAX).toBeLessThanOrEqual(0.1);
  });
  it('pans toward the nearest machine, following the way the player faces', () => {
    expect(whirState([bot(0, 3)], P).pan).toBeGreaterThan(0.5);
    expect(whirState([bot(0, -3)], P).pan).toBeLessThan(-0.5);
    expect(whirState([bot(3, 0)], P).pan).toBeCloseTo(0);
    expect(whirState([bot(0, 5), bot(0, -2)], P).pan).toBeLessThan(0);
    expect(whirState([bot(3, 0)], { ...P, a: Math.PI / 2 }).pan).toBeLessThan(-0.5);
  });
  it('ignores wrecks, sleepers and machines that cannot close in', () => {
    const quiet = [bot(1, 0, { dead: true }), bot(1, 0, { awake: false }), bot(1, 0, { speed: 0 })];
    expect(whirState(quiet, P).gain).toBe(0);
  });
});
