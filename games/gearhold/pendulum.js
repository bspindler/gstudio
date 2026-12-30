// Gearhold brass pendulums: a solid brass bob on a fixed arc across a corridor, on a slow beat.
// No randomness, no glow. The bob blocks shots and sight while it is in the way, and is clear of the
// middle for part of each swing, so the player learns the beat and times the look or the shot.
export const PENDULUM = { period: 6.0, reach: 1.4, radius: 0.32, height: 0.9 };

/** Seconds of delay for a pendulum in column x: half a second per column, so neighbours swing out of step. */
export const pendulumOffset = (x) => x * 0.5;

/** Sideways position of the bob from its pivot, in cells, at time t (a smooth swing from -reach to +reach). */
export function pendulumSwing(t, x) {
  const phase = (((t + pendulumOffset(x)) % PENDULUM.period) + PENDULUM.period) % PENDULUM.period;
  return Math.sin((phase / PENDULUM.period) * Math.PI * 2) * PENDULUM.reach;
}

/** Does the flat segment a->b pass through the bob of a pendulum whose pivot is the centre of cell (x, y)? */
export function pendulumBlocks(t, x, y, ax, ay, bx, by) {
  const cx = x + 0.5 + pendulumSwing(t, x), cy = y + 0.5;
  const dx = bx - ax, dy = by - ay, len2 = dx * dx + dy * dy;
  const u = len2 === 0 ? 0 : Math.max(0, Math.min(1, ((cx - ax) * dx + (cy - ay) * dy) / len2));
  const px = ax + dx * u - cx, py = ay + dy * u - cy;
  return px * px + py * py < PENDULUM.radius * PENDULUM.radius;
}
