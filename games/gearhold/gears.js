// Gearhold: a destroyed machine collapses into a few small brass gears that tumble and settle on the floor.
// Draw-only and pure: it uses its own position hash (never the game's random stream) and touches no sim state,
// so play is identical with or without it. The gears are plain dim brass shapes: no light, no glow, no vignette.

export const GEAR_LIFE = 1.2; // seconds from the kill until the gears have settled and are dropped
const G = 16;                 // gravity for the little hop
const REST = 0.03;            // resting height of a flat gear above the floor

const hash = (x, y, k) => { const s = Math.sin(x * 127.1 + y * 311.7 + k * 74.7) * 43758.5453; return s - Math.floor(s); };

/** The gears for a machine wrecked at (x, y); `big` machines (golem, boss) shed more. Deterministic in x, y. */
export function spawnGears(x, y, big = false) {
  const n = big ? 6 : 4, out = [];
  for (let i = 0; i < n; i++) {
    const a = hash(x, y, i) * Math.PI * 2, sp = 0.9 + hash(x, y, i + 20) * 1.3;
    out.push({
      x, y, vx: Math.cos(a) * sp, vy: Math.sin(a) * sp, vz: 2.2 + hash(x, y, i + 40) * 1.6,
      spin: (hash(x, y, i + 60) - 0.5) * 24, phase: hash(x, y, i + 80) * 6.28,
      scale: (big ? 1.25 : 1) * (0.8 + hash(x, y, i + 100) * 0.5),
    });
  }
  return out;
}

/**
 * Where a gear is `age` seconds after the kill: { x, y, z, spin, tilt, scale } or null once it is gone.
 * It flies out, hops once with a smaller bounce, then slides to a stop lying flat; its spin and tilt wind down.
 */
export function gearPose(g, age) {
  if (age < 0 || age >= GEAR_LIFE) return null;
  const t1 = (2 * g.vz) / G;                       // first flight
  const vz2 = g.vz * 0.35, t2 = (2 * vz2) / G;     // one small bounce
  let z;
  if (age < t1) z = g.vz * age - 0.5 * G * age * age;
  else if (age < t1 + t2) { const u = age - t1; z = vz2 * u - 0.5 * G * u * u; }
  else z = 0;
  const slide = 1 - Math.exp(-age * 3.2);           // horizontal motion eases to a stop
  const wind = Math.max(0, 1 - age / (t1 + t2 + 0.15)); // spin and tilt wind down once landed
  const tilt = z > 0 ? 0.9 * wind + 0.2 : 0;        // flat on the floor when settled
  return {
    x: g.x + g.vx * slide * 0.5, y: g.y + g.vy * slide * 0.5, z: REST + z,
    spin: g.phase + g.spin * age * wind, tilt, scale: g.scale,
  };
}

export const SLUMP_TIME = 0.4; // seconds for a wrecked body to sag from upright to its settled wreck

/** How far a wreck has slumped, 0 (still upright) to 1 (settled), `age` seconds after the kill. Eases out. Draw only. */
export function slump(age) {
  if (!Number.isFinite(age) || age >= SLUMP_TIME) return 1;
  if (age <= 0) return 0;
  const u = age / SLUMP_TIME;
  return 1 - (1 - u) * (1 - u);
}

/** Advance a list of { g, age } debris by dt and drop the finished ones. */
export function stepGears(list, dt) {
  const out = [];
  for (const d of list) { d.age += dt; if (d.age < GEAR_LIFE) out.push(d); }
  return out;
}
