import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const html = readFileSync(fileURLToPath(new URL('../../../games/block-barn/index.html', import.meta.url)), 'utf8');

describe('block-barn: floor animals watch a dragged friend', () => {
  it('moves only the eyes, slowly, with the separate translate property', () => {
    const m = html.match(/\.animal\.track \.eye \{([^}]*)\}/);
    expect(m).toBeTruthy();
    const secs = Number(m![1]!.match(/transition: translate (\d+(\.\d+)?)s/)![1]!);
    expect(secs).toBeGreaterThanOrEqual(1);
    expect(m![1]).not.toMatch(/opacity|animation/);
  });
  it('stays still under reduced motion', () => {
    const rm = html.slice(html.indexOf('@media (prefers-reduced-motion: reduce)'));
    expect(rm).toMatch(/\.animal\.track \.eye \{ translate: none/);
    expect(html).toMatch(/function eyesFollowDrag\(g\) \{\s*if \(g\.fired \|\| matchMedia\('\(prefers-reduced-motion: reduce\)'\)/);
  });
  it('clears on every end or cancel of the gesture', () => {
    expect(html).toMatch(/function endPointer\(e, cancelled\) \{[^]*?clearEyeFollow\(\);/);
    expect(html).toMatch(/pointercancel', \(e\) => endPointer\(e, true\)/);
  });
});
