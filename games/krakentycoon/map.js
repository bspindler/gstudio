// The town in 3D (three.js, the shared core library): every customer is a house with a coloured roof, and the
// trucks drive to the week's real jobs. It draws what the rules decided and decides nothing itself.
import * as THREE from '../sdk/vendor/three.module.js';
import { LINES, PLACES, REACH, TOWN, YARD, grime, lengthOf, placeOf, rounds, route } from './town.js';

// Roof colours, by where the customer came from: the plan uses the same ones.
// The crew's own colours, for their cab on the map and their cap on the desk.
export const CABS = ['#62ebcb', '#ffc861', '#ff9e8f', '#8fb7ff', '#d8a5ff'];
export const COLOURS = ['#ffb84d', '#ff7d6b', '#a98bff', '#4fe0bd'];
const PLAIN_ROOF = '#8b93a3';
const RIVAL_ROOF = '#8a1626';
const SKIES = { day: '#bfe3ee', rain: '#8ea5b3', winter: '#dfe9f0' };
const GROUND = { day: '#8cc27a', rain: '#6fa06c', winter: '#eef3f6' };
const WEEK_SECONDS = 9;
// How long a wash takes, as metres the truck could have driven.
const WASH = 13;
const LANE = 0.45;
const BEHIND = 6; // three.js's GreaterDepth, which the shared bundle does not export by name

export function createMap(canvas, labels, { calm = false } = {}) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'low-power' });
  renderer.setPixelRatio(Math.min(2, devicePixelRatio || 1));
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFShadowMap;
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  const scene = new THREE.Scene();
  scene.background = new THREE.Color(SKIES.day);
  const camera = new THREE.OrthographicCamera(-1, 1, 1, -1, 1, 260);
  const look = new THREE.Vector3(2, 0, 4);
  const sky = new THREE.HemisphereLight('#ffffff', '#7d9a78', 1.9);
  const sun = new THREE.DirectionalLight('#fff1d6', 2.4);
  sun.position.set(-34, 52, 16);
  sun.castShadow = true;
  sun.shadow.mapSize.set(2048, 2048);
  Object.assign(sun.shadow.camera, { left: -48, right: 48, top: 48, bottom: -48, near: 1, far: 140 });
  sun.shadow.bias = -0.0008;
  scene.add(sky, sun);

  const flat = (colour) => new THREE.MeshLambertMaterial({ color: colour });
  const box = (w, h, d, colour, x = 0, y = 0, z = 0, parent = scene) => {
    const mesh = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), typeof colour === 'string' ? flat(colour) : colour);
    mesh.position.set(x, y + h / 2, z);
    mesh.castShadow = mesh.receiveShadow = true;
    parent.add(mesh);
    return mesh;
  };

  // ---- the ground and the streets ----
  const land = flat(GROUND.day);
  const ground = box(400, 1, 400, land, 0, -1, 0);
  ground.castShadow = false;
  const road = flat('#4d5866');
  const kerb = flat('#c9cfd2');
  const paint = flat('#e9dcae');
  const span = 2 * REACH + 2.4;
  for (const at of LINES) {
    for (const [w, d, x, z] of [[span, 1, 0, at], [1, span, at, 0]]) {
      const long = w > d;
      box(long ? w : 2.9, 0.06, long ? 2.9 : d, kerb, x, 0, z).castShadow = false;
      box(long ? w : 2.1, 0.08, long ? 2.1 : d, road, x, 0, z).castShadow = false;
    }
  }
  const dashes = [];
  for (const at of LINES) for (let i = -REACH + 2.5; i < REACH; i += 2.5) if (Math.abs(i % 10) > 1.3) dashes.push([i, at, 0], [at, i, 1]);
  const dash = new THREE.InstancedMesh(new THREE.BoxGeometry(0.8, 0.02, 0.09), paint, dashes.length);
  const put = new THREE.Object3D();
  dashes.forEach(([x, z, turn], i) => {
    put.position.set(x, 0.1, z);
    put.rotation.set(0, turn * Math.PI / 2, 0);
    put.updateMatrix();
    dash.setMatrixAt(i, put.matrix);
  });
  put.rotation.set(0, 0, 0);
  scene.add(dash);

  // ---- houses, one instanced mesh for each part of them ----
  const white = flat('#ffffff');
  // Walls and roofs carry their own dirt: how much (x), and how far along the house it has been washed off (y).
  const dirty = flat('#ffffff');
  dirty.onBeforeCompile = (shader) => {
    shader.vertexShader = 'attribute vec2 dirt; varying vec2 vDirt; varying vec3 vSpot; varying float vAlong;\n' + shader.vertexShader.replace(
      '#include <begin_vertex>',
      '#include <begin_vertex>\n vDirt = dirt; vAlong = position.x + 0.5; vSpot = (instanceMatrix * vec4(position, 1.0)).xyz;',
    );
    shader.fragmentShader = 'varying vec2 vDirt; varying vec3 vSpot; varying float vAlong;\n' + shader.fragmentShader.replace(
      '#include <color_fragment>',
      `#include <color_fragment>
      float streak = 0.5 + 0.5 * sin(vSpot.x * 5.3 + sin(vSpot.z * 4.1) * 1.7 + sin(vSpot.y * 2.3));
      float blotch = 0.5 + 0.5 * sin(vSpot.x * 2.1 - vSpot.y * 3.7 + vSpot.z * 2.9);
      float muck = vDirt.x * (0.5 + 0.3 * streak + 0.2 * blotch) * smoothstep(vDirt.y - 0.04, vDirt.y + 0.04, vAlong + 0.04);
      diffuseColor.rgb = mix(diffuseColor.rgb, diffuseColor.rgb * vec3(0.36, 0.33, 0.2), muck);`,
    );
  };
  const parts = (geometry, count, material = dirty) => {
    if (material === dirty) geometry.setAttribute('dirt', new THREE.InstancedBufferAttribute(new Float32Array(count * 2), 2));
    const mesh = new THREE.InstancedMesh(geometry, material, count);
    mesh.castShadow = mesh.receiveShadow = true;
    scene.add(mesh);
    return mesh;
  };
  // A roof with its ridge running along x.
  const gable = new THREE.CylinderGeometry(1, 1, 1, 3, 1).toNonIndexed().rotateZ(Math.PI / 2).rotateX(-Math.PI / 2);
  gable.computeBoundingBox();
  const g = gable.boundingBox;
  gable.translate(0, -g.min.y, -(g.max.z + g.min.z) / 2).scale(1, 1 / (g.max.y - g.min.y), 1 / (g.max.z - g.min.z));
  gable.computeVertexNormals();
  const walls = parts(new THREE.BoxGeometry(1, 1, 1).translate(0, 0.5, 0), PLACES.length);
  const roofs = parts(gable, TOWN.houses.length);
  const tops = parts(new THREE.BoxGeometry(1, 1, 1).translate(0, 0.5, 0), TOWN.buildings.length);
  const doors = parts(new THREE.BoxGeometry(0.42, 0.8, 0.1).translate(0, 0.4, 0), PLACES.length, white);
  const panes = [];
  const WALLS = ['#f4ead7', '#e7d8c6', '#dfe6e4', '#f2dccb', '#d9dfea'];
  const colour = new THREE.Color();
  const stand = (mesh, i, x, y, z, sx, sy, sz) => {
    put.position.set(x, y, z);
    put.scale.set(sx, sy, sz);
    put.updateMatrix();
    mesh.setMatrixAt(i, put.matrix);
  };
  PLACES.forEach((p, i) => {
    const w = p.tall ? 6.2 : 2.7 + (i % 3) * 0.2;
    const h = p.tall ? 4.4 + (i % 2) * 1.5 : 1.5;
    const d = p.tall ? 2.9 : 2.3;
    p.height = p.tall ? h + 0.3 : h + 1.3;
    stand(walls, i, p.x, 0, p.z, w, h, d);
    walls.setColorAt(i, colour.set(WALLS[i % WALLS.length]));
    const front = p.z + p.facing * (d / 2);
    stand(doors, i, p.x, 0, front, 1, 1, 1);
    doors.setColorAt(i, colour.set('#4b5a6e'));
    if (p.tall) {
      const k = i - TOWN.houses.length;
      stand(tops, k, p.x, h, p.z, w + 0.4, 0.35, d + 0.4);
      for (let y = 1.1; y < h - 0.6; y += 1.15) for (const x of [-2.3, -1.15, 1.15, 2.3]) panes.push([p.x + x, y, front]);
    } else {
      stand(roofs, i, p.x, h, p.z, w + 0.4, 1.2, d + 0.6);
      for (const x of [-0.85, 0.85]) panes.push([p.x + x, 0.65, front]);
    }
  });
  const glass = new THREE.InstancedMesh(new THREE.BoxGeometry(0.5, 0.5, 0.08), flat('#6f93ad'), panes.length);
  panes.forEach(([x, y, z], i) => stand(glass, i, x, y + 0.2, z, 1, 1, 1));
  scene.add(glass);
  put.scale.set(1, 1, 1);

  // ---- trees, the parks and the yard ----
  const trees = [];
  let seed = 11;
  const any = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  for (const p of TOWN.parks) for (let i = 0; i < 11; i++) trees.push([p.x + (any() - 0.5) * 6.6, p.z + (any() - 0.5) * 6.6, 0.9 + any() * 0.5]);
  for (const p of TOWN.houses) if (any() < 0.5) trees.push([p.x + 2 * Math.sign(any() - 0.5), p.z - p.facing * 1.6, 0.5 + any() * 0.3]);
  for (let i = 0; i < 90; i++) {
    const turn = any() * Math.PI * 2;
    const out = REACH + 5 + any() * 16;
    const k = out / Math.max(Math.abs(Math.cos(turn)), Math.abs(Math.sin(turn)));
    trees.push([Math.cos(turn) * k, Math.sin(turn) * k, 0.9 + any() * 0.8]);
  }
  const leaves = new THREE.InstancedMesh(new THREE.IcosahedronGeometry(1, 1).translate(0, 1.9, 0), flat('#4f9a62'), trees.length);
  const trunks = new THREE.InstancedMesh(new THREE.CylinderGeometry(0.14, 0.2, 1.2, 6).translate(0, 0.6, 0), flat('#7b5b43'), trees.length);
  leaves.castShadow = true;
  trees.forEach(([x, z, k], i) => {
    stand(leaves, i, x, 0, z, k, k, k);
    stand(trunks, i, x, 0, z, k, k, k);
  });
  put.scale.set(1, 1, 1);
  scene.add(leaves, trunks);

  const sign = document.createElement('canvas');
  sign.width = 512;
  sign.height = 96;
  const ink = sign.getContext('2d');
  ink.fillStyle = '#10304a';
  ink.fillRect(0, 0, 512, 96);
  ink.fillStyle = '#62ebcb';
  ink.font = '900 62px system-ui, sans-serif';
  ink.textAlign = 'center';
  ink.textBaseline = 'middle';
  ink.fillText('KRAKEN', 256, 52);
  const signFace = new THREE.CanvasTexture(sign);
  signFace.colorSpace = THREE.SRGBColorSpace;
  box(8.4, 0.12, 7.2, '#98a3ab', YARD.x, 0, YARD.z).castShadow = false;
  box(7.4, 2.7, 3.6, '#e8eff0', YARD.x, 0, YARD.z - 1.5);
  box(7.8, 0.4, 4, '#1b4a67', YARD.x, 2.7, YARD.z - 1.5);
  for (const x of [-2.4, 0, 2.4]) box(1.8, 1.7, 0.1, '#3c6580', YARD.x + x, 0.1, YARD.z + 0.32);
  const board = new THREE.Mesh(new THREE.PlaneGeometry(5.6, 1.05), new THREE.MeshBasicMaterial({ map: signFace }));
  board.position.set(YARD.x, 3.75, YARD.z + 0.5);
  board.rotation.x = -0.25;
  scene.add(board);

  // ---- trucks ----
  const BODY = { ours: '#f7f4e6', rival: '#d6483f', car: '#6f8fb5' };
  const ghost = new THREE.MeshBasicMaterial({ color: '#12b795', depthFunc: BEHIND, depthWrite: false });
  function makeTruck(kind) {
    const truck = new THREE.Group();
    const inside = new THREE.Group();
    truck.add(inside);
    if (kind === 'car') {
      box(1.5, 0.42, 0.8, BODY.car, 0, 0.18, 0, inside);
      box(0.8, 0.36, 0.7, '#dfe8ee', -0.08, 0.6, 0, inside);
    } else {
      box(1.65, 1.15, 0.95, BODY[kind], -0.35, 0.25, 0, inside);
      truck.cab = box(0.75, 0.78, 0.92, kind === 'ours' ? CABS[0] : '#8f2a25', 0.86, 0.25, 0, inside);
      box(0.1, 0.36, 0.8, '#24384a', 1.2, 0.62, 0, inside);
      if (kind === 'ours') box(1.67, 0.24, 0.97, '#1b4a67', -0.35, 0.55, 0, inside);
    }
    const reach = kind === 'car' ? 0.46 : 0.72;
    for (const x of [-reach, reach]) for (const z of [-0.45, 0.45]) {
      const wheel = new THREE.Mesh(new THREE.CylinderGeometry(0.22, 0.22, 0.16, 12).rotateX(Math.PI / 2), flat('#20262d'));
      wheel.position.set(x, 0.22, z);
      inside.add(wheel);
    }
    if (kind === 'ours') {
      // Behind a house the truck shows as a flat shape: drawn after the town, and before the truck itself.
      const shape = inside.clone();
      shape.traverse((part) => { if (part.isMesh) Object.assign(part, { material: ghost, renderOrder: 1, castShadow: false, receiveShadow: false }); });
      inside.traverse((part) => { part.renderOrder = 2; });
      truck.add(shape);
    }
    scene.add(truck);
    return truck;
  }
  const fleet = [];
  const parked = (i) => ({ x: YARD.x - 2.8 + (i % 5) * 1.4, z: YARD.z + 2.2 });
  function setFleet(count) {
    while (fleet.length < count) {
      const truck = makeTruck('ours');
      truck.scale.setScalar(1.5);
      fleet.push(truck);
      park(truck, fleet.length - 1);
    }
    while (fleet.length > count) scene.remove(fleet.pop());
  }
  function park(truck, i) {
    const p = parked(i);
    truck.position.set(p.x, 0.12, p.z);
    truck.rotation.y = -Math.PI / 2;
  }

  let calls = []; // the houses the rival has taken
  // The rest of the town's traffic, and the rival's red vans when it is about.
  const others = ['car', 'car', 'car', 'rival', 'rival'].map((kind, i) => {
    const truck = makeTruck(kind);
    const doorsOf = TOWN.houses.map((h) => h.door);
    const trip = { truck, kind, way: null, gone: 0, at: doorsOf[i * 13], next: i * 29 + 5 };
    trip.go = () => {
      // The rival's vans mostly call at the houses it took from you.
      trip.next += 37;
      const to = kind === 'rival' && calls.length && trip.next % 3 ? PLACES[calls[trip.next % calls.length]].door : doorsOf[trip.next % doorsOf.length];
      trip.way = route(trip.at, to);
      trip.long = lengthOf(trip.way);
      trip.at = to;
      trip.gone = 0;
    };
    trip.go();
    return trip;
  });

  /** Puts a truck `gone` metres along a way, on the right-hand side of the street. */
  function place(truck, way, gone) {
    for (let i = 1; i < way.length; i++) {
      const a = way[i - 1];
      const b = way[i];
      const long = Math.abs(b.x - a.x) + Math.abs(b.z - a.z);
      if (gone > long && i < way.length - 1) {
        gone -= long;
        continue;
      }
      const k = long ? Math.min(1, gone / long) : 1;
      const dx = Math.sign(b.x - a.x);
      const dz = Math.sign(b.z - a.z);
      truck.position.set(a.x + (b.x - a.x) * k - dz * LANE, 0.08, a.z + (b.z - a.z) * k + dx * LANE);
      if (dx || dz) {
        const want = Math.atan2(-dz, dx);
        let turn = want - truck.rotation.y;
        turn = Math.atan2(Math.sin(turn), Math.cos(turn));
        truck.rotation.y += turn * 0.35;
      }
      return;
    }
  }

  // ---- rain and snow ----
  const drops = 420;
  const fall = new Float32Array(drops * 3).map(() => Math.random());
  const weather = new THREE.Points(
    new THREE.BufferGeometry().setAttribute('position', new THREE.BufferAttribute(new Float32Array(drops * 3), 3)),
    new THREE.PointsMaterial({ color: '#ffffff', size: 3, sizeAttenuation: false, transparent: true, opacity: 0.85 }),
  );
  weather.frustumCulled = false;
  weather.visible = false;
  scene.add(weather);
  let kind = 'day';

  // ---- who lives where ----
  const ring = new THREE.InstancedMesh(new THREE.RingGeometry(0.5, 0.72, 24).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ color: '#ffffff' }), PLACES.length);
  ring.count = 0;
  ring.frustumCulled = false;
  scene.add(ring);
  const roofOf = new Map();
  const pops = new Map();
  let dueAt = [];

  function paintRoof(i, tone) {
    const tall = i >= TOWN.houses.length;
    const mesh = tall ? tops : roofs;
    mesh.setColorAt(tall ? i - TOWN.houses.length : i, colour.set(tone));
    mesh.instanceColor.needsUpdate = true;
    roofOf.set(i, tone);
  }
  function soil(i, amount, washed = 0) {
    const tall = i >= TOWN.houses.length;
    // Roofs take less of it, so that their colour still shows whose customer it is.
    for (const [mesh, at, share] of [[walls, i, 1], tall ? [tops, i - TOWN.houses.length, 0.45] : [roofs, i, 0.45]]) {
      const attribute = mesh.geometry.attributes.dirt;
      attribute.setXY(at, amount * share, washed);
      attribute.needsUpdate = true;
    }
  }
  PLACES.forEach((_, i) => paintRoof(i, PLAIN_ROOF));
  const whereIs = (visit) => placeOf(visit.home, visit.from === 2);

  /** Shows the town as it stands between weeks. */
  function show(s, now) {
    const homes = new Map(s.due.map((d) => [whereIs(d), COLOURS[d.from]]));
    for (const visit of s.rivals) homes.set(whereIs(visit), RIVAL_ROOF);
    calls = s.rivals.map(whereIs);
    const visits = new Map(s.due.map((d) => [whereIs(d), d.week - s.week]));
    for (let i = 0; i < PLACES.length; i++) {
      const tone = homes.get(i) ?? PLAIN_ROOF;
      if (roofOf.get(i) !== tone) paintRoof(i, tone);
      soil(i, grime(visits.get(i) ?? null));
    }
    dueAt = s.due.filter((d) => d.week === s.week).map(whereIs);
    ring.count = dueAt.length;
    setFleet(s.trucks);
    // A truck with nobody to drive it is grey.
    fleet.forEach((truck, i) => truck.cab.material.color.set(s.crew[i] ? CABS[i] : '#7c8794'));
    kind = now.winter ? 'winter' : now.rain ? 'rain' : 'day';
    scene.background.set(SKIES[kind]);
    land.color.set(GROUND[kind]);
    leaves.material.color.set(kind === 'winter' ? '#b9cdc9' : '#4f9a62');
    weather.visible = kind !== 'day';
    sun.intensity = kind === 'rain' ? 1.1 : kind === 'winter' ? 1.9 : 2.4;
    for (const trip of others) if (trip.kind === 'rival') trip.truck.visible = now.rival;
  }

  // ---- water ----
  const DROPS = 360;
  const spray = Array.from({ length: DROPS }, () => ({ born: -9, from: new THREE.Vector3(), to: new THREE.Vector3() }));
  const water = new THREE.Points(
    new THREE.BufferGeometry().setAttribute('position', new THREE.BufferAttribute(new Float32Array(DROPS * 3), 3)),
    new THREE.PointsMaterial({ color: '#dff6ff', size: 2, sizeAttenuation: false, transparent: true, opacity: 0.7, depthTest: false }),
  );
  water.frustumCulled = false;
  water.renderOrder = 3;
  scene.add(water);
  const FLIGHT = 0.22;
  let nextDrop = 0;
  /** Sends water from a truck to the edge of what it has washed so far. */
  function squirt(truck, p, washed) {
    const wide = p.tall ? 6.2 : 2.8;
    for (let n = 0; n < 4; n++) {
      const drop = spray[nextDrop++ % DROPS];
      drop.born = time + n * 0.004;
      drop.from.copy(truck.position).setY(1.5);
      drop.to.set(p.x + (washed - 0.5) * wide + (Math.random() - 0.5) * 1.1, 0.2 + Math.random() * (p.tall ? p.height : 2.2), p.z + p.facing * 1.25);
    }
  }
  function stepWater() {
    const at = water.geometry.attributes.position;
    spray.forEach((drop, i) => {
      const k = (time - drop.born) / FLIGHT;
      // Past the wall a drop runs down it for a moment; then it waits out of sight.
      if (k < 0 || k > 1.6) at.setXYZ(i, 0, -500, 0);
      else if (k < 1) at.setXYZ(i, drop.from.x + (drop.to.x - drop.from.x) * k, drop.from.y + (drop.to.y - drop.from.y) * k + Math.sin(k * Math.PI) * 0.5, drop.from.z + (drop.to.z - drop.from.z) * k);
      else at.setXYZ(i, drop.to.x, Math.max(0.1, drop.to.y - (k - 1) * 0.8), drop.to.z);
    });
    at.needsUpdate = true;
  }

  // ---- a week's work ----
  const bubbles = Array.from({ length: 14 }, () => {
    const el = document.createElement('span');
    el.className = 'bubble';
    el.hidden = true;
    labels.append(el);
    return { el, until: 0, at: new THREE.Vector3() };
  });
  let nextBubble = 0;
  function say(i, text, tone) {
    const bubble = bubbles[nextBubble++ % bubbles.length];
    const p = PLACES[i];
    bubble.at.set(p.x, p.height + 0.6, p.z);
    bubble.from = time;
    bubble.until = time + 1.1;
    bubble.el.textContent = text;
    bubble.el.dataset.tone = tone;
    bubble.el.hidden = false;
  }

  // A dilemma waits over the house it is about, or over the yard when it is about your own people.
  let pins = [];
  const overYard = new THREE.Vector3(YARD.x, 5, YARD.z);
  function showPins(list) {
    for (const pin of pins) pin.el.remove();
    pins = list.map((d, n) => {
      const el = document.createElement('button');
      el.className = 'pin';
      el.textContent = '!';
      el.dataset.act = 'dilemma';
      el.dataset.key = n;
      labels.append(el);
      const p = d.home === undefined ? null : PLACES[whereIs(d)];
      return { el, at: p ? new THREE.Vector3(p.x, p.height + 0.4, p.z) : overYard };
    });
  }
  /** Brings a dilemma's place to the middle of the view. */
  function goTo(d) {
    const p = d.home === undefined ? YARD : PLACES[whereIs(d)];
    // A little below the middle: the cash and the week cover the top of a phone's view.
    glide = new THREE.Vector3(p.x - look.x - 5, 0, p.z - look.z - 5);
  }

  let week = null;
  /** Drives the week. Tells of each job as it is done; resolves when the trucks are home. */
  function playWeek(result, tell = {}) {
    return new Promise((done) => {
      const shares = rounds(result.jobs.map((job) => PLACES[whereIs(job)]), result.rooms, result.planned);
      const runs = shares.map((stops) => {
        const legs = [];
        let at = YARD.door;
        let gone = 0;
        for (const { place: to, job } of stops) {
          const way = route(at, to.door);
          legs.push({ way, from: gone, long: lengthOf(way), job });
          gone += lengthOf(way) + WASH;
          at = to.door;
        }
        const home = route(at, YARD.door);
        legs.push({ way: home, from: gone, long: lengthOf(home), job: -1 });
        return { legs, total: gone + lengthOf(home), done: 0 };
      });
      const empty = result.jobs.length === 0;
      week = { runs, result, tell, washing: 0, done, t: 0, seconds: empty ? 1.2 : calm ? 1.5 : WEEK_SECONDS, gone: [...result.left], lost: [...result.missed] };
      ring.count = 0;
      glide = new THREE.Vector3(); // back to the yard, and off with the trucks
    });
  }
  function finishJob(n) {
    const job = week.result.jobs[n];
    const i = whereIs(job);
    paintRoof(i, COLOURS[job.from]);
    pops.set(i, time);
    say(i, '+$' + job.price, job.again ? 'again' : 'won');
    soil(i, 0);
    week.tell.job?.(job);
  }
  function stepWeek(dt) {
    week.t = Math.min(1, week.t + dt / week.seconds);
    const k = week.t;
    let washing = 0;
    week.runs.forEach((run, i) => {
      const gone = k * run.total;
      while (run.done < run.legs.length - 1 && gone >= run.legs[run.done].from + run.legs[run.done].long + WASH) finishJob(run.legs[run.done++].job);
      const leg = run.legs.findLast((l) => gone >= l.from) ?? run.legs[0];
      place(fleet[i], leg.way, gone - leg.from);
      const washed = (gone - leg.from - leg.long) / WASH;
      if (leg.job < 0 || washed <= 0) return;
      washing++;
      const job = week.result.jobs[leg.job];
      const at = whereIs(job);
      soil(at, grime(job.again ? 0 : null), washed);
      if (!calm) squirt(fleet[i], PLACES[at], washed);
    });
    if (washing !== week.washing) week.tell.washing?.(week.washing = washing);
    const due = (list) => Math.ceil(list.length * Math.min(1, dt / week.seconds / Math.max(0.001, 1 - k + 0.15)));
    for (let n = due(week.gone); n > 0 && week.gone.length; n--) {
      const gone = week.gone.pop();
      const i = whereIs(gone);
      paintRoof(i, gone.rival ? RIVAL_ROOF : PLAIN_ROOF);
      soil(i, grime(null));
      say(i, gone.rival ? 'Went to the rival' : 'Left', gone.rival ? 'lost' : 'left');
      week.tell.left?.();
    }
    for (let n = due(week.lost); n > 0 && week.lost.length; n--) {
      say(whereIs(week.lost.pop()), 'No room', 'lost');
      week.tell.missed?.();
    }
    if (k >= 1) {
      const { done } = week;
      fleet.forEach(park);
      week.tell.washing?.(0);
      week = null;
      done();
    }
  }

  // ---- the view ----
  let wide = 0;
  let high = 0;
  const held = new THREE.Vector3();
  let zoom = 1;
  let glide = null;
  function fit() {
    const w = canvas.clientWidth;
    const h = canvas.clientHeight;
    if (!w || !h) return;
    if (w !== wide || h !== high) renderer.setSize(wide = w, high = h, false);
    // Enough of the town to read on a phone; on a wide screen, all of it.
    const across = Math.max(40, Math.min(92, w / 9)) / zoom;
    const tall = across * (h / w);
    Object.assign(camera, { left: -across / 2, right: across / 2, top: tall / 2, bottom: -tall / 2 });
    camera.updateProjectionMatrix();
  }
  /** Moves the view by a drag, in pixels. */
  function drag(dx, dy) {
    glide = null;
    if (week && !week.held) {
      week.held = true;
      held.add(follow);
      follow.set(0, 0, 0);
    }
    const k = (camera.right - camera.left) / wide;
    held.x = Math.max(-26, Math.min(26, held.x - (dx * 0.707 + dy * 1.15) * k));
    held.z = Math.max(-26, Math.min(26, held.z + (dx * 0.707 - dy * 1.15) * k));
  }
  const spot = new THREE.Vector3();
  const follow = new THREE.Vector3();
  const want = new THREE.Vector3();
  let time = 0;
  let last = 0;
  let stopped = false;
  function frame(ms) {
    if (stopped) return;
    requestAnimationFrame(frame);
    const dt = Math.min(0.05, (ms - last) / 1000 || 0);
    last = ms;
    if (document.hidden) return;
    time += dt;
    fit();
    // Where the whole town does not fit, the view rides along with the first truck until the player drags it.
    if (glide) {
      held.lerp(glide, calm ? 1 : 1 - Math.exp(-dt * 4));
      if (held.distanceTo(glide) < 0.05) glide = null;
    }
    want.set(0, 0, 0);
    if (week && !calm && !week.held && week.runs.length && camera.right - camera.left < 70) want.copy(fleet[0].position).sub(look).sub(held).setY(0);
    follow.lerp(want, 1 - Math.exp(-dt * 2.5));
    spot.copy(look).add(held).add(follow);
    camera.position.set(spot.x + 60, 84, spot.z + 60);
    camera.lookAt(spot);
    if (week) stepWeek(dt);
    for (const trip of others) {
      if (!trip.truck.visible) continue;
      trip.gone += dt * (trip.kind === 'car' ? 4.2 : 5.5);
      if (trip.gone >= trip.long) trip.go();
      place(trip.truck, trip.way, trip.gone);
    }
    // Whoever is due back this week has a ring at the door.
    dueAt.forEach((i, n) => {
      const p = PLACES[i];
      const k = 1 + 0.25 * Math.sin(time * 3 + n);
      stand(ring, n, p.door.x, 0.16, p.door.z - p.facing * 1.9, k, 1, k);
    });
    ring.instanceMatrix.needsUpdate = true;
    // A house hops when its job is done.
    for (const [i, since] of pops) {
      const age = time - since;
      const hop = age < 0.5 ? Math.sin(age / 0.5 * Math.PI) * 0.5 : 0;
      const p = PLACES[i];
      if (p.tall) stand(tops, i - TOWN.houses.length, p.x, p.height - 0.3 + hop, p.z, 6.6, 0.35, 3.3);
      else stand(roofs, i, p.x, 1.5 + hop, p.z, 3.1 + (i % 3) * 0.2, 1.2, 2.9);
      (p.tall ? tops : roofs).instanceMatrix.needsUpdate = true;
      if (!hop) pops.delete(i);
    }
    put.scale.set(1, 1, 1);
    stepWater();
    if (weather.visible) {
      const at = weather.geometry.attributes.position;
      const speed = kind === 'rain' ? 1.7 : 0.16;
      for (let i = 0; i < drops; i++) {
        fall[i * 3 + 1] = (fall[i * 3 + 1] + 1 - dt * speed * (0.7 + (i % 5) * 0.12)) % 1;
        const sway = kind === 'winter' ? Math.sin(time + i) * 0.8 : 0;
        at.setXYZ(i, spot.x + (fall[i * 3] - 0.5) * 90 + sway, fall[i * 3 + 1] * 34, spot.z + (fall[i * 3 + 2] - 0.5) * 90);
      }
      at.needsUpdate = true;
      weather.material.size = kind === 'rain' ? 2 : 4;
    }
    renderer.render(scene, camera);
    for (const pin of pins) {
      spot.copy(pin.at).project(camera);
      pin.el.style.transform = `translate(${((spot.x + 1) / 2 * wide).toFixed(1)}px, ${((1 - spot.y) / 2 * high - Math.abs(Math.sin(time * 2.5)) * (calm ? 0 : 6)).toFixed(1)}px) translate(-50%, -100%)`;
    }
    for (const bubble of bubbles) {
      if (bubble.el.hidden) continue;
      const age = (time - bubble.from) / 1.1;
      if (time > bubble.until) {
        bubble.el.hidden = true;
        continue;
      }
      spot.copy(bubble.at).project(camera);
      bubble.el.style.transform = `translate(${((spot.x + 1) / 2 * wide).toFixed(1)}px, ${((1 - spot.y) / 2 * high - age * 22).toFixed(1)}px) translate(-50%, -100%)`;
      bubble.el.style.opacity = String(Math.min(1, (1 - age) * 3));
    }
  }
  requestAnimationFrame(frame);

  return {
    show, playWeek, drag, showPins, goTo,
    /** Ends the week's drive now. */
    hurry() { if (week) week.seconds = Math.min(week.seconds, 0.6); },
    zoomBy(k) { zoom = Math.max(0.7, Math.min(2.4, zoom * k)); },
    get busy() { return week !== null; },
    stop() { stopped = true; renderer.dispose(); },
  };
}
