// Getaway is a native Godot game: games/getaway/ has a game.yaml (with `engine: godot`) and no index.html.
// The studio's web pipeline (Pages build, dev server, registry seed) and Hal work on HTML5 games only,
// so each of them must pass over a folder like that instead of failing on it or picking it up.
import { mkdirSync, mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { createSqliteStore } from '@studio/adapters-local';
import { seedLibrary } from '@studio/api/jobs';
import { isWebGame, loadGameLibrary } from '@studio/core';
import { gamesDir } from './local-env.js';

const webYaml = 'slug: web-one\ntitle: Web One\ngenre: puzzle\ntargetSegment: casual 13+\nversion: 0.1.0\nageRating: null\n';
// What games/getaway/game.yaml holds: `engine` is not a key the web library's strict schema knows.
const nativeYaml = 'slug: native-one\ntitle: Native One\ngenre: open-world crime action\ntargetSegment: "action, mature 17+"\n'
  + 'version: 0.1.0\nageRating: null\nchildDirected: false\nengine: godot\n';

function fixture(): string {
  const dir = mkdtempSync(join(tmpdir(), 'getaway-skip-'));
  mkdirSync(join(dir, 'web-one'));
  writeFileSync(join(dir, 'web-one', 'game.yaml'), webYaml);
  writeFileSync(join(dir, 'web-one', 'index.html'), '<!doctype html>');
  mkdirSync(join(dir, 'native-one'));
  writeFileSync(join(dir, 'native-one', 'game.yaml'), nativeYaml);
  writeFileSync(join(dir, 'native-one', 'project.godot'), 'config_version=5\n');
  return dir;
}

describe('a game folder with game.yaml and no index.html', () => {
  it('is not a web game', () => {
    const dir = fixture();
    expect(isWebGame(join(dir, 'web-one'))).toBe(true);
    expect(isWebGame(join(dir, 'native-one'))).toBe(false);
    expect(isWebGame(join(dir, 'no-such-folder'))).toBe(false);
  });

  it('is left out of the library that build-pages and dev list', async () => {
    expect((await loadGameLibrary(fixture())).map((g) => g.slug)).toEqual(['web-one']);
  });

  it('is not seeded into the registry', async () => {
    const store = createSqliteStore(':memory:');
    expect(await seedLibrary(store, fixture(), new Date('2026-12-18T00:00:00Z'))).toEqual(['web-one']);
    expect((await store.listGames()).map((g) => g.slug)).toEqual(['web-one']);
  });
});

describe('the real games/ folder', () => {
  it('holds Getaway as a native game, and the web library loads without it', async () => {
    expect(isWebGame(join(gamesDir, 'getaway'))).toBe(false);
    const slugs = (await loadGameLibrary(gamesDir)).map((g) => g.slug);
    expect(slugs).not.toContain('getaway');
    expect(slugs).toContain('hyperline');
  });
});
