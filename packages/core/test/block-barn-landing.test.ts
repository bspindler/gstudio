import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const html = readFileSync(fileURLToPath(new URL('../../../games/block-barn/index.html', import.meta.url)), 'utf8');
const between = (a: string, b: string) => html.slice(html.indexOf(a), html.indexOf(b));

describe('block-barn: an animal let go on the hay lands with one soft squash', () => {
  it('is one slow squash of the picture only, with no flashing', () => {
    expect(html).toMatch(/\.animal\.land \.pic \{ animation: land-squash 1\.4s ease-in-out; \}/);
    const m = html.match(/@keyframes land-squash \{[^]*?\}\s*\}/);
    expect(m).toBeTruthy();
    expect(m![0]).not.toMatch(/opacity|color|filter|infinite/);
  });
  it('stays still under reduced motion', () => {
    const rm = html.slice(html.indexOf('@media (prefers-reduced-motion: reduce)'));
    expect(rm).toMatch(/\.animal\.land \.pic \{ animation: none/);
  });
  it('is queued only by the trot, as it arrives, so a cancelled touch gets nothing', () => {
    const trot = between('function trotAnimal', 'function landAnimal');
    expect(trot).toMatch(/if \(!matchMedia\([^]*landAnimal\(a, l, 2400\)/);
    expect(html.match(/landAnimal\(/g)).toHaveLength(2); // the definition and the one call
  });
  it('plays at most once per release, silently, and gives way to newer answers', () => {
    const land = between('function landAnimal', 'function hoofprints');
    expect(land).not.toMatch(/sfx\.|talk\(|textContent/);
    expect(land).toMatch(/a\._landTok !== tok/);
    expect(land).toMatch(/inside\.has\(l\)/);
    for (const [from, to] of [['function moveAnimal', 'function react'], ['function yawnAnimal', 'function trotAnimal'], ['function trotAnimal', 'function landAnimal']]) {
      expect(between(from!, to!)).toMatch(/cancelLand\(a\)/);
    }
  });
});
