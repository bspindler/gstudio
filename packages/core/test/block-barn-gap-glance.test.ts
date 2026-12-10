import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const html = readFileSync(fileURLToPath(new URL('../../../games/block-barn/index.html', import.meta.url)), 'utf8');
const fn = (name: string) => html.match(new RegExp(`function ${name}\\([^)]*\\) \\{[^]*?\\n\\}`))![0];

type Box = { kind: string; k: number; x: number; y: number; w: number; h: number };

/** Runs the real glanceAt/clearGlance source against stand-in animals and a manual clock. */
function barn(opts: { reduced?: boolean; dusk?: boolean; boxes?: Box[] } = {}) {
  const animals = [0, 1].map(() => {
    const classes = new Set<string>();
    const vars: Record<string, string> = {};
    return {
      classes,
      vars,
      classList: { add: (c: string) => classes.add(c), remove: (c: string) => classes.delete(c) },
      style: { setProperty: (k: string, v: string) => { vars[k] = v; } },
    };
  });
  const boxes = opts.boxes ?? [0, 1].map((k) => ({ kind: 'animal', k, x: k * 300, y: 400, w: 100, h: 100 }));
  const timers = new Map<number, { at: number; run: () => void }>();
  let now = 0, next = 1;
  const api = new Function('hitBoxes', 'distTo', 'slotsEl', 'matchMedia', 'dusk', 'setTimeout', 'clearTimeout', `
    let glancing = null, glanceTimer = 0;
    ${fn('clearGlance')}
    ${fn('glanceAt')}
    return { glanceAt, clearGlance };
  `)(
    () => boxes,
    (b: Box, x: number, y: number) => Math.hypot(Math.max(b.x - x, 0, x - (b.x + b.w)), Math.max(b.y - y, 0, y - (b.y + b.h))),
    { children: animals.map((a) => ({ querySelector: () => a })) },
    () => ({ matches: !!opts.reduced }),
    !!opts.dusk,
    (run: () => void, ms: number) => { timers.set(next, { at: now + ms, run }); return next++; },
    (id: number) => { timers.delete(id); },
  ) as { glanceAt: (x: number, y: number) => void; clearGlance: () => void };
  const tick = (ms: number) => {
    const end = now + ms;
    for (;;) {
      const due = [...timers].filter(([, t]) => t.at <= end).sort((a, b) => a[1].at - b[1].at)[0];
      if (!due) break;
      timers.delete(due[0]);
      now = due[1].at;
      due[1].run();
    }
    now = end;
  };
  return { ...api, animals, tick, timers };
}

describe('block-barn: a gap tap gets a glance from the nearest floor animal', () => {
  it('turns only the nearest animal toward the puff, then drifts back and clears', () => {
    const b = barn();
    b.glanceAt(230, 450); // left of the second animal
    expect(b.animals[0]!.classes.has('track')).toBe(false);
    expect(b.animals[1]!.classes.has('track')).toBe(true);
    expect(b.animals[1]!.vars['--track']).toBe('-1');
    b.tick(2000);
    expect(b.animals[1]!.vars['--track']).toBe('0');
    expect(b.animals[1]!.classes.has('track')).toBe(true); // still easing home
    b.tick(1500);
    expect(b.animals[1]!.classes.has('track')).toBe(false);
  });
  it('can be cut short at any time, leaving no timer behind', () => {
    const b = barn();
    b.glanceAt(130, 450);
    expect(b.animals[0]!.vars['--track']).toBe('1');
    b.clearGlance();
    expect(b.animals[0]!.classes.has('track')).toBe(false);
    expect(b.timers.size).toBe(0);
  });
  it('does nothing under reduced motion, at nap time or with no floor animal', () => {
    for (const b of [barn({ reduced: true }), barn({ dusk: true }), barn({ boxes: [] })]) {
      b.glanceAt(130, 450);
      expect(b.animals.some((a) => a.classes.has('track'))).toBe(false);
      expect(b.timers.size).toBe(0);
    }
  });
  it('is part of the gap tap only, with no sound of its own', () => {
    expect(html).toMatch(/if \(!best \|\| bestD > NEAR\) \{ puffAt\(x, y\); glanceAt\(x, y\); return; \}/);
    expect(html.match(/glanceAt\(/g)).toHaveLength(3); // the definition, that one call and the idle butterfly glance
    expect(fn('glanceAt')).not.toMatch(/sfx|say|opacity/);
  });
  it('hands the eyes over to a drag without a stale timer clearing them', () => {
    expect(fn('eyesFollowDrag')).toMatch(/if \(!g\.dragL\) return;\s*clearGlance\(\);/);
  });
  it('is not cut off by a later touch ending, so a cancelled touch changes nothing', () => {
    expect(fn('endPointer')).not.toMatch(/clearGlance/);
    expect(fn('clearEyeFollow')).not.toMatch(/glanc/i);
  });
});
