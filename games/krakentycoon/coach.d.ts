import type { State, Week } from './sim.js';
export type Coach = { on: boolean; met: string[]; guess: number | null; asked: number; right: number };
export type Lesson = {
  id: string; season: 1 | 2; when(s: State): boolean; say(s: State): string;
  ask?(s: State): string; options?: string[]; judge?(before: State, week: Week, after: State): [number, string];
};
export const COACH: string;
export const LESSONS: Lesson[];
export function lesson(s: State): Lesson | null;
export function listen(s: State): (week: Week) => { id: string; question: string; answer: string; guess: string | null; right: boolean; why: string } | null;
export function warning(s: State): { id: string; text: string } | null;
export function onInvesting(s: State, cost: number): string | null;
export function farewell(s: State): string;
