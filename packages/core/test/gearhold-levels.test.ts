import { describe, expect, it } from 'vitest';

// Gearhold keeps its maps in a plain ES module so they can be checked here without a browser.
type Level = { name: string; hint: string; map: string[] };
const { LEVELS, WALLS, FLOOR_THINGS } = (await import(new URL('../../../games/gearhold/levels.js', import.meta.url).href)) as {
  LEVELS: Level[];
  WALLS: string;
  FLOOR_THINGS: string;
};

const DOORS = 'DK';
const solid = (ch: string) => WALLS.includes(ch) || DOORS.includes(ch);

function find(map: string[], ch: string): [number, number][] {
  const out: [number, number][] = [];
  map.forEach((row, y) => [...row].forEach((c, x) => { if (c === ch) out.push([x, y]); }));
  return out;
}

/** Cells reachable on foot from the start. Plain doors open; locked doors open only when keyed. */
function reach(map: string[], keyed: boolean): Set<string> {
  const [start] = find(map, 'S');
  const seen = new Set<string>();
  const queue: [number, number][] = start ? [start] : [];
  while (queue.length) {
    const [x, y] = queue.shift()!;
    const id = `${x},${y}`;
    if (seen.has(id)) continue;
    const c = map[y]?.[x] ?? '#';
    if (WALLS.includes(c) || (c === 'K' && !keyed)) continue;
    seen.add(id);
    queue.push([x + 1, y], [x - 1, y], [x, y + 1], [x, y - 1]);
  }
  return seen;
}

describe.each(LEVELS.map((l, i) => [i + 1, l] as const))('gearhold level %i', (_n, level) => {
  const { map } = level;

  it('is a rectangle made of known tiles', () => {
    expect(map.length).toBeGreaterThan(4);
    for (const row of map) expect(row.length).toBe(map[0]!.length);
    const known = new Set([...WALLS, ...DOORS, ...FLOOR_THINGS, '.', 'S']);
    for (const row of map) for (const c of row) expect(known.has(c), `unknown tile "${c}"`).toBe(true);
  });

  it('is sealed by walls on every edge', () => {
    const h = map.length, w = map[0]!.length;
    for (let x = 0; x < w; x++) expect(WALLS.includes(map[0]![x]!) && WALLS.includes(map[h - 1]![x]!)).toBe(true);
    for (let y = 0; y < h; y++) expect(WALLS.includes(map[y]![0]!) && WALLS.includes(map[y]![w - 1]!)).toBe(true);
  });

  it('has one start and an exit panel', () => {
    expect(find(map, 'S')).toHaveLength(1);
    expect(find(map, 'X').length).toBeGreaterThan(0);
  });

  it('gives a reachable key before any locked door', () => {
    if (find(map, 'K').length === 0) return;
    const open = reach(map, false);
    expect(find(map, 'k').some(([x, y]) => open.has(`${x},${y}`))).toBe(true);
  });

  it('lets the player reach the exit and everything placed in the level', () => {
    const hasKey = find(map, 'k').some(([x, y]) => reach(map, false).has(`${x},${y}`));
    const all = reach(map, hasKey);
    const touchesExit = find(map, 'X').some(([x, y]) =>
      [[1, 0], [-1, 0], [0, 1], [0, -1]].some(([dx, dy]) => all.has(`${x + dx!},${y + dy!}`)));
    expect(touchesExit).toBe(true);
    for (const ch of FLOOR_THINGS) for (const [x, y] of find(map, ch)) expect(all.has(`${x},${y}`), `${ch} at ${x},${y}`).toBe(true);
  });

  it('never puts a door where it cannot slide (walls on both sides along one axis)', () => {
    for (const ch of DOORS) for (const [x, y] of find(map, ch)) {
      const ew = solid(map[y]![x - 1]!) && solid(map[y]![x + 1]!);
      const ns = solid(map[y - 1]![x]!) && solid(map[y + 1]![x]!);
      expect(ew || ns, `door at ${x},${y}`).toBe(true);
    }
  });
});

describe('gearhold levels', () => {
  it('has at least three levels, each with a name and a hint', () => {
    expect(LEVELS.length).toBeGreaterThanOrEqual(3);
    for (const l of LEVELS) expect(l.name.length * l.hint.length).toBeGreaterThan(0);
  });

  it('gives every level a sky and lighting mood (colours, sun direction, fog)', () => {
    for (const l of LEVELS as (Level & { mood?: Record<string, number[] | number> })[]) {
      for (const k of ['skyTop', 'skyHorizon', 'cloud', 'sunColor', 'ambient', 'ground', 'lamp', 'crystal']) {
        const c = l.mood?.[k] as number[] | undefined;
        expect(c, `${l.name} mood.${k}`).toHaveLength(3);
        for (const v of c!) expect(v).toBeGreaterThanOrEqual(0);
      }
      const sun = l.mood?.sunDir as number[];
      expect(sun, `${l.name} mood.sunDir`).toHaveLength(3);
      expect(sun[1], 'the sun is above the horizon').toBeGreaterThan(0);
      expect(l.mood?.fog as number).toBeGreaterThan(0);
    }
  });

  it('puts gear presses on the Terrace of Dials main route: full columns across the first room', () => {
    const map = LEVELS[0]!.map;
    const presses = find(map, 'u');
    expect(presses.length).toBeGreaterThanOrEqual(6);
    // two press columns span every row of the first room (rows 1-4, x 5-14), so crossing means timing a beat
    const cols = new Set(presses.filter(([x, y]) => y >= 1 && y <= 4 && x >= 5 && x <= 14).map(([x]) => x));
    expect(cols.size).toBeGreaterThanOrEqual(2);
    for (const x of cols) for (let y = 1; y <= 4; y++) expect(map[y]![x], `column ${x} row ${y}`).toBe('u');
  });

  it('Regulator Hall (level 8) has three steam regulators, no key, a kilnwarden and a long route', () => {
    const l = LEVELS[7]!;
    expect(l.name).toBe('Regulator Hall');
    expect(find(l.map, 'g')).toHaveLength(3);
    expect(find(l.map, 'k')).toHaveLength(0);
    expect(find(l.map, 'K')).toHaveLength(0);
    expect(find(l.map, 'b')).toHaveLength(1);
  });

  it('Escapement Yard (level 11) has its key at the far end, the exit by the start, and only plain machines', () => {
    const l = LEVELS[10]!;
    expect(l.name).toBe('Escapement Yard');
    const [[kx]] = find(l.map, 'k') as [[number, number]];
    expect(kx).toBeGreaterThan(l.map[0]!.length - 4);
    expect(find(l.map, 'X')[0]![0]).toBe(0);
    expect(find(l.map, 'K')).toHaveLength(1);
    for (const ch of 'bgmrtu') expect(find(l.map, ch), ch).toHaveLength(0);
  });

  it('Escapement Yard is no difficulty wall after Bellworks', async () => {
    const { scoreGearhold, GEARHOLD_BANDS: B } = await import('../src/hal/gearhold-score.js');
    const [prev, yard] = scoreGearhold().levels.slice(9, 11);
    expect(yard!.threat / yard!.routeLen, JSON.stringify([prev, yard])).toBeLessThanOrEqual(
      B.wallRatio * Math.max(prev!.threat / prev!.routeLen, B.minThreatPerStep),
    );
  });

  it('Pendulum Hall (level 12) hangs pendulums on its main routes, keeps key and sealed exit, and only plain machines', () => {
    const l = LEVELS[11]!;
    expect(l.name).toBe('Pendulum Hall');
    expect(find(l.map, 'q').length).toBeGreaterThanOrEqual(3);
    expect(find(l.map, 'K')).toHaveLength(1);
    expect(find(l.map, 'k')).toHaveLength(1);
    for (const ch of 'bgmrtu') expect(find(l.map, ch), ch).toHaveLength(0);
  });

  it('Mainspring Ring (level 13) offers an upper and a lower way round the core to the gear key', () => {
    const l = LEVELS[12]!;
    expect(l.name).toBe('Mainspring Ring');
    expect(find(l.map, 'K')).toHaveLength(1);
    expect(find(l.map, 'k')).toHaveLength(1);
    for (const ch of 'bgmrtuq') expect(find(l.map, ch), ch).toHaveLength(0);
    const [[kx, ky]] = find(l.map, 'k') as [[number, number]];
    // with either half of the ring walled off, the key is still reachable from the start
    for (const rows of [[1, 4], [8, 11]] as const) {
      const cut = l.map.map((row, y) => (y >= rows[0] && y <= rows[1] ? '#'.repeat(row.length) : row));
      expect(reach(cut, false).has(`${kx},${ky}`), `without rows ${rows.join('-')}`).toBe(true);
    }
  });

  it('Governor Court (level 14) is crossed out through its north half and home through its south half', () => {
    const l = LEVELS[13]!;
    expect(l.name).toBe('Governor Court');
    expect(l.map).toHaveLength(13);
    for (const row of l.map) expect(row).toHaveLength(33);
    expect(find(l.map, 'K')).toHaveLength(1);
    expect(find(l.map, 'k')).toHaveLength(1);
    for (const ch of 'bgmrtuq') expect(find(l.map, ch), ch).toHaveLength(0);
    const [[kx, ky]] = find(l.map, 'k') as [[number, number]];
    // with the court's south half walled off: the key is still reachable, but the way home to the exit is not
    const cut = l.map.map((row, y) =>
      y >= 8 && y <= 11 ? row.slice(0, 9) + '#'.repeat(15) + row.slice(24) : row);
    expect(reach(cut, false).has(`${kx},${ky}`)).toBe(true);
    const [[ex, ey]] = find(l.map, 'X') as [[number, number]];
    expect(reach(cut, true).has(`${ex + 1},${ey}`)).toBe(false);
    expect(reach(l.map, true).has(`${ex + 1},${ey}`)).toBe(true);
  });

  it('places explosive canisters (o) somewhere in the campaign', () => {
    expect(FLOOR_THINGS).toContain('o');
    expect(LEVELS.some((l) => l.map.some((row) => row.includes('o')))).toBe(true);
  });
});
