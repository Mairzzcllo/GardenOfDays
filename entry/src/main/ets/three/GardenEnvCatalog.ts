// 纯 TS 环境视觉目录：逻辑键 → 资源路径与三角面元数据的唯一映射。
// 不得 import @kit.*（Vitest 覆盖）；资源命名见 docs/渲染与美术管线.md §12。
import { GardenEnvPart } from './pure/envLayout';

export { GardenEnvPart };

export interface GardenEnvEntry {
  part: GardenEnvPart;
  nodeName: string;
  lodFiles: string[];
  tris: number[];
}

const ENV_TRIS: Map<GardenEnvPart, number[]> = new Map<GardenEnvPart, number[]>([
  ['lawn', [70, 24, 4]],
  ['bed', [100, 60, 40]],
  ['tuft', [60, 28, 10]],
  ['stone', [64, 48, 32]],
  ['marker', [26, 26, 26]],
  ['ridge', [48, 48, 48]]
]);

const PARTS: GardenEnvPart[] = ['lawn', 'bed', 'tuft', 'stone', 'marker', 'ridge'];

function filesFor(part: GardenEnvPart): string[] {
  const out: string[] = [];
  for (let lod = 0; lod < 3; lod++) {
    if (part === 'ridge') {
      out.push('models/env/garden_ridge_lod0.glb');
    } else {
      out.push(`models/env/garden_${part}_lod${lod}.glb`);
    }
  }
  return out;
}

function trisFor(part: GardenEnvPart): number[] {
  const tris: number[] | undefined = ENV_TRIS.get(part);
  if (tris === undefined) {
    return [0, 0, 0];
  }
  return [tris[0], tris[1], tris[2]];
}

export class GardenEnvCatalog {
  static parts(): GardenEnvPart[] {
    const out: GardenEnvPart[] = [];
    for (let i = 0; i < PARTS.length; i++) {
      out.push(PARTS[i]);
    }
    return out;
  }

  static entry(part: GardenEnvPart): GardenEnvEntry {
    const safe: GardenEnvPart = PARTS.indexOf(part) >= 0 ? part : 'lawn';
    return {
      part: safe,
      nodeName: `garden_${safe}`,
      lodFiles: filesFor(safe),
      tris: trisFor(safe)
    };
  }

  static fileFor(part: GardenEnvPart, lod: number): string {
    const files: string[] = filesFor(part);
    const index: number = lod >= 0 && lod < files.length ? lod : 0;
    return files[index];
  }

  static trisFor(part: GardenEnvPart, lod: number): number {
    const tris: number[] = trisFor(part);
    const index: number = lod >= 0 && lod < tris.length ? lod : 0;
    return tris[index];
  }

  static isKnown(part: string): boolean {
    return PARTS.indexOf(part as GardenEnvPart) >= 0;
  }
}
