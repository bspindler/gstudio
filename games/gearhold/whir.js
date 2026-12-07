// Gearhold: how loud, and from which side, the clockwork whir of the nearest closing machine sounds. Pure (no
// randomness, no state), so it changes nothing about play. Only awake, living machines that can move count.
export const WHIR_RANGE = 7;
export const WHIR_MAX = 0.06;

/** `P` is the player ({x, y, a}). Returns gain 0..WHIR_MAX and pan -1 (left) .. 1 (right). */
export function whirState(enemies, P) {
  let near = null, nd = WHIR_RANGE;
  for (const e of enemies) {
    if (e.dead || !e.awake || !(e.speed > 0)) continue;
    const d = Math.hypot(e.x - P.x, e.y - P.y);
    if (d < nd) { nd = d; near = e; }
  }
  if (!near) return { gain: 0, pan: 0 };
  const side = -(near.x - P.x) * Math.sin(P.a) + (near.y - P.y) * Math.cos(P.a);
  const close = Math.min(1, (WHIR_RANGE - nd) / (WHIR_RANGE - 1));
  return { gain: WHIR_MAX * close * close, pan: nd > 0 ? 0.85 * side / nd : 0 };
}
