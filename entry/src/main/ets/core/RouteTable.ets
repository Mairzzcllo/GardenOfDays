/**
 * M1 路由契约：页面名与入栈参数集中定义。
 * 页面只通过 NavigationController + RouteName 入栈，不得使用 router 或重建根页面。
 */
export class RouteName {
  static readonly PROBE_3D: string = 'Probe3D';
  static readonly PROBE_UI: string = 'ProbeUI';
  static readonly PROBE_M1: string = 'ProbeM1';
  // M4 产品路由：debug/release 都注册，探针路由仍受 PROBE_ENABLED 控制。
  static readonly PLANT: string = 'Plant';
  static readonly CATALOG: string = 'Catalog';
  static readonly SETTINGS: string = 'Settings';
  /** M7 年份总览：12 月卡 + 年度统计。 */
  static readonly YEAR: string = 'Year';
  /** F4 月度流水：搜索、状态、补记。 */
  static readonly ARCHIVE: string = 'Archive';
  /** F8 月度长图：预览 + 保存 PNG。 */
  static readonly SHARE: string = 'Share';
  /** AI 回顾：月度 / 年度共用一页，靠入参 scope/kind 区分。 */
  static readonly REVIEW: string = 'Review';
  /** 已生成的回顾列表。 */
  static readonly REVIEW_LIST: string = 'ReviewList';
}

/** 探针页入栈参数：depth 用于验证参数随页面栈传递。 */
export class RouteParam {
  depth: number = 1;
}
