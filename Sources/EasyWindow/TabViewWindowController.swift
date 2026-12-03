import AppKit
import SwiftUI

/// Presents window cards for quick switching. The hosting view is created on
/// demand from in-memory snapshots and discarded on close so titles do not
/// outlive the overlay.
@MainActor
final class TabViewWindowController {
    private var panel: NSPanel?

    func show(
        windows: [TabWindowSnapshot],
        initialSelection: Int?,
        onSelect: @escaping (WindowIdentity) -> Void,
        onCancel: @escaping () -> Void
    ) {
        close()
        guard !windows.isEmpty else { return }
        let columns = TabViewPlanner.columnCount(for: windows.count)
        let rows = Int(ceil(Double(windows.count) / Double(max(1, columns))))
        let cellWidth: CGFloat = 190
        let cellHeight: CGFloat = 112
        let width = CGFloat(columns) * cellWidth + CGFloat(columns + 1) * 12
        let height = CGFloat(rows) * cellHeight + CGFloat(rows + 1) * 12 + 52
        let screen = NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = CGRect(
            x: screen.midX - width / 2,
            y: screen.midY - height / 2,
            width: width,
            height: height
        )
        let panel = NSPanel(
            contentRect: frame,
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = ""
        panel.titlebarAppearsTransparent = true
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: TabOverview(
            windows: windows,
            columns: columns,
            selection: initialSelection ?? 0,
            onSelect: { [weak self] identity in
                self?.close()
                onSelect(identity)
            },
            onCancel: { [weak self] in
                self?.close()
                onCancel()
            }
        ))
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.panel = panel
    }

    func close() {
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
    }
}

struct TabOverview: View {
    let windows: [TabWindowSnapshot]
    let columns: Int
    @State var selection: Int
    let onSelect: (WindowIdentity) -> Void
    let onCancel: () -> Void

    private let gridSpacing: CGFloat = 12

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Tab View", systemImage: "rectangle.on.rectangle")
                    .font(.headline)
                Spacer()
                Text("方向键选择 · Enter 打开 · Esc 关闭")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            LazyVGrid(
                columns: Array(repeating: GridItem(.fixed(190), spacing: gridSpacing), count: columns),
                spacing: gridSpacing
            ) {
                ForEach(Array(windows.enumerated()), id: \.element.id) { index, window in
                    card(window, selected: index == selection)
                        .onTapGesture {
                            selection = index
                            onSelect(window.identity)
                        }
                }
            }
        }
        .padding(14)
        .frame(width: CGFloat(columns) * 190 + CGFloat(columns + 1) * gridSpacing)
        .background(VisualEffectBackground())
        .onKeyPress(.leftArrow) { move(.left); return .handled }
        .onKeyPress(.rightArrow) { move(.right); return .handled }
        .onKeyPress(.upArrow) { move(.up); return .handled }
        .onKeyPress(.downArrow) { move(.down); return .handled }
        .onKeyPress(.return) {
            if let identity = TabViewPlanner.activationTarget(windows, at: selection) {
                onSelect(identity)
            }
            return .handled
        }
        .onKeyPress(.escape) {
            onCancel()
            return .handled
        }
        .onExitCommand { onCancel() }
    }

    private func card(_ window: TabWindowSnapshot, selected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "app.dashed")
                    .foregroundStyle(Color.accentColor)
                Text(window.bundleIdentifier)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if window.isFocused {
                    Spacer()
                    Image(systemName: "circle.fill")
                        .font(.system(size: 6))
                        .foregroundStyle(Color.accentColor)
                }
            }
            Text(window.displayTitle)
                .font(.callout.weight(.medium))
                .lineLimit(2)
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)
        }
        .padding(10)
        .frame(width: 190, height: 112, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(selected ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(selected ? Color.accentColor : Color.clear, lineWidth: 2)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(window.displayTitle)，\(window.bundleIdentifier)")
        .accessibilityValue(selected ? "已选中" : "未选中")
    }

    private func move(_ direction: TabNavigationDirection) {
        guard let next = TabViewPlanner.move(
            from: selection,
            direction: direction,
            count: windows.count,
            columns: columns
        ) else { return }
        selection = next
    }
}

private struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .withinWindow
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = 14
        view.layer?.masksToBounds = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
