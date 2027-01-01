import type { Conditions, Dilemma, State } from './sim.js';
export const DILEMMAS: Array<{ id: string; title: string; when(s: State, now: Conditions, h: number): Partial<Dilemma> | null }>;
export function dilemma(id: string): (typeof DILEMMAS)[number];
export function familyOf(home: number): string;
