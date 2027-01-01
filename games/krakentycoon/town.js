// The town on paper: its streets, who lives where, and how a truck gets from one door to the next. No drawing.
//
// Streets run along x and z every BLOCK metres, from -REACH to REACH. Houses stand four to a block and open onto
// the street north or south of them, so every door is on a street that runs along x.

export const BLOCK = 10;
export const REACH = 30;
const HALF = BLOCK / 2;
export const LINES = Array.from({ length: (2 * REACH) / BLOCK + 1 }, (_, i) => i * BLOCK - REACH);

// Blocks are named by their middle. The yard the trucks start from is at the heart of town.
export const YARD = { x: 5, z: 5, door: { x: 5, z: 10 } };
const PARKS = [[-15, -15], [15, -5], [-5, 25]];
const BUILDINGS = [[-5, -5], [15, 15], [-15, 15], [25, -15], [-25, 5], [5, -25]];
const is = (list, x, z) => list.some(([a, b]) => a === x && b === z);

// The same shuffle every time: neighbours on the list should not be neighbours on the street.
function scatter(list) {
  let seed = 7;
  const out = [...list];
  for (let i = out.length - 1; i > 0; i--) {
    seed = (seed * 16807) % 2147483647;
    const j = seed % (i + 1);
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

function layOut() {
  const houses = [];
  const buildings = [];
  for (let x = -REACH + HALF; x < REACH; x += BLOCK) {
    for (let z = -REACH + HALF; z < REACH; z += BLOCK) {
      if ((x === YARD.x && z === YARD.z) || is(PARKS, x, z)) continue;
      if (is(BUILDINGS, x, z)) {
        for (const side of [-1, 1]) buildings.push({ x, z: z + side * 2, tall: true, facing: side, door: { x, z: z + side * HALF } });
        continue;
      }
      for (const dx of [-2.1, 2.1]) for (const side of [-1, 1]) {
        houses.push({ x: x + dx, z: z + side * 1.9, tall: false, facing: side, door: { x: x + dx, z: z + side * HALF } });
      }
    }
  }
  return { houses: scatter(houses), buildings: scatter(buildings), parks: PARKS.map(([x, z]) => ({ x, z })) };
}
export const TOWN = layOut();
export const PLACES = [...TOWN.houses, ...TOWN.buildings];

/** The place a customer lives, as an index into PLACES. Managers have the tall buildings. */
export function placeOf(home, managed) {
  return managed ? TOWN.houses.length + (home % TOWN.buildings.length) : home % TOWN.houses.length;
}

/** How dirty a house is, 0 to 1. A customer's is clean after a visit and grimy by the next; nobody else's gets washed. */
export function grime(weeksToVisit) {
  return weeksToVisit === null ? 0.75 : [1, 0.6, 0.25][Math.max(0, weeksToVisit)] ?? 0;
}

/** The corners a truck turns at on its way between two doors, the doors included. */
export function route(from, to) {
  const points = [from];
  if (from.z !== to.z) {
    // The cross street that makes the trip shortest.
    const along = LINES.reduce((a, b) => (Math.abs(from.x - b) + Math.abs(to.x - b) < Math.abs(from.x - a) + Math.abs(to.x - a) ? b : a));
    points.push({ x: along, z: from.z }, { x: along, z: to.z });
  }
  points.push(to);
  return points.filter((p, i) => i === 0 || p.x !== points[i - 1].x || p.z !== points[i - 1].z);
}

export const lengthOf = (points) => points.slice(1).reduce((sum, p, i) => sum + Math.abs(p.x - points[i].x) + Math.abs(p.z - points[i].z), 0);

/** Shares the week's jobs between the trucks. `rooms` is how many jobs each can
 *  take, and each gets its part of that. Planned, each truck has its own side of town and does not zigzag;
 *  otherwise they drive in the order the phone rang. */
export function rounds(places, rooms, planned = true) {
  const out = rooms.map(() => []);
  // By compass direction from the yard, so each truck has its own side of town.
  const turn = (p) => Math.atan2(p.door.z - YARD.door.z, p.door.x - YARD.door.x);
  const sorted = places.map((place, job) => ({ place, job }));
  if (planned) sorted.sort((a, b) => turn(a.place) - turn(b.place) || a.job - b.job);
  const all = rooms.reduce((a, b) => a + b, 0);
  let room = 0;
  let given = 0;
  rooms.forEach((n, i) => {
    room += n;
    const upTo = Math.ceil((sorted.length * room) / all);
    out[i].push(...sorted.slice(given, upTo));
    given = upTo;
  });
  if (planned) for (const stops of out) {
    let at = YARD.door;
    for (let i = 0; i < stops.length; i++) {
      let best = i;
      for (let j = i; j < stops.length; j++) {
        if (lengthOf(route(at, stops[j].place.door)) < lengthOf(route(at, stops[best].place.door))) best = j;
      }
      [stops[i], stops[best]] = [stops[best], stops[i]];
      at = stops[i].place.door;
    }
  }
  return out;
}
