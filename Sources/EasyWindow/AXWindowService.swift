import AppKit
import ApplicationServices
import CoreGraphics

@MainActor
final class AXWindowService {
    var onChange: (() -> Void)?
    var onGeometryChange: (() -> Void)?
    private var observers: [pid_t: AXObserver] = [:]
    private var observedWindows: Set<WindowIdentity> = []

    var isAuthorized: Bool {
        AXIsProcessTrusted()
    }

    func requestAuthorizationPrompt() {
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
    }

    func scan() -> [ManagedWindow] {
        guard isAuthorized else {
            NSLog("EW_DIAG AX_SCAN unauthorized")
            return []
        }
        let displays = DisplayDescriptor.current()
        let visibleWindows = onScreenWindows()
        let applications = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isHidden
                && $0.processIdentifier != ProcessInfo.processInfo.processIdentifier
        }
        var result: [ManagedWindow] = []
        var readableApplications = 0
        var accessibilityWindows = 0
        var standardWindows = 0
        var visibleMatches = 0

        for app in applications {
            let pid = app.processIdentifier
            guard let bundleID = app.bundleIdentifier else { continue }
            let appElement = AXUIElementCreateApplication(pid)
            installObserver(for: pid, application: appElement)
            guard let windows = attribute(appElement, kAXWindowsAttribute as CFString) as? [AXUIElement] else { continue }
            readableApplications += 1
            accessibilityWindows += windows.count
            let focusedWindow = attribute(appElement, kAXFocusedWindowAttribute as CFString).map { $0 as! AXUIElement }

            for element in windows {
                guard attribute(element, kAXRoleAttribute as CFString) as? String == (kAXWindowRole as String),
                      attribute(element, kAXSubroleAttribute as CFString) as? String == (kAXStandardWindowSubrole as String) else { continue }
                standardWindows += 1
                guard
                      (attribute(element, kAXMinimizedAttribute as CFString) as? Bool) != true,
                      (attribute(element, "AXFullScreen" as CFString) as? Bool) != true,
                      let position = pointAttribute(element, kAXPositionAttribute as CFString),
                      let size = sizeAttribute(element, kAXSizeAttribute as CFString) else { continue }

                let axRect = CGRect(origin: position, size: size)
                guard let nativeWindow = matchingVisibleWindow(pid: pid, frame: axRect, windows: visibleWindows) else { continue }
                visibleMatches += 1
                let identity = WindowIdentity(processID: pid, token: UInt(nativeWindow.number))
                installWindowNotifications(for: element, identity: identity, pid: pid)
                let cocoaRect = CoordinateMapper.accessibilityToCocoa(axRect)
                guard let display = display(containing: cocoaRect, in: displays) else { continue }
                let resizable = isAttributeSettable(element, kAXSizeAttribute as CFString)
                let minimumSize = resizable
                    ? (sizeAttribute(element, "AXMinSize" as CFString) ?? CGSize(width: 320, height: 200))
                    : size
                let title = attribute(element, kAXTitleAttribute as CFString) as? String
                result.append(ManagedWindow(
                    identity: identity,
                    bundleIdentifier: bundleID,
                    displayID: display.id,
                    frame: cocoaRect,
                    minimumSize: minimumSize,
                    isMovable: isAttributeSettable(element, kAXPositionAttribute as CFString),
                    isResizable: resizable,
                    title: title,
                    isFocused: focusedWindow.map { CFEqual($0, element) } ?? false,
                    element: element
                ))
            }
        }
        NSLog(
            "EW_DIAG AX_SCAN apps=%ld visible=%ld readable=%ld axWindows=%ld standard=%ld matched=%ld accepted=%ld",
            applications.count,
            visibleWindows.count,
            readableApplications,
            accessibilityWindows,
            standardWindows,
            visibleMatches,
            result.count
        )
        return result
    }

    /// Activates the owning application and raises the chosen window.
    @discardableResult
    func activate(_ window: ManagedWindow) -> Bool {
        let app = NSRunningApplication(processIdentifier: window.identity.processID)
        let activated = app?.activate() ?? false
        return raise(window) && activated
    }

    /// Brings a window to the front without activating its application.
    @discardableResult
    func raise(_ window: ManagedWindow) -> Bool {
        let status = AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
        if status != .success {
            NSLog("EW_DIAG AX_RAISE failed status=%d", status.rawValue)
        }
        return status == .success
    }

    @discardableResult
    func move(_ window: ManagedWindow, to cocoaFrame: CGRect) -> Bool {
        var position = CoordinateMapper.cocoaToAccessibility(cocoaFrame).origin
        var size = cocoaFrame.size
        guard let positionValue = AXValueCreate(.cgPoint, &position),
              let sizeValue = AXValueCreate(.cgSize, &size) else { return false }
        let positionResult = AXUIElementSetAttributeValue(window.element, kAXPositionAttribute as CFString, positionValue)
        let sizeResult = window.isResizable
            ? AXUIElementSetAttributeValue(window.element, kAXSizeAttribute as CFString, sizeValue)
            : .success
        if positionResult != .success || sizeResult != .success {
            NSLog("EW_DIAG AX_MOVE failed position=%d size=%d", positionResult.rawValue, sizeResult.rawValue)
        }
        return positionResult == .success && sizeResult == .success
    }

    private func installObserver(for pid: pid_t, application: AXUIElement) {
        guard observers[pid] == nil else { return }
        var observer: AXObserver?
        guard AXObserverCreate(pid, easyWindowAXObserverCallback, &observer) == .success,
              let observer else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        let notifications = [
            kAXWindowCreatedNotification,
            kAXFocusedWindowChangedNotification,
            kAXApplicationActivatedNotification
        ]
        for notification in notifications {
            _ = AXObserverAddNotification(observer, application, notification as CFString, context)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        observers[pid] = observer
    }

    private func installWindowNotifications(for window: AXUIElement, identity: WindowIdentity, pid: pid_t) {
        guard !observedWindows.contains(identity), let observer = observers[pid] else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        // Geometry notifications only reposition overlays; they do not trigger another layout pass.
        let notifications = [
            kAXUIElementDestroyedNotification,
            kAXWindowMiniaturizedNotification,
            kAXWindowDeminiaturizedNotification,
            kAXWindowMovedNotification,
            kAXWindowResizedNotification
        ]
        for notification in notifications {
            _ = AXObserverAddNotification(observer, window, notification as CFString, context)
        }
        observedWindows.insert(identity)
    }

    private func display(containing rect: CGRect, in displays: [DisplayDescriptor]) -> DisplayDescriptor? {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        return displays.first(where: { $0.screen.frame.contains(center) })
            ?? displays.max(by: { $0.screen.frame.intersection(rect).area < $1.screen.frame.intersection(rect).area })
    }

    private func onScreenWindows() -> [VisibleWindow] {
        let rows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        return rows.compactMap { row in
            guard let pid = row[kCGWindowOwnerPID as String] as? NSNumber,
                  let number = row[kCGWindowNumber as String] as? NSNumber,
                  let boundsValue = row[kCGWindowBounds as String] else { return nil }
            let bounds = boundsValue as! CFDictionary
            guard let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            return VisibleWindow(processID: pid.int32Value, number: number.uint32Value, frame: frame)
        }
    }

    private func matchingVisibleWindow(pid: pid_t, frame: CGRect, windows: [VisibleWindow]) -> VisibleWindow? {
        let candidates = windows.filter { $0.processID == pid }
        guard let match = candidates.min(by: { frameDistance($0.frame, frame) < frameDistance($1.frame, frame) }),
              frameDistance(match.frame, frame) < 48 else { return nil }
        return match
    }

    private func frameDistance(_ lhs: CGRect, _ rhs: CGRect) -> CGFloat {
        abs(lhs.minX - rhs.minX) + abs(lhs.minY - rhs.minY)
            + abs(lhs.width - rhs.width) + abs(lhs.height - rhs.height)
    }

    private func attribute(_ element: AXUIElement, _ name: CFString) -> Any? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name, &value) == .success else { return nil }
        return value
    }

    private func pointAttribute(_ element: AXUIElement, _ name: CFString) -> CGPoint? {
        guard let value = attribute(element, name), CFGetTypeID(value as CFTypeRef) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        guard AXValueGetValue(value as! AXValue, .cgPoint, &point) else { return nil }
        return point
    }

    private func sizeAttribute(_ element: AXUIElement, _ name: CFString) -> CGSize? {
        guard let value = attribute(element, name), CFGetTypeID(value as CFTypeRef) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        guard AXValueGetValue(value as! AXValue, .cgSize, &size) else { return nil }
        return size
    }

    private func isAttributeSettable(_ element: AXUIElement, _ name: CFString) -> Bool {
        var settable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(element, name, &settable) == .success && settable.boolValue
    }
}

private let easyWindowAXObserverCallback: AXObserverCallback = { _, _, notification, refcon in
    guard let refcon else { return }
    let service = Unmanaged<AXWindowService>.fromOpaque(refcon).takeUnretainedValue()
    let name = notification as String
    Task { @MainActor in
        if name == kAXWindowMovedNotification || name == kAXWindowResizedNotification {
            service.onGeometryChange?()
        } else {
            service.onChange?()
        }
    }
}

private extension CGRect {
    var area: CGFloat { max(0, width) * max(0, height) }
}

private struct VisibleWindow {
    let processID: pid_t
    let number: UInt32
    let frame: CGRect
}
