// M4 外壳 ←→ 种花/花园 的纯 TS 请求契约。不得 import @kit.*。
export interface GrowRequest {
  dayKey: string;
  mode: 'full' | 'stage';
}
