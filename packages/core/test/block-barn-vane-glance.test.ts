import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const html = readFileSync(fileURLToPath(new URL('../../../games/block-barn/index.html', import.meta.url)), 'utf8');
const fn = (name: string) => html.match(new RegExp(`function ${name}\\([^)]*\\) \\{[^]*?\\n\\}`))![0];

describe('block-barn: a vane tap makes the nearest animals look up', () => {
  it('is part of the vane tap, eyes only, with no sound', () => {
    expect(fn('tapVane')).toMatch(/vaneGlance\(\)/);
    const src = fn('vaneGlance');
    expect(src).toMatch(/\.slice\(0, 2\)/);
    expect(src).toMatch(/dusk \|\| sunDusk \|\| matchMedia\('\(prefers-reduced-motion: reduce\)'\)\.matches/);
    expect(src).toMatch(/'--lift', '1'/);
    expect(src).not.toMatch(/sfx|say|opacity/);
  });

  it('drifts back and clears on its own timer', () => {
    const src = fn('vaneGlance');
    expect(src).toMatch(/'--track', '0'/);
    expect(src).toMatch(/clearVaneLook, 1500/);
    expect(fn('clearVaneLook')).toMatch(/clearTimeout\(vaneTimer\)/);
  });
});
