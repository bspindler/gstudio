// Types for pendulum.js, so the TypeScript hal bot can read the pendulum beat. The game itself loads the .js.
export const PENDULUM: { period: number; reach: number; radius: number; height: number };
export function pendulumOffset(x: number): number;
export function pendulumSwing(t: number, x: number): number;
export function pendulumBlocks(t: number, x: number, y: number, ax: number, ay: number, bx: number, by: number): boolean;
