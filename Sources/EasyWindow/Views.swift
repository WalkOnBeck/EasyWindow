import AppKit
import SwiftUI

// MARK: - Menu bar panel

struct MenuBarPanel: View {
    @ObservedObject var model: AppModel
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            statusHeader

            if let error = model.lastError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .accessibilityLabel("状态提示：\(error)")
            }

            Divider()

            Text("布局")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 6) {
                ForEach(LayoutKind.allCases) { kind in
                    layoutTile(kind)
                }
            }

            if let displayID = model.selectedDisplayID {
                displayControls(for: displayID)
            }

            Divider()

            if let bundleID = model.focusedBundleIdentifier {
                Toggle("平铺此窗口", isOn: Binding(
                    get: { model.isTilingEnabled(for: bundleID) },
                    set: { model.setTilingEnabled($0, for: bundleID) }
                ))
                .font(.callout)
                .accessibilityLabel("平铺此窗口：\(bundleID)")
            }

            Button {
                if model.hasCompletedOnboarding {
                    model.togglePaused()
                } else {
                    model.startManaging()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: model.hasCompletedOnboarding
                          ? (model.isPaused ? "play.fill" : "pause.fill")
                          : "rectangle.split.2x1")
                    Text(primaryActionLabel)
                    Spacer()
                    if model.hasCompletedOnboarding {
                        Text("⌃⌥T").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(primaryActionLabel)

            Menu("更多窗口操作") {
                Button("与左侧窗口交换") { model.perform(.left) }
                Button("与右侧窗口交换") { model.perform(.right) }
                Button("与上方窗口交换") { model.perform(.up) }
                Button("与下方窗口交换") { model.perform(.down) }
                Button("切换堆叠成员") { model.perform(.cycleStack) }
                Button("Tab View 窗口总览") { model.perform(.tabView) }
                Button("管理 Setups…") { openWindow(id: "setups") }
                if !model.setups.isEmpty {
                    Menu("启动 Setup") {
                        ForEach(Array(model.setups.enumerated()), id: \.element.id) { index, setup in
                            if index < 9 {
                                Button("⌃⌥\(index + 1) \(setup.name)") { model.activateSetup(id: setup.id) }
                            }
                        }
                        Divider()
                        Button("退出当前 Setup") { model.deactivateSetup() }
                    }
                }
                Divider()
                Button("专注当前窗口") {
                    if let id = model.focusedWindowIdentity { model.setWorkspaceMode(.focus(window: id)) }
                }
                Button("No peek 防窥") { model.setWorkspaceMode(.noPeek) }
                Button("Clean Space 清屏") { model.setWorkspaceMode(.cleanSpace) }
                if model.workspaceMode != .none {
                    Button("退出当前模式（Esc）") { model.setWorkspaceMode(.none) }
                }
                Divider()
                Button("重播首次导览") {
                    model.replayOnboarding()
                    openWindow(id: "welcome")
                }
            }
            .accessibilityLabel("更多窗口操作")

            Divider()

            HStack {
                Button("偏好设置…") { openSettings() }
                    .keyboardShortcut(",")
                Spacer()
                Label(licenseMenuLabel, systemImage: "shield")
                    .font(.caption)
                    .foregroundStyle(licenseMenuColor)
            }
            Button("退出 EasyWindow") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .padding(12)
        .frame(width: 320)
        .onAppear {
            if !model.hasPresentedWelcome && !model.hasCompletedOnboarding {
                model.markWelcomePresented()
                openWindow(id: "welcome")
            }
        }
    }

    private var statusHeader: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: statusSymbol)
                .font(.title3)
                .foregroundStyle(statusColor)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("EasyWindow")
                    .font(.headline)
                Text(statusDetail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Text(statusLabel)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(statusColor.opacity(0.14), in: Capsule())
                .foregroundStyle(statusColor)
        }
    }

    @ViewBuilder
    private func displayControls(for displayID: String) -> some View {
        let profile = model.profile(for: displayID)
        VStack(alignment: .leading, spacing: 8) {
            Picker("显示器", selection: Binding(
                get: { model.selectedDisplayID ?? displayID },
                set: { model.selectedDisplayID = $0 }
            )) {
                ForEach(model.displayIDs, id: \.self) { id in
                    Text(model.displayName(for: id)).tag(id)
                }
            }
            .labelsHidden()
            .accessibilityLabel("目标显示器")

            Stepper(value: Binding(
                get: { profile.tileLimit },
                set: { model.setTileLimit($0, for: displayID) }
            ), in: 1...model.maximumTileCount(for: displayID)) {
                HStack {
                    Text("窗口数量")
                    Spacer()
                    Text("\(profile.tileLimit)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .font(.callout)
            }
            .accessibilityLabel("窗口数量，当前 \(profile.tileLimit)")

            Toggle("突出主窗口", isOn: Binding(
                get: { profile.mainWindowEnabled },
                set: { model.setMainWindowEnabled($0, for: displayID) }
            ))
            .font(.callout)
            .accessibilityLabel("突出主窗口")

            if profile.layout == .side || profile.mainWindowEnabled {
                Picker("主窗口比例", selection: Binding(
                    get: { MainWindowRatio.nearest(to: profile.mainRatio) },
                    set: { model.setMainRatio($0, for: displayID) }
                )) {
                    ForEach(MainWindowRatio.allCases) { ratio in
                        Text(ratio.label).tag(ratio)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("主窗口比例")
            }
        }
    }

    private func layoutTile(_ kind: LayoutKind) -> some View {
        let selected = model.selectedDisplayID.map { model.profile(for: $0).layout == kind } ?? false
        return Button {
            guard let displayID = model.selectedDisplayID else { return }
            model.setLayout(kind, for: displayID)
        } label: {
            VStack(spacing: 3) {
                Image(systemName: kind.symbolName)
                    .frame(height: 18)
                Text(kind.rawValue)
                    .font(.caption2)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(selected ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .stroke(selected ? Color.accentColor : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("布局 \(kind.rawValue)")
        .accessibilityValue(selected ? "已选中" : "未选中")
    }

    private var statusLabel: String {
        if !model.isAuthorized { return "未授权" }
        if !model.hasCompletedOnboarding { return "尚未开始" }
        if model.isPaused { return "已暂停" }
        switch model.workspaceMode {
        case .focus: return "专注中"
        case .noPeek: return "防窥中"
        case .cleanSpace: return "已清屏"
        case .none: break
        }
        if model.lastError != nil { return "有提示" }
        return "正在平铺"
    }

    private var statusSymbol: String {
        if !model.isAuthorized { return "lock.circle" }
        if !model.hasCompletedOnboarding { return "sparkles" }
        if model.lastError != nil { return "exclamationmark.triangle" }
        return model.isPaused ? "pause.circle" : "checkmark.circle"
    }

    private var statusColor: Color {
        if !model.isAuthorized { return .red }
        if !model.hasCompletedOnboarding || model.isPaused || model.lastError != nil { return .orange }
        return .green
    }

    private var statusDetail: String {
        if let displayID = model.selectedDisplayID {
            let profile = model.profile(for: displayID)
            return "\(model.displayName(for: displayID)) · \(profile.layout.rawValue) · \(profile.tileLimit) 窗"
        }
        return "未检测到显示器"
    }

    private var primaryActionLabel: String {
        guard model.hasCompletedOnboarding else { return "整理工作区" }
        return model.isPaused ? "恢复平铺" : "暂停平铺"
    }

    private var licenseMenuLabel: String {
        switch model.entitlementStatus {
        case .active: "许可已激活"
        case .trial(let days): "试用 \(days) 天"
        case .needsActivation: "待激活"
        case .unavailable: "许可不可用"
        }
    }

    private var licenseMenuColor: Color {
        switch model.entitlementStatus {
        case .active, .trial: .green
        case .needsActivation: .orange
        case .unavailable: .red
        }
    }
}

// MARK: - Onboarding

struct WelcomeView: View {
    @ObservedObject var model: AppModel
    var onClose: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    @State private var selectedLayout: LayoutKind = .grid

    var body: some View {
        VStack(spacing: 16) {
            progressDots

            Group {
                switch step {
                case 0: introductionStep
                case 1: authorizationStep
                case 2: shortcutStep
                case 3: layoutStep
                default: readyStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack {
                if step > 0 && step < 4 {
                    Button("上一步") { step -= 1 }
                        .accessibilityLabel("上一步")
                }
                Spacer()
                Button("跳过导览") { finish(skipped: true) }
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("跳过导览并关闭")
            }
        }
        .padding(24)
        .frame(width: 480, height: 440)
        .onAppear {
            model.start()
            if model.onboardingReplayRequested {
                step = 0
                selectedLayout = model.selectedDisplayID.map { model.profile(for: $0).layout } ?? .grid
                model.clearReplayRequest()
            } else if model.hasCompletedOnboarding {
                step = 4
            }
        }
    }

    private var progressDots: some View {
        HStack(spacing: 6) {
            ForEach(0..<5) { index in
                Capsule()
                    .fill(index == step ? Color.accentColor : Color.secondary.opacity(0.25))
                    .frame(width: index == step ? 16 : 6, height: 6)
            }
        }
        .accessibilityLabel("第 \(step + 1) 步，共 5 步")
    }

    private var introductionStep: some View {
        VStack(spacing: 14) {
            Image(systemName: "rectangle.split.2x1")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text("打开窗口，自动就位").font(.title2.weight(.semibold))
            Text("EasyWindow 常驻菜单栏，按你选择的布局整理普通应用窗口；关闭窗口后其余窗口自动补位。")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 5).fill(Color.accentColor.opacity(0.18)).frame(width: 110, height: 64)
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 5).fill(Color.secondary.opacity(0.14)).frame(width: 54, height: 29)
                    RoundedRectangle(cornerRadius: 5).fill(Color.secondary.opacity(0.14)).frame(width: 54, height: 29)
                }
            }
            Button("继续") { step = 1 }
                .buttonStyle(.borderedProminent)
                .accessibilityLabel("继续到辅助功能授权")
        }
    }

    private var authorizationStep: some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.shield")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text("需要辅助功能权限").font(.title2.weight(.semibold))
            Text("仅用于移动与缩放其他应用窗口。不截图、不读取文档内容、不记录键入。")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            HStack(spacing: 10) {
                Image(systemName: "gearshape")
                VStack(alignment: .leading, spacing: 2) {
                    Text("系统设置").font(.callout.weight(.semibold))
                    Text("隐私与安全性 → 辅助功能").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(model.isAuthorized ? "已授权" : "未授权")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(model.isAuthorized ? .green : .orange)
            }
            .padding(12)
            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
            Button("打开系统设置") { model.openAccessibilitySettings() }
                .accessibilityLabel("打开系统设置的辅助功能页面")
            Button(model.isAuthorized ? "继续" : "我已授权，检查并继续") {
                model.requestAccessibilityPermission()
                if model.refreshAuthorizationStatus() { step = 2 }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel("重新检查辅助功能授权")
        }
    }

    private var shortcutStep: some View {
        VStack(spacing: 14) {
            Image(systemName: "keyboard")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text("检查快捷键冲突").font(.title2.weight(.semibold))
            Text("冲突的组合不会注册，其他功能照常可用；每项操作都有菜单入口替代。")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            VStack(spacing: 0) {
                shortcutRow("\(model.shortcutPreferences.modifier.label) + 方向键", "交换窗口", conflict: model.hasShortcutConflict)
                Divider()
                shortcutRow("\(model.shortcutPreferences.modifier.label)T", "暂停 / 恢复", conflict: model.hasShortcutConflict)
            }
            .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
            if let error = model.lastError {
                Text(error).font(.caption).foregroundStyle(.orange)
            }
            Button("应用建议并继续") {
                if model.hasShortcutConflict { model.setShortcutModifier(.controlOptionShift) }
                model.recheckShortcuts()
                step = 3
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel("检查快捷键冲突并继续")
        }
    }

    private func shortcutRow(_ keys: String, _ name: String, conflict: Bool) -> some View {
        HStack {
            Text(keys).monospacedDigit()
            Spacer()
            Text(name).font(.caption).foregroundStyle(.secondary)
            Text(conflict ? "冲突" : "可用")
                .font(.caption.weight(.semibold))
                .foregroundStyle(conflict ? .orange : .green)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var layoutStep: some View {
        VStack(spacing: 14) {
            Text("选择默认布局").font(.title2.weight(.semibold))
            Text("之后可在菜单栏或设置中随时切换，每台显示器独立保存。")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(LayoutKind.allCases) { kind in
                    Button {
                        selectedLayout = kind
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: kind.symbolName).font(.title2)
                            Text(kind.rawValue).font(.caption)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(selectedLayout == kind ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9)
                                .stroke(selectedLayout == kind ? Color.accentColor : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("默认布局 \(kind.rawValue)")
                    .accessibilityValue(selectedLayout == kind ? "已选中" : "未选中")
                }
            }
            Button("继续") {
                if let displayID = model.selectedDisplayID { model.setLayout(selectedLayout, for: displayID) }
                step = 4
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel("保存默认布局并继续")
        }
    }

    private var readyStep: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text("准备就绪").font(.title2.weight(.semibold))
            Text("整理后，当前打开的普通窗口会按选中布局自动入位。你可以随时暂停或恢复。")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            Button("整理工作区") {
                guard model.isAuthorized else {
                    model.requestAccessibilityPermission()
                    return
                }
                model.startManaging()
                finish(skipped: false)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel("开始整理工作区")
            Button("稍后整理") { finish(skipped: true) }
                .foregroundStyle(.secondary)
                .accessibilityLabel("稍后整理并关闭导览")
        }
    }

    private func finish(skipped: Bool) {
        model.markWelcomePresented()
        if skipped { step = 4 }
        onClose?()
        dismiss()
    }
}

// MARK: - Settings

private enum SettingsSection: String, CaseIterable, Identifiable, Hashable {
    case general, layout, display, apps, keyboard, appearance, license

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "通用"
        case .layout: "布局"
        case .display: "显示器"
        case .apps: "应用规则"
        case .keyboard: "键盘"
        case .appearance: "外观"
        case .license: "许可与关于"
        }
    }

    var symbol: String {
        switch self {
        case .general: "slider.horizontal.3"
        case .layout: "rectangle.split.2x1"
        case .display: "display"
        case .apps: "square.grid.2x2"
        case .keyboard: "keyboard"
        case .appearance: "paintpalette"
        case .license: "shield"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @State private var selection: SettingsSection = .layout
    @State private var showResetConfirmation = false
    @State private var shortcutSearch = ""

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $selection) { section in
                Label(section.title, systemImage: section.symbol)
                    .tag(section)
            }
            .listStyle(.sidebar)
            .navigationTitle("EasyWindow")
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch selection {
                    case .general: generalPanel
                    case .layout: layoutPanel
                    case .display: displayPanel
                    case .apps: appsPanel
                    case .keyboard: keyboardPanel
                    case .appearance: appearancePanel
                    case .license: licensePanel
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minWidth: 470)
        }
        .frame(width: 760, height: 530)
        .alert("恢复默认设置？", isPresented: $showResetConfirmation) {
            Button("取消", role: .cancel) {}
            Button("恢复默认", role: .destructive) { model.resetWorkspacePreferences() }
        } message: {
            Text("将清除每台显示器的布局偏好、应用规则和快捷键自定义。导览状态与登录启动设置会保留。")
        }
    }

    private var generalPanel: some View {
        Group {
            sectionHeader("通用", "启动、授权与隐私边界。")
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("登录时启动", isOn: Binding(
                        get: { model.launchAtLogin },
                        set: { model.setLaunchAtLogin($0) }
                    ))
                    .accessibilityLabel("登录时启动 EasyWindow")
                    LabeledContent("辅助功能") {
                        HStack {
                            Text(model.isAuthorized ? "已授权" : "未授权")
                                .foregroundStyle(model.isAuthorized ? .green : .orange)
                            Button("打开系统设置") { model.openAccessibilitySettings() }
                        }
                    }
                    LabeledContent("语言", value: "跟随系统")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button("重播首次导览") {
                model.replayOnboarding()
                openWindow(id: "welcome")
            }
            .accessibilityLabel("重播首次导览")
            infoCallout("隐私边界：仅读取窗口位置、大小、所属应用与必要标题（仅总览期间在内存显示）；不截图、不读取文档内容、不上传窗口活动。", symbol: "hand.raised")
            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    Text("重置").font(.headline)
                    Button("恢复所有设置为默认值…", role: .destructive) { showResetConfirmation = true }
                        .accessibilityLabel("恢复所有设置为默认值")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var layoutPanel: some View {
        Group {
            sectionHeader("布局", "切换布局即时重排；相同配置得到稳定结果。")
            if let displayID = model.selectedDisplayID {
                let profile = model.profile(for: displayID)
                Text("当前显示器：\(model.displayName(for: displayID))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                GroupBox("默认布局") {
                    VStack(spacing: 10) {
                        HStack(spacing: 8) {
                            ForEach(LayoutKind.allCases) { kind in
                                Button {
                                    model.setLayout(kind, for: displayID)
                                } label: {
                                    VStack(spacing: 4) {
                                        Image(systemName: kind.symbolName).frame(height: 20)
                                        Text(kind.rawValue).font(.caption2)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(profile.layout == kind ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("布局 \(kind.rawValue)")
                            }
                        }
                        layoutPreview(profile.layout)
                            .frame(height: 92)
                    }
                }

                GroupBox("主窗口比例") {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("比例", selection: Binding(
                            get: { MainWindowRatio.nearest(to: profile.mainRatio) },
                            set: { model.setMainRatio($0, for: displayID) }
                        )) {
                            ForEach(MainWindowRatio.allCases) { ratio in Text(ratio.label).tag(ratio) }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityLabel("主窗口比例")
                        Toggle("突出主窗口", isOn: Binding(
                            get: { profile.mainWindowEnabled },
                            set: { model.setMainWindowEnabled($0, for: displayID) }
                        ))
                        .accessibilityLabel("突出主窗口")
                    }
                }

                GroupBox("窗口间距：\(Int(profile.gap)) px") {
                    Slider(value: Binding(
                        get: { profile.gap },
                        set: { model.setGap($0, for: displayID) }
                    ), in: 0...24, step: 1)
                    .accessibilityLabel("窗口间距")
                }

                Stepper(value: Binding(
                    get: { profile.tileLimit },
                    set: { model.setTileLimit($0, for: displayID) }
                ), in: 1...model.maximumTileCount(for: displayID)) {
                    Text("最大平铺窗口数：\(profile.tileLimit)")
                }
                .accessibilityLabel("最大平铺窗口数")

                Toggle("超额窗口叠放（Stacks）", isOn: Binding(
                    get: { model.stacksEnabled(for: displayID) },
                    set: { model.setStacksEnabled($0, for: displayID) }
                ))
                .accessibilityLabel("超额窗口叠放")

                infoCallout("竖屏时主窗口优先位于上方；应用最小尺寸优先于比例。超宽屏 Side 布局最多 5 个窗口。", symbol: "info.circle")
            } else {
                Text("未检测到显示器").foregroundStyle(.secondary)
            }
        }
    }

    private func layoutPreview(_ kind: LayoutKind) -> some View {
        let fill = Color.accentColor.opacity(0.16)
        let plain = Color.secondary.opacity(0.12)
        return Group {
            switch kind {
            case .grid:
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(0..<4) { _ in RoundedRectangle(cornerRadius: 5).fill(plain) }
                }
            case .columns:
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 5).fill(fill).frame(maxWidth: .infinity)
                    VStack(spacing: 6) {
                        ForEach(0..<2) { _ in RoundedRectangle(cornerRadius: 5).fill(plain) }
                    }
                    .frame(maxWidth: .infinity)
                }
            case .rows:
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 5).fill(fill).frame(maxHeight: .infinity)
                    HStack(spacing: 6) {
                        ForEach(0..<2) { _ in RoundedRectangle(cornerRadius: 5).fill(plain) }
                    }
                    .frame(maxHeight: .infinity)
                }
            case .side:
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 5).fill(fill).frame(maxWidth: .infinity)
                    VStack(spacing: 6) {
                        ForEach(0..<3) { _ in RoundedRectangle(cornerRadius: 5).fill(plain) }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var displayPanel: some View {
        Group {
            sectionHeader("显示器", "每台显示器独立保存；拔除后保留配置，重连自动恢复。")
            ForEach(model.displayIDs, id: \.self) { displayID in
                let profile = model.profile(for: displayID)
                GroupBox {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(model.displayName(for: displayID)).font(.headline)
                            Text("\(profile.layout.rawValue) · \(profile.tileLimit) 窗 · 主窗 \(MainWindowRatio.nearest(to: profile.mainRatio).label)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Label("连接中", systemImage: "checkmark.circle")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }
            }
            let saved = model.allDisplayProfiles.keys.filter { !model.displayIDs.contains($0) }.sorted()
            if !saved.isEmpty {
                ForEach(saved, id: \.self) { displayID in
                    let profile = model.allDisplayProfiles[displayID] ?? DisplayProfile()
                    GroupBox {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("已保存显示器 · \(displayID.prefix(4))").font(.headline)
                                Text("\(profile.layout.rawValue) · \(profile.tileLimit) 窗").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Label("已保存", systemImage: "archivebox")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            infoCallout("热插拔、分辨率或排列变化后重新计算安全区；原配置不删除。", symbol: "display")
        }
    }

    private var appsPanel: some View {
        Group {
            sectionHeader("应用规则", "排除单个应用或让窗口始终浮动；系统对话框与面板默认不进入平铺。")
            GroupBox {
                VStack(spacing: 0) {
                    let bundleIDs = model.allKnownBundleIdentifiers()
                    if bundleIDs.isEmpty {
                        Text("打开应用窗口后，可在此管理平铺规则。")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                    } else {
                        ForEach(bundleIDs, id: \.self) { bundleID in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(bundleID).font(.callout)
                                    Text(model.isTilingEnabled(for: bundleID) ? "自动平铺" : "已排除 · 新窗口不再自动平铺")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Toggle("平铺", isOn: Binding(
                                    get: { model.isTilingEnabled(for: bundleID) },
                                    set: { model.setTilingEnabled($0, for: bundleID) }
                                ))
                                .labelsHidden()
                                .accessibilityLabel("平铺 \(bundleID)")
                            }
                            .padding(.vertical, 7)
                        }
                    }
                }
            }
            infoCallout("窗口不接受目标尺寸时先调整分割线；仍不满足则居中浮动并记录诊断码，不影响其他窗口。", symbol: "bolt")
        }
    }

    private var keyboardPanel: some View {
        Group {
            sectionHeader("键盘", "已实现的快捷操作均有菜单入口替代；冲突项保持未注册。")
            TextField("搜索操作或快捷键", text: $shortcutSearch)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("搜索快捷键")
            Toggle("启用全局快捷键", isOn: Binding(
                get: { model.shortcutPreferences.enabled },
                set: { model.setShortcutsEnabled($0) }
            ))
            .accessibilityLabel("启用全局快捷键")
            Picker("修饰键组合", selection: Binding(
                get: { model.shortcutPreferences.modifier },
                set: { model.setShortcutModifier($0) }
            )) {
                ForEach(GlobalShortcutModifier.allCases) { modifier in Text(modifier.label).tag(modifier) }
            }
            .accessibilityLabel("快捷键修饰键组合")

            GroupBox {
                VStack(spacing: 0) {
                    ForEach(filteredShortcuts) { row in
                        HStack {
                            Text(row.name)
                            Spacer()
                            Text(row.keys).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                            Text(row.implemented ? "已接入" : "规划中")
                                .font(.caption2)
                                .foregroundStyle(row.implemented ? .green : .secondary)
                        }
                        .padding(.vertical, 6)
                    }
                }
            }
            HStack {
                Button("检查冲突") { model.recheckShortcuts() }
                    .accessibilityLabel("重新检查快捷键冲突")
                Text(model.hasShortcutConflict ? "检测到冲突，冲突项未注册。" : "未检测到冲突。")
                    .font(.caption)
                    .foregroundStyle(model.hasShortcutConflict ? .orange : .secondary)
            }
        }
    }

    private var filteredShortcuts: [ShortcutDefinition] {
        let modifier = model.shortcutPreferences.modifier.label
        let rows = [
            ShortcutDefinition(name: "与相邻窗口交换", keys: "\(modifier) + 方向键", implemented: true),
            ShortcutDefinition(name: "暂停 / 恢复", keys: "\(modifier)T", implemented: true),
            ShortcutDefinition(name: "切换堆叠成员", keys: "\(modifier)]", implemented: true),
            ShortcutDefinition(name: "切换布局", keys: "\(modifier)L", implemented: false),
            ShortcutDefinition(name: "主窗口比例", keys: "\(modifier)R", implemented: false),
            ShortcutDefinition(name: "Tab View", keys: "\(modifier)Tab", implemented: true),
            ShortcutDefinition(name: "专注模式", keys: "菜单入口 + Esc", implemented: true),
            ShortcutDefinition(name: "防窥 / 清屏", keys: "菜单入口 + Esc", implemented: true),
            ShortcutDefinition(name: "打开 Setup", keys: "\(modifier)1…9", implemented: true)
        ]
        guard !shortcutSearch.isEmpty else { return rows }
        return rows.filter {
            $0.name.localizedCaseInsensitiveContains(shortcutSearch)
                || $0.keys.localizedCaseInsensitiveContains(shortcutSearch)
        }
    }

    private var appearancePanel: some View {
        Group {
            sectionHeader("外观", "修改即时预览并保存到本地，重启后保留；跟随系统时尊重系统外观。")
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("外观", selection: Binding(
                        get: { model.appearance.mode },
                        set: { mode in
                            model.updateAppearance(updatedAppearance { $0.mode = mode })
                        }
                    )) {
                        ForEach(AppearanceMode.allCases) { mode in Text(mode.label).tag(mode) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel("外观模式")

                    Picker("强调色", selection: Binding(
                        get: { model.appearance.accentName },
                        set: { name in
                            model.updateAppearance(updatedAppearance { $0.accentName = name })
                        }
                    )) {
                        ForEach(AccentChoice.presets) { accent in Text(accent.name).tag(accent.name) }
                    }
                    .accessibilityLabel("强调色")

                    Slider(value: Binding(
                        get: { model.appearance.highlightOpacity },
                        set: { value in
                            model.updateAppearance(updatedAppearance { $0.highlightOpacity = value })
                        }
                    ), in: 0.06...0.45, step: 0.01)
                    .accessibilityLabel("高亮透明度")
                    Text("高亮透明度：\(Int(model.appearance.highlightOpacity * 100))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Toggle("显示窗口边框 / 高亮描边", isOn: Binding(
                        get: { model.appearance.showBorders },
                        set: { value in
                            model.updateAppearance(updatedAppearance { $0.showBorders = value })
                        }
                    ))
                    .accessibilityLabel("显示窗口边框高亮描边")

                    Toggle("减少动态效果", isOn: Binding(
                        get: { model.appearance.reduceMotion },
                        set: { value in
                            model.updateAppearance(updatedAppearance { $0.reduceMotion = value })
                        }
                    ))
                    .accessibilityLabel("减少动态效果")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            infoCallout("高对比度焦点环由系统管理；减少动态效果偏好会与系统设置一并尊重。", symbol: "paintpalette")
        }
    }

    private func updatedAppearance(_ mutate: (inout AppearancePreferences) -> Void) -> AppearancePreferences {
        var current = model.appearance
        mutate(&current)
        return current
    }

    private var licenseStateColor: Color {
        switch model.entitlementStatus {
        case .active, .trial: .green
        case .needsActivation: .orange
        case .unavailable: .red
        }
    }

    private var licensePanel: some View {
        Group {
            sectionHeader("许可与关于", "离线期间核心窗口管理继续工作。")
            HStack(spacing: 14) {
                Image(systemName: "rectangle.split.2x1")
                    .font(.system(size: 34))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("EasyWindow").font(.title3.weight(.semibold))
                    Text("macOS 15+ · Apple silicon · 开发构建")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("当前状态：\(LicensePlanner.label(for: model.entitlementStatus))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(licenseStateColor)
                }
                Spacer()
            }
            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    LabeledContent("当前许可", value: LicensePlanner.label(for: model.entitlementStatus))
                    LabeledContent("激活服务", value: "未接入 · 无在线核验")
                    LabeledContent("检查更新", value: "未接入更新服务")
                    if case .needsActivation = model.entitlementStatus {
                        Text("试用期已结束。激活服务尚未接入，核心窗口管理仍可继续使用。")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            infoCallout("本地演示状态，不代表已购买或已验证的许可。正式激活需要在线核验并将密钥引用存入 Keychain；更新须经验签且由用户确认后安装，网络失败时显示可重试状态，不暗示成功。", symbol: "hand.raised")
        }
    }

    private func sectionHeader(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.title3.weight(.semibold))
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private func infoCallout(_ text: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol).foregroundStyle(Color.accentColor)
            Text(text).font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct ShortcutDefinition: Identifiable {
    let name: String
    let keys: String
    let implemented: Bool
    var id: String { name }
}

private extension LayoutKind {
    var symbolName: String {
        switch self {
        case .grid: "square.grid.2x2"
        case .columns: "rectangle.split.3x1"
        case .rows: "rectangle.split.1x3"
        case .side: "rectangle.split.2x1"
        }
    }
}
