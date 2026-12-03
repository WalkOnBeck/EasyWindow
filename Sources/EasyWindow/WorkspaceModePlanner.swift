import Foundation

enum WorkspaceMode: Equatable {
    case none
    case focus(window: WindowIdentity)
    case noPeek
    case cleanSpace
}

/// The frame/order state captured before entering a reversible mode.
struct WorkspaceModeSnapshot {
    var frames: [WindowIdentity: CGRect] = [:]
    var order: [String: [WindowIdentity]] = [:]
}

/// Pure rules for reversible workspace modes. Kept independent of AppKit so
/// mode transitions and restoration can be verified deterministically.
enum WorkspaceModePlanner {
    /// Selecting the active mode exits it; selecting another mode replaces it.
    static func toggled(_ requested: WorkspaceMode, from current: WorkspaceMode) -> WorkspaceMode {
        requested == current ? .none : requested
    }

    /// Layout automation must pause while a mode owns window frames.
    static func isLayoutLocked(_ mode: WorkspaceMode) -> Bool {
        if case .focus = mode { return true }
        return false
    }

    /// Enlarges the focused window toward the center of its work area.
    static func focusFrame(windowFrame: CGRect, in workArea: CGRect, scale: CGFloat = 0.82) -> CGRect {
        guard workArea.width >= 240, workArea.height >= 200 else { return workArea }
        let bounded = min(0.95, max(0.5, scale))
        let width = workArea.width * bounded
        let height = workArea.height * bounded
        let frame = CGRect(
            x: workArea.midX - width / 2,
            y: workArea.midY - height / 2,
            width: width,
            height: height
        )
        return frame.intersection(workArea)
    }

    static func capture(
        windows: [(identity: WindowIdentity, frame: CGRect, displayID: String)],
        order: [String: [WindowIdentity]]
    ) -> WorkspaceModeSnapshot {
        var snapshot = WorkspaceModeSnapshot()
        snapshot.order = order
        for window in windows {
            snapshot.frames[window.identity] = window.frame
        }
        return snapshot
    }

    /// Restores only windows that still exist, so closing a window during a
    /// mode cannot resurrect a stale frame.
    static func restoredFrames(
        _ snapshot: WorkspaceModeSnapshot,
        present: Set<WindowIdentity>
    ) -> [WindowIdentity: CGRect] {
        snapshot.frames.filter { present.contains($0.key) }
    }

    static func shouldExitOnInterruption(_ mode: WorkspaceMode) -> Bool {
        mode != .none
    }
}
