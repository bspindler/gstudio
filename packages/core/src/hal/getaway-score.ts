// Scores Getaway (native Godot) from a run of its own tests, seeded bot escapes and a frame-time sample, all made by
// scripts/hal/getaway.ts. Three measures, 100 when healthy:
//   coldEscapes  each escape route works against level 1 police, but not every time (per route, then averaged)
//   hotEscapes   level 2 police are dangerous, but not hopeless (all routes together: few get away)
//   smooth       the mean frame fits 60 a second and the slowest 1% stay under two frames
// A failing test is a hard failure. Escapes depend on their seeds, so they carry seed noise for the gate.
import { bootstrapNoise } from './noise.js';
import type { Scorer } from './scorers.js';
import type { Measures, ScoreReport } from './types.js';

/** One bot escape (games/getaway/test/scenario/bot_escapes.gd). `secondsToLose` is null when the police never gave up. */
export type GetawayEscape = { route: string; seed: number; startHeat: number; secondsToLose: number | null; caught: boolean };
export type GetawayRun = {
  tests: { scripts: number; total: number; failures: string[] };
  escapes: GetawayEscape[];
  frames: { meanMs: number; p99Ms: number };
};

/**
 * Healthy share of escapes, as [too hard below, too easy above]. The design says a clean escape at level 1 works and
 * that no chase is scripted either way. Seeds are few, so the bands are wide on purpose.
 */
export const GETAWAY_BANDS = { cold: [0.5, 0.9], hot: [0.1, 0.6] } as const;
export const GETAWAY_FRAMES = { meanMs: 1000 / 60, p99Ms: 2000 / 60 } as const;

export type GetawayRouteStats = { route: string; heat: 'cold' | 'hot'; runs: number; away: number; medianSecondsToLose: number | null };

const round2 = (x: number): number => Math.round(x * 100) / 100;
const mean = (xs: number[]): number => (xs.length ? xs.reduce((a, b) => a + b, 0) / xs.length : 0);
const away = (e: GetawayEscape): boolean => e.secondsToLose !== null && !e.caught;
const rate = (es: GetawayEscape[]): number => mean(es.map((e) => (away(e) ? 1 : 0)));
/** 100 inside the band, falling evenly to `atNever` when nobody gets away and to `atAlways` when everybody does. */
function band(x: number, [lo, hi]: readonly [number, number], atNever: number, atAlways: number): number {
  if (x < lo) return atNever + ((100 - atNever) * x) / lo;
  if (x > hi) return atAlways + (100 - atAlways) * ((1 - x) / (1 - hi));
  return 100;
}

export function scoreGetaway(run: GetawayRun): ScoreReport<GetawayRouteStats> {
  if (run.escapes.length === 0) throw new Error('scoreGetaway: no escapes were run');
  if (!(run.frames.meanMs > 0) || !(run.frames.p99Ms > 0)) throw new Error('scoreGetaway: no frame times');
  const hardFailures = run.tests.failures.map((f) => `test failed: ${f}`);
  if (run.tests.total === 0) hardFailures.push('no tests ran');

  const routes = [...new Set(run.escapes.map((e) => e.route))];
  const isHot = (e: GetawayEscape) => e.startHeat > 0;
  const smooth = round2(100 * Math.min(1, GETAWAY_FRAMES.meanMs / run.frames.meanMs, GETAWAY_FRAMES.p99Ms / run.frames.p99Ms));
  // The noise resamples single escapes: the bot, the traffic and the police differ in each, whatever the seed.
  const cold = run.escapes.filter((e) => !isHot(e)), hot = run.escapes.filter(isHot);
  const measure = (idx: number[]): { measures: Measures; fitness: number } => {
    const pick = (list: GetawayEscape[]) => idx.flatMap((i) => list[i] ?? []);
    const c = pick(cold), h = pick(hot);
    const drawn = routes.filter((r) => c.some((e) => e.route === r)); // a resample can miss a route
    const measures: Measures = {
      // A cold route that always works is only mildly too easy; a level 2 chase everybody loses is broken. One hot
      // escape in 16 is luck, so none at all still scores 40: the drop stays inside the measure's own noise.
      coldEscapes: round2(mean(drawn.map((r) => band(rate(c.filter((e) => e.route === r)), GETAWAY_BANDS.cold, 0, 70)))),
      hotEscapes: round2(band(rate(h), GETAWAY_BANDS.hot, 40, 0)),
      smooth,
    };
    return { measures, fitness: round2(mean(Object.values(measures))) };
  };
  const n = Math.max(cold.length, hot.length);
  const { measures, fitness } = measure(Array.from({ length: n }, (_, i) => i));
  const levels = routes.flatMap((route) => ([false, true] as const).map((h): GetawayRouteStats => {
    const es = run.escapes.filter((e) => e.route === route && isHot(e) === h);
    const secs = es.filter(away).map((e) => e.secondsToLose!).sort((a, b) => a - b);
    return { route, heat: h ? 'hot' : 'cold', runs: es.length, away: secs.length, medianSecondsToLose: secs[Math.floor(secs.length / 2)] ?? null };
  }));
  return { game: 'getaway', levels, measures, fitness, hardFailures, noise: { ...bootstrapNoise(n, measure), smooth: 0 } };
}

/** Injected, so core never starts Godot. */
export type GetawayRunner = () => Promise<GetawayRun>;
/** Registering this (scripts/hal.ts, check-entry.ts) is what puts Getaway in Hal's loop. It takes no range. */
export function getawayScorer(run: GetawayRunner): Scorer {
  return { game: 'getaway', defaults: {}, validate: () => null, score: async () => scoreGetaway(await run()) };
}
