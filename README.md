# EasyWindow for macOS

[English](#english) | [简体中文](#简体中文)

## English

Native macOS 15+ menu bar window manager scaffold, written in Swift and SwiftUI.

## Build and launch

The app targets Apple silicon (arm64) and requires a matching Swift toolchain and macOS SDK:

```sh
./scripts/build-app.sh
open .build/EasyWindow.app
```

If the selected Swift toolchain and default macOS SDK versions differ, set `MACOS_SDK_PATH` to a compatible SDK path when building.

Run the standalone layout checks with `./scripts/check-layout-smoke.sh`. The XCTest suite runs with `swift test` when a full Xcode test SDK is installed.

The script creates an ad hoc signed development bundle. Direct distribution still needs the team's Developer ID signing identity, hardened runtime configuration, and notarization.

## Current implementation

- AX authorization status and onboarding path.
- AX window discovery and notifications, with standard-window filtering.
- Deterministic Grid, Columns, Rows, and Side placement per display, including main-window ratios and minimum-size fallback.
- Current-Space window filtering, display-change recovery, title-bar drag-to-swap, and draggable main split ratio.
- A non-activating floating toolbar centered on the focused window's title bar, with drag-to-swap, next-window swap, make-main, session floating, and app exclusion actions. It follows AX geometry changes; Stacks remains visibly marked as planned.
- A 2px dashed accent-colored swap-target overlay with a translucent fill and release hint. The same deterministic target planner drives the preview and final swap; Escape, pause, authorization loss, and no-target drops clear the overlay.
- Deterministic window stacks: surplus windows fold into visible cells round-robin, the active member is raised, and the toolbar, menu and `⌃⌥]` cycle through members. Stacks can be disabled per display.
- Reversible Focus / No peek / Clean Space modes with a deterministic planner, dimming/veiling overlays, a clickable exit badge, and Esc/menu exit that restores the saved frames and order.
- Tab View: a keyboard-navigable window overview (`⌃⌥Tab`) that reads titles only into runtime memory, activates the selected window, and discards the overlay on close.
- Setups: save named app/layout scenarios, activate or toggle them with `⌃⌥1…9`, launch missing apps, hide non-scenario apps without quitting them, and restore hidden apps on exit.
- Appearance preferences: system/light/dark mode, accent presets, highlight opacity, border stroke, and reduced-motion preference, persisted locally and applied instantly to panels and the swap overlay.
- Local versioned settings, app tiling rules, pause/resume, and launch-at-login setting.
- Configurable global modifier combinations, shortcut disable, directional swap and pause/resume, with registration-conflict feedback.
- A design-aligned menu bar panel: real status, layout tiles, per-display window count and main ratio, focused-window tiling toggle, pause/resume, settings and onboarding replay.
- A seven-section settings window (General, Layout, Displays, App Rules, Keyboard, Appearance, License/About), with unimplemented P1/P2 controls visibly marked instead of presented as active.
- A five-step onboarding flow covering introduction, Accessibility authorization, shortcut conflicts, default layout, and a replayable finish/skip path.
- A local, offline-safe license boundary: trial/active/needs-activation state machine, an injected key-reference store ready for Keychain, and honest UI that never claims online verification or a signed update service.

The first version deliberately avoids window-content capture. Window titles are read into runtime memory only; persisted settings contain app bundle identifiers and display profiles.

Automation coverage includes 91 XCTest cases for layout determinism, bounds, gaps, portrait ratios, minimum-size fallbacks, settings persistence and version fallback, no-title-on-disk behavior, model defaults, hotkey dispatch mapping, toolbar geometry, toolbar window ordering, deterministic swap-target selection, stack assignment/cycling, reversible mode transitions/restoration, Tab View navigation/selection, setup normalization/persistence, appearance planning, and license state transitions. Run them with `swift test`.

## Known next implementation slices

Online license activation and signed updates remain unimplemented; the UI reports local entitlement state and marks both services as unavailable rather than implying success. Stage Manager and Spaces behavior must be validated on supported macOS versions before promising automation beyond the public APIs. Release packaging also needs production signing, hardened runtime configuration, and notarization.

## 简体中文

EasyWindow 是一款面向 macOS 15 及更新版本的原生菜单栏窗口管理工具，使用 Swift 和 SwiftUI 编写。

### 构建与启动

应用目前面向 Apple silicon（arm64），需要匹配的 Swift 工具链和 macOS SDK：

```sh
./scripts/build-app.sh
open .build/EasyWindow.app
```

如果所选 Swift 工具链与默认 macOS SDK 版本不兼容，可设置 `MACOS_SDK_PATH` 指向兼容的 SDK。

运行独立布局检查：

```sh
./scripts/check-layout-smoke.sh
```

安装了完整 Xcode 测试 SDK 时，可运行 XCTest 测试套件：

```sh
swift test
```

构建脚本会生成使用临时签名的开发版应用包。正式分发仍需配置团队的 Developer ID 签名身份、强化运行时和公证。

### 当前实现

- 辅助功能（AX）授权状态检查和引导流程。
- AX 窗口发现与通知，并筛选标准窗口。
- 确定性的 Grid、Columns、Rows 和 Side 布局，支持每台显示器独立配置、主窗口比例及最小尺寸回退。
- 当前 Space 窗口筛选、显示器变化恢复、通过拖动标题栏交换窗口，以及拖动调整主分区比例。
- 居中于活动窗口标题栏的非激活悬浮工具条，支持拖动交换、与下一窗口交换、设为主窗、会话内浮动和应用排除；跟随 AX 几何变化，Stacks 明确标为规划中。
- 交换目标使用 2px 虚线强调色边框、半透明填充和释放提示；预览与最终交换共用确定性判定。Esc、暂停、失去授权与无目标释放均会清理覆盖层。
- 确定性堆叠：超额窗口按轮询方式叠入现有格子，激活成员置前；悬浮工具条、菜单与 `⌃⌥]` 均可切换成员，每台显示器可关闭堆叠。
- 可逆的 Focus / No peek / Clean Space 模式：确定性规划器、暗化/遮蔽覆盖层、可点击退出提示，Esc 或菜单退出后恢复保存的窗口位置与顺序。
- Tab View：快捷键 `⌃⌥Tab` 打开窗口总览，方向键浏览、Enter 激活所选窗口、Esc 关闭；标题只在运行时内存中存在，关闭即丢弃。
- Setups：保存命名场景（应用组合 + 每屏布局），`⌃⌥1…9` 或菜单一键启动/退出；缺失应用自动打开，场景外应用只隐藏不退出，退出时恢复；仅持久化应用标识与布局。
- 外观偏好：跟随系统/浅色/深色、强调色预设、高亮透明度、边框描边与减少动态效果，本地持久化并即时应用到面板与交换高亮。
- 本地版本化设置、应用平铺规则、暂停/恢复和登录时启动设置。
- 可配置的全局修饰键组合、快捷键禁用、方向交换、暂停/恢复，以及注册冲突提示。
- 按 UI 设计稿重构的菜单栏面板：真实状态、布局磁贴、每屏窗口数与主窗比例、当前窗口平铺开关、暂停/恢复、设置与导览重播。
- 七分组设置窗口（通用、布局、显示器、应用规则、键盘、外观、许可与关于）；未实现的 P1/P2 控件明确标为规划中，不伪装为可用。
- 五步首次导览：产品介绍、辅助功能授权、快捷键冲突、默认布局、完成/跳过与重播闭环。
- 本地离线的许可状态边界：试用/激活/待激活状态机、可注入的密钥引用存储（可替换为 Keychain），界面如实呈现本地状态，不宣称在线核验或签名更新服务。

首版刻意不采集窗口内容。窗口标题只在运行时内存中读取；持久化设置仅保存应用 bundle identifier 和显示器配置。

自动化测试现有 91 个 XCTest 用例，覆盖布局确定性、边界与间距、竖屏主窗比例、最小尺寸回退、设置持久化与版本回退、标题不落盘、模型默认值、快捷键映射、工具条位置与窗口排序、交换目标判定、堆叠分组与切换、可逆模式切换与恢复、Tab View 导航与选择、Setups 规范化与持久化、外观规划与持久化，以及许可状态切换；使用 `swift test` 运行。

### 后续计划

在线许可激活与签名更新尚未实现；界面展示本地许可状态，并将两项服务明确标为不可用，不伪装成功。在承诺支持更广泛的自动化之前，必须先在受支持的 macOS 版本上验证 Stage Manager 和 Spaces 行为。正式发行还需要生产签名、强化运行时配置和公证。
