# 日历花园（Garden of Days）

HarmonyOS NEXT 原生应用：把每日打卡、习惯、任务与心情记录，变成一片会开花的 3D 花园。

- 运行时：ArkTS / ArkUI
- 3D：ArkGraphics3D（`Component3D` + glTF）优先；XComponent + OpenGL ES 3 兜底
- 美术：Blender → glTF 2.0 / GLB
- 数据：Preferences + Repository
- 测试：Vitest（领域）+ hypium（集成）

## 文档

| 文档 | 内容 |
|---|---|
| `docs/技术路线与约束.md` | 唯一技术事实来源 |
| `docs/开发路线拆解.md` | 里程碑、门禁、Sprint 拆解 |
| `docs/渲染与美术管线.md` | Blender → glTF 规范 |
| `docs/M0-构建与验证Runbook.md` | 构建、签名、模拟器与验证清单 |
| `docs/ADR-001-放弃Cocos改为原生HarmonyOS渲染.md` | 架构决策记录 |
| `AGENTS.md` | Agent 协作规则与红线 |

## 当前状态

文档 v2.1 生效；M0 进行中。独立根页面 `pages/Probe3DRoot` 已显示 GLB 单花并播放 `grow`；`Component3D` 与 `Navigation` 同页在当前 x86_64 模拟器黑屏（根页面可用，真机待复核）。G2 的 365/LOD/raycast 与 G3 待补；Vitest 30/30。

## M0 构建

```powershell
$env:NODE_HOME='C:\Program Files\nodejs'
$env:DEVECO_SDK_HOME='D:\apps\Huawei\DevEco Studio\sdk'
& 'D:\apps\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.bat' --mode module -p product=default -p module=entry@default assembleHap
& 'D:\apps\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe' install -r 'entry\build\default\outputs\default\entry-default-unsigned.hap'
```

## 环境

- DevEco Studio 26.0
- `targetSdkVersion 26.0.0`，`compatibleSdkVersion 6.1.1(24)`
- 模拟器：HarmonyOS 7.0（API 26，x86_64）

## DevEco 运行

用 DevEco Studio 26.0 打开本工程，选择 x86_64 模拟器运行；`hdc install -r` 可安装当前 unsigned HAP（模拟器实测）。签名材料与构建产物不入库。
