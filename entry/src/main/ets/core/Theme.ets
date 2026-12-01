/**
 * M1 设计 token 契约：颜色、字号、间距、圆角、阴影、时长集中定义。
 * 页面不得硬编码色值/字号；新增 token 先改本文件，再同步 base/element/color.json。
 * 设计基准：Soft 3D Botanical（奶油陶瓷 + 植物薄荷 + 阳光金），文档 docs/design/Mint-Sunshine-设计系统.md。
 * 表面色带 alpha，用于让云海背景透出（#AARRGGBB）；纯色底用 CREAM_* 与 MINT_*。
 */
export class ThemeColor {
  // ---------------------------------------------------------------- 基础色板（规范原值）

  /** 薄荷绿：主交互色。 */
  static readonly MINT: string = '#91B77F';
  static readonly MINT_LIGHT: string = '#B8D9B4';
  static readonly MINT_SOFT: string = '#EAF2E4';
  /** 深植物绿：标题与重要文字。 */
  static readonly MINT_DEEP: string = '#55745A';
  /** 柔鼠尾草绿：次级强调、装饰。 */
  static readonly SOFT_SAGE: string = '#A4BD82';

  /** 奶油白：页面与容器底色。 */
  static readonly CREAM_BG: string = '#FFF9EB';
  static readonly CREAM_SURFACE: string = '#FFF0D7';
  static readonly CREAM_CARD: string = '#FFF9EB';
  static readonly WARM_BEIGE: string = '#EBCDAE';

  /** 阳光金：奖励、成就、特殊日期。 */
  static readonly SUNSHINE: string = '#FFD36E';
  static readonly SUNSHINE_LIGHT: string = '#FFE7A3';
  static readonly SUNSHINE_DEEP: string = '#F5B942';

  /** 樱花粉：只用于花朵与少量情绪化装饰。 */
  static readonly SAKURA: string = '#F3AAA3';
  static readonly SAKURA_LIGHT: string = '#F9D6DC';

  // ---------------------------------------------------------------- 语义色（页面只用这些）

  /** 云海背景加载失败时的兜底底色。 */
  static readonly BG_ROOT: string = '#FFF6E7';
  /** 卡片/药丸底色：90% 奶油白，透出天空。 */
  static readonly BG_SURFACE: string = '#E6FFF9EB';
  static readonly BG_SURFACE_ALT: string = '#E6FFF0D7';
  /** 弹窗与浮层：更实的奶油白。 */
  static readonly BG_RAISED: string = '#F5FFFCF2';
  static readonly BG_CONTROL: string = '#E6F7E7D2';
  static readonly BG_EDGE: string = '#E3EDD9';
  static readonly BG_SELECTED: string = '#E6EDF4E4';
  static readonly BG_ACCENT_SOFT: string = '#F0FFE7A3';
  /** 覆盖层药丸底色（日期标签/调试 HUD），半透明白。 */
  static readonly BG_OVERLAY: string = '#D9FFF9EB';

  static readonly BORDER: string = '#F1D9B8';
  static readonly BORDER_SOFT: string = '#F4E5CC';
  static readonly BORDER_ACCENT: string = '#FFD36E';
  /** 弹窗遮罩（唯一）：半透明暖褐，避免纯黑。 */
  static readonly MASK: string = '#5C4A3524';

  static readonly TEXT_PRIMARY: string = '#4F6B54';
  /** 薄荷底上的文字：深植物绿。 */
  static readonly TEXT_ON_PRIMARY: string = '#3F5B46';
  /** 深色填充（危险/遮罩）上的文字：奶油白。 */
  static readonly TEXT_ON_FILLED: string = '#FFF9EB';
  static readonly TEXT_SECONDARY: string = '#6C8269';
  static readonly TEXT_TERTIARY: string = '#7C927A';
  static readonly TEXT_MUTED: string = '#8FA48A';
  static readonly TEXT_FAINT: string = '#A4B8A0';
  static readonly TEXT_DIM: string = '#B4C4AE';
  static readonly TEXT_DISABLED: string = '#C6D0BE';

  /** 可读的金色文本；SUN 用于填充（太阳、选中点）。 */
  static readonly ACCENT: string = '#B4802A';
  static readonly ACCENT_DIM: string = '#C79A4A';
  static readonly SUN: string = '#FFD36E';
  static readonly SUN_CORE: string = '#FFE7A3';
  static readonly PRIMARY: string = '#91B77F';
  static readonly PRIMARY_DEEP: string = '#71976A';
  static readonly SUCCESS: string = '#6E9A64';
  static readonly DANGER: string = '#D98A7A';
  static readonly WARNING: string = '#B4802A';

  // ---------------------------------------------------------------- 开屏 / 引导（Penpot 原型 01–03 原值）

  /** 开屏与引导页标题。 */
  static readonly ONBOARD_TITLE: string = '#3E5A48';
  /** 开屏副标题（Garden of Days）。 */
  static readonly ONBOARD_SUBTITLE: string = '#86A48F';
  /** 引导页正文两行。 */
  static readonly ONBOARD_BODY: string = '#7F9A87';
  /** 引导进度圆点：未选中 / 选中。 */
  static readonly ONBOARD_DOT: string = '#B8CDB3';
  static readonly ONBOARD_DOT_ACTIVE: string = '#F5D78E';
  /** 引导末页「进入花园」实心按钮。 */
  static readonly ONBOARD_BUTTON: string = '#6E9B7E';
  static readonly ONBOARD_BUTTON_TEXT: string = '#FFFFFF';
}

/**
 * 奶油纸张材质（卡片 / 选项 / 列表）：比按钮更平，靠底部边缘与内高光体现厚度。
 * 页面上不要再手写这些色值。
 */
export class ThemePaper {
  /** 04 主体填充。 */
  static readonly BODY: string = '#FFF9EB';
  /** 02 底部边缘：浅米色，轻微厚度。 */
  static readonly EDGE: string = '#F3E2C6';
  /** 03 外描边：细腻暖米色。 */
  static readonly OUTLINE: string = '#F1D9B8';
  /** 05 内部高光：非常轻微的顶部亮度变化。 */
  static readonly HIGHLIGHT: string = '#8CFFFFFF';
  /** 列表分隔线。 */
  static readonly DIVIDER: string = '#F0DFC4';
  /** 选项默认 / 选中主体。 */
  static readonly OPTION_BODY: string = '#FFF9EB';
  static readonly OPTION_BODY_ON: string = '#EEF5E5';
  /** 选项底部厚度。 */
  static readonly OPTION_EDGE: string = '#EBD8BC';
}

/** 12 色板（与 data/Dto.MOOD_COLOR_IDS 顺序一致）；页面只经 colorOf 取色。 */
export class ThemeMoodColor {
  static readonly AMBER: string = '#FFD36E';
  static readonly AQUA: string = '#A8CFC0';
  static readonly BLUE: string = '#AFC5D4';
  static readonly CORAL: string = '#E8A79C';
  static readonly VIOLET: string = '#C3B0D6';
  static readonly MINT: string = '#91B77F';
  static readonly PEACH: string = '#F2C4A8';
  static readonly LILAC: string = '#D8BDE2';
  static readonly SKY: string = '#B4D3E0';
  static readonly ROSE: string = '#F3AAA3';
  static readonly SAND: string = '#E6D3A8';
  static readonly SAGE: string = '#A4BD82';

  static colorOf(colorId: string): string {
    if (colorId === 'amber') {
      return ThemeMoodColor.AMBER;
    }
    if (colorId === 'aqua') {
      return ThemeMoodColor.AQUA;
    }
    if (colorId === 'blue') {
      return ThemeMoodColor.BLUE;
    }
    if (colorId === 'coral') {
      return ThemeMoodColor.CORAL;
    }
    if (colorId === 'violet') {
      return ThemeMoodColor.VIOLET;
    }
    if (colorId === 'mint') {
      return ThemeMoodColor.MINT;
    }
    if (colorId === 'peach') {
      return ThemeMoodColor.PEACH;
    }
    if (colorId === 'lilac') {
      return ThemeMoodColor.LILAC;
    }
    if (colorId === 'sky') {
      return ThemeMoodColor.SKY;
    }
    if (colorId === 'rose') {
      return ThemeMoodColor.ROSE;
    }
    if (colorId === 'sand') {
      return ThemeMoodColor.SAND;
    }
    if (colorId === 'sage') {
      return ThemeMoodColor.SAGE;
    }
    return ThemeMoodColor.AMBER;
  }
}

export class ThemeFont {
  static readonly DISPLAY: number = 30;
  /** 开屏 / 引导主标题（原型 26vp）。 */
  static readonly HERO: number = 26;
  static readonly TITLE: number = 20;
  static readonly HEADLINE: number = 17;
  static readonly BODY: number = 14;
  static readonly LABEL: number = 13;
  static readonly CAPTION: number = 12;
  static readonly MICRO: number = 11;
  static readonly TINY: number = 10;
}

export class ThemeSpace {
  static readonly XS: number = 2;
  static readonly SM: number = 4;
  static readonly MD: number = 6;
  static readonly LG: number = 8;
  static readonly XL: number = 10;
  static readonly XXL: number = 12;
  static readonly SECTION: number = 16;
  static readonly PAGE: number = 16;
  static readonly PAGE_WIDE: number = 20;
}

export class ThemeRadius {
  static readonly SM: number = 8;
  static readonly MD: number = 12;
  static readonly LG: number = 16;
  /** 卡片与输入框。 */
  static readonly CARD: number = 20;
  /** 输入框。 */
  static readonly INPUT: number = 14;
  /** 弹窗。 */
  static readonly DIALOG: number = 24;
  static readonly PILL: number = 999;
}

/** 图标尺寸；所有图标统一 24 网格、以 1:1 尺寸渲染。 */
export class ThemeIcon {
  static readonly SM: number = 14;
  static readonly MD: number = 16;
  static readonly LG: number = 20;
  static readonly XL: number = 24;
  /** 最小触控边长（HarmonyOS 建议 ≥ 40vp）。 */
  static readonly TOUCH: number = 40;
}

/** 柔和投影：只在卡片、弹窗、浮层使用，禁止厚重阴影。 */
export class ThemeShadow {
  static readonly SOFT: ShadowOptions = {
    radius: 16,
    color: '#142F5A3F',
    offsetX: 0,
    offsetY: 6
  };
  static readonly CARD: ShadowOptions = {
    radius: 22,
    color: '#122F5A3F',
    offsetX: 0,
    offsetY: 8
  };
  static readonly POP: ShadowOptions = {
    radius: 30,
    color: '#1C2F5A3F',
    offsetX: 0,
    offsetY: 12
  };
  /** 显式无投影（`.shadow()` 不接受 undefined）。 */
  static readonly NONE: ShadowOptions = {
    radius: 0,
    color: '#00000000',
    offsetX: 0,
    offsetY: 0
  };
  /** 奶油纸张：极弱悬浮，只用于卡片。 */
  static readonly PAPER: ShadowOptions = {
    radius: 12,
    color: '#0F5A4630',
    offsetX: 0,
    offsetY: 4
  };
}

/**
 * 按钮 7 层质感（素材见 docs/design/Mint-Sunshine-设计系统.md §6.1）：
 * 环境投影 → 底部厚度 → 外描边 → 主体填充 → 内描边 → 顶部高光 → 内容层。
 * 每层只取色不写死尺寸；尺寸由 AppButton 按 compact 计算。
 */
export class ButtonSkin {
  /** 04 主体填充。 */
  readonly body: string;
  /** 02 底部厚度层：比主体深一档。 */
  readonly depth: string;
  /** 03 外描边：浅暖色轮廓。 */
  readonly outline: string;
  /** 05 内描边：白色高光边缘。 */
  readonly inner: string;
  /** 07 内容层文字色。 */
  readonly text: string;

  constructor(body: string, depth: string, outline: string, inner: string, text: string) {
    this.body = body;
    this.depth = depth;
    this.outline = outline;
    this.inner = inner;
    this.text = text;
  }
}

export class ThemeButtonSkin {
  /** 奶油白（次级按钮）：取规范参考色。 */
  static readonly CREAM: ButtonSkin =
    new ButtonSkin('#FFF9EB', '#EBCDAE', '#F1D9B8', '#FFFFFF', '#55745A');
  /** 薄荷绿（主按钮）。 */
  static readonly MINT: ButtonSkin =
    new ButtonSkin('#B8D9B4', '#8FB287', '#A3C99B', '#FFFFFF', '#3F5B46');
  /** 阳光金（奖励/成就）。 */
  static readonly GOLD: ButtonSkin =
    new ButtonSkin('#FFE7A3', '#E5BA63', '#EFC97E', '#FFFFFF', '#6B5220');
  /** 珊瑚（危险操作）。 */
  static readonly CORAL: ButtonSkin =
    new ButtonSkin('#F0A79E', '#CE8981', '#DFA097', '#FFFFFF', '#FFF9EB');
  /** 禁用：整体退成暖米色，仍保留厚度与描边，不塌成纯文字。 */
  static readonly DISABLED: ButtonSkin =
    new ButtonSkin('#F7EFE1', '#E3D5BF', '#EBDCC5', '#FFFFFF', '#A4B8A0');
}

export class ThemeDuration {
  /** 页面转场：门禁区间 150–250ms。 */
  static readonly NAV_TRANSITION_MS: number = 200;
  /** 弹窗内容退场，必须短于遮罩。 */
  static readonly DIALOG_CONTENT_MS: number = 140;
  static readonly DIALOG_MASK_MS: number = 240;
  /** 导航/弹窗重复触发拦截窗口。 */
  static readonly PUSH_GUARD_MS: number = 300;
  /** 数据批量写入防抖。 */
  static readonly WRITE_DEBOUNCE_MS: number = 200;
  /** 生长动画门禁区间。 */
  static readonly GROW_MIN_MS: number = 3000;
  static readonly GROW_MAX_MS: number = 5000;
  /** 同日阶段推进。 */
  static readonly STAGE_MIN_MS: number = 1200;
  static readonly STAGE_MAX_MS: number = 1800;
  /** 轻量反馈（按钮按压、图标过渡）。 */
  static readonly TAP_MS: number = 120;
}

export class ThemeLayout {
  static readonly DESIGN_WIDTH: number = 750;
  static readonly DESIGN_HEIGHT: number = 1334;
  static readonly ROW_HEIGHT: number = 64;
  static readonly LIST_CACHE_COUNT: number = 3;
}
