import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

import { glowSurfaces } from '../../../games/hyperline/render3d.js';
import { CEIL_Y, PS } from '../../../games/hyperline/lib/world.js';

const src = readFileSync(new URL('../../../games/hyperline/render3d.js', import.meta.url), 'utf8');
const flip = { t: 'flip', x: 20, w: 30 };

describe('hyperline runner glow fades out at the track instead of being sliced by it', () => {
  it('fades at the floor track, with no ceiling where none is drawn', () => {
    const s = glowSurfaces({ x: 5, y: 0 }, [flip]);
    expect(s.floor).toBe(0);
    expect(s.ceil).toBeGreaterThan(CEIL_Y + 10);
  });

  it('fades at the ceiling track too inside a flip zone', () => {
    expect(glowSurfaces({ x: 30, y: CEIL_Y - PS }, [flip])).toEqual({ floor: 0, ceil: CEIL_Y });
  });

  it('follows a runner falling into a pit, so the glow does not vanish below track level', () => {
    expect(glowSurfaces({ x: 5, y: -1.5 }, []).floor).toBe(-1.5);
  });

  it('keeps the depth test, so blocks and hazards in front still hide the glow', () => {
    expect(src).toMatch(/const glow = new T\.Sprite\(new T\.SpriteMaterial\(\{ map: glowTex, blending: T\.AdditiveBlending, depthWrite: false, transparent: true, opacity: 0\.3, toneMapped: false \}\)\);/);
  });
});
