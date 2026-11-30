// Why a run ended. The sim is deterministic and its collisions never depend on the flags it writes on objects, so at a
// death the last stretch of the run can be replayed: from each recorded frame, would a tap have cleared the obstacle?
// That gives the real take-off window, and the player's own last jump is placed against it (early, late, none). No DOM;
// tested in hyperline-insight.test.ts.

import { INTRO, lowerBound } from './course.js';
import { step } from './sim.js';
import { PS, STEP } from './world.js';

/** Frames of history kept: 1.1 s, more than a jump's air time plus a reaction. */
export const HIST = 132;
/** A tap is held for the 0.12 s press buffer (index.html press(): G.buf = 0.12), or until it jumps. */
export const TAP = Math.floor(0.12 / STEP) + 1;

export function createHistory() { return { buf: [] }; }
export function clearHistory(h) { h.buf.length = 0; }

/** Call before each sim step with the runner as it is and whether the jump control is pressed; then markJump if it jumped. */
export function recordFrame(h, r, press = false) {
  h.buf.push({ r: { ...r }, jumped: false, press });
  if (h.buf.length > HIST) h.buf.shift();
}
export function markJump(h) { if (h.buf.length) h.buf[h.buf.length - 1].jumped = true; }

/** Player-facing names for each pattern (what killed you, your nemesis). */
export const PATTERN_NAMES = {
  spikes: 'Spikes', block: 'Blocks', steps: 'Steps', pit: 'Pits', blockSpike: 'Block and spike', bar: 'Low ceilings',
  spikeBar: 'Spike and ceiling', padPit: 'Pad over a pit', padWall: 'Pad over a wall', twin: 'Twin fangs',
  mover: 'Moving platforms', flip: 'Gravity flips', gate: 'Slot gates', sweep: 'Sweep columns', pulse: 'Pulse rails',
  crumble: 'Crumble track', boost: 'Boost pads', riser: 'Riser steps', stagger: 'Stagger spikes', drop: 'Drop ledges',
  shuttle: 'Shuttle blocks', pillars: 'Falling pillars', pendulum: 'Pendulum blades', springs: 'Spring spikes',
  stones: 'Stepping stones', ledge: 'Sliding ledge', drift: 'Drift blocks', beat: 'On the beat', backbeat: 'Backbeat',
};

// Death causes whose killing object is of another kind.
const KIND = { fall: 'pit', wall: 'pit' };
const BY_PATTERN = Object.fromEntries(Object.entries(INTRO).map(([s, id]) => [id, Number(s)]));

/** The object that killed runner r (the last object of the killing kind at or before it), or null. */
export function killerObj(r, objs) {
  if (!r.dead) return null;
  const kind = KIND[r.dead] || r.dead, x1 = r.x + PS;
  for (let i = lowerBound(objs, x1 + 0.5) - 1; i >= 0 && objs[i].x > r.x - 30; i--) if (objs[i].t === kind) return objs[i];
  return null;
}
/** The pattern id of the object that killed runner r, or ''. */
export const killer = (r, objs) => (killerObj(r, objs) || {}).p || '';
/** 0-based sector a pattern is introduced in, or -1 for the basic patterns of sector 1. */
export const patternSector = (id) => (id in BY_PATTERN ? BY_PATTERN[id] : -1);

/**
 * Replays the history against a copy of the course. dead: the runner as it died. Returns
 * { cause, pattern, verdict, ms, win } where verdict is
 *   'early' | 'late'  the jump (or, dying on the ground, the tap) was ms milliseconds outside the window
 *   'none'            no jump: the window (win ms wide) passed by
 *   'held'            a held press jumped again on landing and took the runner in
 *   'again'           the jump was on time, but this one needs another hop on landing
 *   'boxed'           no tap in the last second clears it: an earlier jump had already committed the run
 * ms and win are whole milliseconds (win 0 when there is no window).
 */
export function deathInsight(h, course, dead) {
  const cause = dead.dead, ko = killerObj(dead, course.objs), buf = h.buf;
  const out = { cause, pattern: (ko && ko.p) || '', verdict: 'boxed', ms: 0, win: 0 };
  if (!buf.length) return out;
  const x0 = buf[0].r.x - 30, x1 = dead.x + 40;
  const objs = [];
  for (let i = lowerBound(course.objs, x0); i < course.objs.length && course.objs[i].x < x1; i++) objs.push({ ...course.objs[i] });
  const c = { ...course, objs, nextX: Infinity };
  // past the killing object (a pit's far side), not just past where the runner died
  const goal = Math.max(dead.x + PS + 1.5, ko ? ko.x + (ko.w || 0.8) + 1 : 0);

  let J = -1;
  for (let k = buf.length - 1; k >= 0; k--) if (buf[k].jumped) { J = k; break; }
  // "Jump at frame k instead": the real run up to min(k, J), then no input until k, then a tap that is either let go
  // or held (holding hops again on each landing, which is how steps and twin spikes are cleared).
  const clears = (k, hold) => {
    const b = J >= 0 && k > J ? J : k, r = { ...buf[b].r };
    let tapping = true;
    for (let i = 0; i < 1200 && r.x < goal; i++) {
      const f = b + i, tap = f >= k && (hold || f < k + TAP);
      const ev = step(r, c, tapping && tap);
      if (r.dead) return false;
      if (!hold && tapping && tap && ev.some((e) => e.t === 'jump')) tapping = false;
    }
    return true;
  };
  const ok = buf.map((_, k) => clears(k, false) || clears(k, true));

  const wins = [];
  for (let k = 0; k < ok.length; k++) {
    if (!ok[k]) continue;
    const lo = k; while (k + 1 < ok.length && ok[k + 1]) k++;
    wins.push({ lo, hi: k });
  }
  if (!wins.length) return out;

  // the press that matters: the last jump, or, if it never jumped for this, the first press after the last jump
  let P = -1;
  for (let k = J + 1; k < buf.length; k++) if (buf[k].press && !(k > 0 && buf[k - 1].press)) { P = k; break; }
  const ms = (f) => Math.round(f * STEP * 1000);
  const T = J >= 0 ? J : P;
  const dist = (w) => (T < 0 ? 0 : T < w.lo ? w.lo - T : T > w.hi ? T - w.hi : 0);
  const w = T < 0 ? wins[wins.length - 1] : wins.reduce((a, b) => (dist(b) < dist(a) ? b : a));
  out.win = ms(w.hi - w.lo + 1);

  // a jump that fired while the press was still held from an earlier jump
  let held = false;
  if (J > 0 && buf[J].press) { let k = J; while (k > 0 && buf[k - 1].press) { k--; if (buf[k].jumped) { held = true; break; } } }
  const groundedIn = (a, b) => buf.slice(a, b + 1).some((f) => f.r.grounded);

  if (held && J > w.hi) out.verdict = 'held';
  else if (J >= 0 && J < w.lo && !groundedIn(w.lo, w.hi)) { out.verdict = 'early'; out.ms = ms(w.lo - J); }
  else if (J >= 0 && J > w.hi) { out.verdict = 'late'; out.ms = ms(J - w.hi); }
  else if (J >= 0 && J >= w.lo) out.verdict = held ? 'held' : 'again'; // on time; it needed another hop on landing
  else if (P > w.hi) { out.verdict = 'late'; out.ms = ms(P - w.hi); }
  else out.verdict = 'none';
  return out;
}
