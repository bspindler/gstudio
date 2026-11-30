import { describe, expect, it } from 'vitest';

import { createCourse, type Course, type Obj } from '../../../games/hyperline/lib/course.js';
import { createHistory, deathInsight, HIST, markJump, patternSector, recordFrame, TAP } from '../../../games/hyperline/lib/insight.js';
import { createRunner, step } from '../../../games/hyperline/lib/sim.js';
import { BAR_Y, STEP } from '../../../games/hyperline/lib/world.js';

const bare = (objs: Obj[]): Course => { const c = createCourse(5); c.objs.length = 0; c.nextX = 1e9; c.objs.push(...objs.map((o) => ({ ...o }))); return c; };
const spikes = (x: number, n: number, p = 'spikes'): Obj[] => Array.from({ length: n }, (_, i) => ({ t: 'spike', x: x + i * 0.8, y: 0, inv: false, p }) as Obj);

/** Plays a course as the game does: input(frame) is the raw press; a press is buffered for TAP frames. */
function play(c: Course, input: (f: number) => boolean, until = 60) {
  const r = createRunner(), h = createHistory();
  let buf = 0;
  for (let f = 0; !r.dead && r.x < until; f++) {
    if (input(f)) buf = TAP;
    recordFrame(h, r, input(f));
    const ev = step(r, c, buf > 0);
    if (buf > 0) buf--;
    if (ev.some((e) => e.t === 'jump')) { markJump(h); buf = 0; }
  }
  return { r, h };
}
/** Frames at which a single tap clears the course. */
function tapWindow(objs: Obj[]) {
  const ok: number[] = [];
  for (let f = 0; f < 200; f++) if (!play(bare(objs), (k) => k === f).r.dead) ok.push(f);
  return ok;
}

describe('hyperline death insight', () => {
  const course = () => spikes(14, 3);
  const win = tapWindow(course());

  it('the test course has a real window', () => {
    expect(win.length).toBeGreaterThan(5);
  });

  it('a jump before the window is early, by how much', () => {
    const f = win[0]! - 12, { r, h } = play(bare(course()), (k) => k === f);
    expect(r.dead).toBe('spike');
    const ins = deathInsight(h, bare(course()), r);
    expect(ins.verdict).toBe('early');
    expect(ins.ms).toBe(Math.round(12 * STEP * 1000));
    expect(ins.win).toBe(Math.round(win.length * STEP * 1000));
    expect(ins.pattern).toBe('spikes');
  });

  it('a jump after the window is late', () => {
    // a frame or two past the window the runner is already on the spikes, so the tap is what came late
    for (const d of [1, 2]) {
      const f = win.at(-1)! + d, { r, h } = play(bare(course()), (k) => k === f);
      expect(r.dead).toBe('spike');
      const ins = deathInsight(h, bare(course()), r);
      expect(ins.verdict).toBe('late');
      expect(ins.ms).toBe(Math.round(d * STEP * 1000));
    }
  });

  it('no jump at all', () => {
    const { r, h } = play(bare(course()), () => false);
    expect(deathInsight(h, bare(course()), r).verdict).toBe('none');
  });

  it('clearing one cluster then missing the next is a missed jump, not an early one', () => {
    const objs = [...spikes(14, 2), ...spikes(30, 2, 'twin')];
    const first = tapWindow(spikes(14, 2));
    const { r, h } = play(bare(objs), (k) => k === first[Math.floor(first.length / 2)]);
    expect(r.dead).toBe('spike');
    const ins = deathInsight(h, bare(objs), r);
    expect(ins.verdict).toBe('none');
    expect(ins.pattern).toBe('twin');
  });

  it('holding jump into a low ceiling reads as held, not mistimed', () => {
    const objs: Obj[] = [...spikes(14, 1), { t: 'bar', x: 19, w: 5, y: BAR_Y, p: 'spikeBar' } as Obj];
    const w = tapWindow(spikes(14, 1)), f = w[Math.floor(w.length / 2)]!;
    const { r, h } = play(bare(objs), (k) => k >= f); // pressed and held
    expect(r.dead).toBe('bar');
    expect(deathInsight(h, bare(objs), r).verdict).toBe('held');
  });

  it('a gap too long for any jump is boxed: no tap clears it', () => {
    const objs = [{ t: 'pit', x: 14, w: 16, p: 'pit' } as Obj];
    const { r, h } = play(bare(objs), (k) => k === 40);
    expect(deathInsight(h, bare(objs), r).verdict).toBe('boxed');
  });

  it('keeps about a second of history and does not change the real course', () => {
    const c = bare(course()), { r, h } = play(c, () => false);
    expect(h.buf.length).toBeLessThanOrEqual(HIST);
    const before = JSON.stringify(c.objs);
    deathInsight(h, c, r);
    expect(JSON.stringify(c.objs)).toBe(before);
  });

  it('knows which sector introduced a pattern', () => {
    expect(patternSector('gate')).toBe(6);
    expect(patternSector('spikes')).toBe(-1);
  });
});
