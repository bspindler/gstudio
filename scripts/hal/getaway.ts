// Getaway in Hal's checks: the native Godot game's tests, score, pictures and key presses, run by the pinned Godot
// (games/getaway/tools/godot.sh) without opening a window. check-entry.ts calls these inside Hal's sandbox, so:
//   - nothing is written to the tree being checked. Each check works in a throwaway copy of games/getaway in its own
//     private temp dir, with a throwaway home folder, so the player's save and settings are never read or written;
//   - there is no network. Godot and the downloaded art must already be on this Mac: the art and its imported form are
//     cloned from the main checkout (games/getaway/assets_cache and .godot, both git-ignored), which no check can write.
//     Without them the game's plain stand-ins are drawn and the tests that need them are pending.
import { execFile, spawn } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { cpSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { homedir, tmpdir } from 'node:os';
import { basename, dirname, join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';
import type { GetawayEscape, GetawayRun } from '@studio/core/hal';
import type { ControlCheck } from './controls.js';
import type { ScreensResult } from './screens.js';

const GAME = 'getaway';
/** Godots at once: enough to finish in about a minute, leaving a few cores for whoever is at the Mac. */
const PARALLEL = 8;
const GODOT_TIMEOUT_MS = 6 * 60_000;
/**
 * A test script with this line runs in real time (tools/test.sh reads it too). The rest run at --fixed-fps 60, where
 * game time goes as fast as the Mac can step it; these wait for the walking map, which is baked in real time.
 */
const REAL_TIME = /^# test\.sh: real time/m;
/** The slowest scripts, started first so the pool ends evenly. */
const SLOW_FIRST = ['test_traffic.gd', 'test_fast_driving.gd', 'test_enemy_ai.gd', 'test_enemy_hunt.gd', 'test_car_physics.gd', 'test_game.gd', 'test_game_running.gd'];
const ROUTES = ['tunnel', 'garage', 'alley', 'traffic'] as const;
/** Each route's 8 seeds, half with a cold district and half a hot one, in two halves of 4. */
const ESCAPE_HALVES = [0, 4] as const, ESCAPE_RUNS = 4;

type Out = { code: number | null; text: string };
type Project = { dir: string; art: boolean; godot: (args: string[], env?: NodeJS.ProcessEnv) => Promise<Out> };

/** The checkout that holds .data/hal, for a tree under it (a candidate, a snapshot, Hal's main worktree); else the tree itself. */
export function checkoutOf(tree: string): string {
  const i = tree.indexOf(join('/', '.data', 'hal') + '/');
  return i > 0 ? tree.slice(0, i) : tree;
}

/** Runs `jobs` with at most `n` at once, results in order. */
export async function pool<T>(n: number, jobs: Array<() => Promise<T>>): Promise<T[]> {
  const out = new Array<T>(jobs.length);
  let next = 0;
  await Promise.all(Array.from({ length: Math.min(n, jobs.length) }, async () => { while (next < jobs.length) { const i = next++; out[i] = await jobs[i]!(); } }));
  return out;
}

async function openProject(tree: string): Promise<Project> {
  const from = join(tree, 'games', GAME);
  const root = mkdtempSync(join(tmpdir(), 'getaway-'));
  const dir = join(root, 'project');
  const own = new Set(['.godot', 'assets_cache', 'build', '.tools']);
  cpSync(from, dir, { recursive: true, filter: (p) => !own.has(relative(from, p)) });
  const main = join(checkoutOf(tree), 'games', GAME);
  // Copy-on-write clones: instant, and the main checkout's files cannot be changed through them.
  for (const d of ['assets_cache', '.godot']) if (existsSync(join(main, d))) await promisify(execFile)('/bin/cp', ['-Rcp', join(main, d), join(dir, d)]);
  cpSync(fileURLToPath(new URL('./getaway/judge.gd', import.meta.url)), join(dir, 'hal_judge.gd'));
  // macOS apps find their home through CFFIXED_USER_HOME; godot.sh finds the pinned engine through GODOT_CACHE_DIR.
  const env = { ...process.env, GODOT_CACHE_DIR: process.env.GODOT_CACHE_DIR ?? join(homedir(), '.cache', 'getaway-godot') };
  const godot = (args: string[], extra: NodeJS.ProcessEnv = {}) => new Promise<Out>((done) => {
    // A home of its own for each run: Godots side by side trip over each other's log files in a shared one.
    const home = mkdtempSync(join(root, 'home-'));
    const child = spawn('/bin/bash', [join(dir, 'tools', 'godot.sh'), '--path', dir, ...args], { cwd: dir, env: { ...env, HOME: home, CFFIXED_USER_HOME: home, ...extra }, stdio: ['ignore', 'pipe', 'pipe'] });
    let text = '';
    const add = (d: Buffer) => { text = (text + d.toString('utf8')).slice(-4 * 1024 * 1024); };
    child.stdout.on('data', add); child.stderr.on('data', add);
    const timer = setTimeout(() => { text += '\ntimed out'; child.kill('SIGKILL'); }, GODOT_TIMEOUT_MS);
    child.on('error', (e) => { clearTimeout(timer); done({ code: null, text: `${text}\n${e.message}` }); });
    child.on('close', (code) => { clearTimeout(timer); done({ code, text }); });
  });
  const r = await godot(['--headless', '--import']);
  if (r.code !== 0) throw new Error(`getaway: Godot could not import the project: ${r.text.slice(-1000)}`);
  // Godot reports a script that does not parse and still exits 0.
  const broken = r.text.split('\n').filter((l) => /SCRIPT ERROR|Parse Error/.test(l));
  if (broken.length) throw new Error(`getaway: a script does not parse: ${r.text.slice(r.text.indexOf(broken[0]!)).slice(0, 1000)}`);
  return { dir, art: existsSync(join(dir, 'assets_cache')), godot };
}

async function withProject<T>(tree: string, fn: (p: Project) => Promise<T>): Promise<T> {
  const p = await openProject(tree);
  try { return await fn(p); } finally { rmSync(dirname(p.dir), { recursive: true, force: true }); }
}

/** Every GUT test script under test/, slowest first. */
export function testScripts(project: string): string[] {
  const all = (readdirSync(join(project, 'test'), { recursive: true }) as string[]).filter((f) => /^test_.*\.gd$/.test(basename(f))).sort();
  const rank = (f: string) => { const i = SLOW_FIRST.indexOf(basename(f)); return i < 0 ? SLOW_FIRST.length : i; };
  return all.sort((a, b) => rank(a) - rank(b));
}

/** What one GUT run says: its test count and failures. A script that did not load, or ran nothing, is a failure. */
export function readGut(script: string, r: Out): { total: number; failures: string[] } {
  const name = basename(script, '.gd');
  const total = Number(/^Tests\s+(\d+)/m.exec(r.text)?.[1] ?? 0);
  const failures: string[] = [];
  if (/Parse Error|Ignoring script/.test(r.text)) failures.push(`${name}: the script did not load: ${/.*(?:Parse Error|Ignoring script).*/.exec(r.text)![0].trim().slice(0, 200)}`);
  let test = '';
  const lines = r.text.split('\n');
  for (const [i, line] of lines.entries()) {
    const t = /^\* (test_\w+)/.exec(line);
    if (t) test = t[1]!;
    const f = /^\s*\[Failed\]:\s*(.*)/.exec(line);
    // GUT lists what an "Unexpected Errors:" was on the next line.
    if (f) failures.push(`${name}: ${test}: ${`${f[1]}${/Errors:\s*$/.test(f[1]!) ? ` ${(lines[i + 1] ?? '').trim()}` : ''}`.slice(0, 300)}`);
  }
  if (!failures.length && total === 0) failures.push(`${name}: no tests ran (exit ${r.code}): ${r.text.trim().slice(-300)}`);
  if (!failures.length && r.code !== 0) failures.push(`${name}: exit ${r.code}: ${r.text.trim().slice(-300)}`);
  return { total, failures: [...new Set(failures)] };
}

/**
 * On a busy Mac Godot's physics can run short of job slots for a moment. It waits and carries on, but warns, and GUT
 * fails whichever test was running. True when every failure is that warning: the script then gets one more run, alone.
 */
export const isBusyWarning = (failures: string[]): boolean => failures.length > 0 && failures.every((f) => f.includes('Unexpected Errors') && f.includes('Jolt Physics job system exceeded'));

const gut = (script: string) => ['--headless', '-s', 'addons/gut/gut_cmdln.gd', `-gtest=res://test/${script}`, '-gexit', '-gdisable_colors'];

/**
 * Runs `fn` with Godot held to two worker threads. It starts one for every core otherwise, and eight Godots at once then
 * swamp the Mac and starve each other's physics. Lifted again for pictures and frame times, which run alone.
 */
async function sideBySide<T>(p: Project, fn: () => Promise<T>): Promise<T> {
  const f = join(p.dir, 'override.cfg');
  writeFileSync(f, '[threading]\n\nworker_pool/max_threads=2\n');
  try { return await fn(); } finally { rmSync(f, { force: true }); }
}

async function tests(p: Project): Promise<GetawayRun['tests']> {
  const scripts = testScripts(p.dir);
  const one = async (s: string) => readGut(s, await p.godot([...(REAL_TIME.test(readFileSync(join(p.dir, 'test', s), 'utf8')) ? [] : ['--fixed-fps', '60']), ...gut(s)]));
  const runs = await pool(PARALLEL, scripts.map((s) => () => one(s)));
  for (const [i, s] of scripts.entries()) if (isBusyWarning(runs[i]!.failures)) runs[i] = await one(s);
  return { scripts: scripts.length, total: runs.reduce((n, r) => n + r.total, 0), failures: runs.flatMap((r) => r.failures) };
}

/** Rows of bot_escapes.gd's table. */
export function readEscapes(csv: string): GetawayEscape[] {
  const [head, ...rows] = csv.trim().split('\n').map((l) => l.split(','));
  const col = (row: string[], name: string) => row[head!.indexOf(name)] ?? '';
  return rows.map((r) => ({
    route: col(r, 'route'), seed: Number(col(r, 'seed')), startHeat: Number(col(r, 'start_heat')),
    secondsToLose: col(r, 'seconds_to_lose') === '' ? null : Number(col(r, 'seconds_to_lose')), caught: col(r, 'caught') === 'true',
  }));
}

async function escapes(p: Project): Promise<GetawayEscape[]> {
  const jobs = ESCAPE_HALVES.flatMap((first) => ROUTES.map((route) => async () => {
    const out = join(dirname(p.dir), `escapes-${route}-${first}.csv`);
    const r = await p.godot(['--fixed-fps', '60', ...gut('scenario/bot_escapes.gd')], { ESCAPE_ONLY: route, ESCAPE_RUNS: String(ESCAPE_RUNS), ESCAPE_FIRST: String(first), ESCAPE_OUT: out });
    const rows = existsSync(out) ? readEscapes(readFileSync(out, 'utf8')) : [];
    if (rows.length !== ESCAPE_RUNS) throw new Error(`getaway: ${rows.length} of ${ESCAPE_RUNS} ${route} escapes ran (exit ${r.code}): ${r.text.slice(-600)}`);
    return rows;
  }));
  return (await pool(PARALLEL, jobs)).flat();
}

/** The judge's one answer line, matched on a word only this run knows. */
export function readJudge<T>(text: string, token: string): T {
  const lines = text.split('\n').filter((l) => l.startsWith(`GETAWAY-JUDGE ${token} `));
  if (lines.length !== 1) throw new Error(`getaway: the game gave ${lines.length} answers: ${text.trim().slice(-800)}`);
  return JSON.parse(lines[0]!.slice(`GETAWAY-JUDGE ${token} `.length)) as T;
}
/** Script errors the game printed while the judge ran. */
export const scriptErrors = (text: string): string[] => [...new Set(text.split('\n').filter((l) => /^(?:SCRIPT ERROR|USER ERROR):/.test(l)).map((l) => l.trim().slice(0, 240)))];

type JudgeOptions = { out?: string; fixed?: boolean; headless?: boolean };
/**
 * Draws with the real renderer but opens no window, so a run never takes the screen, the keyboard or the mouse (the game
 * holds the pointer on foot). `--headless` would draw nothing. This is the mode the Godot editor shows a running game in,
 * and macOS only. It crashes without a debugger, so `-d` gives it the built-in one, and `--ignore-error-breaks` keeps that
 * one from stopping at a script error, which is still printed. Godot does not document `--embedded`: try it again
 * whenever GODOT_VERSION changes.
 */
const WINDOWLESS = ['--embedded', '-d', '--ignore-error-breaks'];
export const judgeArgs = (op: string, o: JudgeOptions, token: string, platform: NodeJS.Platform = process.platform): string[] => [
  ...(o.headless ? ['--headless'] : platform === 'darwin' ? WINDOWLESS : []), ...(o.fixed === false ? [] : ['--fixed-fps', '60']),
  '-s', 'hal_judge.gd', '--', `op=${op}`, `out=${o.out ?? ''}`, `token=${token}`,
];

async function judge<T>(p: Project, op: string, o: JudgeOptions = {}): Promise<{ answer: T; errors: string[] }> {
  const token = randomBytes(12).toString('hex');
  const r = await p.godot(judgeArgs(op, o, token));
  return { answer: readJudge<T>(r.text, token), errors: scriptErrors(r.text) };
}

/** Tests, then escapes, then frame times: one after another, so a busy Mac never skews the frame times. */
export const runGetaway = (tree: string): Promise<GetawayRun> => withProject(tree, async (p) => {
  const t = await sideBySide(p, () => tests(p));
  if (t.failures.length) return { tests: t, escapes: ROUTES.map((route) => ({ route, seed: 0, startHeat: 0, secondsToLose: null, caught: false })), frames: { meanMs: 1000, p99Ms: 1000 } };
  const e = await sideBySide(p, () => escapes(p));
  return { tests: t, escapes: e, frames: (await judge<GetawayRun['frames']>(p, 'frames', { fixed: false })).answer };
});

export const getawayTests = (tree: string): Promise<GetawayRun['tests']> => withProject(tree, (p) => sideBySide(p, () => tests(p)));

export const getawayScreens = (tree: string, outDir: string): Promise<ScreensResult> => withProject(tree, async (p) => {
  const dir = join(outDir, GAME);
  rmSync(dir, { recursive: true, force: true });
  mkdirSync(dir, { recursive: true });
  const { answer, errors } = await judge<{ shots: string[] }>(p, 'screens', { out: dir });
  return {
    game: GAME, shots: answer.shots, errors, reached: answer.shots.length >= 2, blockedRequests: [],
    notes: p.art ? [] : ['the downloaded art is not on this Mac (games/getaway/tools/fetch_assets.sh), so plain stand-ins are shown'],
  };
});

export const getawayControls = (tree: string): Promise<ControlCheck[]> => withProject(tree, async (p) => {
  const { answer, errors } = await judge<{ checks: Array<{ check: string; ok: boolean; detail: string }> }>(p, 'controls', { headless: true });
  return [...answer.checks.map((c) => ({ game: GAME, ...c })), ...(errors.length ? [{ game: GAME, check: 'no script errors', ok: false, detail: errors.join('; ').slice(0, 600) }] : [])];
});

export const getawayShoot = (tree: string, outPath: string): Promise<void> => withProject(tree, async (p) => {
  mkdirSync(dirname(outPath), { recursive: true });
  const { answer } = await judge<{ ok: boolean }>(p, 'shoot', { out: outPath });
  if (!answer.ok) throw new Error('getaway: the picture could not be written');
});
