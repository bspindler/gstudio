import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const html = readFileSync(fileURLToPath(new URL('../../../games/block-barn/index.html', import.meta.url)), 'utf8');
const fn = (name: string) => html.match(new RegExp(`function ${name}\\([^)]*\\) \\{[^]*?\\n\\}`))![0];

type Opts = { reduced?: boolean; dusk?: boolean; sunDusk?: boolean; hidden?: boolean; corner?: boolean; gesture?: boolean; quietMs?: number; glancing?: boolean };

/** Runs the real butterflyGlance source with a spy standing in for glanceAt. */
function run(opts: Opts = {}) {
  const calls: unknown[][] = [];
  const timers: { run: () => void; ms: number }[] = [];
  new Function('glanceAt', '$', 'matchMedia', 'document', 'dusk', 'sunDusk', 'cornerOpen', 'gesture', 'quietMs', 'glancing', 'setTimeout', `
    ${fn('butterflyGlanceLater')}
    butterflyGlanceLater();
  `)(
    (...a: unknown[]) => calls.push(a),
    () => ({ getBoundingClientRect: () => ({ left: 100, top: 50, width: 16, height: 12 }) }),
    () => ({ matches: !!opts.reduced }),
    { hidden: !!opts.hidden },
    !!opts.dusk, !!opts.sunDusk, !!opts.corner,
    opts.gesture ? {} : null,
    opts.quietMs ?? 6000,
    opts.glancing ? {} : null,
    (r: () => void, ms: number) => timers.push({ run: r, ms }),
  );
  const first = timers[0]!;
  first.run();
  return { calls, timers, ms: first.ms };
}

describe('block-barn: floor animals now and then glance up at the window butterfly', () => {
  it('while idle, looks up at the middle of the butterfly, now and then', () => {
    const r = run();
    expect(r.calls).toEqual([[108, 56, true]]);
    expect(r.ms).toBeGreaterThanOrEqual(12000);
    expect(r.timers).toHaveLength(2); // it comes round again
  });
  it('stays out of the way when not idle, when the butterfly is hidden or under reduced motion', () => {
    for (const o of [{ reduced: true }, { dusk: true }, { sunDusk: true }, { hidden: true }, { corner: true }, { gesture: true }, { quietMs: 0 }, { glancing: true }]) {
      const r = run(o);
      expect(r.calls, JSON.stringify(o)).toEqual([]);
      expect(r.timers).toHaveLength(2);
    }
  });
  it('lifts the eyes only, with the lift cleared for gap glances and drags', () => {
    expect(html).toMatch(/\.animal\.track \.eye \{ translate: calc\(var\(--track, 0\) \* 3px\) calc\(var\(--lift, 0\) \* -3px\);/);
    expect(fn('glanceAt')).toMatch(/setProperty\('--lift', up \? '1' : '0'\)/);
    expect(fn('glanceAt')).toMatch(/setProperty\('--lift', '0'\)/);
    expect(fn('eyesFollowDrag')).toMatch(/setProperty\('--lift', '0'\)/);
    expect(fn('butterflyGlanceLater')).not.toMatch(/sfx|say|talk/);
  });
});
