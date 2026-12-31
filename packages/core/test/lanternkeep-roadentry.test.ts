import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

import { entryGlow, entryTile } from '../../../games/lanternkeep/roadentry.js';
import { LEVELS } from '../../../games/lanternkeep/lib/levels.js';

const toPath = (pts: number[][]) => ({ pts: pts.map(([c, r]) => ({ x: c! + 0.5, y: r! + 0.5 })) });

describe('lanternkeep road entry glow', () => {
  it('marks the first stone on the board for night 1', () => {
    expect(entryTile(toPath(LEVELS[0]!.paths[0] as number[][]))).toEqual({ c: 4, r: 0 });
  });

  it('handles a side entry and a missing path', () => {
    expect(entryTile(toPath([[-1, 3], [4, 3]]))).toEqual({ c: 0, r: 3 });
    expect(entryTile(undefined)).toBeNull();
  });

  it('is passed to the renderers only on night 1 before a wave is running', () => {
    const html = readFileSync(new URL('../../../games/lanternkeep/index.html', import.meta.url), 'utf8');
    expect(html).toContain("entry: levelIndex === 0 && g.phase === 'ready' ? entryTile(g.paths[0]) : null");
  });

  it('stays steady and soft, with no breath under reduced motion', () => {
    for (let t = 0; t < 20; t += 0.1) {
      expect(entryGlow(t)).toBeGreaterThan(0.6);
      expect(entryGlow(t)).toBeLessThanOrEqual(1);
    }
    expect(entryGlow(0.3, true)).toBe(entryGlow(7, true));
  });
});
