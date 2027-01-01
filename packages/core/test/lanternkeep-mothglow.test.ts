import { describe, expect, it } from 'vitest';

// @ts-expect-error plain JS game module without types
import { creatureModel } from '../../../games/lanternkeep/models-three.js';

type Mat = { emissive: { r: number; g: number; b: number }; emissiveIntensity: number };

/** Linear luminance of the light the wing gives off on its own, so it reads on the dark road. */
function wingGlow(type: string): number {
  const m: Mat = creatureModel(type).parts.wings[0].g.children[0].material;
  return (0.2126 * m.emissive.r + 0.7152 * m.emissive.g + 0.0722 * m.emissive.b) * m.emissiveIntensity;
}

describe('lanternkeep: moth wings against the night road', () => {
  it('the plain moth glows softly, well above the near-black it was', () => {
    expect(wingGlow('moth')).toBeGreaterThan(0.025);
  });

  it('stays dimmer than the Moth Mother', () => {
    expect(wingGlow('moth')).toBeLessThan(wingGlow('mothmother') * 0.8);
  });

  it('leaves fireflies and lampmoths as they were', () => {
    for (const type of ['firefly', 'lampmoth']) expect(wingGlow(type)).toBeLessThan(0.007);
  });
});
