# 真实花生长使用资产 120 帧动画（2026-11-29）

## 现象

九种真实花种下后，`playGrow` 仍使用固定的 `models/flower_daisy_c0_lod0.glb` 和它的 `grow` clip：
生长过程显示雏菊，`settle` 后切换成槽位里的真实花，出现“长出之前的旧花，长成瞬间变新花”。

## 修复

- `three/ArkGarden3D.ets`：真实花不再走固定雏菊 clip。`ensureSpeciesGrowClip` 用
  `Scene.importScene` 把该品种 GLB 导入主场景；`importScene` 会把资产自带的
  120 帧 `Animation` 一并复制到主场景。播放时 `anim.start()` 保证场景持续渲染，
  同时 40ms 定时器按真实时间 `seek` 校正，总时长约 4s（资产 clip 3.967s，
  模拟器实测约 4.1–4.3s）。
- `three/pure/growPose.ts` 保留为兜底：导入或播放失败时退回整株 0.08→1.0 缩放。
- 旧 `flower_placeholder` 仍走原雏菊 `grow` clip；枯萎仍用雏菊枯萎资产。
- 真实花整体放大 1.6×（`GardenRenderStyle.FLOWER_SCALE`）；槽位姿态与 grow 节点同基准，
  避免生长完成时尺寸跳变。最终观感见 `flower-scale-1.6-2026-11-29.jpeg`。

## 验证

模拟器 x86_64 / API 26，任务模式种下薰衣草：

- 生长序列：0% 空槽 → 33% 小芽/叶 → 70% 半开薰衣草 → 100% 完整薰衣草，
  可见资产自身的茎/叶/花序动画，不是整株等比放大。
- 日志：`garden species grow ready id=lavender ... dur=3967ms`；
  `garden grow clip start`；`garden grow finished ... clip=true`。
- 开始 22:57:58.697 → 完成 22:58:02.896，约 4.2s，落在 3–5s 门禁内。
- 完成状态与最终槽位花一致，无换花。

## 测试与构建

- Vitest：27 文件 / 410 用例通过（`growPose` 兜底仍有测试）。
- `assembleHap`：BUILD SUCCESSFUL。

## 备注

- 资产动画使用 `importScene` 复制到主场景；每品种只导入一次，节点/动画缓存复用，`dispose` 时统一释放。
- 只依赖引擎 `anim.start()` 时，模拟器按帧推进实测 3.967s 的 clip 跑了约 8s；
  只 `seek` 不 `start` 时部分运行时不刷新渲染。两者同时使用：引擎负责持续渲染，
  实时 `seek` 负责把时长校正到约 4s。
