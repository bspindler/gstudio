import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

const html = readFileSync(new URL('../../../games/lanternkeep/index.html', import.meta.url), 'utf8');
const rule = /\.card \.name \{([^}]*)\}/.exec(html)?.[1] ?? '';

describe('lanternkeep plant card name label', () => {
  it('wraps instead of truncating', () => {
    expect(rule).not.toBe('');
    expect(rule).toMatch(/white-space:\s*normal/);
    expect(rule).toMatch(/overflow-wrap:\s*anywhere/);
    expect(rule).not.toMatch(/nowrap|ellipsis|overflow:\s*hidden/);
  });
});
