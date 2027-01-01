import type { Conditions, Job, State, Week } from './sim.js';
export const COLOURS: string[];
export function createMap(canvas: HTMLCanvasElement, labels: HTMLElement, options?: { calm?: boolean }): {
  show(s: State, now: Conditions): void;
  playWeek(result: Week, onJob?: (job: Job) => void): Promise<void>;
  drag(dx: number, dy: number): void;
  hurry(): void;
  zoomBy(k: number): void;
  readonly busy: boolean;
  stop(): void;
};
