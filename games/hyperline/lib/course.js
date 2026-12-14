// Data-driven course generator. A course is a sorted list of world objects built from a library
// of patterns; the only randomness is the seeded rng, so a seed always builds the same course
// (the daily run seeds it from the UTC date). No DOM; tested in hyperline-course.test.ts.
//
// Object kinds (x = start along the track, all in units):
//   spike {x, y, inv}     0.8 wide; inv hangs from a ceiling at y
//   block {x, w, h}       solid; stand on top, crash into the side
//   pit   {x, w}          no track; fall and the run ends
//   chip  {x, y}          pickup
//   bar   {x, w, y}       low ceiling from y up BAR_H; any jump under it crashes
//   pad   {x, w}          launches the runner at PAD_V
//   mover {x, w, base, amp, k, ph}  platform bobbing at base + amp*sin(runnerX*k + ph)
//   flip  {x, w}          gravity points up; the runner rides the ceiling track at CEIL_Y
//   gate  {x, w, y, h}    slot gate: solid below y and above h; pass through the gap between
//   pit with c: 1         a crumbling panel: glows `glow` units ahead, drops `drop` units ahead; a plain pit to the sim
//   blade {x, w, h, amp, k, ph}  pendulum blade: solid below h; its left edge swings x .. x + 2*amp as the runner advances
//   block with sl, m: a shuttle or drift block that slides back toward the runner (see blockX in sim.js)
//   rail  {x, w, per, ph} blinking floor rail: lit for half of every `per` units; lethal to the grounded runner while lit

import { mulberry32 } from './rng.js';
import { AIR, BAR_Y, BEAT, CEIL_Y, GATE_HI, GATE_LO, GATE_W, GRAV, JV, PAD_AIR, PAD_V, PS, SECTOR_LEN, sectorAt, speedAt, STEP, tauAt, xAtTau } from './world.js';

const SW = 0.8; // spike width

/** Left edge of a pendulum blade when the runner's left edge is at x0: a function of x0 alone, so a run still replays exactly. */
export function bladeX(o, x0) {
  return o.x + o.amp * (1 + Math.sin(o.k * x0 + o.ph));
}

/**
 * Far edge of a pit when the runner's left edge is at x0. A sliding ledge (o.sa > 0) has its landing edge drift between
 * x + w and x + w + 2 * sa as the runner advances; any other pit ends at x + w. A function of x0 alone, so a run still replays exactly.
 */
export function pitEnd(o, x0) {
  return o.sa ? o.x + o.w + o.sa * (1 + Math.sin(o.sk * x0 + o.sph)) : o.x + o.w;
}

/** Whether a runner with left edge x0 and base height y is inside the blade (it is solid from the track up to o.h). */
export function bladeHit(o, x0, y) {
  const bx = bladeX(o, x0);
  return x0 + PS > bx + 0.06 && x0 < bx + o.w - 0.06 && y < o.h;
}

/**
 * A jump that starts with the runner's left edge at xs: false if it is inside the blade at any frame until the blade is
 * behind it. Steps as sim.js does (x first, then gravity), so a window found here is the window in play.
 */
function bladeSafe(o, xs, end) {
  let x = xs, y = 0, vy = JV, air = true;
  while (x < end) {
    x += speedAt(x) * STEP;
    if (air) { vy -= GRAV * STEP; y += vy * STEP; if (y <= 0) { y = 0; air = false; } }
    if (bladeHit(o, x, y)) return false;
  }
  return true;
}

/** The longest run of jump-start frames that clear blade o, from a standing run: { n frames, first and last start x }. */
function bladeWindow(o, sc, from = -Infinity) {
  const end = o.x + 2 * o.amp + o.w + 1;
  let best = { n: 0, lo: sc, hi: sc }, run = null;
  // a runner who has not jumped is killed the first frame the blade reaches it: no start counts after that
  for (let xs = Math.max(from, sc - speedAt(sc) * AIR - 3); xs < sc + 3 && !bladeHit(o, xs, 0); xs += speedAt(xs) * STEP) {
    if (bladeSafe(o, xs, end)) { run = run ? { n: run.n + 1, lo: run.lo, hi: xs } : { n: 1, lo: xs, hi: xs }; if (run.n > best.n) best = run; }
    else run = null;
  }
  return best;
}
const range = (x) => speedAt(x) * AIR;

// Times when a normal jump is above a ground spike's hitbox (top 0.58 plus 0.08 slack).
const H0 = 0.66;
const T1 = (JV - Math.sqrt(JV * JV - 2 * GRAV * H0)) / GRAV;
const T2 = (JV + Math.sqrt(JV * JV - 2 * GRAV * H0)) / GRAV;

function spikes(o, x, n, y = 0, inv = false) {
  for (let i = 0; i < n; i++) o.push({ t: 'spike', x: x + i * SW, y, inv });
  return n * SW;
}

/** Jump-start window (runner left edge) that clears a ground spike cluster at sx of n spikes. */
function spikeWindow(sx, n, v) {
  const a = sx + 0.2, b = sx + (n - 1) * SW + 0.6;
  return [b - 0.16 - T2 * v, a - 0.64 - T1 * v];
}

/**
 * The pattern library. sector: first sector it can appear in. weight(s): how often, by sector.
 * build(x, d, rng) returns { o: objects, len }, where d in [0, 1] is the difficulty at x.
 */
export const PATTERNS = [
  { id: 'spikes', sector: 0, weight: () => 3.4,
    build(x, d, r) {
      const o = [], n = 1 + Math.floor(r() * (d > 0.25 ? 3 : 2));
      const len = spikes(o, x, n);
      o.push({ t: 'chip', x: x + len / 2, y: 2.7 });
      return { o, len };
    } },
  { id: 'block', sector: 0, weight: () => 2,
    build(x, d, r) {
      const o = [], w = 2 + Math.floor(r() * 3);
      o.push({ t: 'block', x, w, h: 1 });
      if (d > 0.35 && w >= 3 && r() < 0.55) o.push({ t: 'spike', x: x + w / 2 - 0.4, y: 1, inv: false });
      else o.push({ t: 'chip', x: x + w / 2, y: 1.6 });
      return { o, len: w };
    } },
  { id: 'steps', sector: 0, weight: () => 1.4,
    build(x) {
      return { o: [{ t: 'block', x, w: 2, h: 1 }, { t: 'block', x: x + 2, w: 2, h: 2 }, { t: 'chip', x: x + 3, y: 2.6 }], len: 4 };
    } },
  { id: 'pit', sector: 0, weight: () => 1.7,
    build(x, d, r) {
      const w = Math.min(range(x) * 0.66, 1.8 + r() * (0.5 + d * 0.7));
      return { o: [{ t: 'pit', x, w }, { t: 'chip', x: x + w / 2, y: 2.3 }], len: w };
    } },
  { id: 'blockSpike', sector: 0, weight: () => 1.5,
    build(x) {
      return { o: [{ t: 'block', x, w: 2, h: 1 }, { t: 'spike', x: x + 2, y: 0, inv: false }], len: 2.8 };
    } },

  // Sector 1: low ceilings. Stay grounded; chips run along the floor underneath.
  { id: 'bar', sector: 1, weight: (s) => (s === 1 ? 3 : 1.6),
    build(x, d, r, intro) {
      const lead = range(x) * 0.5, w = 2.5 + r() * (2 + d * 1.5), bx = x + lead;
      const o = [{ t: 'bar', x: bx, w, y: BAR_Y }];
      for (let k = 0.6; k < w - 0.3; k += 1.1) o.push({ t: 'chip', x: bx + k, y: 0.45 });
      if (intro) {
        // The first bar also asks for a tap: a spike field starts just after the slab's far edge, as long as it can be
        // while the clear-jump window stays at 0.07 s (never under 50 ms), so the player leaves the bar, then times one jump.
        const v = speedAt(bx), end = bx + w;
        let n = 3;
        while (n < 12 && (spikeWindow(0, n + 1, v)[1] - spikeWindow(0, n + 1, v)[0]) / v >= 0.07) n++;
        const [lo0] = spikeWindow(0, n, v);
        const sx = end + v * 0.04 - lo0;
        spikes(o, sx, n);
        o.push({ t: 'chip', x: sx + n * SW / 2, y: 2.7 });
        return { o, len: sx + n * SW - x + 0.5 };
      }
      return { o, len: lead + w };
    } },
  { id: 'spikeBar', sector: 1, weight: (s) => (s === 1 ? 1.4 : 1),
    build(x, d, r) {
      const o = [];
      spikes(o, x, 1);
      const bx = x + range(x) + 1.2, w = 2 + r() * 2;
      o.push({ t: 'chip', x: x + 0.4, y: 2.7 }, { t: 'bar', x: bx, w, y: BAR_Y });
      return { o, len: bx - x + w };
    } },

  // Sector 2: jump pads, over a long pit or up a wall too tall to jump.
  { id: 'padPit', sector: 2, weight: (s) => (s === 2 ? 2.6 : 1.1),
    build(x, d, r, intro) {
      const v = speedAt(x), rp = v * PAD_AIR, px = x + 0.5;
      const pw = rp * (0.48 + r() * 0.1), pitX = px + 2.2;
      const o = [{ t: 'pad', x: px, w: 1.6 }, { t: 'pit', x: pitX, w: pw }];
      for (const f of [0.3, 0.5, 0.7]) {
        const t = f * PAD_AIR;
        o.push({ t: 'chip', x: px + f * rp, y: PAD_V * t - (GRAV / 2) * t * t + PS / 2 });
      }
      if (intro) {
        // The first pad also asks for a tap: a spike field starts just after the landing, as long as it can be while the
        // clear-jump window stays at 0.1 s (never under 50 ms), so the player lands, then times one jump.
        const left = px - 0.4 + rp;
        let n = 3;
        while (n < 10 && (spikeWindow(0, n + 1, v)[1] - spikeWindow(0, n + 1, v)[0]) / v >= 0.1) n++;
        const [lo0] = spikeWindow(0, n, v);
        const sx = Math.max(left + 1, left + v * 0.05 - lo0);
        spikes(o, sx, n);
        o.push({ t: 'chip', x: sx + n * SW / 2, y: 2.7 });
        return { o, len: sx + n * SW - x + 0.5 };
      }
      return { o, len: Math.max(pitX + pw, px + rp + 1.5) - x };
    } },
  { id: 'padWall', sector: 2, weight: (s) => (s === 2 ? 1.6 : 0.9),
    build(x, d, r) {
      const v = speedAt(x), px = x + 0.5, wx = px + Math.max(3, 0.9 + v * 0.16), ww = 3 + r() * 2;
      const o = [{ t: 'pad', x: px, w: 1.4 }, { t: 'block', x: wx, w: ww, h: 3 }, { t: 'chip', x: wx + ww / 2, y: 3.5 }];
      return { o, len: Math.max(wx + ww + 0.32 * v + 1, px + PAD_AIR * v + 1.5) - x };
    } },

  // Sector 3: double spikes. The second cluster sits where a held jump re-launches on landing.
  { id: 'twin', sector: 3, weight: (s) => (s === 3 ? 2.8 : 1.4),
    build(x, d, r, intro) {
      const v = speedAt(x + 4), nA = intro ? 8 : 2, nB = (intro ? 4 : 1) + Math.floor(r() * 2);
      const o = [], ax = x + 1;
      spikes(o, ax, nA);
      const [lo, hi] = spikeWindow(ax, nA, v);
      const land = (lo + hi) / 2 + AIR * v;
      const next = land + v * STEP;
      const [blo, bhi] = spikeWindow(0, nB, v);
      const bx = next - (blo + bhi) / 2;
      spikes(o, bx, nB);
      o.push({ t: 'chip', x: ax + nA * SW / 2, y: 2.7 }, { t: 'chip', x: bx + nB * SW / 2, y: 2.7 });
      return { o, len: bx + nB * SW - x + 0.5 };
    } },

  // Sector 4: a bobbing platform across a pit too long to jump in one go.
  { id: 'mover', sector: 4, weight: (s) => (s === 4 ? 2.6 : 1.3),
    build(x, d, r) {
      const g = Math.min(range(x) * 0.45, 3.2), pw = 2.6, pitX = x + 0.5;
      const o = [
        { t: 'pit', x: pitX, w: g + pw + g },
        { t: 'mover', x: pitX + g, w: pw, base: 0.75, amp: 0.45, k: 0.55, ph: r() * Math.PI * 2 },
        { t: 'chip', x: pitX + g + pw / 2, y: 1.4 },
      ];
      return { o, len: 0.5 + g + pw + g + 1 };
    } },

  // Sector 5: gravity flips. Ride the ceiling; spikes hang from it; jumping drops you down.
  { id: 'flip', sector: 5, weight: (s) => (s === 5 ? 2.4 : 1.1),
    build(x, d, r, intro) {
      const v = speedAt(x), zx = x + 0.5, L = 13 + r() * 5 + d * 2;
      const o = [{ t: 'flip', x: zx, w: L }, { t: 'pit', x: zx + 3, w: L - 6 }];
      const gap = Math.max(range(x) * (intro ? 0.6 : 0.95), 4.6);
      let sx = zx + (intro ? 5.7 : 8);
      while (sx <= zx + L - 4) {
        const n = (intro ? 8 : 1) + Math.floor(r() * 2);
        spikes(o, sx, n, CEIL_Y, true);
        sx += n * SW + gap + r() * 1.5;
      }
      for (let cx = zx + 4.5; cx < zx + L - 1; cx += 1.6) {
        if (!o.some((q) => q.t === 'spike' && Math.abs(q.x + 0.4 - cx) < 1.2)) o.push({ t: 'chip', x: cx, y: CEIL_Y - PS / 2 - 0.05 });
      }
      return { o, len: 0.5 + L + 0.32 * v + 1.5 };
    } },

  // Sector 6: slot gates. Jump so the rise or the fall of the arc threads the gap; the apex is too tall.
  { id: 'gate', sector: 6, weight: (s) => (s === 6 ? 2.6 : 1.1),
    build(x) {
      const gx = x + 1;
      const o = [{ t: 'gate', x: gx, w: GATE_W, y: GATE_LO, h: GATE_HI }, { t: 'chip', x: gx + GATE_W / 2, y: (GATE_LO + GATE_HI) / 2 }];
      // An early jump threads the slot on its rise and lands most of a jump later: leave it room to come down.
      return { o, len: 1 + GATE_W + GATE_TAIL * speedAt(x) };
    } },

  // Sector 7: sweep columns. Two or three slot gates a jump apart: thread one, land, jump again. The spacing is a jump
  // plus SWEEP_BEAT seconds of ground, so a late thread of one gate still leaves a clean early or late take-off for the next.
  { id: 'sweep', sector: 7, weight: (s) => (s === 7 ? 2.6 : 1.2),
    build(x, d, r) {
      const v = speedAt(x), n = 2 + (d > 0.5 && r() < 0.4 ? 1 : 0);
      const gap = v * (AIR + SWEEP_BEAT) + 1 + r() * 1.5;
      const o = [];
      for (let i = 0; i < n; i++) {
        const gx = x + 1 + i * gap;
        o.push({ t: 'gate', x: gx, w: GATE_W, y: GATE_LO, h: GATE_HI }, { t: 'chip', x: gx + GATE_W / 2, y: (GATE_LO + GATE_HI) / 2 });
      }
      return { o, len: 1 + (n - 1) * gap + GATE_W + GATE_TAIL * v };
    } },

  // Sector 8: pulse rails. A rail across the track glows lit, dark, lit to a beat. Touch it lit and you
  // crash: be in the air when it glows, land in the dark half, and hop again for the second glow.
  { id: 'pulse', sector: 8, weight: (s) => (s === 8 ? 2.6 : 1.2),
    build(x, d, r) {
      const v = speedAt(x + 4), per = v * 0.8, w = per * 1.5, rx = x + 1;
      const o = [
        { t: 'rail', x: rx, w, per },
        { t: 'chip', x: rx + per * 0.2, y: 1.7 },
        { t: 'chip', x: rx + per * 1.2, y: 1.7 },
      ];
      return { o, len: 1 + w + 1 };
    } },

  // Sector 9: crumble track. Floor panels glow, then drop out ahead of the runner, leaving holes to leap.
  // To the sim each is a plain pit (c: 1); `glow` and `drop` are how far ahead the panel starts to glow
  // and when it falls away, so the renderer can warn the player. Solid track between holes fits any landing.
  { id: 'crumble', sector: 9, weight: (s) => (s === 9 ? 2.6 : 1.2),
    build(x, d, r, intro) {
      const v = speedAt(x + 4), rg = range(x + 4), hw = rg * ((intro ? 0.8 : 0.36) + r() * 0.06), gp = rg * 0.7;
      const n = 2 + (d > 0.5 && r() < 0.4 ? 1 : 0), o = [];
      let hx = x + 1;
      for (let i = 0; i < n; i++) {
        o.push({ t: 'pit', x: hx, w: hw, c: 1, glow: v * 1.3, drop: v * 0.7 }, { t: 'chip', x: hx + hw / 2, y: 2.3 });
        hx += hw + gp;
      }
      return { o, len: hx - gp - x + 0.5 };
    } },

  // Sector 10: boost pads. A pad throws the runner over tall walls onto a short landing strip that ends at a pit:
  // land, then tap in the short stretch before the edge. Single-lane, jump-only: the only input is that one tap.
  { id: 'boost', sector: 10, weight: (s) => (s === 10 ? 2.6 : 1.1),
    build(x, d, r, intro) {
      const v = speedAt(x + 6), rp = v * PAD_AIR, px = x + 0.5;
      const o = [{ t: 'pad', x: px, w: 1.4 }];
      for (let wx = px + Math.max(3, 0.9 + v * 0.16), i = 0, n = 1 + (r() < 0.5 ? 1 : 0); i < n; i++) {
        const ww = 1.6 + r() * 1.2;
        o.push({ t: 'block', x: wx, w: ww, h: 3 }, { t: 'chip', x: wx + ww / 2, y: 3.6 });
        wx += ww + 1.4;
      }
      // The landing strip: the arc comes down, and a wide spike field starts just after the first safe takeoff. The
      // field is as long as it can be while the clear-jump window stays at `want` seconds, so the tap has to be timed.
      const want = intro ? 0.065 : 0.085, left = px - 0.4 + rp;
      let n = 4;
      while (n < 14 && (spikeWindow(0, n + 1, v)[1] - spikeWindow(0, n + 1, v)[0]) / v >= want) n++;
      const [lo0] = spikeWindow(0, n, v);
      const sx = Math.max(left + 1, left + v * 0.05 - lo0); // takeoff window opens ~50 ms after landing
      spikes(o, sx, n);
      o.push({ t: 'chip', x: sx + n * SW / 2, y: 2.7 });
      return { o, len: sx + n * SW - x + 0.5 };
    } },

  // Sector 11: riser steps. A short raised block (hop up onto it) ends straight at a pit: land on the step, then
  // jump before the edge. The pit is as wide as it can be while the take-off window stays at `want` seconds.
  { id: 'riser', sector: 11, weight: (s) => (s === 11 ? 2.6 : 1.1),
    build(x, d, r, intro) {
      const v = speedAt(x + 6), lead = range(x) * 0.6, bx = x + lead, bw = 2 + r() * 0.8, want = intro ? 0.05 : 0.09;
      const pw = 0.34 + v * (RISER_REACH - want), ex = bx + bw;
      const o = [
        { t: 'block', x: bx, w: bw, h: 1 },
        { t: 'pit', x: ex, w: pw },
        { t: 'chip', x: bx + bw / 2, y: 1.7 },
        { t: 'chip', x: ex + pw / 2, y: 2.4 },
      ];
      return { o, len: lead + bw + pw + 0.5 };
    } },

  // Sector 12: stagger spikes. Two spike pairs, each close enough to clear in one jump, then a long gap, so the rhythm
  // of a held jump is wrong: read the gap, jump the first pair, land, wait, and jump the second. The first pair's
  // take-off window is wide; the second opens a beat after any landing from the first and is as narrow as `want`.
  { id: 'stagger', sector: 12, weight: (s) => (s === 12 ? 1.8 : 0.9),
    build(x, d, r, intro) {
      const v = speedAt(x + 6), want = intro ? 0.08 : 0.18, w1 = 0.28 + r() * 0.04;
      const cw1 = (T2 - T1 - w1) * v - 0.08, cw2 = (T2 - T1 - want) * v - 0.08; // cluster widths: first spike start to last spike end
      const hi1 = -0.44 - T1 * v;
      // In the intro the second window opens from a mid-window landing (a late first jump lands inside it and must
      // jump at once); later sectors keep the beat after the latest landing.
      const lo2 = hi1 + (AIR + (intro ? -0.05 : 0.05)) * v;
      const sx2 = lo2 - cw2 + 0.36 + T2 * v, ax = x + 1, bx = ax + sx2;
      const o = [
        { t: 'spike', x: ax, y: 0, inv: false }, { t: 'spike', x: ax + cw1 - SW, y: 0, inv: false },
        { t: 'spike', x: bx, y: 0, inv: false }, { t: 'spike', x: bx + cw2 - SW, y: 0, inv: false },
        { t: 'chip', x: ax + cw1 / 2, y: 2.7 }, { t: 'chip', x: bx + cw2 / 2, y: 2.7 },
      ];
      return { o, len: bx + cw2 - x + 0.5 };
    } },

  // Sector 13: drop ledges. A raised ledge (hop up onto it) ends straight over a spike strip on the floor: running
  // off the edge drops you into the spikes, so jump off the edge. The strip is as long as it can be while the
  // take-off window (the last `want` seconds before the edge) still clears its far end.
  { id: 'drop', sector: 13, weight: (s) => (s === 13 ? 1.8 : 0.9),
    build(x, d, r, intro) {
      const v = speedAt(x + 6), lead = range(x) * 0.6, bx = x + lead, bw = 3 + r() * 0.8, want = intro ? 0.015 : 0.08;
      const ex = bx + bw, sx = ex + 0.5, farEnd = ex - 0.06 + v * (DROP_TOP - want) - 0.44; // last spike's start
      const n = Math.max(3, Math.floor((farEnd - sx) / SW) + 1);
      const o = [{ t: 'block', x: bx, w: bw, h: 1 }, { t: 'chip', x: bx + bw / 2, y: 1.7 }];
      spikes(o, sx, n);
      o.push({ t: 'chip', x: sx + n * SW / 2, y: 2.7 });
      return { o, len: lead + bw + 0.5 + n * SW + 0.5 };
    } },

  // Sector 14: shuttle blocks. A one-unit block slides back along the track toward the runner (it closes at 1.6x the
  // track speed), so the hop depends on how fast it is coming, not on a fixed spacing. A short spike strip lies past
  // the block's contact point: hop too early and the arc lands in the spikes, too late and the block is in your face.
  // The tap has two windows: an early jump that lands on the block's top (then rides it off), and a late hop clean
  // over it. A later strip widens the first and narrows the second; a longer strip narrows the first. `want` and `n`
  // are tuned with jumpWindow (hyperline-shuttle-probe) so both come out near 80-110 ms.
  { id: 'shuttle', sector: 14, weight: (s) => (s === 14 ? 1.8 : 0.9),
    build(x, d, r, intro) {
      const xc = x + 8 + r() * 2, v = speedAt(xc + 6), want = intro ? 0.076 : 0.096, n = 5, SL = 0.6, M = 12;
      const sx = xc - (TB + want) * v + 0.16 + T2 * v - (n - 1) * SW - 0.6;
      const o = [{ t: 'block', x: xc + (PS - 0.06) - SL * M, w: 1.4 + r() * 0.4, h: 1, sl: SL, m: xc + M }];
      spikes(o, sx, n);
      o.push({ t: 'chip', x: sx + n * SW / 2, y: 2.7 });
      return { o, len: sx + n * SW - x + 0.5 };
    } },

  // Sector 15: falling pillars. A one-unit pillar drops onto the track (o.f: the runner position where it lands) with a
  // short spike strip right behind it. Hop it and the strip in one jump: too early and the arc comes down on the strip,
  // too late and the pillar is in your face. The pillar lands `PILLAR_LEAD` seconds before the take-off window opens,
  // so the read is the landing, and the window is `want` seconds wide (110-125 ms, the L-133 sizing).
  { id: 'pillars', sector: 15, weight: (s) => (s === 15 ? 1.8 : 0.9),
    build(x, d, r, intro) {
      const v = speedAt(x + 8), want = intro ? 0.112 : 0.125, units = intro ? 1 : 1 + (r() < 0.45 ? 1 : 0);
      // Take-off window (runner left edge) relative to the pillar's left edge: clear its side, then stay above the strip's far end.
      const hiRel = 0.06 - PS - TB * v, loRel = hiRel - want * v, midRel = (loRel + hiRel) / 2;
      const o = [];
      let bx = x + 1 - loRel + v * PILLAR_LEAD, end = bx;
      for (let i = 0; i < units; i++) {
        const pw = 0.9 + r() * 0.2, sl = bx + loRel - 0.44 + T2 * v; // last spike start, so the window is exactly `want` wide
        const n = Math.max(2, Math.floor((sl - (bx + pw + 0.1)) / SW) + 1), sx = sl - (n - 1) * SW;
        o.push({ t: 'block', x: bx, w: pw, h: 1, f: bx + loRel - v * PILLAR_LEAD });
        spikes(o, sx, n);
        o.push({ t: 'chip', x: sx + n * SW / 2, y: 2.7 });
        end = sx + n * SW;
        bx = bx + midRel + AIR * v + v * (PILLAR_LEAD + 0.2) + 1 - loRel;
      }
      return { o, len: end - x + 0.5 };
    } },

  // Sector 16: pendulum blades. A blade sways back and forth along the track as you advance (its left edge over 2 * BLADE_A
  // units) and is solid from the track up to `h`: stay down and it takes you. The hop is timed to where the swing is, not
  // to a fixed spacing. `h` is the tallest the blade can be while the take-off window (from a standing run, by the sim's
  // own physics) stays at `want` seconds: a blade swung quickly past leaves a longer window, so it is stood taller.
  // Windows are 112 ms (the first) and 125 ms (after) or more, the L-133 sizing. The first meeting is two blades a landing
  // apart, so each is its own read; later ones are one or two.
  { id: 'pendulum', sector: 16, weight: (s) => (s === 16 ? 1.8 : 0.9),
    build(x, d, r, intro) {
      const v = speedAt(x + 6), want = Math.ceil((intro ? 0.112 : 0.125) / STEP), n = intro ? 2 : 1 + (r() < 0.45 ? 1 : 0);
      const o = [];
      let sc = x + 4.5 + range(x) * 0.6, from = -Infinity, end = x;
      for (let i = 0; i < n; i++) {
        const th = intro ? (i ? -0.7 : 0.9) : (r() * 2 - 1) * 1.85; // swing phase when the blade meets the runner
        const ph = th - BLADE_K * sc, bsc = sc;
        const blade = (h) => ({ t: 'blade', x: bsc - BLADE_A * (1 + Math.sin(th)), w: BLADE_W, h, amp: BLADE_A, k: BLADE_K, ph });
        let lo = 0.6, hi = 2.2, h = hi;
        if (bladeWindow(blade(hi), bsc, from).n < want) {
          if (bladeWindow(blade(lo), bsc, from).n < want) h = lo;
          else { for (let k = 0; k < 9; k++) { const m = (lo + hi) / 2; if (bladeWindow(blade(m), bsc, from).n >= want) lo = m; else hi = m; } h = lo; }
        }
        const b = blade(h), w = bladeWindow(b, bsc, from), mid = (w.lo + w.hi) / 2;
        o.push(b, { t: 'chip', x: mid + v * AIR / 2 + PS / 2, y: 2.9 });
        end = Math.max(w.hi + v * AIR, bsc + 3);
        // the next blade comes after the worst-case landing, so its take-off window starts on the ground
        from = w.hi + v * AIR + 0.5; sc = from + v * AIR * 0.8 + 4;
      }
      return { o, len: end - x + 0.5 };
    } },

  // Sector 17: spring spikes. A strip of spikes lies flush in the track (o.f: the runner position where it springs up). It
  // is up SPRING_LEAD seconds before the take-off window opens, so the read is the rise: jump on it, not on sight and not
  // before. The strip is the longest that keeps the window at `want` seconds (112-125 ms, the L-133 sizing). The first
  // meeting is one strip; later ones are one or two.
  { id: 'springs', sector: 17, weight: (s) => (s === 17 ? 1.8 : 0.9),
    build(x, d, r, intro) {
      const v = speedAt(x + 8), want = intro ? 0.1 : 0.11, units = intro ? 1 : 1 + (r() < 0.45 ? 1 : 0);
      // the strip's first-to-last spike span that leaves a jump-start window exactly `want` wide, spread over the fewest
      // spikes that keep them no more than SW apart
      const span = (T2 - T1 - want) * v - 0.88, n = Math.max(2, Math.ceil(span / SW) + 1), sp = span / (n - 1);
      const o = [];
      let lo = x - 1, end = x; // the strip starts about 4 units after its window opens, so no object is before x
      for (let i = 0; i < units; i++) {
        const sx = lo + 0.16 + T2 * v - span - 0.6, wl = lo, wh = sx + 0.2 - 0.64 - T1 * v;
        const f = wl - v * SPRING_LEAD;
        for (let k = 0; k < n; k++) o.push({ t: 'spike', x: sx + k * sp, y: 0, inv: false, f });
        o.push({ t: 'chip', x: sx + span / 2 + 0.4, y: 2.7 });
        end = sx + span + SW;
        lo = wh + v * AIR + 2.5;
      }
      return { o, len: end - x + 0.5 };
    } },

  // Sector 18: stepping stones. Two pits with a short island of track between them: jump the first pit, land on the
  // island, and tap again before its far edge. The first pit is wide enough to leave a roomy take-off window; the island
  // is a little over a tenth of a second of running, so the second tap follows the landing at once; the second pit is as
  // wide as it can be while its take-off window stays at `want` seconds. Single-lane, jump-only.
  { id: 'stones', sector: 18, weight: (s) => (s === 18 ? 1.8 : 0.9),
    build(x, d, r, intro) {
      const v1 = speedAt(x + 1), want = intro ? 0.08 : 0.095, first = 0.19 + r() * 0.03;
      const w1 = v1 * (AIR - first), ix = x + 1 + w1, isl = v1 * (0.15 + r() * 0.04), px = ix + isl;
      const w2 = speedAt(px) * (AIR - want);
      const o = [
        { t: 'pit', x: x + 1, w: w1 },
        { t: 'pit', x: px, w: w2 },
        { t: 'chip', x: x + 1 + w1 / 2, y: 2.3 },
        { t: 'chip', x: px + w2 / 2, y: 2.3 },
      ];
      return { o, len: 1 + w1 + isl + w2 + 0.5 };
    } },

  // Sector 19: sliding ledge. One pit whose far edge slides slowly in and out as you advance (LEDGE_A each way, a gentle
  // swing, LEDGE_K per unit of track). The take-off window is how much of the jump is left once the pit's far edge is
  // cleared, so it opens and closes as the ledge slides: the pit is as wide as it can be while the narrowest window
  // (ledge furthest out) stays at `want` seconds, and the widest is about 0.04 s more. Single-lane, jump-only.
  { id: 'ledge', sector: 19, weight: (s) => (s === 19 ? 1.8 : 0.9),
    build(x, d, r, intro) {
      const px = x + 1, v = speedAt(px + 4), want = intro ? 0.12 : 0.135, ph = r() * Math.PI * 2;
      const w = v * (AIR - want), far = w + 2 * LEDGE_A;
      const o = [
        { t: 'pit', x: px, w, sa: LEDGE_A, sk: LEDGE_K, sph: ph },
        { t: 'chip', x: px + w / 2 + LEDGE_A, y: 2.3 },
      ];
      return { o, len: 1 + far + 0.5 };
    } },

  // Sector 20: drift blocks. A raised block drifts slowly toward the runner (it closes at 1.3x the track speed, against
  // the shuttle's 1.6x) over a short spike strip, so the take-off point moves with the block's pace: hop it as it
  // arrives. Same two-sided window as the shuttle, `want` seconds wide, with a wider block and a gentler drift.
  { id: 'drift', sector: 20, weight: (s) => (s === 20 ? 1.8 : 0.9),
    build(x, d, r, intro) {
      const xc = x + 9 + r() * 2, v = speedAt(xc + 6), want = intro ? 0.12 : 0.15, n = 5, SL = 0.3, M = 20;
      const sx = xc - (TB + want) * v + 0.16 + T2 * v - (n - 1) * SW - 0.6;
      const o = [{ t: 'block', x: xc + (PS - 0.06) - SL * M, w: 1.6 + r() * 0.4, h: 1, sl: SL, m: xc + M }];
      spikes(o, sx, n);
      o.push({ t: 'chip', x: sx + n * SW / 2, y: 2.7 });
      return { o, len: sx + n * SW - x + 0.5 };
    } },

  // Sector 21 (ON THE BEAT): the music's clock is course time (world.js tauAt), so a take-off placed on a beat is a
  // jump on the kick drum. Spikes whose ideal take-off falls on every other beat, a chip at each apex; between them a
  // low ceiling that ends just before the take-off point, so a jump must wait for the beat: early hits the slab, late
  // hits the spike.
  { id: 'beat', sector: 21, weight: (s) => (s === 21 ? 3.4 : s === 22 ? 1.2 : 0.7),
    build(x, d, r) {
      const o = [], n = 3 + Math.floor(r() * 2);
      let b = Math.ceil(tauAt(x + 2) / BEAT); if (b % 2) b++; // a strong beat
      let end = x;
      for (let k = 0; k < n; k++) {
        const t = (b + 2 * k) * BEAT, mid = beatMid(t);
        if (k > 0) beatBar(o, t - 2 * BEAT, t);
        o.push({ t: 'spike', x: mid - 0.4, y: 0, inv: false }, { t: 'chip', x: mid, y: 2.7 });
        end = mid + 0.4;
      }
      return { o, len: end - x + beatTail(end) };
    } },
  // Sector 22 (BACKBEAT): the same lock, in an uneven count. Take-offs fall 3, 2, 3 beats apart (a tresillo), over
  // spikes and short pits in turn.
  { id: 'backbeat', sector: 22, weight: (s) => (s === 22 ? 3.4 : 0.7),
    build(x, d, r) {
      const o = [], gaps = [0, 3, 2, 3];
      let b = Math.ceil(tauAt(x) / BEAT), end = x;
      gaps.forEach((g, k) => {
        b += g;
        const t = b * BEAT, xt = xAtTau(t);
        if (k > 0) beatBar(o, t - g * BEAT, t); // a low ceiling holds you down until the count comes round
        if (k % 2) {
          // a pit centred on the jump from the beat
          const w = range(xt) * 0.55, px = xt + (range(xt) - w) / 2; // wide: only a take-off near the beat clears it
          o.push({ t: 'pit', x: px, w }, { t: 'chip', x: px + w / 2, y: 2.3 });
          end = px + w;
        } else {
          const mid = beatMid(t);
          o.push({ t: 'spike', x: mid - 0.4, y: 0, inv: false }, { t: 'chip', x: mid, y: 2.7 });
          end = mid + 0.4;
        }
      });
      return { o, len: end - x + beatTail(end) };
    } },
];

/**
 * Room after a beat pattern's last obstacle: its jump is pinned to the beat, so the next pattern starts only after the
 * runner has landed (half a jump past the obstacle) and had a moment of ground.
 */
const beatTail = (end) => range(end) / 2 + 1;

/** Seconds before a beat take-off that its low ceiling ends: jump earlier than this and you hit the slab. */
export const BEAT_EARLY = 0.11;
/** A low ceiling over the ground between a landing (a jump taken at course time t0) and the next take-off at t1. */
function beatBar(o, t0, t1) {
  const land = xAtTau(t0 + AIR) + 0.8, xt = xAtTau(t1), bx1 = xt - BEAT_EARLY * speedAt(xt) + PS;
  if (bx1 - land > 2) o.push({ t: 'bar', x: land, w: bx1 - land, y: BAR_Y });
}

/** The middle of an obstacle whose ideal take-off is at course time t: half a jump's length past the take-off point. */
function beatMid(t) {
  const xt = xAtTau(t);
  return xt + (AIR * speedAt(xt)) / 2;
}

// Slot gates: seconds of run-out after the last gate (an early thread lands about half a second past it), and the extra
// ground between sweep columns beyond one jump.
const GATE_TAIL = 0.3, SWEEP_BEAT = 0.15;

/** Low-ceiling patterns: you stay grounded and do nothing under them, so two never come back to back. */
const STILL = new Set(['bar', 'spikeBar']);

/**
 * Ground between patterns, in units at x: GAP_MIN seconds' worth through the mid game, widening over LATE_FROM..LATE_AT
 * to GAP_FAST seconds, so past 1500m (top speed) there is room to land one jump and set up the next. With the old flat
 * 0.4 s the late game chained every jump into the next and felt like a slot machine (playtest, 2026-11-30).
 */
export const GAP_MIN = 0.4, GAP_FAST = 0.62, LATE_FROM = 1250, LATE_AT = 1500;
export function gapAt(x, d) {
  const k = GAP_MIN + (GAP_FAST - GAP_MIN) * Math.min(1, Math.max(0, (x - LATE_FROM) / (LATE_AT - LATE_FROM)));
  return Math.max(2.8, 5.4 - d * 2.6, speedAt(x) * k);
}

/**
 * Ground spikes that start within LEE of a block's far end sit in its shadow from the chase camera: flag them
 * (o.lee = 1) so the renderer can raise a marker above the block line.
 */
export const LEE = 1.6;

/** Units past a sector's start a pattern from the sector before may reach while the new sector's intro is pending. */
const INTRO_SLACK = 6;

// Sliding ledge: half the slide (units) and its pace (radians per unit of track).
const LEDGE_A = 0.4, LEDGE_K = 0.42;

// Seconds a spring spike has been up when the take-off window opens.
const SPRING_LEAD = 0.1;

// Pendulum blades: half the swing, its pace (radians per unit of track), and the blade's width.
const BLADE_A = 2, BLADE_K = 0.26, BLADE_W = 0.7;

// Seconds a falling pillar has been on the track when its take-off window opens.
const PILLAR_LEAD = 0.12;

// Seconds after a jump when the runner first clears a one-unit block's side (top at 1 less the 0.14 sink-in).
const TB = (JV - Math.sqrt(JV * JV - 2 * GRAV * 0.86)) / GRAV;

// Seconds a jump from the ledge (one unit up) stays at least 0.5 above the track, the height that clears a spike.
const DROP_TOP = (JV + Math.sqrt(JV * JV + 2 * GRAV * 0.5)) / GRAV;

// Seconds a jump from the edge of a one-unit step takes to come down to the track on the far side of the pit.
const RISER_REACH = (JV + Math.sqrt(JV * JV + 2 * GRAV * 0.88)) / GRAV;

const BY_ID =Object.fromEntries(PATTERNS.map((p) => [p.id, p]));

/** The pattern each sector opens with: the obstacle it introduces. */
export const INTRO = { 1: 'bar', 2: 'padPit', 3: 'twin', 4: 'mover', 5: 'flip', 6: 'gate', 7: 'sweep', 8: 'pulse', 9: 'crumble', 10: 'boost', 11: 'riser', 12: 'stagger', 13: 'drop', 14: 'shuttle', 15: 'pillars', 16: 'pendulum', 17: 'springs', 18: 'stones', 19: 'ledge', 20: 'drift', 21: 'beat', 22: 'backbeat' };

/** startX: where the run begins (0, or a sector start for a practice run); the same 24-unit lead-in follows it. */
export function createCourse(seed, startX = 0) {
  return { seed: seed >>> 0, rng: mulberry32(seed), objs: [], nextX: startX + 24, introduced: [], last: '', count: 0 };
}

/** Appends patterns until the course reaches untilX. Idempotent for x already built. */
export function extendCourse(c, untilX) {
  const r = c.rng;
  while (c.nextX < untilX) {
    const x = c.nextX, s = sectorAt(x), d = Math.min(1, x / 900);
    let p, isIntro = false;
    const intro = INTRO[s];
    if (intro && !c.introduced.includes(s)) { c.introduced.push(s); p = BY_ID[intro]; isIntro = true; }
    else {
      const avail = PATTERNS.filter((q) => q.sector <= s);
      const ws = avail.map((q) => (STILL.has(q.id) && STILL.has(c.last) ? 0 : q.weight(s) * (q.id === c.last ? 0.4 : 1)));
      let k = r() * ws.reduce((a, b) => a + b, 0), i = 0;
      while (i < ws.length - 1 && (k -= ws[i]) >= 0) i++;
      p = avail[i];
    }
    const { o, len } = p.build(x, d, r, isIntro);
    // A pattern that would run well into a sector still waiting for its new obstacle is dropped, and the course picks
    // up at the boundary with that obstacle, so it arrives with the sector's banner (the wide late-game gaps made long
    // patterns push it ~3 s in).
    const nb = (s + 1) * SECTOR_LEN;
    if (!isIntro && INTRO[s + 1] && !c.introduced.includes(s + 1) && x + len > nb + INTRO_SLACK) { c.nextX = nb; continue; }
    o.sort((a, b) => a.x - b.x);
    const g = c.count++;
    for (const ob of o) { ob.p = p.id; ob.g = g; c.objs.push(ob); }
    markLee(c.objs, o);
    c.last = p.id;
    c.nextX += len + gapAt(x, d) + r() * 1.8;
  }
}

/** Flags the new ground spikes (in `added`) that a block just before them hides from the camera. */
function markLee(objs, added) {
  for (const sp of added) {
    if (sp.t !== 'spike' || sp.inv || sp.y !== 0) continue;
    for (let i = objs.length - 1; i >= 0 && objs[i].x > sp.x - 12; i--) {
      const b = objs[i];
      if (b.t === 'block' && !b.sl && b.h >= 1 && b.h < 3 && b.x < sp.x && sp.x - (b.x + b.w) < LEE && sp.x >= b.x + b.w - 0.01) { sp.lee = 1; break; }
    }
  }
}

/** Index of the first object with x >= v (objects are sorted by x). */
export function lowerBound(objs, v) {
  let lo = 0, hi = objs.length;
  while (lo < hi) { const m = (lo + hi) >> 1; if (objs[m].x < v) lo = m + 1; else hi = m; }
  return lo;
}

/** Drops objects far behind x so long runs stay cheap. */
export function pruneCourse(c, x) {
  const i = lowerBound(c.objs, x - 40);
  if (i > 200) c.objs.splice(0, i);
}
