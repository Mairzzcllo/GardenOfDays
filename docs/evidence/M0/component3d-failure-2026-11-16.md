# 更正：Component3D 黑屏的实际结论（2026-11-16）

本文件原记录“Component3D 在该模拟器不呈现”，该结论不准确。后续对照实验确认：

- **独立根页面 + Component3D：可见**（程序化立方体/球、GLB 花）。
- **Component3D 与 Navigation 同页：黑屏**（NavDestination 内或根 Stack 同时存在 Navigation）。

因此真正的限制是：**本模拟器上 Component3D 不能与 Navigation 共存于同一页面**。
最新结果与截图见：

- `docs/evidence/M0/g1-g2-root-2026-11-16.md`
- `docs/evidence/M0/g2-single-flower.png`
- `docs/evidence/M0/g1-g2-root-2026-11-16.log`

`Scene.load($rawfile(...))` 返回空场景、沙箱绝对路径可加载的结论仍然成立。
