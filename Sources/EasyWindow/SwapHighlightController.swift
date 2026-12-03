import AppKit

struct SwapWindowSnapshot {
    let identity: WindowIdentity
    let displayID: String
    let frame: CGRect
    var isTilingEnabled = true
}

enum SwapTargetPlanner {
    static func destination(
        sourceID: WindowIdentity,
        sourceDisplayID: String,
        draggedFrame: CGRect,
        pointer: CGPoint,
        candidates: [SwapWindowSnapshot]
    ) -> SwapWindowSnapshot? {
        let draggedCenter = CGPoint(x: draggedFrame.midX, y: draggedFrame.midY)
        let hits = candidates.filter { candidate in
            candidate.identity != sourceID
                && candidate.displayID == sourceDisplayID
                && candidate.isTilingEnabled
                && (candidate.frame.contains(pointer) || candidate.frame.contains(draggedCenter))
        }
        return hits.max { lhs, rhs in
            let lhsArea = lhs.frame.intersection(draggedFrame).area
            let rhsArea = rhs.frame.intersection(draggedFrame).area
            if lhsArea != rhsArea { return lhsArea < rhsArea }
            return lhs.identity.description < rhs.identity.description
        }
    }
}

@MainActor
final class SwapHighlightController {
    private let panel: NSPanel
    private let highlight: SwapHighlightView

    init() {
        panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.setAccessibilityLabel("拖动交换目标")

        highlight = SwapHighlightView()
        highlight.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(highlight)
        NSLayoutConstraint.activate([
            highlight.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            highlight.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            highlight.topAnchor.constraint(equalTo: content.topAnchor),
            highlight.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
        panel.contentView = content
    }

    func show(frame: CGRect) {
        panel.setFrame(frame, display: true)
        panel.orderFront(nil)
    }

    func hide() {
        panel.orderOut(nil)
    }

    func updateAppearance(opacity: CGFloat, showBorder: Bool) {
        highlight.opacity = opacity
        highlight.showBorder = showBorder
        highlight.needsDisplay = true
    }
}

private final class SwapHighlightView: NSView {
    private let label = NSTextField(labelWithString: "释放以交换")
    var opacity: CGFloat = 0.14
    var showBorder = true

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        label.font = .systemFont(ofSize: 12, weight: .semibold)
        label.textColor = .controlAccentColor
        label.alignment = .center
        label.backgroundColor = .clear
        label.isBezeled = false
        label.isEditable = false
        label.setAccessibilityLabel("交换目标，松开鼠标以交换")
        addSubview(label)
        label.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -16)
        ])
        setAccessibilityLabel("交换目标，松开鼠标以交换")
        setAccessibilityRole(.staticText)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 8, yRadius: 8)
        NSColor.controlAccentColor.withAlphaComponent(opacity).setFill()
        path.fill()
        guard showBorder else { return }
        path.lineWidth = 2
        path.setLineDash([6, 4], count: 2, phase: 0)
        NSColor.controlAccentColor.setStroke()
        path.stroke()
    }
}

private extension CGRect {
    var area: CGFloat { max(0, width) * max(0, height) }
}
