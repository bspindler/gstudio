import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

const html = readFileSync(new URL('../../../games/hyperline/index.html', import.meta.url), 'utf8');

describe('hyperline HUD sector line vs sector banner', () => {
  it('hides the small sector line only while the banner is showing', () => {
    expect(html).toContain('.stage:has(.banner:not([hidden])) .dist .sec{opacity:0}');
  });
  it('fades the line out and back in', () => {
    expect(html).toMatch(/\.dist \.sec\{[^}]*transition:opacity [^}]*\}/);
  });
});
