import AppKit

/// Renders the reversible-mode feedback without capturing window content.
/// Focus dims everything outside the focused frame; No peek covers the screen
/// with an opaque veil; Clean Space shows a small instruction badge while the
/// windows are parked by AppModel.
@MainActor
final class WorkspaceModeOverlayController {
    private var panels: [NSPanel] = []
    var onRequestExit: (() -> Void)?

    func showFocus(excluding frame: CGRect, in displays: [DisplayDescriptor]) {
        clear()
        for display in displays {
            for mask in FocusMaskPlanner.masks(for: display.workArea, excluding: frame) {
                addPanel(frame: mask, style: .dim)
            }
        }
        addBadge(title: "Focus", detail: "点击此提示或按 Esc 恢复", displays: displays)
    }

    func showNoPeek(in displays: [DisplayDescriptor]) {
        clear()
        for display in displays {
            addPanel(frame: display.screen.frame, style: .veil)
        }
        addBadge(title: "No peek", detail: "点击此提示或按 Esc 恢复", displays: displays)
    }

    func showCleanSpace(in displays: [DisplayDescriptor]) {
        clear()
        for display in displays {
            addPanel(frame: display.screen.frame, style: .opaque)
        }
        addBadge(title: "Clean Space", detail: "点击此提示或按 Esc 恢复", displays: displays)
    }

    func hide() { clear() }

    private enum Style {
        case dim, veil, opaque
    }

    private func addPanel(frame: CGRect, style: Style) {
        let panel = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .screenSaver
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false

        let view = NSVisualEffectView(frame: panel.contentLayoutRect)
        view.material = style == .veil ? .hudWindow : .popover
        view.blendingMode = .withinWindow
        view.state = .active
        view.wantsLayer = true
        let opacity: CGFloat = style == .veil ? 0.82 : (style == .opaque ? 0.97 : 0.46)
        view.layer?.backgroundColor = NSColor.black.withAlphaComponent(opacity).cgColor
        panel.contentView = view
        panel.setFrame(frame, display: true)
        panel.orderFront(nil)
        panels.append(panel)
    }

    private func addBadge(title: String, detail: String, displays: [DisplayDescriptor]) {
        guard let display = displays.first else { return }
        let width: CGFloat = 280
        let height: CGFloat = 74
        let frame = CGRect(
            x: display.workArea.midX - width / 2,
            y: display.workArea.minY + 36,
            width: width,
            height: height
        )
        let panel = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .screenSaver + 1
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false

        let view = NSVisualEffectView(frame: panel.contentLayoutRect)
        view.material = .popover
        view.blendingMode = .withinWindow
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = 12
        view.layer?.masksToBounds = true
        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        titleLabel.textColor = .labelColor
        let detailLabel = NSTextField(labelWithString: detail)
        detailLabel.font = .systemFont(ofSize: 11)
        detailLabel.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [titleLabel, detailLabel])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 3
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
        let click = NSClickGestureRecognizer(target: self, action: #selector(requestExit))
        view.addGestureRecognizer(click)
        panel.contentView = view
        panel.orderFront(nil)
        panels.append(panel)
    }

    @objc private func requestExit() {
        onRequestExit?()
    }

    private func clear() {
        for panel in panels {
            panel.orderOut(nil)
            panel.close()
        }
        panels.removeAll()
    }
}
