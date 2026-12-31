import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';

const html = readFileSync(new URL('../../../games/gearhold/index.html', import.meta.url), 'utf8');
const phone = /@media \(max-width: 560px\) \{([\s\S]*?)\n {2}\}/.exec(html)?.[1] ?? '';

describe('gearhold phone health panel', () => {
  it('centres the health bar beside the Integrity number once the label is hidden', () => {
    expect(phone).toMatch(/#hpbox \.bar \{[^}]*grid-row: span 2;[^}]*align-self: center;/);
  });
});
