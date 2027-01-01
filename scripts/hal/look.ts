// The look review: before Hal keeps a change, a Claude that did not build it compares pictures of main and of the change,
// and a change that clearly looks worse is thrown out (candidate.ts step 7b). Scores cannot see an ugly picture.
import { lstatSync, readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { extractJson } from './run-util.js';

export type Look = { verdict: 'better' | 'same' | 'worse'; note: string };
/** One place in the game. No `before`: main's pictures do not have it (a new level). */
export type PicturePair = { name: string; before?: string; after: string };

export const LOOK_TIMEOUT_MS = 10 * 60_000;
/** Pairs shown at most, so a game with a picture for each level stays cheap. */
export const MAX_PAIRS = 12;
/** The game being judged names these files, and the names go into the prompt: nothing but plain path words. */
const PICTURE = /^[\w-]+(?:\.[\w-]+)*\.(?:png|jpe?g)$/, FOLDER = /^[\w-]+$/;

/** Picture files under `dir` by relative path, sorted. Links are never followed: one could point outside the folder. */
function pictures(dir: string, rel = ''): string[] {
  let names: string[];
  try { if (!lstatSync(join(dir, rel)).isDirectory()) return []; names = readdirSync(join(dir, rel)).sort(); } catch { return []; }
  return names.flatMap((n) => {
    const p = rel ? `${rel}/${n}` : n, st = lstatSync(join(dir, p));
    return st.isDirectory() && FOLDER.test(n) ? pictures(dir, p) : st.isFile() && PICTURE.test(n) ? [p] : [];
  });
}

/** The places whose picture changed, or is new. */
export function pairPictures(beforeDir: string, afterDir: string): PicturePair[] {
  const had = new Set(pictures(beforeDir));
  return pictures(afterDir).flatMap((name): PicturePair[] => {
    const before = join(beforeDir, name), after = join(afterDir, name);
    if (!had.has(name)) return [{ name, after }];
    return readFileSync(before).equals(readFileSync(after)) ? [] : [{ name, before, after }];
  }).slice(0, MAX_PAIRS);
}

/** The reviewer's reply, or null if it does not match its contract. */
export function parseLook(text: string): Look | null {
  const v = extractJson(text) as Record<string, unknown> | null;
  if (!v || typeof v !== 'object' || typeof v.note !== 'string' || !v.note.trim()) return null;
  if (v.verdict !== 'better' && v.verdict !== 'same' && v.verdict !== 'worse') return null;
  return { verdict: v.verdict, note: v.note.replace(/\s+/g, ' ').trim().slice(0, 400) };
}
