import { existsSync } from 'node:fs';
import { join } from 'node:path';

/**
 * True when a game folder holds an HTML5 game, which is one with an `index.html`. A native game (Getaway, built in
 * Godot) has a `game.yaml` and no `index.html`. The web pipeline skips it: the library, the Pages build, the dev
 * server, the registry seed, Hal, and the per-game tests. Everything that lists `games/` asks this one function.
 */
export function isWebGame(gameDir: string): boolean {
  return existsSync(join(gameDir, 'index.html'));
}
