import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

const html = readFileSync(new URL('../../../games/hyperline/index.html', import.meta.url), 'utf8');
const audioSrc = readFileSync(new URL('../../../games/hyperline/audio.js', import.meta.url), 'utf8');

describe('hyperline near-miss graze', () => {
  it('has a quiet tick in the audio mix', () => {
    expect(audioSrc).toMatch(/tick\(\)\s*\{\s*tone\(/);
  });
  it('sparks cyan at the feet and never shakes the camera on a near event', () => {
    const block = html.slice(html.indexOf("case 'near':"), html.indexOf("case 'pad':"));
    expect(block).toContain('audio.tick()');
    expect(block).toMatch(/spawn\(cxw, [^)]*'#22F0FF'/);
    expect(block).not.toMatch(/shake|kick\(/);
  });
});
