// The planting hint as moonlight resting on the soil: a soft radial falloff with a faint rounded outline.
// Pure. u and v run -1..1 across the hint plane; returns [r, g, b, a], each 0..1.
const smooth = (a, b, x) => { const t = Math.max(0, Math.min(1, (x - a) / (b - a))); return t * t * (3 - 2 * t); };

export function hintTexel(u, v) {
  const half = 0.84, round = 0.36;
  const qx = Math.abs(u) - half + round, qy = Math.abs(v) - half + round;
  // signed distance to the rounded square: negative inside
  const d = Math.hypot(Math.max(qx, 0), Math.max(qy, 0)) + Math.min(Math.max(qx, qy), 0) - round;
  const r = Math.hypot(u, v);
  const pool = (0.14 + 0.72 * (1 - smooth(0, 1, r))) * (1 - smooth(-0.12, 0.1, d));
  const edge = 0.5 * Math.exp(-((d / 0.07) ** 2));
  const a = Math.min(1, pool + edge);
  // warm in the middle, cooling to moonlight at the edge
  const k = smooth(0.1, 0.85, r);
  return [1 - 0.22 * k, 0.93 - 0.05 * k, 0.68 + 0.32 * k, a];
}

// Opacity of the light: the slow breath, or one steady level with reduced motion.
export function hintPulse(time, reduced = false) {
  return reduced ? 0.65 : 0.6 + 0.18 * Math.sin(time * 4);
}
