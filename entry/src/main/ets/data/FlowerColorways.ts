// 花朵配色目录（纯 TS）：10 个调色板色 + 每品种 1 个原色，共 10 个 colorway/品种。
// 资产来自 E:\AI\mcp\blender\output\colors\manifest.csv（90 个 GLB）：
// 每品种 = Original + 调色板中排除“最接近原色”的 9 色。
// 不得 import @kit.*；只做键 → 资源路径/色值的纯映射。

export interface FlowerColorwayDef {
  id: string;
  name: string;
  hex: string;
}

/** 原色 colorway 键；每品种都可渲染，不属于全局 10 色调色板。 */
export const ORIGINAL_COLORWAY_ID: string = 'original';

/** 10 色取色器色板（与 MOOD_PICKER_COLOR_IDS 一致，去 mint/sage）。顺序即选择顺序。 */
export const FLOWER_COLORWAY_IDS: string[] = [
  'amber', 'aqua', 'blue', 'coral', 'violet',
  'peach', 'lilac', 'sky', 'rose', 'sand'
];

export const FLOWER_COLORWAY_DEFS: FlowerColorwayDef[] = [
  { id: 'amber', name: '琥珀', hex: '#FFD36E' },
  { id: 'aqua', name: '水青', hex: '#A8CFC0' },
  { id: 'blue', name: '雾蓝', hex: '#AFC5D4' },
  { id: 'coral', name: '珊瑚', hex: '#E8A79C' },
  { id: 'violet', name: '紫藤', hex: '#C3B0D6' },
  { id: 'peach', name: '蜜桃', hex: '#F2C4A8' },
  { id: 'lilac', name: '丁香', hex: '#D8BDE2' },
  { id: 'sky', name: '天青', hex: '#B4D3E0' },
  { id: 'rose', name: '玫瑰', hex: '#F3AAA3' },
  { id: 'sand', name: '沙金', hex: '#E6D3A8' }
];

/** 资产目录里的品种名（colors/<Base>/GardenOfDays_<Base>_<色>.glb）。 */
const ASSET_BASE: Map<string, string> = new Map<string, string>([
  ['daisy', 'Daisy'],
  ['tulip', 'Tulip'],
  ['cosmos', 'Cosmos'],
  ['lavender', 'Lavender'],
  ['lily', 'LilyOfTheValley'],
  ['camellia', 'Camellia'],
  ['forget_me_not', 'ForgetMeNot'],
  ['sakura', 'CherryBlossom'],
  ['bellflower', 'Bellflower']
]);

/** 每种花没有单独调色板文件的颜色（与原色最接近，渲染时回落 Original）。 */
const SKIPPED_PALETTE: Map<string, string> = new Map<string, string>([
  ['daisy', 'sand'],
  ['lily', 'sand'],
  ['cosmos', 'sand'],
  ['sakura', 'rose'],
  ['camellia', 'rose'],
  ['tulip', 'rose'],
  ['lavender', 'violet'],
  ['bellflower', 'violet'],
  ['forget_me_not', 'blue']
]);

/** 原色 hex（manifest.csv 的 Original 行）。 */
const ORIGINAL_HEX: Map<string, string> = new Map<string, string>([
  ['daisy', 'FFF8E9'],
  ['lily', 'FFF8E9'],
  ['cosmos', 'F7E1A0'],
  ['sakura', 'F2B7C6'],
  ['camellia', 'F0B4C3'],
  ['tulip', 'F2B2C2'],
  ['lavender', 'C0A2DE'],
  ['bellflower', 'C6B4E0'],
  ['forget_me_not', 'A9C6EA']
]);

/** 合法调色板色（不含原色）。 */
export function isPaletteColorway(colorId: string): boolean {
  return FLOWER_COLORWAY_IDS.indexOf(colorId) >= 0;
}

/** 该品种没有独立文件的调色板色；无则返回空串。 */
export function skippedPaletteColorOf(flowerId: string): string {
  const skipped: string | undefined = SKIPPED_PALETTE.get(flowerId);
  return skipped === undefined ? '' : skipped;
}

export function flowerAssetBaseOf(flowerId: string): string {
  const base: string | undefined = ASSET_BASE.get(flowerId);
  return base === undefined ? '' : base;
}

/**
 * 语义色 → 可渲染 colorway。
 * - 调色板色有独立文件 → 原样返回；
 * - 该品种跳过该色（与原色最接近）→ original；
 * - 未知色/空色/旧 12 色中的 mint·sage → original。
 */
export function colorwayIdFor(flowerId: string, colorId: string): string {
  if (colorId === ORIGINAL_COLORWAY_ID) {
    return ORIGINAL_COLORWAY_ID;
  }
  if (flowerAssetBaseOf(flowerId).length === 0) {
    return ORIGINAL_COLORWAY_ID;
  }
  if (!isPaletteColorway(colorId)) {
    return ORIGINAL_COLORWAY_ID;
  }
  if (skippedPaletteColorOf(flowerId) === colorId) {
    return ORIGINAL_COLORWAY_ID;
  }
  return colorId;
}

export function colorwayNameOf(colorwayId: string): string {
  if (colorwayId === ORIGINAL_COLORWAY_ID) {
    return '原色';
  }
  for (const def of FLOWER_COLORWAY_DEFS) {
    if (def.id === colorwayId) {
      return def.name;
    }
  }
  return '原色';
}

/** colorway 的十六进制（不含 #）；原色按品种查；未知返回空串。 */
export function colorwayHexOf(flowerId: string, colorwayId: string): string {
  if (colorwayId === ORIGINAL_COLORWAY_ID) {
    const hex: string | undefined = ORIGINAL_HEX.get(flowerId);
    return hex === undefined ? '' : hex;
  }
  for (const def of FLOWER_COLORWAY_DEFS) {
    if (def.id === colorwayId) {
      return def.hex.substring(1);
    }
  }
  return '';
}

/**
 * colorway → rawfile 相对路径。
 * 例：daisy + amber → models/colors/Daisy/GardenOfDays_Daisy_amber.glb
 *     daisy + original → models/colors/Daisy/GardenOfDays_Daisy_Original.glb
 * 未知品种返回空串（由视觉层回落占位花）。
 */
export function colorwayFileOf(flowerId: string, colorwayId: string): string {
  const base: string = flowerAssetBaseOf(flowerId);
  if (base.length === 0) {
    return '';
  }
  const suffix: string = colorwayId === ORIGINAL_COLORWAY_ID ? 'Original' : colorwayId;
  return `models/colors/${base}/GardenOfDays_${base}_${suffix}.glb`;
}

/** 该品种可渲染的 colorway 列表（Original + 9 调色板，顺序稳定）。 */
export function colorwaysOf(flowerId: string): string[] {
  if (flowerAssetBaseOf(flowerId).length === 0) {
    return [ORIGINAL_COLORWAY_ID];
  }
  const out: string[] = [ORIGINAL_COLORWAY_ID];
  const skipped: string = skippedPaletteColorOf(flowerId);
  for (const id of FLOWER_COLORWAY_IDS) {
    if (id !== skipped) {
      out.push(id);
    }
  }
  return out;
}
