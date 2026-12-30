import { describe, expect, it } from 'vitest';
import { LAST_HAND_LEVEL, features, levelDef, validateLevel } from '../../../games/tidepool-pals/levels.js';

describe('tidepool pals: level 38, seahorse pool with nets and a stranded pal', () => {
  const def = levelDef(38);
  it('is valid and is a hand-built level', () => {
    expect(def.n).toBe(38);
    expect(LAST_HAND_LEVEL).toBeGreaterThanOrEqual(38);
    expect(validateLevel(def)).toEqual([]);
  });
  it('has three nets, one stranded pal, a downward exit and a rightward tide', () => {
    const f = features(def);
    expect(f.ice).toBe(3);
    expect(f.rock).toBe(0);
    expect(def.layout.join('').split('P').length - 1).toBe(1);
    expect(def.exit).toBe('down');
    expect(def.tide?.dir).toBe('right');
  });
});
