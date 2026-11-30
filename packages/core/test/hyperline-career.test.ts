import { describe, expect, it } from 'vitest';

import { PATTERNS } from '../../../games/hyperline/lib/course.js';
import { PATTERN_NAMES } from '../../../games/hyperline/lib/insight.js';
import { foldRun, freshSave, migrateSave, nemesis, newRunStats, RANKS, rankAt } from '../../../games/hyperline/lib/meta.js';

describe('hyperline ranks: goals past Apex', () => {
  it('climb with best distance, Apex at 1500m and more beyond it', () => {
    expect(RANKS[0]!.at).toBe(0);
    for (let i = 1; i < RANKS.length; i++) expect(RANKS[i]!.at).toBeGreaterThan(RANKS[i - 1]!.at);
    expect(RANKS.find((r) => r.name === 'APEX')!.at).toBe(1500);
    expect(RANKS.filter((r) => r.at > 1500).length).toBeGreaterThanOrEqual(3);
  });

  it('rankAt gives the rank, the next one and progress to it', () => {
    expect(rankAt(0)).toMatchObject({ i: 0, next: RANKS[1], k: 0 });
    const a = rankAt(1750);
    expect(a.rank.name).toBe('APEX');
    expect(a.next!.at).toBeGreaterThan(1750);
    expect(a.k).toBeGreaterThan(0); expect(a.k).toBeLessThan(1);
    const top = rankAt(1e6);
    expect(top.next).toBeNull(); expect(top.k).toBe(1);
  });
});

describe('hyperline career record', () => {
  it('a fresh save has an empty record; old saves gain one; junk is cleaned', () => {
    expect(freshSave().life).toEqual({ m: 0, streak: 0, near: 0, deaths: {} });
    expect(migrateSave({ v: 3, best: 900 }).life).toEqual({ m: 0, streak: 0, near: 0, deaths: {} });
    const m = migrateSave({ v: 3, life: { m: 1234.7, streak: -3, near: 'x', deaths: { gate: 4, bad: -1, sweep: 2.9 } } });
    expect(m.life).toEqual({ m: 1234, streak: 0, near: 0, deaths: { gate: 4, sweep: 2 } });
  });

  it('folding a run adds its distance, keeps the bests, and counts what killed it', () => {
    let life = freshSave().life;
    life = foldRun(life, { ...newRunStats('endless'), dist: 812.6, maxStreak: 14, near: 6 }, 'gate');
    life = foldRun(life, { ...newRunStats('endless', 7), dist: 1700, maxStreak: 9, near: 9 }, 'gate');
    life = foldRun(life, { ...newRunStats('endless'), dist: 100, maxStreak: 3, near: 1 }, 'sweep');
    expect(life).toEqual({ m: 812 + 200 + 100, streak: 14, near: 9, deaths: { gate: 2, sweep: 1 } });
    expect(nemesis(life)).toEqual({ id: 'gate', n: 2 });
    expect(nemesis(freshSave().life)).toBeNull();
  });

  it('every pattern has a player-facing name', () => {
    for (const p of PATTERNS) expect(PATTERN_NAMES[p.id], p.id).toBeTruthy();
  });
});
