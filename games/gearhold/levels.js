// Gearhold levels. One character per map cell; each map is a sealed grid.
// Gearhold is a clockwork citadel floating above a sea of clouds. Each level has a mood: sky colours,
// sun direction and colour, ambient light from sky and ground, lantern and crystal colours, fog.
// Colours are written as display (sRGB) values from 0 to 1; sunColor may go above 1 (brightness).
//   Walls:  # ivory stone   M lacquered panel   P crystal conduit   X exit arch (walk into it to finish)
//   Doors:  D door (opens when you walk up)   K locked door (needs the gear key)
//   Things: S start   k gear key   h repair crystal   a shell pack   w scatter cannon
//           o volatile energy cell (shoot it; chains)
//           u gear press (floor plate that thumps on a fixed beat; see press.js)
//           d wisp drone (shoots)   c tick crawler (bites up close)   b kilnwarden (tough, shoots spreads)
//           m cinder mite (small, fast, one-hit; comes in swarms of three)
//           r brass ram (rears up, then charges in a straight line; stunned after hitting a wall)
//           g steam regulator (a brass drum: wreck every one to unseal the exit; it never moves or shoots)
//           (on level 10, Bellworks, the one b is a bell-golem instead: its eye glows, then a slow shockwave arc rolls out; wreck it to unseal the exit)
//           t brass turret (fixed; sweeps its hall, glows, then fires a three-shot volley along a locked line; shootable)
// packages/core/test/gearhold-levels.test.ts checks that every level is sealed and finishable.

export const WALLS = '#MPX';
export const FLOOR_THINGS = 'khawdcbourgtm';

export const LEVELS = [
  {
    name: 'Terrace of Dials',
    hint: 'Scrap the rogue machines and step through the glowing exit arch.',
    mood: {
      skyTop: [0.27, 0.46, 0.8], skyHorizon: [1.0, 0.8, 0.62], cloud: [1.0, 0.9, 0.84],
      sunDir: [-0.55, 0.42, -0.35], sunColor: [1.7, 1.3, 0.95],
      ambient: [0.5, 0.58, 0.78], ground: [0.42, 0.33, 0.28], lamp: [1.0, 0.78, 0.48], crystal: [0.35, 0.95, 0.9],
      fog: 0.018, stars: 0,
    },
    map: [
      '####################',
      '#S..#..u..a.uo.#...#',
      '#...#..u....u..D.h.#',
      '#...D..u.c..u..#...#',
      '#...#..u....u..#.d.#',
      '##D###MMMMDMMMMM...#',
      '#....M.u.....uoM.a.#',
      '#....M.ud...cu.D...#',
      '#....M.u.....u.M####',
      '#....D.u...h.u.M...#',
      '#....M.u..a..u.M.w.X',
      '#..c.Mou.....u.D.b.#',
      '####################',
    ],
  },
  {
    name: 'The Orrery',
    hint: 'The exit is sealed. Find the gear key to open the locked door.',
    mood: {
      skyTop: [0.16, 0.42, 0.78], skyHorizon: [0.74, 0.9, 0.96], cloud: [0.97, 0.98, 1.0],
      sunDir: [0.35, 0.78, -0.25], sunColor: [1.65, 1.6, 1.5],
      ambient: [0.5, 0.62, 0.8], ground: [0.36, 0.36, 0.34], lamp: [1.0, 0.85, 0.6], crystal: [0.4, 0.7, 1.0],
      fog: 0.016, stars: 0,
    },
    map: [
      '########################',
      '#S...#.......c...o#....#',
      '#....#............#.h..#',
      '#....D....PP..PP..Duuuu#',
      '#....#....PP..PP..#.d..#',
      '#.a..#............#uuuu#',
      '##D#####MMMDMMMMMM##D###',
      '#......#.........#.....#',
      '#..c...#..d...d..#..k..#',
      '#......D.........#uuuuu#',
      '#..h...#....a...o#..c..#',
      '#......#.........#.....#',
      '###D####MMMMMMMMMM######',
      '#.....o...#.h..w...#..b#',
      '#..d...c..D........K.a.X',
      '########################',
    ],
  },
  {
    name: 'Kiln Heart',
    hint: 'A kilnwarden guards the heart of the citadel. Grab the key, then take it down.',
    mood: {
      skyTop: [0.05, 0.04, 0.14], skyHorizon: [0.95, 0.38, 0.2], cloud: [0.55, 0.28, 0.32],
      sunDir: [0.6, 0.16, 0.5], sunColor: [1.5, 0.62, 0.35],
      ambient: [0.26, 0.24, 0.42], ground: [0.3, 0.16, 0.12], lamp: [1.0, 0.6, 0.3], crystal: [1.0, 0.5, 0.25],
      fog: 0.02, stars: 1,
    },
    map: [
      '##########################',
      '#S..#........#...........#',
      '#...D...d....#....c..c...X',
      '#...#........#...........#',
      '#.a.#..PP....#####D#######',
      '##D##..PP....#...........#',
      '#....#.......#..h.....ao.#',
      '#.c..#####D###...........#',
      '#....#.......#....b......#',
      '#.h..D...d...#.o.........#',
      '#....#.......#...........#',
      '###D##MMMMMMM###MMKMMMMMM#',
      '#.......#....k...o.#.....#',
      '#..d....D..........D..w..#',
      '#.......#..........#.....#',
      '#..a....#..........#....h#',
      '##########################',
    ],
  },
  {
    name: 'Press Gallery',
    hint: 'Brass presses thump in a steady wave. Cross while one rests; a hot glow means it is about to slam. Fission drones split in two when shot.',
    fission: true, // every wisp drone (d) in this level splits into two bigger, slower biters when scrapped
    mood: {
      skyTop: [0.12, 0.2, 0.42], skyHorizon: [0.92, 0.7, 0.42], cloud: [0.95, 0.82, 0.7],
      sunDir: [-0.4, 0.3, 0.55], sunColor: [1.6, 1.15, 0.7],
      ambient: [0.46, 0.5, 0.66], ground: [0.4, 0.3, 0.2], lamp: [1.0, 0.72, 0.38], crystal: [0.95, 0.75, 0.3],
      fog: 0.017, stars: 0,
    },
    map: [
      '################################################',
      '#S...#MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM#.h....#',
      '#....#...u...u...u.h.u...u...u...u..u...#......#',
      '#.w..D...u.d.u...u.c.u...u.d.u.c.u..u...D..d...X',
      '#....#...u...u...u...u...u...u...u..u...#......#',
      '#.a..#MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM#....a.#',
      '################################################',
    ],
  },
  {
    name: 'Cog Bridge',
    hint: 'Gear platforms turn over the drop. Wait for one to line up, then cross; a hot glow means it is about to slam.',
    mood: {
      skyTop: [0.1, 0.3, 0.55], skyHorizon: [0.98, 0.78, 0.5], cloud: [0.96, 0.86, 0.76],
      sunDir: [0.3, 0.4, -0.5], sunColor: [1.6, 1.2, 0.75],
      ambient: [0.45, 0.52, 0.7], ground: [0.38, 0.3, 0.22], lamp: [1.0, 0.74, 0.4], crystal: [0.5, 0.85, 0.95],
      fog: 0.017, stars: 0,
    },
    map: [
      '##################################################',
      '#S...#MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM####',
      '#....D....w....d...u...c...b...u...u...u......h.X#',
      '#.a..#.........o...u.h.ca......u.a.u...u..d.....##',
      '#....#MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM####',
      '##################################################',
    ],
  },
  {
    name: 'Boiler Stair',
    hint: 'The gear key lies deep in the boilers. Carry it back through the last hall to the sealed exit.',
    mood: {
      skyTop: [0.1, 0.1, 0.22], skyHorizon: [0.85, 0.5, 0.25], cloud: [0.6, 0.4, 0.34],
      sunDir: [-0.3, 0.35, 0.45], sunColor: [1.5, 0.85, 0.5],
      ambient: [0.36, 0.34, 0.5], ground: [0.34, 0.22, 0.14], lamp: [1.0, 0.66, 0.34], crystal: [0.9, 0.6, 0.3],
      fog: 0.019, stars: 0,
    },
    map: [
      '##############################',
      '#S...D...d...D.....mmm.....k.#',
      '#....#.......#...............#',
      '#.a..#..mmm..#...h...d.......#',
      '############################D#',
      '#.....#..cd....#.............#',
      'X.....K....c...D..c..h.......#',
      '#.....#...cd.c.#.............#',
      '##############################',
    ],
  },
  {
    name: 'Ram Foundry',
    hint: 'Brass rams rear up, glow, then charge in a straight line. Step aside and shoot them while they reel from the wall.',
    mood: {
      skyTop: [0.14, 0.08, 0.16], skyHorizon: [0.95, 0.42, 0.18], cloud: [0.62, 0.34, 0.3],
      sunDir: [0.4, 0.3, -0.5], sunColor: [1.6, 0.8, 0.4],
      ambient: [0.4, 0.34, 0.46], ground: [0.36, 0.2, 0.12], lamp: [1.0, 0.6, 0.28], crystal: [1.0, 0.55, 0.2],
      fog: 0.018, stars: 0,
    },
    map: [
      '##############################',
      '#S...#.........#.............#',
      '#....#.........#.............#',
      '#.a..#...P.P...#...P...P...h.#',
      '#....D..r...r..D.......r...d.#',
      '#.h..#...P.P...#...P...P.....#',
      '#....#....r....#..r..........#',
      '#.w..#.........#...........d.#',
      '#....#.......o.#.....c.r.....#',
      '#....#.......c.#.........a...X',
      '##############################',
    ],
  },
  {
    name: 'Regulator Hall',
    hint: 'The exit is sealed until every steam regulator is wrecked. Shoot the brass drums; a kilnwarden guards the last crossing.',
    mood: {
      skyTop: [0.08, 0.2, 0.26], skyHorizon: [0.62, 0.86, 0.74], cloud: [0.74, 0.88, 0.8],
      sunDir: [0.2, 0.5, 0.4], sunColor: [1.3, 1.45, 1.2],
      ambient: [0.34, 0.5, 0.5], ground: [0.26, 0.3, 0.26], lamp: [1.0, 0.78, 0.42], crystal: [0.3, 1.0, 0.8],
      fog: 0.021, stars: 0,
    },
    map: [
      '####################################',
      '#........#....#.......#....#.......#',
      '#..c.....#..g.#..d....D....#....g..#',
      '#........#....#.......#.h..#.......#',
      '#........#....#...#...#....#.......#',
      '#S.......D....#...#...#....#.......#',
      '#........#....#...#.h.#....#.......#',
      '#.a...g..#......c.#...#............#',
      '#.w...c..#........#...#......b.....X',
      '#.h......#........#...#..a.........#',
      '####################################',
    ],
  },
  {
    name: 'Turret Gallery',
    hint: 'Brass turrets sweep these halls. A hot glow means a three-shot volley is coming down a locked line: step out of it, then cross. Shoot a turret to scrap it.',
    mood: {
      skyTop: [0.18, 0.14, 0.34], skyHorizon: [0.96, 0.62, 0.4], cloud: [0.8, 0.62, 0.6],
      sunDir: [-0.25, 0.32, 0.5], sunColor: [1.55, 0.95, 0.6],
      ambient: [0.4, 0.38, 0.58], ground: [0.34, 0.26, 0.22], lamp: [1.0, 0.7, 0.4], crystal: [0.75, 0.55, 1.0],
      fog: 0.019, stars: 0,
    },
    map: [
      '##############################################',
      '#.....#.......t......#............t.#........#',
      '#..w..#...P..........#..P...t.......#........#',
      '#.....#.h............#.........P....#..h.....#',
      '#S....D............t.D...c..........D........X',
      '#.a...#.a.P..........#.h.......P....#........#',
      '#.....#...P..........#..P...t.......#.....h..#',
      '#.....#.......t......#..............#........#',
      '##############################################',
    ],
  },
  {
    name: 'Bellworks',
    hint: 'A bell-golem guards the exit hall. Its eye glows, then a slow shockwave rolls toward you: sidestep it, keep shooting, and the exit unseals when the golem falls.',
    mood: {
      skyTop: [0.1, 0.2, 0.3], skyHorizon: [0.88, 0.76, 0.5], cloud: [0.84, 0.8, 0.7],
      sunDir: [0.1, 0.38, -0.55], sunColor: [1.5, 1.2, 0.8],
      ambient: [0.4, 0.46, 0.58], ground: [0.34, 0.28, 0.2], lamp: [1.0, 0.76, 0.4], crystal: [0.45, 0.9, 0.85],
      fog: 0.018, stars: 0,
    },
    map: [
      '##############################################',
      '#.....#............#.........................#',
      '#.w...#...h........#..h........P.............#',
      '#.....#............#.......P........b........#',
      '#.....#....P.......#.........................#',
      '#S....D............D.........................X',
      '#.....#....P.......#.........................#',
      '#.....#............#.......P.................#',
      '#.a...#.......a....#..h........P.............#',
      '#.....#............#...a.....................#',
      '##############################################',
    ],
  },
  {
    name: 'Escapement Yard',
    hint: 'The gear key waits at the far end of the yard. Work down the short brass halls to it, then take the lower halls back to the sealed exit.',
    mood: {
      skyTop: [0.14, 0.24, 0.44], skyHorizon: [0.98, 0.72, 0.38], cloud: [0.9, 0.78, 0.62],
      sunDir: [-0.45, 0.34, -0.4], sunColor: [1.6, 1.1, 0.65],
      ambient: [0.42, 0.44, 0.58], ground: [0.38, 0.28, 0.16], lamp: [1.0, 0.72, 0.34], crystal: [0.95, 0.7, 0.3],
      fog: 0.018, stars: 0,
    },
    map: [
      '#################################',
      '#.......#.......#.......#.......#',
      '#.a.....#...P...#...P...#.......#',
      '#S.w....D..d.c..D..c.d..D..c.d.k#',
      '#.......#...P...#...P...#..h....#',
      '#MMMMMMMMMMMMMMMMMMMMMMMMMMMDMMM#',
      '#.....#.......#.......#.........#',
      '#..h..#...P...#...P...#..a......#',
      'X.....K...d...D.c.....D.....c...#',
      '#.....#...P...#...P...#.....d...#',
      '#################################',
    ],
  },
];
