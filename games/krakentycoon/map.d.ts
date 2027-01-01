import type { Conditions, Dilemma, Job, State, Week } from './sim.js';
export const CABS: string[];
export const COLOURS: string[];
export function createMap(canvas: HTMLCanvasElement, labels: HTMLElement, options?: { calm?: boolean }): {
  show(s: State, now: Conditions): void;
  playWeek(result: Week, tell?: {
    job?(job: Job): void; left?(): void; missed?(): void;
    /** How many trucks are washing now; called when it changes. */
    washing?(trucks: number): void;
  }): Promise<void>;
  showPins(list: Dilemma[]): void;
  goTo(d: Dilemma): void;
  drag(dx: number, dy: number): void;
  hurry(): void;
  zoomBy(k: number): void;
  readonly busy: boolean;
  stop(): void;
};
