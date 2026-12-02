import ApplicationServices
import CoreGraphics
import XCTest
@testable import EasyWindow

final class LayoutEngineTests: XCTestCase {
    private let engine = LayoutEngine()
    private let area = CGRect(x: 0, y: 0, width: 1200, height: 800)

    func testEveryLayoutKeepsFourPlacementsInsideWorkAreaWithoutOverlap() {
        for layout in LayoutKind.allCases {
            let placements = engine.placements(
                windows: (1...4).map(window),
                profile: DisplayProfile(layout: layout, tileLimit: 4, mainRatio: 0.6),
                workArea: area
            )

            XCTAssertEqual(placements.count, 4, "\(layout) should place four regular windows")
            for placement in placements {
                XCTAssertTrue(area.contains(placement.frame), "\(layout) placed a window outside the work area")
            }
            for left in placements.indices {
                for right in placements.indices where right > left {
                    XCTAssertEqual(placements[left].frame.intersection(placements[right].frame).area, 0, "\(layout) placements must not overlap")
                }
            }
        }
    }

    func testSideAllowsFiveWindowsOnlyOnUltraWideArea() {
        let windows = (1...5).map(window)
        let side = DisplayProfile(layout: .side, tileLimit: 5)
        let grid = DisplayProfile(layout: .grid, tileLimit: 5)

        XCTAssertEqual(engine.placements(windows: windows, profile: side, workArea: CGRect(x: 0, y: 0, width: 3000, height: 1200)).count, 5)
        XCTAssertEqual(engine.placements(windows: windows, profile: grid, workArea: CGRect(x: 0, y: 0, width: 1200, height: 800)).count, 4)
    }

    func testMainRatioChangesPrimaryWindowSize() {
        let windows = (1...2).map(window)
        var profile = DisplayProfile(layout: .grid, tileLimit: 2, mainWindowEnabled: true, mainRatio: 0.5)
        let half = engine.placements(windows: windows, profile: profile, workArea: area)[0].frame
        profile.mainRatio = 0.7
        let larger = engine.placements(windows: windows, profile: profile, workArea: area)[0].frame

        XCTAssertGreaterThan(larger.width, half.width)
        XCTAssertEqual(half.width / area.width, 0.5, accuracy: 0.01)
        XCTAssertEqual(larger.width / area.width, 0.7, accuracy: 0.01)
    }

    func testWindowBelowMinimumCellSizeIsLeftFloating() {
        let tooLarge = (1...2).map { index in
            window(index, minimumSize: CGSize(width: 700, height: 500))
        }
        let placements = engine.placements(
            windows: tooLarge,
            profile: DisplayProfile(layout: .grid, tileLimit: 2),
            workArea: area
        )

        XCTAssertTrue(placements.isEmpty)
    }

    private func window(_ index: Int, minimumSize: CGSize = CGSize(width: 100, height: 80)) -> ManagedWindow {
        ManagedWindow(
            identity: WindowIdentity(processID: 1000, token: UInt(index)),
            bundleIdentifier: "example.app",
            displayID: "test-display",
            frame: .zero,
            minimumSize: minimumSize,
            isMovable: true,
            isResizable: true,
            title: nil,
            isFocused: false,
            element: AXUIElementCreateSystemWide()
        )
    }
}

private extension CGRect {
    var area: CGFloat { max(0, width) * max(0, height) }
}
