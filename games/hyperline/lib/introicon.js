// Small neon silhouettes of each sector's intro obstacle, shown in the sector banner. Drawn in code on a 72x30 box with
// the track at y = 26. Cyan is safe to touch, magenta is a hazard, red is a drop. Still images: nothing animates.
import { INTRO } from './course.js';

const C = '#22F0FF', M = '#FF2BD6', R = '#FF2B5E';
const path = (col, d) => `<path stroke="${col}" d="${d}"/>`;
const safe = (d) => path(C, d), bad = (d) => path(M, d), drop = (d) => path(R, d);
const floor = safe('M2 26H70');
const spikes = (x, n, y = 26, up = -1) => bad(Array.from({ length: n }, (_, k) => `M${x + k * 7} ${y}l3.5 ${9 * up}l3.5 ${-9 * up}`).join(''));
const box = (x, y, w, h) => safe(`M${x} ${y}h${w}v${h}h${-w}z`);
const pit = (a, b) => drop(`M${a} 26v3H${b}v-3`);

const ART = {
  bar: floor + bad('M18 5h36v8H18z'),
  padPit: safe('M2 26H24M58 26H70M6 23h12M12 20V6M8 10l4-4l4 4') + pit(24, 58),
  twin: floor + spikes(10, 3) + spikes(46, 2),
  mover: safe('M2 26H16M56 26H70M26 16h20v4H26zM36 12V4M33 7l3-3l3 3') + pit(16, 56),
  flip: safe('M2 3H70') + spikes(26, 3, 3, 1) + safe('M11 25V11M7 15l4-4l4 4'),
  gate: floor + bad('M32 0h8v8h-8zM32 19h8v7h-8z'),
  sweep: floor + bad('M15 0h7v8h-7zM15 19h7v7h-7zM50 0h7v8h-7zM50 19h7v7h-7z'),
  pulse: floor + bad('M8 20H26M46 20H64') + safe('M30 20h2M36 20h2M42 20h1'),
  crumble: safe('M2 26H18M32 26H42M56 26H70') + pit(18, 32) + pit(42, 56),
  boost: safe('M2 26H70M4 23h10') + box(20, 5, 10, 21) + spikes(46, 3),
  riser: safe('M2 26H12V16H38') + pit(38, 58) + safe('M58 26H70'),
  stagger: floor + spikes(8, 2) + spikes(52, 2),
  drop: safe('M2 26H70M6 26V14H30V26') + spikes(34, 4),
  shuttle: floor + box(48, 15, 14, 11) + safe('M43 9H27M31 5l-4 4l4 4') + spikes(14, 3),
  pillars: floor + box(22, 14, 10, 12) + safe('M27 0V10M23 6l4 4l4-4') + spikes(36, 3),
  pendulum: floor + bad('M36 0L48 17M44 17h8v9h-8z') + safe('M26 14q10 8 14 7'),
  springs: floor + spikes(30, 3) + safe('M40 13V2M36 6l4-4l4 4'),
  stones: safe('M2 26H12M32 26H42M62 26H70') + pit(12, 32) + pit(42, 62),
  ledge: safe('M2 26H18M50 26H70M38 16H62M42 12l-4 4l4 4M58 12l4 4l-4 4') + pit(18, 50),
  drift: floor + box(42, 16, 22, 10) + safe('M38 9H28M31 6l-3 3l3 3M46 9h-1') + spikes(8, 3),
  beat: floor + spikes(10, 1) + spikes(32, 1) + spikes(54, 1) + safe('M13 7v2M35 7v2M57 7v2'),
  backbeat: safe('M2 26H20M38 26H70') + spikes(6, 1) + pit(20, 38) + spikes(56, 1) + bad('M42 8h10v5H42z'),
};

export function introIcon(i) {
  const art = ART[INTRO[i]];
  return art ? `<svg viewBox="0 0 72 30" aria-hidden="true" fill="none" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${art}</svg>` : '';
}
