// M4 外壳 ←→ 种花/花园 的纯 TS 请求契约。不得 import @kit.*。
export interface GrowRequest {
  dayKey: string;
  mode: 'full' | 'stage';
  /** F3 解锁反馈：本次绽放新解锁的花，花园在生长结束后展示解锁卡。 */
  unlocks?: string[];
}
