import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { INTRO } from '../../../games/hyperline/lib/course.js';
import { introIcon } from '../../../games/hyperline/lib/introicon.js';

const html = readFileSync(new URL('../../../games/hyperline/index.html', import.meta.url), 'utf8');
const sectors = Object.keys(INTRO).map(Number);

describe('hyperline sector intro silhouette', () => {
  it('draws one for every sector that introduces an obstacle, each different', () => {
    const icons = sectors.map(introIcon);
    for (const s of icons) expect(s).toMatch(/^<svg [^>]*aria-hidden="true".*<\/svg>$/);
    expect(new Set(icons).size).toBe(sectors.length);
  });
  it('draws none where nothing is introduced', () => {
    expect(introIcon(0)).toBe('');
    expect(introIcon(sectors.length + 1)).toBe('');
    expect(introIcon(99)).toBe('');
  });
  it('is text-free, still, asset-free and only magenta, red or cyan', () => {
    for (const s of sectors.map(introIcon)) {
      expect(s).not.toMatch(/<text|<animate|<image|href|url\(|http/);
      for (const c of s.match(/#[0-9A-F]{6}/gi) ?? []) expect(['#FF2BD6', '#FF2B5E', '#22F0FF']).toContain(c);
    }
  });
  it('is filled in by the banner', () => {
    expect(html).toContain('id="banI"');
    expect(html).toContain("$('banI').innerHTML = introIcon(i)");
  });
});
