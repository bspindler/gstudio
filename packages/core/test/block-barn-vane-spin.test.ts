import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

const html = readFileSync(new URL('../../../games/block-barn/index.html', import.meta.url), 'utf8');
const src = html.match(/function vanePlace\([\s\S]*?\n}\n/)?.[0] ?? '';
type Box = { x: number; w: number };
type Place = (zone: Box, H: number, cx: number, ring: { x: number; y: number; r: number } | null) => { ax: number; ay: number; s: number };
const vanePlace = new Function(`${src}; return vanePlace;`) as () => Place;

const R = Math.hypot(19, 13);

describe('block-barn weathervane spin', () => {
  // wall-relative px; the zone is pinned to the wall's right edge, with the 56px ring 10px in from it
  for (const W of [330, 360, 390, 430]) {
    for (const H of [90, 110, 140, 200]) {
      for (const ringY of [30, 38, 50]) {
        it(`stays in its zone and clear of the ring (wall ${W}x${H}, ring y ${ringY})`, () => {
          const zone = { x: W - 88, w: 88 };
          const ring = { x: W - 38, y: ringY, r: 28 };
          const p = vanePlace()(zone, H, W - 40, ring);
          const r = R * p.s;
          expect(p.ax - r).toBeGreaterThanOrEqual(zone.x);
          expect(p.ax + r).toBeLessThanOrEqual(zone.x + zone.w);
          expect(p.ay + r).toBeLessThanOrEqual(H);
          expect(Math.hypot(p.ax - ring.x, p.ay - ring.y)).toBeGreaterThanOrEqual(ring.r + r);
          const bh = (H - p.ay) / 0.6;
          expect(Math.hypot(p.ax - ring.x, p.ay - 0.18 * bh + 0.5 - ring.y)).toBeGreaterThanOrEqual(ring.r + 5.5);
        });
      }
    }
  }

  it('stays full size and in place when the ring is far away', () => {
    const p = vanePlace()({ x: 100, w: 120 }, 140, 160, { x: 350, y: 38, r: 28 });
    expect(p).toEqual({ ax: 160, ay: 30 + 0.4 * 110, s: 1 });
  });
});
