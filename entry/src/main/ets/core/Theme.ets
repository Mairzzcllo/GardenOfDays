/**
 * M1 设计 token 契约：颜色、字号、间距、圆角、时长集中定义。
 * 页面不得硬编码色值/字号；新增 token 先改本文件，再同步资源文件。
 * 设计基准 750×1334 竖屏（docs/技术路线与约束.md §6.9）。
 */
export class ThemeColor {
  static readonly BG_ROOT: string = '#0B1220';
  static readonly BG_SURFACE: string = '#0E1726';
  static readonly BG_SURFACE_ALT: string = '#101A2B';
  static readonly BG_RAISED: string = '#141F33';
  static readonly BG_CONTROL: string = '#22314A';
  static readonly BG_EDGE: string = '#1B2C46';
  static readonly BG_SELECTED: string = '#1E3A5F';
  static readonly BG_ACCENT_SOFT: string = '#3A2F12';

  static readonly BORDER: string = '#2A3B55';
  static readonly BORDER_SOFT: string = '#22314A';
  static readonly BORDER_ACCENT: string = '#5A4A22';
  static readonly MASK: string = '#80000000';

  static readonly TEXT_PRIMARY: string = '#E6F0FF';
  static readonly TEXT_ON_PRIMARY: string = '#EAF7F0';
  static readonly TEXT_SECONDARY: string = '#B8CBE4';
  static readonly TEXT_TERTIARY: string = '#9FB6D4';
  static readonly TEXT_MUTED: string = '#8FA6C4';
  static readonly TEXT_FAINT: string = '#7F94AE';
  static readonly TEXT_DIM: string = '#6F86A6';
  static readonly TEXT_DISABLED: string = '#5C6E88';

  static readonly ACCENT: string = '#FFD27A';
  static readonly ACCENT_DIM: string = '#C9B37A';
  static readonly PRIMARY: string = '#2E7D5B';
  static readonly SUCCESS: string = '#A9E5C0';
  static readonly DANGER: string = '#FFB4A2';
  static readonly WARNING: string = '#FFD27A';
}

export class ThemeFont {
  static readonly DISPLAY: number = 32;
  static readonly TITLE: number = 18;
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
  static readonly SM: number = 6;
  static readonly MD: number = 8;
  static readonly LG: number = 14;
  static readonly PILL: number = 999;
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
}

export class ThemeLayout {
  static readonly DESIGN_WIDTH: number = 750;
  static readonly DESIGN_HEIGHT: number = 1334;
  static readonly ROW_HEIGHT: number = 64;
  static readonly LIST_CACHE_COUNT: number = 3;
}
