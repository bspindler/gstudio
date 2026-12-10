import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

const html = readFileSync(new URL('../../../games/tidepool-pals/index.html', import.meta.url), 'utf8');

describe('tidepool-pals win hop', () => {
  const fn = html.match(/function palHop\(\)\s*\{([\s\S]*?)\n\}/)?.[1] ?? '';

  it('hops the free pals once when the last goal lands, before the unchanged win delay', () => {
    expect(html).toContain('bloomWave(); palHop(); setTimeout(win, 380)');
    expect(fn).toContain('!motion()');
    expect(fn).toMatch(/cell\.k !== 'pal' \|\| cell\.ice/);
  });

  it('staggers across the 7x8 board and finishes in under a second', () => {
    const step = Number(fn.match(/\(r \+ c\) \* (\d+)/)![1]);
    const dur = Number(html.match(/animation:winhop (\.\d+)s [^;}]*var\(--hd/)![1]) * 1000;
    expect(step).toBeGreaterThan(0);
    expect((7 + 6) * step + dur).toBeLessThan(1000);
  });
});
