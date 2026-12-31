import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

const src = readFileSync(new URL('../../../games/hyperline/render3d.js', import.meta.url), 'utf8');

describe('hyperline: the raised spike marker stays magenta', () => {
  it('is drawn without additive blending, so strokes over cyan blocks do not sum to white under bloom', () => {
    expect(src).toMatch(/segs\(leeMark\(o\.x \+ 0\.4\), HAZ, 3\.4, 0\.8 \+ 0\.2 \* Math\.sin\(t \* 9\), false\)/);
  });
});
