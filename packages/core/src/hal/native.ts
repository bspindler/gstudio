// Games in Hal's loop that are not web games. They have no index.html, so their version lives in game.yaml and
// CHANGELOG.md only, and their checks run in the game's own engine (scripts/hal/getaway.ts) and not a browser.

/** `shot`: the size of the game's before/after history pictures (web games use phone portrait). */
export type NativeGame = { shot: { width: number; height: number } };

export const NATIVE_GAMES: Record<string, NativeGame> = {
  getaway: { shot: { width: 960, height: 540 } }, // Godot, landscape
};

export const isNativeGame = (game: string): boolean => Object.hasOwn(NATIVE_GAMES, game);
