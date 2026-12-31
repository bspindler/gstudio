// Hal release edits: version bump in three places, CHANGELOG entry, commit trailers. Pure string in, string out.

import { isNativeGame } from './native.js';

export type ChangeKind = 'fix' | 'tuning' | 'polish' | 'feature';
export type BumpKind = 'patch' | 'minor';

export function bumpKind(kind: ChangeKind): BumpKind {
  return kind === 'feature' ? 'minor' : 'patch';
}

const SEMVER = /^(\d+)\.(\d+)\.(\d+)$/;
function parseSemver(v: string): [number, number, number] {
  const m = SEMVER.exec(v);
  if (!m) throw new Error(`release: not a MAJOR.MINOR.PATCH version: ${JSON.stringify(v)}`);
  return [Number(m[1]), Number(m[2]), Number(m[3])];
}
function bump(v: string, by: BumpKind): string {
  const [a, b, c] = parseSemver(v);
  return by === 'minor' ? `${a}.${b + 1}.0` : `${a}.${b}.${c + 1}`;
}

export interface PlanVersionInput {
  /** The game's version now (game.yaml). */
  current: string;
  kind: ChangeKind;
}

/** Every change Hal ships gets a version of its own (Brian, N-015): a feature bumps the minor number, the rest the patch. */
export function planVersion(i: PlanVersionInput): string {
  return bump(i.current, bumpKind(i.kind));
}

/** A Hal-Run id (`run-<iso stamp>` / `undo-<iso stamp>`, colons and dot as dashes) back to its Date, or null. */
export function runIdDate(run: string): Date | null {
  const m = /^(?:run|undo)-(\d{4}-\d{2}-\d{2})T(\d{2})-(\d{2})-(\d{2})-(\d{3})Z(?:-\d+)?$/.exec(run);
  if (!m) return null;
  const d = new Date(`${m[1]}T${m[2]}:${m[3]}:${m[4]}.${m[5]}Z`);
  return Number.isFinite(d.getTime()) ? d : null;
}

export interface ReleaseFiles {
  yaml: string;
  /** null for a native game (native.ts), which has no index.html. */
  html: string | null;
  changelog: string;
}
export interface ReleaseInput {
  slug: string;
  version: string;
  night: string;
  entry: { kind: ChangeKind; text: string };
}

const oneLine = (s: string) => s.replace(/\s*[\r\n]+\s*/g, ' ').trim();
const HEADING = /^## (\d+\.\d+\.\d+) \((\d{4}-\d{2}-\d{2})\)[ \t]*$/m;
const escapeRe = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/** The newest CHANGELOG heading, or null. */
export function topEntry(changelog: string): { version: string; date: string } | null {
  const m = HEADING.exec(changelog);
  return m ? { version: m[1]!, date: m[2]! } : null;
}

/** index.html with its createStudio version set; a native game's stays null. Throws if a web game's page lacks the call. */
function setHtmlVersion(html: string | null, slug: string, version: string): string | null {
  if (html === null && isNativeGame(slug)) return null;
  const re = htmlVersionRe(slug);
  if (html === null || !re.test(html)) throw new Error(`release: index.html has no createStudio({ game: '${slug}', version: '...' })`);
  return html.replace(re, (_m, a: string, b: string) => `${a}${version}${b}`);
}
/** The files a release edits, by repo path: index.html only for a web game. */
export type ReleasePaths = { yaml: string; html: string | null; changelog: string };
export function releasePathsFor(game: string): ReleasePaths {
  const at = (f: string) => `games/${game}/${f}`;
  return { yaml: at('game.yaml'), html: isNativeGame(game) ? null : at('index.html'), changelog: at('CHANGELOG.md') };
}
/** The release files that exist for this game, as [key, path]. */
export const releaseEntries = (p: ReleasePaths): Array<['yaml' | 'html' | 'changelog', string]> =>
  (['yaml', 'html', 'changelog'] as const).flatMap((k) => (p[k] === null ? [] : [[k, p[k]!] as ['yaml' | 'html' | 'changelog', string]]));

/** Edits game.yaml, index.html and CHANGELOG.md. Throws if any file lacks the expected shape. */
export function applyRelease(files: ReleaseFiles, r: ReleaseInput): ReleaseFiles {
  parseSemver(r.version);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(r.night)) throw new Error(`release: bad night ${JSON.stringify(r.night)}`);
  const text = oneLine(r.entry.text).replace(/^-\s+/, '');
  if (!text) throw new Error('release: empty changelog entry');

  const yamlRe = /^version:[ \t]*\S+[ \t]*$/m;
  if (!yamlRe.test(files.yaml)) throw new Error('release: game.yaml has no version: line');
  const yaml = files.yaml.replace(yamlRe, () => `version: ${r.version}`);

  const html = setHtmlVersion(files.html, r.slug, r.version);

  const top = HEADING.exec(files.changelog);
  if (!top) throw new Error('release: CHANGELOG.md has no "## x.y.z (date)" heading');
  const [ca, cb, cc] = parseSemver(top[1]!);
  const [na, nb, nc] = parseSemver(r.version);
  if (na * 1e12 + nb * 1e6 + nc <= ca * 1e12 + cb * 1e6 + cc) throw new Error(`release: version ${r.version} is not newer than ${top[1]}`);
  const changelog = `${files.changelog.slice(0, top.index)}## ${r.version} (${r.night})\n- ${text}\n\n${files.changelog.slice(top.index)}`;
  return { yaml, html, changelog };
}

/** A release's CHANGELOG section: its heading's date and the lines under it. */
export type ReleaseSection = { date: string; body: string };
const yamlVersionRe = /^version:[ \t]*(\S+)[ \t]*$/m;
const htmlVersionRe = (slug: string) => new RegExp(`(createStudio\\(\\{[^}]*game: '${escapeRe(slug)}', version: ')[^']+(')`);
/** The version in a game.yaml, or null. */
export const yamlVersion = (yaml: string): string | null => yamlVersionRe.exec(yaml)?.[1] ?? null;
/** game.yaml and index.html set to `version` (the CHANGELOG untouched); throws if either lacks the expected shape. */
function setVersion(files: ReleaseFiles, slug: string, version: string): ReleaseFiles {
  if (!yamlVersionRe.test(files.yaml)) throw new Error('release: game.yaml has no version: line');
  return { ...files, yaml: files.yaml.replace(yamlVersionRe, () => `version: ${version}`), html: setHtmlVersion(files.html, slug, version) };
}

/**
 * A held feature's own release edits undone against the main it was built on (`base`): game.yaml and index.html back
 * at base's version (every other edit kept) and its new CHANGELOG section cut out and returned. null unless the
 * CHANGELOG is exactly one new section on top of base's (a shared heading, or any other CHANGELOG edit, is not undone).
 */
export function stripRelease(held: ReleaseFiles, base: ReleaseFiles, slug: string): { files: ReleaseFiles; section: ReleaseSection } | null {
  const baseVersion = yamlVersion(base.yaml);
  const top = HEADING.exec(held.changelog);
  const baseTop = HEADING.exec(base.changelog);
  if (!baseVersion || !top || !baseTop || top[1] === baseTop[1]) return null;
  const after = top.index + top[0].length;
  const next = held.changelog.slice(after).search(/^## /m);
  const end = next === -1 ? held.changelog.length : after + next;
  if (held.changelog.slice(0, top.index) + held.changelog.slice(end) !== base.changelog) return null;
  const body = held.changelog.slice(after, end).trim();
  if (!body) return null;
  try {
    return { files: { ...setVersion(held, slug, baseVersion), changelog: base.changelog }, section: { date: top[2]!, body } };
  } catch { return null; }
}

/** A stripped section released again on top of `files` at `version` (newer than its top heading), dated no earlier than that heading. */
export function reRelease(files: ReleaseFiles, r: { slug: string; version: string; section: ReleaseSection }): ReleaseFiles {
  const top = HEADING.exec(files.changelog);
  if (!top) throw new Error('release: CHANGELOG.md has no "## x.y.z (date)" heading');
  const [ca, cb, cc] = parseSemver(top[1]!);
  const [na, nb, nc] = parseSemver(r.version);
  if (na * 1e12 + nb * 1e6 + nc <= ca * 1e12 + cb * 1e6 + cc) throw new Error(`release: version ${r.version} is not newer than ${top[1]}`);
  const date = r.section.date > top[2]! ? r.section.date : top[2]!;
  const changelog = `${files.changelog.slice(0, top.index)}## ${r.version} (${date})\n${r.section.body.trim()}\n\n${files.changelog.slice(top.index)}`;
  return { ...setVersion(files, r.slug, r.version), changelog };
}

export interface UndoInput {
  slug: string;
  /** Version in game.yaml now. */
  current: string;
  night: string;
  /** Title of the change being undone. */
  title: string;
  /** Its pass id, e.g. 'HAL-012'. */
  pass: string;
  reason: string;
}

/** Adds `Undone: <title> (<pass>): <reason>` under a NEW patch version heading, even if tonight already has one. Versions never go backwards. */
export function undoEntry(files: ReleaseFiles, u: UndoInput): ReleaseFiles {
  const version = bump(u.current, 'patch');
  const text = `Undone: ${oneLine(u.title)} (${oneLine(u.pass)}): ${oneLine(u.reason)}`;
  return applyRelease(files, { slug: u.slug, version, night: u.night, entry: { kind: 'fix', text } });
}

export interface HalTrailers {
  pass: string;
  game: string;
  kind: ChangeKind;
  why: string;
  scoreBefore: number;
  scoreAfter: number;
  version: string;
  run: string;
  /** Undo commits only: the pass being undone. */
  undo?: string;
  reason?: string;
  /** A held "Hal asks" candidate (asks.ts): the implementer's one-line why for its protected change. */
  asks?: string;
}

const KEYS: Array<[keyof HalTrailers, string]> = [
  ['pass', 'Hal-Pass'], ['game', 'Hal-Game'], ['kind', 'Hal-Kind'], ['why', 'Hal-Why'],
  ['scoreBefore', 'Hal-Score-Before'], ['scoreAfter', 'Hal-Score-After'], ['version', 'Hal-Version'], ['run', 'Hal-Run'],
  ['undo', 'Hal-Undo'], ['reason', 'Hal-Reason'], ['asks', 'Hal-Asks'],
];

/** One `Key: value` line per field (optional fields omitted when undefined). Newlines in values become spaces. */
export function formatTrailers(t: HalTrailers): string {
  const lines: string[] = [];
  if (!Number.isFinite(t.scoreBefore) || !Number.isFinite(t.scoreAfter)) throw new Error('release: trailer scores must be finite numbers');
  for (const [f, key] of KEYS) {
    const v = t[f];
    if (v === undefined) continue;
    const val = oneLine(String(v));
    if (!val && !['undo', 'reason', 'asks'].includes(f)) throw new Error(`release: empty value for ${key}`);
    lines.push(`${key}: ${val}`);
  }
  return lines.join('\n');
}

/** Reads Hal trailers from a commit message. Returns null unless all required keys are present and valid. */
export function parseTrailers(message: string): HalTrailers | null {
  const map = new Map<string, string>();
  const last = message.replace(/\s+$/, '').split(/\r?\n[ \t]*\r?\n/).pop() ?? '';
  for (const line of last.split(/\r?\n/)) {
    const m = /^(Hal-[A-Za-z-]+):[ \t]*(.*?)[ \t]*$/.exec(line);
    if (m) map.set(m[1]!, m[2]!);
  }
  const get = (k: string) => map.get(k);
  const kind = get('Hal-Kind');
  const before = Number(get('Hal-Score-Before'));
  const after = Number(get('Hal-Score-After'));
  const need = ['Hal-Pass', 'Hal-Game', 'Hal-Why', 'Hal-Version', 'Hal-Run'].map(get);
  if (need.some((v) => !v) || !SEMVER.test(get('Hal-Version')!) || !['fix', 'tuning', 'polish', 'feature'].includes(kind ?? '')) return null;
  if (!get('Hal-Score-Before') || !get('Hal-Score-After') || !Number.isFinite(before) || !Number.isFinite(after)) return null;
  const out: HalTrailers = {
    pass: get('Hal-Pass')!, game: get('Hal-Game')!, kind: kind as ChangeKind, why: get('Hal-Why')!,
    scoreBefore: before, scoreAfter: after, version: get('Hal-Version')!, run: get('Hal-Run')!,
  };
  if (map.has('Hal-Undo')) out.undo = get('Hal-Undo')!;
  if (map.has('Hal-Reason')) out.reason = get('Hal-Reason')!;
  if (map.has('Hal-Asks')) out.asks = get('Hal-Asks')!;
  return out;
}

/** A run that starts before 6 a.m. belongs to the previous day's night. tzOffsetMinutes is minutes EAST of UTC (e.g. -360 for US Central standard, +540 for Tokyo). */
export function nightOf(date: Date, tzOffsetMinutes: number): string {
  return new Date(date.getTime() + tzOffsetMinutes * 60_000 - 6 * 3_600_000).toISOString().slice(0, 10);
}
