import { describe, it, expect } from 'vitest';
// @ts-expect-error plain JS module without types
import { sidePan } from '../../../games/gearhold/whir.js';

// Player at the origin facing +x; +y is the player's right.
const P = { x: 0, y: 0, a: 0 };

describe('gearhold notice chirp side', () => {
  it('pans toward the machine, following the way the player faces', () => {
    expect(sidePan({ x: 0, y: 3 }, P)).toBeGreaterThan(0.5);
    expect(sidePan({ x: 0, y: -3 }, P)).toBeLessThan(-0.5);
    expect(sidePan({ x: 3, y: 0 }, P)).toBeCloseTo(0);
    expect(sidePan({ x: 3, y: 0 }, { ...P, a: Math.PI / 2 })).toBeLessThan(-0.5);
  });
  it('is centred for a machine on top of the player', () => {
    expect(sidePan({ x: 0, y: 0 }, P)).toBe(0);
  });
});
