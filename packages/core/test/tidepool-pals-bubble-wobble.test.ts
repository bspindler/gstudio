import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

const html = readFileSync(new URL('../../../games/tidepool-pals/index.html', import.meta.url), 'utf8');
const fn = () => html.slice(html.indexOf('function perkLost('), html.indexOf('function animateResult('));

describe('tidepool-pals: a bubble wobbles softly when a clear lands next to it', () => {
  it('has a slow code-drawn css wobble on the bubble shell, off for reduced motion', () => {
    expect(html).toMatch(/\.ice\.bwob\{animation:bwob 1\.1s/);
    expect(html).toContain('@keyframes bwob');
    expect(html).toMatch(/prefers-reduced-motion:reduce\)\{\.ice\.bwob\{animation:none/);
  });
  it('is triggered only for bubbles, only with motion, and touches no board state', () => {
    const f = fn();
    expect(f).toContain("cell.k === 'bubble'");
    expect(f).toContain('bwob');
    expect(f).toContain('motion()');
    expect(f).not.toMatch(/prog|fetch|http|hp\s*[-+]?=/);
  });
});
