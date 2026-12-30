// A soft moonlit glow on the road's first stone on night 1, so new players see where creatures come from.
// Pure. The path's first waypoint sits just off the board; the entry stone is the first cell on the board.
export function entryTile(path, cols = 9, rows = 13) {
  const pts = path && path.pts;
  if (!pts || pts.length < 2) return null;
  const a = pts[0], b = pts[1];
  let c = Math.floor(a.x), r = Math.floor(a.y);
  const dc = Math.sign(b.x - a.x), dr = Math.sign(b.y - a.y);
  for (let i = 0; i < 3 && (c < 0 || r < 0 || c >= cols || r >= rows); i++) { c += dc; r += dr; }
  return c < 0 || r < 0 || c >= cols || r >= rows ? null : { c, r };
}

// Steady 0..1 strength: a very slow, shallow breath (none with reduced motion), never flashing.
export function entryGlow(time, reduced = false) {
  return reduced ? 0.8 : 0.8 + 0.1 * Math.sin(time * 0.9);
}
