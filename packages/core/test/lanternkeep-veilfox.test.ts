import { describe, expect, it } from 'vitest';

import { endlessLevel } from '../../../games/lanternkeep/lib/endless.js';
import { LEVELS } from '../../../games/lanternkeep/lib/levels.js';
import { ENEMIES, TOWER_ORDER, callWave, createGame, place, step, type Group, type Level } from '../../../games/lanternkeep/lib/sim.js';

type Def = { name: string; tip: string; veil: { reach: number; every: number; dark: number } };
const DEF = (ENEMIES as unknown as Record<string, Def>).veilfox!;

function lane(): Level {
  return { name: 't', intro: '', lives: 20, gold: 1000, towers: [...TOWER_ORDER], paths: [[[0, 5], [8, 5]]], waves: [[['veilfox', 1, 1]]] as unknown as Group[][] };
}

// runs until the fox is on a dark stretch, then reports whether a plant at (c, r) hurt it during that stretch
function hurtInDark(c: number, r: number): boolean {
  const g = createGame(lane());
  place(g, 'glowcap', c, r);
  callWave(g);
  let prev = Infinity;
  for (let i = 0; i < 3000 && g.phase === 'wave'; i++) {
    step(g);
    const f = g.enemies[0] as unknown as { hp: number; veiled?: boolean } | undefined;
    if (!f) break;
    if (f.veiled && f.hp < prev) return true;
    prev = f.hp;
  }
  return false;
}

describe('lanternkeep: Veilfox', () => {
  it('has a name and a tip', () => {
    expect(DEF.name).toBe('Veilfox');
    expect(DEF.tip.length).toBeGreaterThan(10);
  });

  it('is hidden from a far plant but not a close one on a dark stretch', () => {
    // road runs along row 5; a plant two rows away sees the fox only while it is lit
    expect(hurtInDark(4, 4)).toBe(true); // 1 cell off the road: inside reach
    expect(hurtInDark(4, 7)).toBe(false); // 2 cells off: out of reach (range 2.3) when veiled
  });

  it('is absent from the story nights and only joins Night Watch from night 21', () => {
    for (const l of LEVELS) expect(l.waves.flat().some((gr) => (gr[0] as string) === 'veilfox')).toBe(false);
    const waves = endlessLevel().waves as unknown as [string, number][][];
    for (const [i, w] of waves.entries()) if (i < 20) expect(w.some(([t]) => t === 'veilfox'), `wave ${i}`).toBe(false);
    expect(waves[20]!.some(([t]) => t === 'veilfox')).toBe(true);
  });
});
