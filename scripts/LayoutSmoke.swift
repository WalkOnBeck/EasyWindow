import AppKit
import ApplicationServices

@main
enum LayoutSmoke {
    static func main() {
        let engine = LayoutEngine()
        let workArea = CGRect(x: 0, y: 0, width: 1200, height: 800)
        let windows = (1...5).map { index in
            ManagedWindow(
                identity: WindowIdentity(processID: 1000, token: UInt(index)),
                bundleIdentifier: "example.app",
                displayID: "display",
                frame: .zero,
                minimumSize: CGSize(width: 100, height: 80),
                isMovable: true,
                isResizable: true,
                title: nil,
                isFocused: false,
                element: AXUIElementCreateSystemWide()
            )
        }

        for layout in LayoutKind.allCases {
            let placements = engine.placements(
                windows: Array(windows.prefix(4)),
                profile: DisplayProfile(layout: layout),
                workArea: workArea
            )
            precondition(placements.count == 4, "Expected four placements for \(layout)")
            for placement in placements {
                precondition(workArea.contains(placement.frame), "Out-of-bounds placement for \(layout)")
            }
            for first in placements.indices {
                for second in placements.indices where second > first {
                    precondition(placements[first].frame.intersection(placements[second].frame).isEmpty, "Overlapping placement for \(layout)")
                }
            }
        }

        let ultraWide = CGRect(x: 0, y: 0, width: 3000, height: 1200)
        precondition(engine.placements(windows: windows, profile: DisplayProfile(layout: .side, tileLimit: 5), workArea: ultraWide).count == 5)
        precondition(engine.placements(windows: windows, profile: DisplayProfile(layout: .grid, tileLimit: 5), workArea: workArea).count == 4)

        var emphasized = DisplayProfile(layout: .grid, mainWindowEnabled: true, mainRatio: 0.5)
        let half = engine.placements(windows: Array(windows.prefix(2)), profile: emphasized, workArea: workArea)[0].frame.width
        emphasized.mainRatio = 0.7
        let wider = engine.placements(windows: Array(windows.prefix(2)), profile: emphasized, workArea: workArea)[0].frame.width
        precondition(wider > half, "Main ratio did not resize the primary tile")

        let constrained = windows.prefix(2).map {
            ManagedWindow(
                identity: $0.identity,
                bundleIdentifier: $0.bundleIdentifier,
                displayID: $0.displayID,
                frame: .zero,
                minimumSize: CGSize(width: 700, height: 500),
                isMovable: true,
                isResizable: true,
                title: nil,
                isFocused: false,
                element: $0.element
            )
        }
        precondition(engine.placements(windows: Array(constrained), profile: DisplayProfile(layout: .grid, tileLimit: 2), workArea: workArea).isEmpty)
        print("Layout smoke checks passed")
    }
}
