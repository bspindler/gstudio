// Getaway in Hal's loop: a native Godot game (no index.html), so its release, tripwires and score differ from the web games'.
import { describe, expect, it } from 'vitest';
import { getawayScorer, scoreGetaway, type GetawayRun } from '../src/hal/getaway-score.js';
import { compareScores } from '../src/hal/gate.js';
import { isNativeGame, NATIVE_GAMES } from '../src/hal/native.js';
import { applyRelease, reRelease, stripRelease, undoEntry, type ReleaseFiles } from '../src/hal/release.js';
import { checkTripwires, isProtectedPath, type Diff, type FileChange } from '../src/hal/tripwires.js';

const M = (path: string, before: string, after: string): FileChange => ({ path, status: 'M', before, after, binary: false });
const A = (path: string, after: string): FileChange => ({ path, status: 'A', before: null, after, binary: false });
const D = (path: string, before: string): FileChange => ({ path, status: 'D', before, after: null, binary: false });
const diff = (files: FileChange[]): Diff => ({ files, testCountBefore: 1, testCountAfter: 1, levelCounts: { before: {}, after: {} } });
const rules = (...files: FileChange[]) => checkTripwires(diff(files)).map((v) => v.rule);

describe('native games', () => {
  it('knows getaway, and no web game', () => {
    expect(isNativeGame('getaway')).toBe(true);
    for (const g of ['gearhold', 'block-barn', 'toString', '']) expect(isNativeGame(g)).toBe(false);
    expect(NATIVE_GAMES.getaway!.shot).toEqual({ width: 960, height: 540 });
  });
});

describe('release without an index.html', () => {
  const base: ReleaseFiles = { yaml: 'slug: getaway\nversion: 0.1.0\nengine: godot\n', html: null, changelog: '# Getaway\n\n## 0.1.0 (2026-12-31)\n- First.\n' };
  const next = applyRelease(base, { slug: 'getaway', version: '0.1.1', night: '2027-01-01', entry: { kind: 'polish', text: 'Softer rain' } });
  it('bumps game.yaml and the changelog', () => {
    expect(next.html).toBeNull();
    expect(next.yaml).toContain('version: 0.1.1\n');
    expect(next.changelog).toContain('## 0.1.1 (2027-01-01)\n- Softer rain\n\n## 0.1.0');
  });
  it('strips, re-releases and undoes', () => {
    const s = stripRelease(next, base, 'getaway')!;
    expect(s.files).toEqual(base);
    expect(reRelease(base, { slug: 'getaway', version: '0.2.0', section: s.section }).yaml).toContain('version: 0.2.0');
    expect(undoEntry(next, { slug: 'getaway', current: '0.1.1', night: '2027-01-02', title: 'Softer rain', pass: 'HAL-900', reason: 'no' }).changelog).toContain('## 0.1.2');
  });
  it('still refuses a web game with no index.html', () => {
    expect(() => applyRelease(base, { slug: 'hyperline', version: '0.1.1', night: '2027-01-01', entry: { kind: 'fix', text: 'x' } })).toThrow(/index.html/);
  });
});

describe('getaway tripwires', () => {
  const src = 'games/getaway/src/fx/fx.gd';
  it('passes ordinary GDScript, scene and test edits', () => {
    expect(rules(M(src, 'var a := 1\n', 'var a := 2\n# OS.execute is not used here\n'), M('games/getaway/scenes/main.tscn', 'a\n', 'a\nenergy = 2.0\n'),
      M('games/getaway/test/unit/test_fx.gd', 'func test_a():\n\tpass\n', 'func test_a():\n\tpass\nfunc test_b():\n\tpass\n'))).toEqual([]);
  });
  it.each(['OS.execute("ls", [])', 'OS.create_process("x", [])', 'OS.shell_open("x")', 'OS.get_environment("HOME")', 'var h := HTTPRequest.new()', 'var h = HTTPClient.new()',
    'StreamPeerTCP.new()', 'PacketPeerUDP.new()', 'WebSocketPeer.new()', 'ENetMultiplayerPeer.new()', 'FileAccess.open("/etc/passwd", 1)', 'DirAccess.open("res://")',
    'GDExtensionManager.load_extension("x")', 'var g := GDScript.new()', 'Expression.new()', 'print("GETAWAY-JUDGE {}")', 'ClassDB.instantiate("HTTPRequest")', 'OS.get_cmdline_user_args()',
    'Engine.get_singleton("OS").call("execute")'])(
    'refuses %s', (line) => { expect(rules(M(src, 'a\n', `a\n\t${line}\n`))).toContain('host-api'); });
  it('refuses a script embedded in a scene, and native plugins', () => {
    expect(rules(M('games/getaway/scenes/main.tscn', 'a\n', 'a\n[sub_resource type="GDScript" id="1"]\nscript/source = "x"\n'))).toContain('host-api');
    expect(rules(A('games/getaway/x.gdextension', '[configuration]\n'))).toContain('host-api');
  });
  it('protects the engine pin, the tools, GUT, the project file and the escape judge', () => {
    for (const p of ['GODOT_VERSION', 'assets.lock.json', 'project.godot', 'export_presets.cfg', 'tools/test.sh', 'addons/gut/gut.gd', 'test/scenario/bot_escapes.gd', 'test/scenario/escape_bot.gd', '.gutconfig.json'])
      expect(isProtectedPath(`games/getaway/${p}`), p).toBe(true);
    expect(isProtectedPath('games/getaway/src/police/dispatcher.gd')).toBe(false);
  });
  it('refuses fewer, deleted or newly skipped GUT tests', () => {
    const t = 'games/getaway/test/unit/test_fx.gd', two = 'func test_a():\n\tpass\nfunc test_b():\n\tpass\n';
    expect(rules(M(t, two, 'func test_a():\n\tpass\n'))).toContain('tests-removed');
    expect(rules(D(t, two))).toContain('tests-removed');
    expect(rules(M(t, two, two.replace('pass', 'pending("later")')))).toContain('tests-removed');
    expect(rules({ path: 'games/getaway/test/unit/helper_fx.gd', oldPath: t, status: 'R', before: two, after: two, binary: false })).toContain('tests-removed');
  });
});

/** Every route run `n` times cold and hot; the first `cold` / `hot` of each get away. */
const run = (cold: number, hot: number, over: Partial<GetawayRun> = {}, n = 4): GetawayRun => ({
  tests: { scripts: 48, total: 908, failures: [] },
  frames: { meanMs: 6, p99Ms: 12 },
  escapes: ['tunnel', 'garage', 'alley', 'traffic'].flatMap((route) => Array.from({ length: n * 2 }, (_, i) => {
    const heat = i % 2 ? 55 : 0, k = Math.floor(i / 2), away = k < (heat ? hot : cold);
    return { route, seed: 100 + i, startHeat: heat, secondsToLose: away ? 80 : null, caught: !away };
  })),
  ...over,
});

describe('scoreGetaway', () => {
  it('is 100 when chases are fair, hot chases are dangerous and frames are smooth', () => {
    const r = scoreGetaway(run(3, 1));
    expect(r.measures).toEqual({ coldEscapes: 100, hotEscapes: 100, smooth: 100 });
    expect(r.fitness).toBe(100);
    expect(r.hardFailures).toEqual([]);
    expect(Object.keys(r.noise!)).toContain('coldEscapes');
  });
  it('scores police nobody can lose, and police everybody loses, below 100', () => {
    expect(scoreGetaway(run(0, 0)).measures).toMatchObject({ coldEscapes: 0, hotEscapes: 40 });
    expect(scoreGetaway(run(4, 4)).measures.coldEscapes).toBeLessThan(100);
    expect(scoreGetaway(run(4, 4)).measures.hotEscapes).toBe(0);
  });
  it('luck alone (one hot escape, then none) stays inside the noise the gate allows for', () => {
    const lucky = run(3, 0), none = scoreGetaway(run(3, 0));
    for (const e of lucky.escapes.filter((x) => x.startHeat > 0).slice(0, 1)) Object.assign(e, { secondsToLose: 80, caught: false });
    const r = compareScores(scoreGetaway(lucky), none, { mode: 'polish' });
    expect(r.reasons).toEqual([]);
  });
  it('one route that always works does not make up for one that never does', () => {
    const r = run(3, 1);
    for (const e of r.escapes) if (e.route === 'tunnel') e.secondsToLose = null;
    expect(scoreGetaway(r).measures.coldEscapes).toBe(75);
  });
  it('loses smoothness past 60 frames a second', () => {
    expect(scoreGetaway(run(3, 1, { frames: { meanMs: 33.4, p99Ms: 40 } })).measures.smooth).toBeLessThan(60);
  });
  it('fails hard on a failing test, no tests, or no escapes', () => {
    expect(scoreGetaway(run(3, 1, { tests: { scripts: 48, total: 908, failures: ['test_fx: test_a'] } })).hardFailures.join()).toMatch(/test_fx: test_a/);
    expect(scoreGetaway(run(3, 1, { tests: { scripts: 0, total: 0, failures: [] } })).hardFailures.join()).toMatch(/no tests/);
    expect(() => scoreGetaway(run(3, 1, { escapes: [] }))).toThrow(/no escapes/);
    expect(() => scoreGetaway(run(3, 1, { frames: { meanMs: NaN, p99Ms: 1 } }))).toThrow(/frame/);
  });
  it('is registered under the game slug', async () => {
    const s = getawayScorer(async () => run(3, 1));
    expect([s.game, s.validate({})]).toEqual(['getaway', null]);
    expect((await s.score({})).game).toBe('getaway');
  });
});
