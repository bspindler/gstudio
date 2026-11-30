import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const html = readFileSync(fileURLToPath(new URL('../../../games/block-barn/index.html', import.meta.url)), 'utf8');

describe('block-barn: sleeping animals stretch awake at morning', () => {
  const wake = html.slice(html.indexOf('function wakeStretch('), html.indexOf('function tapSun('));
  const tap = html.slice(html.indexOf('function tapSun('), html.indexOf('function resetSun('));
  it('staggers the existing dusk-stretch, no sound or text, off under reduced motion', () => {
    expect(wake).toMatch(/prefers-reduced-motion/);
    expect(wake).toMatch(/i \* \d+/);
    expect(wake).toMatch(/restart\(a, 'dusk-stretch'\)/);
    expect(wake).not.toMatch(/textContent|sfx\.|tone\(|talk\(/);
  });
  it('the sun tap still toggles once and only morning stretches', () => {
    expect(tap.match(/sunDusk = !sunDusk/g)?.length).toBe(1);
    expect(tap).toMatch(/sunDusk \? \[\]/);
    expect(tap).toMatch(/wakeStretch\(sleepers\)/);
  });
});
