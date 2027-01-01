// The parts of Getaway's checks that need no Godot: reading what GUT, the bots and the judge print. The checks
// themselves run the real game: `npm run hal -- score --game getaway`.
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { checkoutOf, isBusyWarning, judgeArgs, pool, readEscapes, readGut, readJudge, scriptErrors, testScripts } from './getaway.js';
import { gamesDir } from '../local-env.js';

const PASS = '* test_a\n* test_b\n\nTotals\n------\nScripts               1\nTests                 2\nPassing Tests         2\n';

describe('getaway checks', () => {
  it('reads a passing and a failing GUT run', () => {
    expect(readGut('unit/test_fx.gd', { code: 0, text: PASS })).toEqual({ total: 2, failures: [] });
    const r = readGut('unit/test_fx.gd', { code: 1, text: `* test_a\n    [Failed]:  the lamp glows\n* test_b\n    [Failed]:  Unexpected Errors:\n    [1] <engine>null value\n${PASS.slice(18)}` });
    expect(r.failures).toEqual(['test_fx: test_a: the lamp glows', 'test_fx: test_b: Unexpected Errors: [1] <engine>null value']);
  });
  it('fails a run that loaded no script, ran no test, or died', () => {
    expect(readGut('test_x.gd', { code: 0, text: `SCRIPT ERROR: Parse Error: bad\n${PASS}` }).failures.join()).toMatch(/did not load/);
    expect(readGut('test_x.gd', { code: 0, text: 'nothing' }).failures.join()).toMatch(/no tests ran/);
    expect(readGut('test_x.gd', { code: null, text: PASS }).failures.join()).toMatch(/exit null/);
  });
  it('gives a script another run only when the engine\'s busy warning is all that failed', () => {
    const busy = 'test_x: test_a: Unexpected Errors: [1] <engine-1>Jolt Physics job system exceeded the maximum number of jobs.';
    expect(isBusyWarning([busy])).toBe(true);
    expect(isBusyWarning([busy, 'test_x: test_b: the lamp glows'])).toBe(false);
    expect(isBusyWarning([])).toBe(false);
  });
  it('reads the escape table', () => {
    expect(readEscapes('route,seed,start_heat,seconds_to_lose,caught,units_active,heat,level,flat_tyres\ntunnel,5,0,,true,3,0,1,0\nalley,6,55,106.3,false,3,2,1,0\n')).toEqual([
      { route: 'tunnel', seed: 5, startHeat: 0, secondsToLose: null, caught: true }, { route: 'alley', seed: 6, startHeat: 55, secondsToLose: 106.3, caught: false }]);
  });
  it('takes only the judge answer that carries this run\'s word', () => {
    expect(readJudge('x\nGETAWAY-JUDGE abc {"ok":true}\n', 'abc')).toEqual({ ok: true });
    expect(() => readJudge('GETAWAY-JUDGE zzz {"ok":true}\n', 'abc')).toThrow(/0 answers/);
    expect(scriptErrors('SCRIPT ERROR: a\nERROR: engine leak\nSCRIPT ERROR: a\n')).toEqual(['SCRIPT ERROR: a']);
  });
  it('draws pictures with the real renderer but no window on a Mac, so a run never takes the screen or the mouse', () => {
    const mac = judgeArgs('screens', { out: '/o' }, 'abc', 'darwin');
    expect(mac.slice(0, 3)).toEqual(['--embedded', '-d', '--ignore-error-breaks']);
    expect(mac).not.toContain('--headless'); // headless draws nothing
    expect(mac.slice(3)).toEqual(['--fixed-fps', '60', '-s', 'hal_judge.gd', '--', 'op=screens', 'out=/o', 'token=abc']);
    expect(judgeArgs('frames', { fixed: false }, 'abc', 'darwin')).not.toContain('--fixed-fps');
    expect(judgeArgs('controls', { headless: true }, 'abc', 'darwin').slice(0, 2)).toEqual(['--headless', '--fixed-fps']);
    expect(judgeArgs('screens', {}, 'abc', 'linux')).not.toContain('--embedded'); // macOS only
  });
  it('finds the checkout that holds a Hal tree, and every test script, slow ones first', () => {
    expect(checkoutOf('/r/games/.data/hal/wt/HAL-1')).toBe('/r/games');
    expect(checkoutOf('/r/games')).toBe('/r/games');
    const s = testScripts(join(gamesDir, 'getaway'));
    expect(s.length).toBeGreaterThan(40);
    expect(s[0]).toMatch(/test_traffic\.gd$/);
    expect(s.join()).not.toMatch(/bot_escapes/);
  });
  it('runs jobs a few at a time and keeps their order', async () => {
    let now = 0, most = 0;
    const out = await pool(2, [3, 1, 2].map((n) => async () => { most = Math.max(most, ++now); await new Promise((r) => setTimeout(r, n)); now--; return n; }));
    expect([out, most]).toEqual([[3, 1, 2], 2]);
  });
});
