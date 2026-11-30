import type { Course, Obj } from './course.js';
import type { Runner } from './sim.js';

export type Frame = { r: Runner; jumped: boolean; press: boolean };
export type History = { buf: Frame[] };
export type Verdict = 'early' | 'late' | 'none' | 'held' | 'again' | 'boxed';
export type Insight = { cause: string; pattern: string; verdict: Verdict; ms: number; win: number };
export const HIST: number;
export const TAP: number;
export function createHistory(): History;
export function clearHistory(h: History): void;
export function recordFrame(h: History, r: Runner, press?: boolean): void;
export function markJump(h: History): void;
export function killer(r: Runner, objs: Obj[]): string;
export function killerObj(r: Runner, objs: Obj[]): Obj | null;
export function patternSector(id: string): number;
export function deathInsight(h: History, course: Course, dead: Runner): Insight;
export const PATTERN_NAMES: Record<string, string>;
