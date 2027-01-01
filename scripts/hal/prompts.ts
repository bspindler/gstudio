// Hal's role prompts: plain Markdown in scripts/hal/prompts/ with {{placeholders}}. Secrets and env values never go in.
import { existsSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

/** `implementer-fix` is appended to the implementer prompt for a fix round after failed checks (candidate.ts). */
export type PromptRole = 'planner' | 'implementer' | 'implementer-fix' | 'reviewer' | 'director';

/** The inputs each template takes. Callers must supply every one. */
export const ROLE_PLACEHOLDERS: Record<PromptRole, readonly string[]> = {
  planner: ['games', 'gameBriefs', 'scores', 'ledger', 'screens', 'controls', 'consoleErrors', 'changelogs', 'notes', 'feedback', 'approvals', 'stagnation', 'lessons', 'held', 'budget'],
  implementer: ['game', 'gameBrief', 'scorers', 'ticket'],
  'implementer-fix': ['round', 'rounds', 'failure'],
  reviewer: ['game', 'gameBrief', 'change', 'pictures'],
  director: ['results', 'notes', 'stagnation', 'feedback', 'lessons'],
};

export const placeholders = (template: string): string[] => [...new Set([...template.matchAll(/\{\{(\w+)\}\}/g)].map((m) => m[1]!))];

/** Breaks up runs of 3+ backticks (with zero-width spaces) so a data value can never close the fenced block it sits in. */
const defang = (v: string) => v.replace(/`{3,}/g, (m) => m.split('').join('\u200b'));

/** Replaces each {{name}} in one pass (values are never re-expanded). Throws if any placeholder has no value. */
export function renderPrompt(template: string, vars: Record<string, string>): string {
  const missing = placeholders(template).filter((k) => !Object.hasOwn(vars, k));
  if (missing.length) throw new Error(`prompt is missing values for: ${missing.join(', ')}`);
  return template.replace(/\{\{(\w+)\}\}/g, (_m, k: string) => defang(vars[k]!));
}

export const loadPrompt = (role: PromptRole): string =>
  readFileSync(fileURLToPath(new URL(`./prompts/${role}.md`, import.meta.url)), 'utf8');

/** What a role must know about one game that is unlike the others (prompts/games/<slug>.md); empty for the rest. */
export function gameBrief(game: string): string {
  if (!/^[a-z0-9][a-z0-9-]*$/.test(game)) return '';
  const f = fileURLToPath(new URL(`./prompts/games/${game}.md`, import.meta.url));
  return existsSync(f) ? readFileSync(f, 'utf8').trim() : '';
}

/**
 * `asks`: "Hal asks" (asks.ts). The game change is built, and the implementer wrote the protected (judge) change it
 * needs as a unified diff in hal-asks.patch; this is its one-line why. Hal holds the result for Brian.
 */
export type ImplementerOutput = { changelog: string; summary: string; blocked?: string; asks?: string };

/** The last top-level JSON object in the text, validated against the implementer contract; null if none or invalid. */
export function parseImplementerOutput(text: string): ImplementerOutput | null {
  let found: unknown;
  for (let start = text.indexOf('{'); start !== -1; start = text.indexOf('{', start + 1)) {
    for (let end = text.indexOf('}', start); end !== -1; end = text.indexOf('}', end + 1)) {
      try {
        const v = JSON.parse(text.slice(start, end + 1));
        if (v && typeof v === 'object' && !Array.isArray(v)) found = v;
        start = end; // skip past this object so nested ones are not taken
        break;
      } catch { /* keep growing */ }
    }
  }
  if (!found) return null;
  const o = found as Record<string, unknown>;
  const line = (x: unknown): x is string => typeof x === 'string' && x.trim() !== '' && !/[\r\n]/.test(x);
  // An empty or null `blocked` is "not blocked": models echo the contract example's field back empty (HAL-021..030).
  const isBlank = (x: unknown) => x === null || (typeof x === 'string' && x.trim() === '');
  if (o.blocked !== undefined && !isBlank(o.blocked)) return line(o.blocked) ? { changelog: line(o.changelog) ? o.changelog : '', summary: line(o.summary) ? o.summary : '', blocked: o.blocked } : null;
  if (!(line(o.changelog) && line(o.summary))) return null;
  if (o.asks !== undefined && !isBlank(o.asks)) return line(o.asks) ? { changelog: o.changelog, summary: o.summary, asks: o.asks } : null;
  return { changelog: o.changelog, summary: o.summary };
}
