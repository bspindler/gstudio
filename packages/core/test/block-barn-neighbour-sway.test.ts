import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const html = readFileSync(fileURLToPath(new URL('../../../games/block-barn/index.html', import.meta.url)), 'utf8');

describe('block-barn: blocks beside a tapped block sway once, tiny and slow', () => {
  const start = html.indexOf('function neighbourSway(');
  const fn = html.slice(start, html.indexOf('\n}\n', start));
  it('is silent, textless, calm and off under reduced motion', () => {
    expect(start).toBeGreaterThan(0);
    expect(fn).toMatch(/prefers-reduced-motion/);
    expect(fn).not.toMatch(/textContent|sfx\.|tone\(|talk\(|createElement/);
  });
  it('sways the neighbours either side, and is part of the naming tap', () => {
    expect(fn).toMatch(/k - 1, k \+ 1/);
    const name = html.slice(html.indexOf('function nameBlock('), html.indexOf('function yawnAnimal('));
    expect(name).toMatch(/neighbourSway\(k\)/);
  });
  it('is a small, slow rotation of the block body only', () => {
    expect(html).toMatch(/\.body\.nsway \{ animation: neighbour-sway 1s/);
    expect(html).toMatch(/\.body\.nsway \{ animation: none/);
    const at = html.indexOf('@keyframes neighbour-sway');
    const kf = html.slice(at, html.indexOf('\n', at));
    expect(kf).toMatch(/rotate\(/);
    expect(kf).not.toMatch(/translate|opacity|filter|brightness/);
    const degs = [...kf.matchAll(/rotate\((-?[\d.]+)deg\)/g)].map((m) => Math.abs(Number(m[1])));
    expect(Math.max(...degs)).toBeLessThanOrEqual(1);
  });
});
