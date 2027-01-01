// A faint, steady moonlit rim on the top of each planting square, so the grid reads in the dark.
// Pure: no three.js here. Sizes match the 0.94 x 0.36 rounded tile in scene-three.js.

export const TILE_EDGE_STRENGTH = 0.1;

// where the rim fades in, and where it fades again down the bevel (distance from the tile's middle)
const RISE = [0.34, 0.41], FALL = [0.43, 0.47], TOP = [0.11, 0.16];

const smooth = ([a, b], x) => { const t = Math.max(0, Math.min(1, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
const glsl = ([a, b], x) => `smoothstep(${a}, ${b}, ${x})`;

// 0..1 glow at a point on the tile, in the tile's own coordinates. The shader below is the same sum.
export function tileEdgeMask(x, y, z) {
  const m = Math.max(Math.abs(x), Math.abs(z));
  return smooth(RISE, m) * (1 - 0.5 * smooth(FALL, m)) * smooth(TOP, y);
}

// For material.onBeforeCompile: `colour` is the linear rim colour, already dimmed.
export function patchTileEdge(shader, colour) {
  shader.uniforms.uTileEdge = { value: colour };
  shader.vertexShader = 'varying vec3 vTilePos;\n' + shader.vertexShader.replace('#include <begin_vertex>', '#include <begin_vertex>\nvTilePos = position;');
  shader.fragmentShader = 'uniform vec3 uTileEdge;\nvarying vec3 vTilePos;\n' + shader.fragmentShader.replace('#include <emissivemap_fragment>', `#include <emissivemap_fragment>
    float tileM = max(abs(vTilePos.x), abs(vTilePos.z));
    totalEmissiveRadiance += uTileEdge * ${glsl(RISE, 'tileM')} * (1.0 - 0.5 * ${glsl(FALL, 'tileM')}) * ${glsl(TOP, 'vTilePos.y')};`);
}
