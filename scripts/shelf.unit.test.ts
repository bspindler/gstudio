import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { loadGameLibrary, loadNativeGames, type GameMeta } from '@studio/core';
import { describe, expect, it } from 'vitest';
import { gamesDir, repo } from './local-env.js';
import { readDownloads, shelfHtml } from './site/shelf.js';

const meta = (slug: string, title: string): GameMeta => ({ slug, title, genre: 'puzzle', targetSegment: 'casual 9+', version: '0.1.0', ageRating: null });

describe('the home page', () => {
  it('has a card for every game, with links that work in a subfolder, and is hidden from search', () => {
    const html = shelfHtml({ games: [meta('a-game', 'Alpha'), meta('b-game', '<b>Bold</b>')] });
    expect(html).toContain('href="./a-game/"');
    expect(html).toContain('&lt;b&gt;Bold&lt;/b&gt;');
    expect(html).not.toContain('<b>Bold');
    expect(html).toContain('9+');
    expect(html).toContain('<meta name="robots" content="noindex">');
    expect(html).toMatch(/nothing is collected/i);
    expect(html).not.toMatch(/(?:href|src)="\/|url\(\/|<!--[A-Z]+-->|undefined/);
    expect(html).not.toMatch(/localhost|8787|npm run/);
  });
  it('asks nothing of other sites, apart from a download', () => {
    expect(shelfHtml({ games: [meta('a-game', 'Alpha')] })).not.toMatch(/https?:/);
  });
  it('introduces every game we have with words and a picture', async () => {
    const games = await loadGameLibrary(gamesDir);
    const native = await loadNativeGames(gamesDir);
    expect(native.map((g) => g.slug)).toContain('getaway');
    for (const g of [...games, ...native]) expect(existsSync(join(repo, 'scripts/site/shots', `${g.slug}-1.webp`)), g.slug).toBe(true);
    for (const g of games) expect(shelfHtml({ games: [g] }), g.slug).toContain('class="line"');
  });
  it('says a downloaded game is coming until it has a download, and keeps it apart from the children\'s games', async () => {
    const native = await loadNativeGames(gamesDir);
    const before = shelfHtml({ games: [], native });
    expect(before).toContain('Coming soon');
    expect(before).toContain('17+');
    const downloads = { getaway: { version: '0.8.0', mac: { url: 'https://example.com/mac.zip', size: '400 MB' } } };
    const after = shelfHtml({ games: [], native, downloads });
    expect(after).toContain('href="https://example.com/mac.zip"');
    expect(after).not.toContain('Coming soon');
    for (const file of Object.values(readDownloads())) expect(file.version).toMatch(/^\d+\.\d+\.\d+$/);
  });
});
