import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';

describe('hyperline: music ducks under the crash and eases back', () => {
  const src = readFileSync(new URL('../../../games/hyperline/audio.js', import.meta.url), 'utf8');
  it('dips on death, holds about 0.6 s, then eases back to full', () => {
    expect(src).toMatch(/const DUCK_HOLD = 0\.6;/);
    expect(src).toMatch(/musicDuck\.gain\.setTargetAtTime\(0\.12, t, 0\.04\); musicDuck\.gain\.setTargetAtTime\(1, t \+ DUCK_HOLD, /);
  });
});
