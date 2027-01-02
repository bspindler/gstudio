// The GStudio home page, for the dev server and for the public Pages build: one page, so the two can't drift apart.
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import type { GameMeta, NativeGameMeta } from '@studio/core';

const here = import.meta.dirname;

/** How each game introduces itself. Its pictures are shots/<slug>-1.webp, -2 and so on; a game with none gets its initial. */
const WORDS: Record<string, { line: string; accent: string }> = {
  'block-barn': { line: 'Tap a letter and its animal pops out to say hello.', accent: '#ff8a70' },
  gearhold: { line: 'Clear the brass halls of clockwork machines, one shot at a time.', accent: '#f0b44c' },
  getaway: { line: 'You drive for people who need to leave quickly. Rain, neon, and the police right behind you.', accent: '#ff7a4d' },
  hyperline: { line: 'Jump the gaps, dodge the blocks and outrun your best.', accent: '#ff6fae' },
  krakentycoon: { line: 'Run a washing company: crews, prices, ads, and a rival on your streets.', accent: '#5eead0' },
  lanternkeep: { line: 'Night creatures are coming for your lantern. Grow glowing plants in their way.', accent: '#ffb454' },
  'tidepool-pals': { line: 'Match the pals, free the ones in nets and clean up the pool.', accent: '#3fe0c5' },
};
const FALLBACK = { line: '', accent: '#b9a2ff' };

/** A file players can download: where it is, and how big. */
export type Download = { url: string; size: string };
export type Downloads = Record<string, { version: string; mac?: Download; windows?: Download }>;
export const readDownloads = (): Downloads => JSON.parse(readFileSync(join(here, 'downloads.json'), 'utf8')) as Downloads;

const esc = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
/** Who a game says it is for, as its youngest age: "casual collectors 13+" is 13+. */
const age = (g: { targetSegment: string }) => /\d+\+/.exec(g.targetSegment)?.[0] ?? '';
const shots = (slug: string) => [1, 2, 3].map((n) => `${slug}-${n}.webp`).filter((f) => existsSync(join(here, 'shots', f)));
const pictures = (slug: string, title: string) => shots(slug)
  .map((f, i) => `<img src="./_site/shots/${f}" alt="${i ? '' : `${esc(title)} being played`}" loading="lazy">`).join('');
const PLAY = '<svg viewBox="0 0 10 10" aria-hidden="true"><path d="M1 0l9 5-9 5z" fill="currentColor"/></svg>';
const favorite = (title: string) => `<button class="fav" aria-pressed="false" aria-label="Favorite ${esc(title)}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 20s-7.5-4.6-9-9.3C2 7.200 4.300 4.500 7.300 4.500c2 0 3.700 1.100 4.700 2.900 1-1.800 2.700-2.900 4.700-2.900 3 0 5.300 2.700 4.300 6.200C19.500 15.400 12 20 12 20z"/></svg></button>`;

function card(g: GameMeta, dev: boolean): string {
  const { line, accent } = WORDS[g.slug] ?? FALLBACK;
  const title = esc(g.title);
  const art = pictures(g.slug, g.title) || `<span class="blank" aria-hidden="true">${title.slice(0, 1)}</span>`;
  return `<article class="card" data-slug="${g.slug}" style="--accent:${accent}">
  <a class="cover" href="./${g.slug}/" tabindex="-1">${art}</a>${age(g) ? `<span class="age">${age(g)}</span>` : ''}
  <div class="body">
    <h3>${title}</h3>
    <p class="genre">${esc(g.genre)}</p>
    ${line ? `<p class="line">${esc(line)}</p>` : ''}
    <p class="ver">Version ${g.version}</p>
    <div class="actions"><a class="play" href="./${g.slug}/">${PLAY}Play</a>${favorite(g.title)}${dev
    ? `<a class="alt" href="./${g.slug}/?ch=portal" title="Open as the web portal channel would">As portal</a><a class="alt" href="./_history/${g.slug}">History</a>` : ''}</div>
  </div>
</article>`;
}

/** A game that is downloaded and not played in the page. Until it has a download it says it is coming. */
function feature(g: NativeGameMeta, files: Downloads[string] | undefined): string {
  const { line, accent } = WORDS[g.slug] ?? FALLBACK;
  const get = (name: string, file?: Download) => (file ? `<a class="play" href="${esc(file.url)}">${name}, ${esc(file.size)}</a>` : '');
  return `<section class="feature" data-slug="${g.slug}" style="--accent:${accent}" aria-label="${esc(g.title)}">
  <div class="scene">${pictures(g.slug, g.title)}</div>
  <div class="pitch">
    ${age(g) ? `<span class="age">${age(g)}, for grown-ups</span>` : ''}
    <h2>${esc(g.title)}</h2>
    <p>${esc(line)}</p>
    ${files ? `<div class="actions">${get('Mac', files.mac)}${get('Windows', files.windows)}</div>
    <p class="ver">Version ${esc(files.version)}. A free test build for your computer.</p>
    <details><summary>Your computer will ask before it opens it</summary>
      <p>This test build is not signed yet. On a Mac, try to open it once, then go to System Settings, Privacy &amp; Security and choose Open Anyway. On Windows, choose More info, then Run anyway.</p></details>`
    : '<p class="soon">Coming soon for Mac and Windows</p>'}
  </div>
</section>`;
}

export function shelfHtml(o: { games: GameMeta[]; native?: NativeGameMeta[]; downloads?: Downloads; dev?: boolean }): string {
  const dev = o.dev === true;
  const fill: Record<string, string> = {
    TAG: dev ? 'Local dev server' : 'Test builds, updated often',
    MARK: [...'GStudio'].map((ch, i) => `<span aria-hidden="true" style="animation-delay:${120 + i * 55}ms">${ch}</span>`).join(''),
    COUNT: `${o.games.length} ${o.games.length === 1 ? 'game' : 'games'} to play now`,
    CARDS: o.games.map((g) => card(g, dev)).join('\n') || '<div class="empty">No games on the shelf yet.</div>',
    FEATURE: (o.native ?? []).map((g) => feature(g, o.downloads?.[g.slug])).join('\n'),
    FOOT: dev
      ? '<span>Play events go to the local ingest on <code>:8787</code>, then <code>npm run rollup</code>.</span>\n<span>New game: <code>npm run new-game &lt;slug&gt;</code></span>'
      : '<span>These are games in progress. Nothing is collected from your play.</span>\n<span>Your favorites stay on this device.</span>',
  };
  return readFileSync(join(here, 'index.html'), 'utf8').replace(/<!--([A-Z]+)-->/g, (_, key: string) => fill[key] ?? '');
}
