// The play view must never show before the level behind it has been drawn.
import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

const html = readFileSync(new URL('../../../games/gearhold/index.html', import.meta.url), 'utf8');
const body = (name: string) => html.match(new RegExp(`\\nfunction ${name}\\([^]*?\\n}\\n`))?.[0] ?? '';

describe('gearhold first frame', () => {
  it('warms up a freshly built level before the frame that is shown', () => {
    expect(body('loadLevel')).toMatch(/buildGfx\(\);\s*coldLevel = true;/);
    expect(body('render')).toMatch(/if \(coldLevel\) \{ coldLevel = false; render\(now\); \}/);
  });

  it('draws the play view in the same task that reveals the HUD', () => {
    const start = body('startLevel');
    expect(start.indexOf('render(performance.now())')).toBeGreaterThan(start.indexOf("$('hud').hidden = false"));
  });

  it('does not draw while loading, so a robot run that never renders stays unchanged', () => {
    expect(body('loadLevel')).not.toContain('render(');
  });
});
