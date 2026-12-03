import AppKit

struct WindowToolbarState {
    let frame: CGRect
    let canDrag: Bool
    let canSwap: Bool
    let canMakeMain: Bool
    let canCycleStack: Bool
    let stackPosition: Int
    let stackCount: Int
    let isFloating: Bool
    let isApplicationExcluded: Bool
}

enum WindowToolbarAction {
    case swap
    case makeMain
    case cycleStack
    case toggleFloating
    case excludeApplication
}

enum WindowToolbarDragPhase {
    case began
    case changed
    case ended
    case cancelled
}

enum WindowOrderPlanner {
    static func swappingWithNext(
        _ order: [WindowIdentity],
        source: WindowIdentity,
        eligible: Set<WindowIdentity>
    ) -> [WindowIdentity]? {
        let eligibleOrder = order.filter(eligible.contains)
        guard eligibleOrder.count > 1,
              let eligibleIndex = eligibleOrder.firstIndex(of: source),
              let sourceIndex = order.firstIndex(of: source) else { return nil }
        let destination = eligibleOrder[(eligibleIndex + 1) % eligibleOrder.count]
        guard let destinationIndex = order.firstIndex(of: destination) else { return nil }
        var result = order
        result.swapAt(sourceIndex, destinationIndex)
        return result
    }

    static func makingMain(_ order: [WindowIdentity], source: WindowIdentity) -> [WindowIdentity]? {
        guard let sourceIndex = order.firstIndex(of: source) else { return nil }
        var result = order
        result.remove(at: sourceIndex)
        result.insert(source, at: 0)
        return result
    }
}

enum WindowToolbarGeometry {
    static let size = CGSize(width: 210, height: 36)

    static func frame(for windowFrame: CGRect) -> CGRect? {
        guard windowFrame.width >= 190, windowFrame.height >= 44 else { return nil }
        let proposedX = windowFrame.midX - size.width / 2
        let minimumX = windowFrame.minX + 52
        let maximumX = windowFrame.maxX - size.width - 12
        let x = minimumX <= maximumX
            ? min(max(proposedX, minimumX), maximumX)
            : windowFrame.midX - size.width / 2
        return CGRect(x: x, y: windowFrame.maxY - 33, width: size.width, height: size.height)
    }
}

@MainActor
final class WindowToolbarController {
    private let panel: NSPanel
    private let dragHandle: WindowToolbarDragHandle
    private let swapButton: NSButton
    private let mainButton: NSButton
    private let stackButton: NSButton
    private let floatingButton: NSButton
    private let excludeButton: NSButton

    init(
        onAction: @escaping (WindowToolbarAction) -> Void,
        onDrag: @escaping (WindowToolbarDragPhase, CGPoint) -> Void
    ) {
        dragHandle = WindowToolbarDragHandle(onDrag: onDrag)
        swapButton = Self.makeButton(
            symbol: "arrow.left.arrow.right",
            label: "与下一个窗口交换",
            action: .swap
        )
        mainButton = Self.makeButton(
            symbol: "arrow.up.left.and.arrow.down.right",
            label: "设为主窗口",
            action: .makeMain
        )
        stackButton = Self.makeButton(symbol: "square.stack.3d.up", label: "切换堆叠成员", action: .cycleStack)
        floatingButton = Self.makeButton(symbol: "eye", label: "浮动此窗口", action: .toggleFloating)
        excludeButton = Self.makeButton(symbol: "nosign", label: "排除此应用", action: .excludeApplication)
        for button in [swapButton, mainButton, stackButton, floatingButton, excludeButton] {
            (button as? WindowToolbarButton)?.actionHandler = onAction
        }

        panel = NSPanel(
            contentRect: CGRect(origin: .zero, size: WindowToolbarGeometry.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.setAccessibilityLabel("窗口快捷操作")

        let background = NSVisualEffectView()
        background.material = .popover
        background.blendingMode = .withinWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 10
        background.layer?.borderWidth = 1
        background.layer?.borderColor = NSColor.separatorColor.cgColor
        background.layer?.masksToBounds = true

        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 2
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 6, bottom: 4, right: 6)
        stack.addArrangedSubview(dragHandle)
        stack.addArrangedSubview(Self.makeSeparator())
        stack.addArrangedSubview(swapButton)
        stack.addArrangedSubview(mainButton)
        stack.addArrangedSubview(stackButton)
        stack.addArrangedSubview(Self.makeSeparator())
        stack.addArrangedSubview(floatingButton)
        stack.addArrangedSubview(excludeButton)

        background.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            stack.topAnchor.constraint(equalTo: background.topAnchor),
            stack.bottomAnchor.constraint(equalTo: background.bottomAnchor)
        ])
        panel.contentView = background
    }

    func update(_ state: WindowToolbarState) {
        dragHandle.isEnabled = state.canDrag
        dragHandle.toolTip = state.canDrag ? "拖动以交换窗口" : "此窗口不可移动"
        swapButton.isEnabled = state.canSwap
        mainButton.isEnabled = state.canMakeMain
        stackButton.isEnabled = state.canCycleStack
        let stackLabel = state.stackCount > 1
            ? "切换堆叠成员（\(state.stackPosition)/\(state.stackCount)）"
            : "切换堆叠成员"
        stackButton.toolTip = state.canCycleStack ? stackLabel : "此窗口没有可切换的堆叠成员"
        stackButton.setAccessibilityLabel(stackLabel)
        excludeButton.isEnabled = !state.isApplicationExcluded
        floatingButton.image = Self.symbol(state.isFloating ? "eye.slash" : "eye")
        floatingButton.toolTip = state.isFloating ? "恢复平铺此窗口" : "本次会话浮动此窗口"
        floatingButton.setAccessibilityLabel(state.isFloating ? "恢复平铺此窗口" : "浮动此窗口")
        panel.setFrame(state.frame, display: true)
        panel.orderFront(nil)
    }

    func hide() {
        panel.orderOut(nil)
    }

    private static func makeButton(symbol: String, label: String, action: WindowToolbarAction?) -> NSButton {
        let button = WindowToolbarButton(action: action)
        button.image = self.symbol(symbol)
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.toolTip = label
        button.setAccessibilityLabel(label)
        button.wantsLayer = true
        button.layer?.cornerRadius = 6
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 28),
            button.heightAnchor.constraint(equalToConstant: 28)
        ])
        return button
    }

    private static func makeSeparator() -> NSView {
        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            separator.widthAnchor.constraint(equalToConstant: 1),
            separator.heightAnchor.constraint(equalToConstant: 16)
        ])
        return separator
    }

    private static func symbol(_ name: String) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(configuration)
    }
}

private final class WindowToolbarButton: NSButton {
    private let toolbarAction: WindowToolbarAction?
    var actionHandler: ((WindowToolbarAction) -> Void)?

    init(action: WindowToolbarAction?) {
        toolbarAction = action
        super.init(frame: .zero)
        target = self
        self.action = #selector(performToolbarAction)
        contentTintColor = .secondaryLabelColor
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func performToolbarAction() {
        guard let toolbarAction else { return }
        actionHandler?(toolbarAction)
    }
}

private final class WindowToolbarDragHandle: NSView {
    private let onDrag: (WindowToolbarDragPhase, CGPoint) -> Void
    private var trackingAreaReference: NSTrackingArea?
    var isEnabled = true

    init(onDrag: @escaping (WindowToolbarDragPhase, CGPoint) -> Void) {
        self.onDrag = onDrag
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6
        toolTip = "拖动以交换窗口"
        setAccessibilityLabel("拖动交换窗口")
        setAccessibilityRole(.button)

        let imageView = NSImageView()
        imageView.image = NSImage(systemSymbolName: "circle.grid.3x3", accessibilityDescription: nil)
        imageView.contentTintColor = .secondaryLabelColor
        addSubview(imageView)
        imageView.translatesAutoresizingMaskIntoConstraints = false
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 28),
            heightAnchor.constraint(equalToConstant: 28),
            imageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: centerYAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 15),
            imageView.heightAnchor.constraint(equalToConstant: 15)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingAreaReference { removeTrackingArea(trackingAreaReference) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingAreaReference = area
    }

    override func mouseEntered(with event: NSEvent) {
        if isEnabled { NSCursor.openHand.set() }
    }

    override func mouseExited(with event: NSEvent) {
        NSCursor.arrow.set()
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        NSCursor.closedHand.set()
        onDrag(.began, NSEvent.mouseLocation)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isEnabled else { return }
        onDrag(.changed, NSEvent.mouseLocation)
    }

    override func mouseUp(with event: NSEvent) {
        NSCursor.openHand.set()
        onDrag(.ended, NSEvent.mouseLocation)
    }

    override func cancelOperation(_ sender: Any?) {
        NSCursor.arrow.set()
        onDrag(.cancelled, NSEvent.mouseLocation)
    }
}
