# M0 模拟器启动记录（2026-11-16）

## 当前状态（已解决）

- 模拟器 `Mate 90 Pro` 已启动，x86_64 / API 26，`hdc` target `127.0.0.1:5555`。
- unsigned HAP 可通过 `hdc install -r` 安装。
- 许可与启动问题已由人工处理，不再是 M0 阻塞。

## 历史记录

首次启动时 `hdc list targets` 为 `[Empty]`；`Emulator.exe -license` 提示需确认 2 项许可。该问题已解决。

## 3D 运行证据

- `docs/evidence/M0/g2-single-flower.png`
- `docs/evidence/M0/g1-g2-root-2026-11-16.md`
- `docs/evidence/M0/g1-g2-root-2026-11-16.log`
