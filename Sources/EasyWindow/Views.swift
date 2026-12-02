import AppKit
import SwiftUI

struct MenuBarPanel: View {
    @ObservedObject var model: AppModel
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("EasyWindow", systemImage: "rectangle.split.2x1")
                    .font(.headline)
                Spacer()
                Text(statusLabel)
                    .foregroundColor(model.hasCompletedOnboarding && !model.isPaused ? .green : .secondary)
            }

            if !model.isAuthorized {
                Text("需要辅助功能权限才能整理其他应用窗口。")
                    .font(.callout)
                HStack {
                    Button("打开系统设置", action: model.openAccessibilitySettings)
                    Button("检查授权", action: model.requestAccessibilityPermission)
                }
            } else {
                if model.displayIDs.count > 1 {
                    Picker("显示器", selection: Binding(
                        get: { model.selectedDisplayID ?? model.displayIDs.first ?? "" },
                        set: { model.selectedDisplayID = $0 }
                    )) {
                        ForEach(model.displayIDs, id: \.self) { displayID in
                            Text(displayLabel(displayID)).tag(displayID)
                        }
                    }
                }

                if let displayID = model.selectedDisplayID {
                    let profile = model.profile(for: displayID)
                    Picker("布局", selection: Binding(
                        get: { model.profile(for: displayID).layout },
                        set: { model.setLayout($0, for: displayID) }
                    )) {
                        ForEach(LayoutKind.allCases) { kind in Text(kind.rawValue).tag(kind) }
                    }
                    Picker("窗口数", selection: Binding(
                        get: { model.profile(for: displayID).tileLimit },
                        set: { model.setTileLimit($0, for: displayID) }
                    )) {
                        ForEach(1...model.maximumTileCount(for: displayID), id: \.self) { Text("\($0)").tag($0) }
                    }
                    Toggle("突出主窗口", isOn: Binding(
                        get: { model.profile(for: displayID).mainWindowEnabled || profile.layout == .side },
                        set: { model.setMainWindowEnabled($0, for: displayID) }
                    ))
                    if profile.layout == .side || profile.mainWindowEnabled {
                        Picker("主窗口比例", selection: Binding(
                            get: { MainWindowRatio.nearest(to: model.profile(for: displayID).mainRatio) },
                            set: { model.setMainRatio($0, for: displayID) }
                        )) {
                            ForEach(MainWindowRatio.allCases) { ratio in Text(ratio.label).tag(ratio) }
                        }
                    }
                }
            }

            if let error = model.lastError {
                Text(error).font(.caption).foregroundStyle(.secondary)
            }

            Divider()
            HStack {
                Menu("交换窗口") {
                    Button("与左侧窗口交换") { model.perform(.left) }
                    Button("与右侧窗口交换") { model.perform(.right) }
                    Button("与上方窗口交换") { model.perform(.up) }
                    Button("与下方窗口交换") { model.perform(.down) }
                }
                Button(primaryActionLabel, action: primaryAction)
                Button("设置…", action: { openSettings() })
                Spacer()
                Button("退出") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .buttonStyle(.borderless)
        }
        .padding(14)
        .frame(width: 330)
        .onAppear {
            if !model.hasPresentedWelcome && !model.hasCompletedOnboarding {
                model.markWelcomePresented()
                openWindow(id: "welcome")
            }
        }
    }

    private var statusLabel: String {
        guard model.hasCompletedOnboarding else { return "尚未开始" }
        return model.isPaused ? "已暂停" : "运行中"
    }

    private var primaryActionLabel: String {
        guard model.hasCompletedOnboarding else { return "整理工作区" }
        return model.isPaused ? "恢复平铺" : "暂停平铺"
    }

    private func primaryAction() {
        if model.hasCompletedOnboarding { model.togglePaused() }
        else { model.startManaging() }
    }

    private func displayLabel(_ id: String) -> String {
        guard let index = model.displayIDs.firstIndex(of: id) else { return "显示器" }
        return index == 0 ? "主显示器" : "显示器 \(index + 1)"
    }
}

struct WelcomeView: View {
    @ObservedObject var model: AppModel
    var onClose: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "rectangle.split.2x1")
                .font(.system(size: 46, weight: .light))
                .foregroundStyle(.tint)
            Text("整理你的工作区")
                .font(.largeTitle.weight(.semibold))
            Text("EasyWindow 使用 macOS 辅助功能权限移动和调整应用窗口。不会读取窗口内容或截屏。")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 380)

            if model.isAuthorized && model.hasCompletedOnboarding {
                Label("辅助功能权限已启用", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Button("开始使用", action: close).buttonStyle(.borderedProminent)
            } else if model.isAuthorized {
                Label("辅助功能权限已启用", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Button("整理工作区") {
                    model.startManaging()
                    close()
                }.buttonStyle(.borderedProminent)
                Button("稍后") { close() }.buttonStyle(.plain)
            } else {
                Button("打开辅助功能设置", action: model.openAccessibilitySettings)
                    .buttonStyle(.borderedProminent)
                Button("检查授权", action: model.requestAccessibilityPermission)
                Button("稍后设置") { close() }.buttonStyle(.plain)
            }
        }
        .padding(32)
        .onAppear { model.start() }
    }

    private func close() {
        onClose?()
        dismiss()
    }
}

struct SettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        TabView {
            generalSettings
                .tabItem { Label("通用", systemImage: "gear") }
            layoutSettings
                .tabItem { Label("布局与应用", systemImage: "rectangle.split.2x1") }
            keyboardSettings
                .tabItem { Label("键盘", systemImage: "keyboard") }
            aboutSettings
                .tabItem { Label("关于", systemImage: "info.circle") }
        }
        .padding(20)
        .frame(width: 560, height: 390)
    }

    private var generalSettings: some View {
        Form {
            Toggle("登录时启动 EasyWindow", isOn: Binding(
                get: { model.launchAtLogin },
                set: { model.setLaunchAtLogin($0) }
            ))
            LabeledContent("辅助功能") {
                HStack {
                    Text(model.isAuthorized ? "已授权" : "未授权")
                    Button("打开系统设置", action: model.openAccessibilitySettings)
                }
            }
            if let error = model.lastError { Text(error).foregroundStyle(.secondary) }
        }
        .padding()
    }

    private var layoutSettings: some View {
        Form {
            if let displayID = model.selectedDisplayID {
                Picker("布局屏幕", selection: Binding(
                    get: { model.selectedDisplayID ?? displayID },
                    set: { model.selectedDisplayID = $0 }
                )) {
                    ForEach(model.displayIDs, id: \.self) { Text($0.prefix(8)).tag($0) }
                }
                ForEach(model.tiledBundleIdentifiers(for: displayID), id: \.self) { bundleID in
                    Toggle(bundleID, isOn: Binding(
                        get: { model.isTilingEnabled(for: bundleID) },
                        set: { model.setTilingEnabled($0, for: bundleID) }
                    ))
                }
                if model.tiledBundleIdentifiers(for: displayID).isEmpty {
                    Text("打开应用窗口后，可在此管理平铺规则。")
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("未检测到显示器")
            }
        }
        .padding()
    }

    private var keyboardSettings: some View {
        Form {
            Toggle("启用全局快捷键", isOn: Binding(
                get: { model.shortcutPreferences.enabled },
                set: { model.setShortcutsEnabled($0) }
            ))
            Picker("修饰键组合", selection: Binding(
                get: { model.shortcutPreferences.modifier },
                set: { model.setShortcutModifier($0) }
            )) {
                ForEach(GlobalShortcutModifier.allCases) { modifier in
                    Text(modifier.label).tag(modifier)
                }
            }
            LabeledContent("交换焦点方向窗口", value: "\(model.shortcutPreferences.modifier.label) + 方向键")
            LabeledContent("暂停 / 恢复", value: "\(model.shortcutPreferences.modifier.label)T")
            Text("冲突的组合键会跳过注册；菜单栏仍提供暂停、布局和显示器操作。")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding()
    }

    private var aboutSettings: some View {
        VStack(spacing: 10) {
            Image(systemName: "rectangle.split.2x1").font(.system(size: 38))
            Text("EasyWindow").font(.title2.weight(.semibold))
            Text("原生 macOS 窗口布局工具")
                .foregroundStyle(.secondary)
            Text("窗口标题仅用于运行期间的窗口状态，不写入偏好设置。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
