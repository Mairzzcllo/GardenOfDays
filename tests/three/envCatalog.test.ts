import { describe, expect, it } from 'vitest';
import { GardenEnvCatalog } from '../../entry/src/main/ets/three/GardenEnvCatalog';

describe('GardenEnvCatalog', () => {
  it('parts 顺序固定且包含 6 个环境件', () => {
    expect(GardenEnvCatalog.parts()).toEqual(['lawn', 'bed', 'tuft', 'stone', 'marker', 'ridge']);
  });

  it('fileFor 生成 models/env 路径，ridge 固定 lod0', () => {
    expect(GardenEnvCatalog.fileFor('lawn', 0)).toBe('models/env/garden_lawn_lod0.glb');
    expect(GardenEnvCatalog.fileFor('bed', 2)).toBe('models/env/garden_bed_lod2.glb');
    expect(GardenEnvCatalog.fileFor('ridge', 0)).toBe('models/env/garden_ridge_lod0.glb');
    expect(GardenEnvCatalog.fileFor('ridge', 2)).toBe('models/env/garden_ridge_lod0.glb');
  });

  it('trisFor 与美术产出预算一致', () => {
    expect(GardenEnvCatalog.trisFor('lawn', 0)).toBe(70);
    expect(GardenEnvCatalog.trisFor('bed', 1)).toBe(60);
    expect(GardenEnvCatalog.trisFor('tuft', 2)).toBe(10);
    expect(GardenEnvCatalog.trisFor('stone', 0)).toBe(64);
    expect(GardenEnvCatalog.trisFor('marker', 0)).toBe(26);
    expect(GardenEnvCatalog.trisFor('ridge', 0)).toBe(48);
  });

  it('未知 lod 回落 lod0，未知 part 回落 lawn', () => {
    expect(GardenEnvCatalog.fileFor('lawn', 9)).toBe('models/env/garden_lawn_lod0.glb');
    expect(GardenEnvCatalog.trisFor('lawn', -1)).toBe(70);
    const entry = GardenEnvCatalog.entry('unknown' as 'lawn');
    expect(entry.part).toBe('lawn');
    expect(entry.nodeName).toBe('garden_lawn');
  });

  it('entry 暴露节点名与三档文件', () => {
    const entry = GardenEnvCatalog.entry('tuft');
    expect(entry.nodeName).toBe('garden_tuft');
    expect(entry.lodFiles).toHaveLength(3);
    expect(entry.lodFiles[2]).toBe('models/env/garden_tuft_lod2.glb');
  });
});
