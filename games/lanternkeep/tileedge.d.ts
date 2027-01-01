export declare const TILE_EDGE_STRENGTH: number;
export declare function tileEdgeMask(x: number, y: number, z: number): number;
export declare function patchTileEdge(
  shader: { uniforms: Record<string, { value: unknown }>; vertexShader: string; fragmentShader: string },
  colour: unknown,
): void;
