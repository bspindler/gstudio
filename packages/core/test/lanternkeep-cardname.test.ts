import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

const html = readFileSync(new URL('../../../games/lanternkeep/index.html', import.meta.url), 'utf8');
const rule = /\.card \.name \{([^}]*)\}/.exec(html)?.[1] ?? '';

describe('lanternkeep plant card name label', () => {
  it('wraps instead of truncating', () => {
    expect(rule).not.toBe('');
    expect(rule).toMatch(/white-space:\s*normal/);
    expect(rule).not.toMatch(/nowrap|ellipsis|overflow:\s*hidden/);
  });

  it('reserves two lines so the labels below line up across cards', () => {
    const lineHeight = Number(/line-height:\s*([\d.]+)/.exec(rule)?.[1]);
    const height = Number(/(?<![-\w])height:\s*([\d.]+)em/.exec(rule)?.[1]);
    expect(height).toBeCloseTo(2 * lineHeight);
  });

  it('never breaks inside a word and keeps the font at 9.5px or larger', () => {
    expect(rule).toMatch(/overflow-wrap:\s*normal/);
    expect(rule).not.toMatch(/anywhere|break-all|break-word/);
    expect(rule).toMatch(/letter-spacing:\s*-/);
    expect(Number(/font-size:\s*([\d.]+)px/.exec(rule)?.[1])).toBeGreaterThanOrEqual(9.5);
  });
});
