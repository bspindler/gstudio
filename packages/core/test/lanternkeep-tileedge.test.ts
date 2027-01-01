import { describe, expect, it } from 'vitest';

import { patchTileEdge, TILE_EDGE_STRENGTH, tileEdgeMask } from '../../../games/lanternkeep/tileedge.js';

describe('lanternkeep planting-square edge', () => {
  it('lights only the rim of the tile top', () => {
    expect(tileEdgeMask(0, 0.18, 0)).toBe(0);
    expect(tileEdgeMask(0.25, 0.18, 0.25)).toBe(0);
    for (const [x, z] of [[0.41, 0], [-0.41, 0], [0, 0.41], [0, -0.41]]) {
      expect(tileEdgeMask(x!, 0.18, z!)).toBeGreaterThan(0.9);
    }
  });

  it('leaves the sides of the tile dark', () => {
    expect(tileEdgeMask(0.47, 0, 0)).toBe(0);
    expect(tileEdgeMask(0, -0.18, 0.41)).toBe(0);
  });

  it('stays very faint', () => {
    expect(TILE_EDGE_STRENGTH).toBeGreaterThan(0);
    expect(TILE_EDGE_STRENGTH).toBeLessThanOrEqual(0.15);
  });

  it('adds a steady emissive term to the standard shader', () => {
    const shader = {
      uniforms: {} as Record<string, { value: unknown }>,
      vertexShader: 'void main() {\n#include <begin_vertex>\n}',
      fragmentShader: 'void main() {\n#include <emissivemap_fragment>\n}',
    };
    const colour = {};
    patchTileEdge(shader, colour);
    expect(shader.uniforms.uTileEdge!.value).toBe(colour);
    expect(shader.vertexShader).toContain('vTilePos = position;');
    expect(shader.fragmentShader).toContain('totalEmissiveRadiance += uTileEdge');
    expect(shader.fragmentShader).not.toContain('uTime');
  });
});
