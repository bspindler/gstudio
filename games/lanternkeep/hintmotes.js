// Slow moonlit motes rising from the night 1 hint tile, shared by both renderers. Pure and time-based.
// dx/dz are offsets from the tile centre in tiles, up runs 0 (ground) to 1 (top), a is a smooth 0..1 fade.
const SPOTS = [[-0.24, 0.12], [0.2, -0.18], [0.02, 0.24], [-0.14, -0.22], [0.27, 0.16]];

export function hintMotes(time, reduced = false) {
  const n = reduced ? 3 : SPOTS.length;
  const life = reduced ? 4.4 : 3.2; // seconds
  return SPOTS.slice(0, n).map(([x, z], i) => {
    const up = (time / life + i / n) % 1;
    const sway = reduced ? 0 : Math.sin(time * 1.6 + i * 2.1) * 0.05;
    return { dx: x + sway, dz: z, up, a: Math.sin(up * Math.PI) ** 2 };
  });
}
