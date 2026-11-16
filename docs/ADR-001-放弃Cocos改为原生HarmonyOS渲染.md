# ADR-001：放弃 Cocos Creator，改为原生 HarmonyOS 渲染

> 状态：已接受  
> 日期：2026-11-15  
> 决策人：项目负责人  
> 影响范围：全部工程结构与文档

## 1. 背景

原技术路线为 Cocos Creator 3.8.8 + 最小 ArkTS 宿主，花园使用 Cocos 3D。实际构建 HarmonyOS NEXT 时遇到不可绕过的环境问题：

- Cocos 3.8.8 的 HarmonyOS NEXT（`OPENHARMONY`）预编译依赖只提供 `arm64-v8a`，没有 `external/openharmony/x86_64`。
- 旧 OHOS 路径下的 `external/ohos/x86_64` 与 NEXT 模板的依赖集不同，且其中 `libsqlite3.a` 实际为 arm64。
- 本机 DevEco 只提供 x86_64 模拟器镜像（HarmonyOS 7.0 / API 26），无 arm64 镜像。
- 补齐 x86_64 依赖需要跨平台重编 curl、sqlite、mbedtls 等并修改 Creator 安装目录，属于不可维护的环境补丁。

结论：引擎在模拟器上的适配成本高于收益，且不符合“演示以模拟器为主”的既定口径。

## 2. 决策

1. **移除 Cocos Creator 运行时**，不再使用 Cocos 构建链路、JSVM、Cocos 场景/Prefab、Cocos MCP。
2. **UI 全部改为 ArkUI（ArkTS/`.ets`）**：页面、弹窗、列表、输入、动效均由系统框架实现。
3. **3D 花园使用 HarmonyOS 系统图形能力**：
   - 主路线：`ArkGraphics3D`（`Component3D` + `Scene`），直接加载 glTF/GLB。
   - 兜底路线：`XComponent` + NDK OpenGL ES 3（自写渲染器）。
4. **美术管线改为 Blender → glTF 2.0 / GLB**，资源放 `entry/src/main/resources/rawfile/`。
5. **数据层改为 Preferences + Repository**，保留 DTO、`schemaVersion`、幂等与事务语义。
6. **测试双轨**：纯领域逻辑用 Vitest；Repository/UI/3D 集成用 HarmonyOS hypium。
7. **新仓库独立**：本仓库为原生版唯一事实来源；旧 Cocos 仓库只作历史归档。

## 3. 备选方案与取舍

| 方案 | 优点 | 缺点 | 结论 |
|---|---|---|---|
| 继续 Cocos + 补齐 x86_64 依赖 | 保留现有代码 | 依赖 Creator 安装目录补丁；升级/重建即失效；sqlite/curl 需自行交叉编译 | 放弃 |
| Cocos UI + 原生 3D 花园 | 花园脱离引擎 | Cocos UI 仍要在模拟器运行，x86_64 问题未解决；双渲染器复杂 | 放弃 |
| 全 ArkUI + ArkGraphics3D | 无引擎；系统维护；glTF + 动画 + raycast + 材质/后处理 | 模拟器支持与容量需探针；LOD/Instancing 能力有限 | **采用（主）** |
| 全 ArkUI + XComponent/GLES | 完全可控；预算可实现；NDK 支持 x86_64 | 自写 glTF 加载与渲染器，工作量大 | **兜底（门禁）** |

## 4. 后果

### 正面

- 模拟器可直接运行 ArkUI 应用，绕开引擎 ABI 适配。
- 原生输入、弹窗、虚拟列表、安全区、权限、分享均使用系统能力，减少桥接。
- glTF 资源可被系统 3D 与备用 GLES 共用，美术管线统一。
- 构建链变为 DevEco/hvigor，工程更简单。

### 负面

- 所有 Cocos 专属设计与代码作废：单场景、UIManager、Prefab、对象池、键盘桥、Cocos 3D 花园、Cocos MCP。
- UI 需按 ArkUI 重写；动画体系从 Tween 改为 ArkUI 动效 + glTF Animation。
- 测试体系需从纯 Node 扩展为 hypium + Vitest 双轨。
- ArkGraphics3D 的容量、LOD、Instancing、模拟器支持存在不确定性。

## 5. 待验证项（M0 门禁）

1. `Component3D` / `Scene.createScene(uri)` 在 x86_64 模拟器上可渲染。
2. glTF/GLB 加载、材质、动画、raycast 在目标 SDK 上可用。
3. 365 朵花克隆后的帧时长、节点数、内存可接受；分块/LOD 有效。
4. ArkUI 虚拟列表、弹窗、TextInput、安全区满足验收。
5. GLES 兜底路径可在 x86_64 + arm64 构建并通过同一组门禁。

任一主路线门禁失败，按顺序降级：

1. 调整 ArkGraphics3D 资源与预算；
2. 切换 GLES 兜底；
3. 不回到 Cocos。

## 6. 回滚条件

- 仅允许回滚到 GLES 兜底，不允许恢复 Cocos 路线。
- 若 GLES 与 ArkGraphics3D 均无法在模拟器通过 G1/G2，暂停开发并重新评估平台与设备条件，不以主观判断替代记录。

## 7. 关联文档

- `docs/技术路线与约束.md` v2.0
- `docs/开发路线拆解.md` v2.0
- `docs/渲染与美术管线.md`
- `docs/M0-构建与验证Runbook.md`
- `AGENTS.md` v2.0
