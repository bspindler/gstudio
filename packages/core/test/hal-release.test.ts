import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { applyRelease, bumpKind, formatTrailers, nightOf, parseTrailers, planVersion, reRelease, runIdDate, stripRelease, undoEntry, type HalTrailers, type ReleaseFiles } from '../src/hal/release.js';
import { isWebGame } from '../src/library/web-game.js';

const gamesDir = fileURLToPath(new URL('../../../games/', import.meta.url));
const slugs = readdirSync(gamesDir).filter((d) => existsSync(join(gamesDir, d, 'game.yaml')) && isWebGame(join(gamesDir, d)));
const load = (slug: string): ReleaseFiles => {
  const r = (f: string) => readFileSync(join(gamesDir, slug, f), 'utf8');
  return { yaml: r('game.yaml'), html: r('index.html'), changelog: r('CHANGELOG.md') };
};

// The same three-way check game-versions.test.ts makes.
function check(slug: string, f: ReleaseFiles) {
  const yaml = f.yaml.match(/^version:\s*(\S+)\s*$/m)?.[1];
  expect(yaml).toMatch(/^\d+\.\d+\.\d+$/);
  const sdk = f.html!.match(new RegExp(`createStudio\\(\\{[^}]*game: '${slug}', version: '([^']+)'`))?.[1];
  expect(sdk).toBe(yaml);
  const versions = [...f.changelog.matchAll(/^## (\d+\.\d+\.\d+)\b/gm)].map((m) => m[1]!);
  expect(versions[0]).toBe(yaml);
  const key = (v: string) => v.split('.').map(Number).reduce((a, n) => a * 1000 + n, 0);
  for (let i = 1; i < versions.length; i++) expect(key(versions[i - 1]!)).toBeGreaterThan(key(versions[i]!));
  expect(new Set(versions).size).toBe(versions.length);
}
const ver = (f: ReleaseFiles) => f.yaml.match(/^version:\s*(\S+)/m)![1]!;

describe('bumpKind / planVersion', () => {
  it('maps kinds', () => {
    expect(bumpKind('fix')).toBe('patch');
    expect(bumpKind('tuning')).toBe('patch');
    expect(bumpKind('polish')).toBe('patch');
    expect(bumpKind('feature')).toBe('minor');
  });
  const base = { current: '0.4.1' } as const;
  it('bumps for every change', () => {
    expect(planVersion({ ...base, kind: 'fix' })).toBe('0.4.2');
    expect(planVersion({ ...base, kind: 'feature' })).toBe('0.5.0');
    expect(planVersion({ ...base, kind: 'polish' })).toBe('0.4.2');
  });
  it('rejects a bad version', () => {
    expect(() => planVersion({ ...base, current: '0.4', kind: 'fix' })).toThrow();
  });
});

it('runIdDate reads run and undo ids', () => {
  expect(runIdDate('run-2026-11-12T03-00-00-000Z')?.toISOString()).toBe('2026-11-12T03:00:00.000Z');
  expect(runIdDate('undo-2026-11-12T03-00-00-000Z-2')?.toISOString()).toBe('2026-11-12T03:00:00.000Z');
  expect(runIdDate('run-x')).toBeNull();
});

describe.each(slugs)('applyRelease on %s', (slug) => {
  const files = load(slug);
  const cur = ver(files);
  const night = '2026-11-20';
  it('real files are consistent to start', () => check(slug, files));

  it('new night: new heading, three-way check passes', () => {
    const v = planVersion({ current: cur, kind: 'fix' });
    const out = applyRelease(files, { slug, version: v, night, entry: { kind: 'fix', text: 'Fix: a thing.' } });
    check(slug, out);
    expect(out.changelog).toContain(`## ${v} (${night})\n- Fix: a thing.\n\n## ${cur}`);
    expect(out.changelog.startsWith(files.changelog.split('## ')[0]!)).toBe(true);
  });

  it('two fixes and a feature the same night: a version and a heading each', () => {
    const v1 = planVersion({ current: cur, kind: 'fix' });
    const a = applyRelease(files, { slug, version: v1, night, entry: { kind: 'fix', text: 'one' } });
    const v2 = planVersion({ current: v1, kind: 'tuning' });
    const b = applyRelease(a, { slug, version: v2, night, entry: { kind: 'tuning', text: 'two' } });
    const v3 = planVersion({ current: v2, kind: 'feature' });
    const c = applyRelease(b, { slug, version: v3, night, entry: { kind: 'feature', text: 'big' } });
    check(slug, c);
    expect(new Set([cur, v1, v2, v3]).size).toBe(4);
    expect(c.changelog).toContain(`## ${v3} (${night})\n- big\n\n## ${v2} (${night})\n- two\n\n## ${v1} (${night})\n- one\n\n## ${cur}`);
  });

  it('undo adds an Undone bullet under a new patch version', () => {
    const out = undoEntry(files, { slug, current: cur, night, title: 'Bigger crabs', pass: 'HAL-012', reason: 'felt\nworse' });
    check(slug, out);
    expect(ver(out)).toBe(planVersion({ current: cur, kind: 'fix' }));
    expect(out.changelog).toContain('- Undone: Bigger crabs (HAL-012): felt worse\n');
  });

  it('undo on a night that already has an entry still gets a new patch version', () => {
    const a = applyRelease(files, { slug, version: planVersion({ current: cur, kind: 'fix' }), night, entry: { kind: 'fix', text: 'x' } });
    const b = undoEntry(a, { slug, current: ver(a), night, title: 't', pass: 'HAL-001', reason: 'r' });
    check(slug, b);
    const [x, y, z] = ver(a).split('.').map(Number);
    expect(ver(b)).toBe(`${x}.${y}.${z! + 1}`);
    expect(b.changelog).toContain(`## ${ver(b)} (${night})\n- Undone: t (HAL-001): r\n\n## ${ver(a)} (${night})`);
  });

  it('strips a leading "- " from the entry text', () => {
    const out = applyRelease(files, { slug, version: planVersion({ current: cur, kind: 'fix' }), night, entry: { kind: 'fix', text: '- hello' } });
    expect(out.changelog).toContain('\n- hello\n');
    expect(out.changelog).not.toContain('- - hello');
  });

  it('throws on malformed files', () => {
    const input = { slug, version: planVersion({ current: cur, kind: 'fix' }), night, entry: { kind: 'fix' as const, text: 'x' } };
    expect(() => applyRelease({ ...files, yaml: 'name: x\n' }, input)).toThrow(/game\.yaml/);
    expect(() => applyRelease({ ...files, html: '<html></html>' }, input)).toThrow(/index\.html/);
    expect(() => applyRelease({ ...files, html: files.html!.replace(`game: '${slug}'`, "game: 'other'") }, input)).toThrow(/index\.html/);
    expect(() => applyRelease({ ...files, changelog: '# Changelog\n\nnothing\n' }, input)).toThrow(/CHANGELOG/);
    expect(() => applyRelease(files, { ...input, version: 'x' })).toThrow();
    expect(() => applyRelease(files, { ...input, version: cur })).toThrow(/not newer/);
    expect(() => applyRelease(files, { ...input, entry: { kind: 'fix', text: '  ' } })).toThrow(/empty/);
  });
});

describe('trailers', () => {
  const t: HalTrailers = { pass: 'HAL-012', game: 'tidepool-pals', kind: 'tuning', why: 'Levels were too easy', scoreBefore: 61.5, scoreAfter: 64, version: '0.4.2', run: '2026-11-11-a' };
  it('round-trips, with a subject and body around it', () => {
    const msg = `hal: tune crabs\n\nBody text.\n\n${formatTrailers(t)}\n`;
    expect(formatTrailers(t)).toContain('Hal-Score-Before: 61.5');
    expect(parseTrailers(msg)).toEqual(t);
  });
  it('round-trips undo fields and flattens newlines', () => {
    const u = { ...t, undo: 'HAL-010', reason: 'two\nlines\r\nhere' };
    const out = formatTrailers(u);
    expect(out.split('\n')).toHaveLength(10);
    expect(parseTrailers(out)).toEqual({ ...u, reason: 'two lines here' });
  });
  it('round-trips a Hal-Asks trailer (a held protected-change request), flattened to one line', () => {
    const a = { ...t, asks: 'The hook lists the tap zones;\nthe vane needs one.' };
    expect(formatTrailers(a)).toContain('Hal-Asks: The hook lists the tap zones; the vane needs one.');
    expect(parseTrailers(formatTrailers(a))).toEqual({ ...a, asks: 'The hook lists the tap zones; the vane needs one.' });
    expect(parseTrailers(formatTrailers(t))).not.toHaveProperty('asks');
  });
  it('returns null for incomplete or invalid trailers', () => {
    expect(parseTrailers('just a message')).toBeNull();
    expect(parseTrailers(formatTrailers(t).replace('Hal-Run: 2026-11-11-a', ''))).toBeNull();
    expect(parseTrailers(formatTrailers(t).replace('tuning', 'bogus'))).toBeNull();
    expect(parseTrailers(formatTrailers(t).replace('64', 'abc'))).toBeNull();
  });
});

describe('trailer strictness', () => {
  const t: HalTrailers = { pass: 'HAL-012', game: 'g', kind: 'fix', why: 'w', scoreBefore: 1, scoreAfter: 2, version: '0.1.1', run: 'r' };
  it('formatTrailers throws on empty required values or non-finite scores', () => {
    expect(() => formatTrailers({ ...t, why: ' \n ' })).toThrow(/Hal-Why/);
    expect(() => formatTrailers({ ...t, scoreAfter: NaN })).toThrow(/finite/);
    expect(() => formatTrailers({ ...t, scoreBefore: Infinity })).toThrow(/finite/);
  });
  it('parseTrailers reads only the final paragraph and checks the version', () => {
    expect(parseTrailers(`subject\n\n${formatTrailers(t)}\n\nNot a trailer block.`)).toBeNull();
    expect(parseTrailers(`Hal-Why: quoted in body\n\n${formatTrailers(t)}\n`)).toEqual(t);
    expect(parseTrailers(formatTrailers({ ...t, version: 'v1' }))).toBeNull();
  });
});

describe('nightOf', () => {
  it('handles positive offsets and the year boundary', () => {
    expect(nightOf(new Date('2026-11-10T20:00:00Z'), 540)).toBe('2026-11-10'); // 05:00 Tokyo Nov 11
    expect(nightOf(new Date('2026-11-10T21:00:00Z'), 540)).toBe('2026-11-11'); // 06:00
    expect(nightOf(new Date('2027-01-01T09:00:00Z'), -360)).toBe('2026-12-31'); // 03:00 local Jan 1
  });
  it('belongs to the previous day before 6 a.m. local', () => {
    const cst = -360;
    expect(nightOf(new Date('2026-11-11T10:00:00Z'), cst)).toBe('2026-11-10'); // 04:00 local
    expect(nightOf(new Date('2026-11-11T11:59:00Z'), cst)).toBe('2026-11-10'); // 05:59
    expect(nightOf(new Date('2026-11-11T12:00:00Z'), cst)).toBe('2026-11-11'); // 06:00
    expect(nightOf(new Date('2026-11-12T05:00:00Z'), cst)).toBe('2026-11-11'); // 23:00
    expect(nightOf(new Date('2026-11-11T02:00:00Z'), 0)).toBe('2026-11-10');
  });
});

describe.each(slugs)('stripRelease / reRelease on %s (shipping a held feature onto a newer main)', (slug) => {
  const base = load(slug);
  const cur = ver(base);
  // The held feature's release edits, made on `base`; meanwhile main released a fix of its own.
  const featV = planVersion({ current: cur, kind: 'feature' });
  const held = applyRelease(base, { slug, version: featV, night: '2026-11-20', entry: { kind: 'feature', text: 'A new level.' } });
  const fixV = planVersion({ current: cur, kind: 'fix' });
  const main = applyRelease(base, { slug, version: fixV, night: '2026-11-21', entry: { kind: 'fix', text: 'A fix.' } });

  it('stripRelease undoes exactly the release edits and keeps the section', () => {
    const s = stripRelease(held, base, slug)!;
    expect(s.files).toEqual(base);
    expect(s.section).toEqual({ date: '2026-11-20', body: '- A new level.' });
  });
  it('reRelease puts the section on top of main with the next version, never an older date', () => {
    const s = stripRelease(held, base, slug)!;
    const v = planVersion({ current: fixV, kind: 'feature' });
    const out = reRelease(main, { slug, version: v, section: s.section });
    check(slug, out);
    expect(out.changelog).toContain(`## ${v} (2026-11-21)\n- A new level.\n\n## ${fixV} (2026-11-21)\n- A fix.\n\n## ${cur}`);
  });
  it('keeps the feature\'s own edits elsewhere in game.yaml and index.html', () => {
    const edited = { ...held, yaml: `${held.yaml}\n# extra\n`, html: `${held.html}<!-- x -->\n` };
    const s = stripRelease(edited, base, slug)!;
    expect(s.files.yaml).toBe(`${base.yaml}\n# extra\n`);
    expect(s.files.html).toContain('<!-- x -->');
    expect(ver(s.files)).toBe(cur);
  });
  it('null when the changelog is not one new section on top', () => {
    expect(stripRelease({ ...held, changelog: `${held.changelog}\nmore\n` }, base, slug)).toBeNull();
    expect(stripRelease(base, base, slug)).toBeNull();
  });
});
