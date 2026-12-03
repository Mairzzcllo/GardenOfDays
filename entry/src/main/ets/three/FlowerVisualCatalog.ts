// 纯 TS 视觉目录：逻辑键 → 资源路径的唯一映射。不得 import @kit.*。
import { AnimationKeys, DayStatus, MOOD_COLOR_IDS, FlowerRarity } from '../data/Dto';
import {
  canonicalFlowerId,
  FLOWER_DEFS,
  FLOWER_IDS,
  FlowerContentDef,
  flowerContentOf
} from '../data/FlowerDefs';
import {
  colorwayFileOf,
  colorwayIdFor,
  ORIGINAL_COLORWAY_ID
} from '../data/FlowerColorways';
import { FlowerVisual } from './Garden3D';

export interface FlowerVisualEntry {
  flowerId: string;
  name: string;
  meaning: string;
  rarity: FlowerRarity;
  lodFiles: string[];
  materialKey: string;
  glowKey: string;
  animKeys: AnimationKeys;
}

export const PLACEHOLDER_FLOWER_ID: string = 'flower_placeholder';

const VARIANT_COUNT: number = 3;

const WITHERED_MATERIAL_KEY: string = 'mat_daisy_withered';

/** 3 色变体按档位拆分 GLB（M5 雏菊资产），仅旧占位花与枯萎使用。 */
function variantLodFiles(variant: number): string[] {
  const out: string[] = [];
  for (let lod = 0; lod < 3; lod++) {
    out.push(`models/flower_daisy_c${variant}_lod${lod}.glb`);
  }
  return out;
}

function witheredLodFiles(): string[] {
  const out: string[] = [];
  for (let lod = 0; lod < 3; lod++) {
    out.push(`models/flower_daisy_withered_lod${lod}.glb`);
  }
  return out;
}

const PLACEHOLDER_LOD_FILES: string[] = variantLodFiles(0);

const PLACEHOLDER_GLOW_KEY: string = 'glow_placeholder';

const PLACEHOLDER_ANIM_KEYS: AnimationKeys = {
  grow: 'grow',
  idle: 'idle',
  withered: 'withered'
};

/** 九种真实花各一个静态 GLB；三档 LOD 暂复用同一文件。 */
const SPECIES_FILES: Map<string, string[]> = new Map<string, string[]>([
  ['daisy', ['models/flower_daisy.glb', 'models/flower_daisy.glb', 'models/flower_daisy.glb']],
  ['tulip', ['models/flower_tulip.glb', 'models/flower_tulip.glb', 'models/flower_tulip.glb']],
  ['cosmos', ['models/flower_cosmos.glb', 'models/flower_cosmos.glb', 'models/flower_cosmos.glb']],
  ['lavender', ['models/flower_lavender.glb', 'models/flower_lavender.glb', 'models/flower_lavender.glb']],
  ['lily', ['models/flower_lily.glb', 'models/flower_lily.glb', 'models/flower_lily.glb']],
  ['camellia', ['models/flower_camellia.glb', 'models/flower_camellia.glb', 'models/flower_camellia.glb']],
  ['forget_me_not', [
    'models/flower_forget_me_not.glb',
    'models/flower_forget_me_not.glb',
    'models/flower_forget_me_not.glb'
  ]],
  ['sakura', ['models/flower_sakura.glb', 'models/flower_sakura.glb', 'models/flower_sakura.glb']],
  ['bellflower', [
    'models/flower_bellflower.glb',
    'models/flower_bellflower.glb',
    'models/flower_bellflower.glb'
  ]]
]);

function copyStrings(values: string[]): string[] {
  const out: string[] = [];
  for (const value of values) {
    out.push(value);
  }
  return out;
}

function copyAnimKeys(keys: AnimationKeys): AnimationKeys {
  return { grow: keys.grow, idle: keys.idle, withered: keys.withered };
}

/** 3 色材质变体键；GLB 已按变体拆文件，材质键与文件名保持一致。 */
function materialKeyOf(variant: number): string {
  return `mat_daisy_c${variant}`;
}

function placeholderEntry(): FlowerVisualEntry {
  return {
    flowerId: PLACEHOLDER_FLOWER_ID,
    name: '光之花',
    meaning: '把今天种成花',
    rarity: 'common',
    lodFiles: copyStrings(PLACEHOLDER_LOD_FILES),
    materialKey: materialKeyOf(0),
    glowKey: PLACEHOLDER_GLOW_KEY,
    animKeys: copyAnimKeys(PLACEHOLDER_ANIM_KEYS)
  };
}

function speciesLodFiles(flowerId: string): string[] {
  const files: string[] | undefined = SPECIES_FILES.get(flowerId);
  if (files === undefined) {
    return copyStrings(PLACEHOLDER_LOD_FILES);
  }
  return copyStrings(files);
}

/** M4 内容品种：名称/花语/稀有度取自 FlowerDefs，视觉资源为 90 色 colorway（默认原色）。 */
function contentEntry(content: FlowerContentDef): FlowerVisualEntry {
  const fallbackFiles: string[] = speciesLodFiles(content.id);
  const originalFile: string = colorwayFileOf(content.id, ORIGINAL_COLORWAY_ID);
  const lodFiles: string[] = originalFile.length > 0
    ? [originalFile, originalFile, originalFile]
    : fallbackFiles;
  return {
    flowerId: content.id,
    name: content.name,
    meaning: content.meaning,
    rarity: content.rarity,
    lodFiles: lodFiles,
    materialKey: `mat_${content.id}_${ORIGINAL_COLORWAY_ID}`,
    glowKey: PLACEHOLDER_GLOW_KEY,
    animKeys: copyAnimKeys(PLACEHOLDER_ANIM_KEYS)
  };
}

const ENTRIES: Map<string, FlowerVisualEntry> = new Map<string, FlowerVisualEntry>();
for (const def of FLOWER_DEFS) {
  ENTRIES.set(def.id, contentEntry(flowerContentOf(def.id)));
}

export class FlowerVisualCatalog {
  private static fallbackLogged: boolean = false;

  /** 未知品种回落到占位条目；不抛错，只记一次日志。 */
  static entry(flowerId: string): FlowerVisualEntry {
    if (flowerId === PLACEHOLDER_FLOWER_ID) {
      return placeholderEntry();
    }
    const canonical: string = canonicalFlowerId(flowerId);
    const found: FlowerVisualEntry | undefined = ENTRIES.get(canonical);
    if (found !== undefined) {
      return found;
    }
    FlowerVisualCatalog.logFallback();
    return placeholderEntry();
  }

  static resolve(flowerId: string, colorId: string): FlowerVisual {
    return FlowerVisualCatalog.resolveFor(flowerId, colorId, 'bloomed');
  }

  /**
   * 九种真实花按 (flowerId,colorId) 选 90 色 colorway GLB；跳过的色回落 Original。
   * 枯萎仍走独立雏菊资产（各品种枯萎美术待补），占位花维持原 3 色逻辑。
   */
  static resolveFor(flowerId: string, colorId: string, status: DayStatus): FlowerVisual {
    const canonical: string = canonicalFlowerId(flowerId);
    const entry: FlowerVisualEntry = FlowerVisualCatalog.entry(canonical);
    const knownColor: boolean = MOOD_COLOR_IDS.indexOf(colorId) >= 0;
    if (!knownColor) {
      FlowerVisualCatalog.logFallback();
    }
    const withered: boolean = status === 'withered';
    if (withered) {
      const witheredFiles: string[] = witheredLodFiles();
      return {
        flowerId: entry.flowerId,
        glbKey: witheredFiles[0],
        lodKeys: witheredFiles,
        materialKey: WITHERED_MATERIAL_KEY,
        glowKey: entry.glowKey,
        animKeys: copyAnimKeys(entry.animKeys),
        colorId: colorId
      };
    }
    if (entry.flowerId === PLACEHOLDER_FLOWER_ID) {
      const variant: number = knownColor ? FlowerVisualCatalog.variantOf(colorId) : 0;
      const files: string[] = variantLodFiles(variant);
      return {
        flowerId: entry.flowerId,
        glbKey: files[0],
        lodKeys: files,
        materialKey: materialKeyOf(variant),
        glowKey: entry.glowKey,
        animKeys: copyAnimKeys(entry.animKeys),
        colorId: colorId
      };
    }
    const colorway: string = colorwayIdFor(canonical, colorId);
    const colorFile: string = colorwayFileOf(canonical, colorway);
    if (colorFile.length > 0) {
      return {
        flowerId: entry.flowerId,
        glbKey: colorFile,
        lodKeys: [colorFile, colorFile, colorFile],
        materialKey: `mat_${canonical}_${colorway}`,
        glowKey: entry.glowKey,
        animKeys: copyAnimKeys(entry.animKeys),
        colorId: colorId
      };
    }
    return {
      flowerId: entry.flowerId,
      glbKey: entry.lodFiles[0],
      lodKeys: copyStrings(entry.lodFiles),
      materialKey: entry.materialKey,
      glowKey: entry.glowKey,
      animKeys: copyAnimKeys(entry.animKeys),
      colorId: colorId
    };
  }

  /** 9 个内容品种，顺序与 FlowerDefs/FLOWER_IDS 一致；不含占位别称。 */
  static ids(): string[] {
    return copyStrings(FLOWER_IDS);
  }

  /** 12 色按 MOOD_COLOR_IDS 顺序均分到 0..2；未知色回落 0，不读时间/随机。 */
  static variantOf(colorId: string): number {
    const index: number = MOOD_COLOR_IDS.indexOf(colorId);
    if (index < 0) {
      return 0;
    }
    const variant: number = Math.floor((index * VARIANT_COUNT) / MOOD_COLOR_IDS.length);
    if (variant < 0) {
      return 0;
    }
    if (variant >= VARIANT_COUNT) {
      return VARIANT_COUNT - 1;
    }
    return variant;
  }

  private static logFallback(): void {
    if (FlowerVisualCatalog.fallbackLogged) {
      return;
    }
    FlowerVisualCatalog.fallbackLogged = true;
    console.log('[GOD] visual fallback');
  }
}
