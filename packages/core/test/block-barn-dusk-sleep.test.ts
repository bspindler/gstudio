import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const html = readFileSync(fileURLToPath(new URL('../../../games/block-barn/index.html', import.meta.url)), 'utf8');

describe('block-barn: idle animals sleep at the sun dusk', () => {
  const fn = html.slice(html.indexOf('function sleepSync('), html.indexOf('function tapSun('));
  it('only at the sun dusk after a quiet spell, never under reduced motion, no sound or text', () => {
    expect(fn).toMatch(/sunDusk && quietMs >= SLEEP_AFTER/);
    expect(fn).toMatch(/prefers-reduced-motion/);
    expect(fn).not.toMatch(/textContent|sfx\.|tone\(|talk\(/);
  });
  it('closes the eyes fully and slows the breathing, off under reduced motion', () => {
    expect(html).toMatch(/\.animal\.drowse\.sleep \.eye \{[^}]*scaleY\(\.06\)/);
    expect(html).toMatch(/\.animal\.drowse\.sleep \.art \{ animation-duration: 11s/);
    expect(html).toMatch(/\.animal\.drowse\.sleep \.art \{ animation: none/);
  });
  it('sleepers breathe out a soft code-drawn bubble that exists only while asleep, off under reduced motion', () => {
    expect(html).toMatch(/\.animal\.drowse\.sleep::after \{ content: ""[^}]*animation: sleep-bubble 6s/);
    expect(html).not.toMatch(/\.animal::after|\.animal\.drowse::after/);
    expect(html).toMatch(/@keyframes sleep-bubble/);
    expect(html).toMatch(/\.animal\.drowse\.sleep::after \{ animation: none; display: none/);
  });
  it('a tap wakes them before it answers', () => {
    const tap = html.slice(html.indexOf('function tapAt('), html.indexOf('function tapAt(') + 200);
    expect(tap.indexOf('quietMs = 0')).toBeLessThan(tap.indexOf('sleepSync()'));
  });
});
