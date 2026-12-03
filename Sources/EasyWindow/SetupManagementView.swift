import AppKit
import SwiftUI

struct SetupManagementView: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var draft = SetupDraft()
    @State private var editingID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Setups 场景", systemImage: "square.stack.3d.up")
                    .font(.title3.weight(.semibold))
                Spacer()
                Text("Beta").font(.caption.weight(.semibold)).foregroundStyle(.orange)
            }

            List {
                if model.setups.isEmpty {
                    Text("保存一个场景后，可用快捷键或此处一键恢复应用组合。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                ForEach(Array(model.setups.enumerated()), id: \.element.id) { index, setup in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "app.dashed").foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(setup.name).font(.callout.weight(.medium))
                            Text("\(setup.bundleIdentifiers.count) 个应用 · ⌃⌥\(index + 1)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if model.activeSetupID == setup.id {
                            Label("运行中", systemImage: "checkmark.circle")
                                .font(.caption)
                                .foregroundStyle(.green)
                        }
                        Button("编辑") { beginEditing(setup) }
                            .buttonStyle(.borderless)
                        if index < 9 {
                            Button(model.activeSetupID == setup.id ? "退出" : "启动") {
                                if model.activeSetupID == setup.id { model.deactivateSetup() }
                                else { model.activateSetup(id: setup.id) }
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .onDelete { indexSet in
                    for index in indexSet where model.setups.indices.contains(index) {
                        model.deleteSetup(id: model.setups[index].id)
                    }
                }
            }
            .listStyle(.inset(alternatesRowBackgrounds: true))
            .frame(minHeight: 180)

            GroupBox(editingID == nil ? "新建场景" : "编辑场景") {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("场景名称", text: $draft.name)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("场景名称")
                    Text("应用 bundle identifier（每行一个）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $draft.bundleIdentifiers)
                        .font(.system(.caption, design: .monospaced))
                        .frame(height: 64)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.3)))
                        .accessibilityLabel("应用列表")
                    HStack {
                        Button("从当前窗口添加") { draft.addCurrentlyTiled(from: model) }
                        Spacer()
                        if editingID != nil {
                            Button("取消") { draft = SetupDraft(); editingID = nil }
                        }
                        Button(editingID == nil ? "保存场景" : "更新场景") { saveDraft() }
                            .buttonStyle(.borderedProminent)
                            .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                infoCallout("仅保存应用标识与布局；不保存窗口标题或文档路径。场景外应用只隐藏不退出。", symbol: "hand.raised")
                Spacer(minLength: 0)
                Button("完成") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 620, height: 620)
    }

    private func beginEditing(_ setup: SetupDefinition) {
        editingID = setup.id
        draft = SetupDraft(
            name: setup.name,
            bundleIdentifiers: setup.bundleIdentifiers.joined(separator: "\n")
        )
    }

    private func saveDraft() {
        let identifiers = draft.bundleIdentifiers
            .split(separator: "\n")
            .map(String.init)
        let profile = model.selectedDisplayID.map { model.profile(for: $0) } ?? DisplayProfile()
        let displayProfiles = model.selectedDisplayID.map { [$0: profile] } ?? [:]
        let setup = SetupDefinition(
            id: editingID ?? UUID(),
            name: SetupPlanner.normalizedName(draft.name),
            bundleIdentifiers: identifiers,
            displayProfiles: displayProfiles,
            shortcut: nil
        )
        model.saveSetup(setup)
        draft = SetupDraft()
        editingID = nil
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

@MainActor
private struct SetupDraft {
    var name = ""
    var bundleIdentifiers = ""

    mutating func addCurrentlyTiled(from model: AppModel) {
        let bundleIDs = Array(Set(model.windows.map(\.bundleIdentifier))).sorted()
        bundleIdentifiers = (Set(bundleIdentifiers.split(separator: "\n").map(String.init))
            .union(bundleIDs)).sorted().joined(separator: "\n")
    }
}
