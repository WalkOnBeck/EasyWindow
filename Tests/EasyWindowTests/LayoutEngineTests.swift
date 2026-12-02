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
                windows: (1...4).map { self.window($0) },
                profile: DisplayProfile(layout: layout, tileLimit: 4, mainRatio: 0.6),
                workArea: area
            )

            XCTAssertEqual(placements.count, 4, "\(layout) should place four regular windows")
            assertNonOverlappingAndInside(placements, in: area, message: "\(layout) four windows")
        }
    }

    func testAllLayoutsAndRatiosStayInsideWorkAreaForEveryWindowCount() {
        for layout in LayoutKind.allCases {
            for ratio in [0.5, 0.6, 0.666667] {
                for count in 1...4 {
                    let profile = DisplayProfile(
                        layout: layout,
                        tileLimit: 4,
                        mainWindowEnabled: true,
                        mainRatio: ratio
                    )
                    let placements = engine.placements(
                        windows: (1...count).map { self.window($0) },
                        profile: profile,
                        workArea: area
                    )
                    XCTAssertEqual(placements.count, count, "\(layout) ratio \(ratio) count \(count)")
                    assertNonOverlappingAndInside(
                        placements,
                        in: area,
                        message: "\(layout) ratio \(ratio) count \(count)"
                    )
                }
            }
        }
    }

    func testSideAllowsFiveWindowsOnlyOnUltraWideArea() {
        let windows = (1...5).map { self.window($0) }
        let side = DisplayProfile(layout: .side, tileLimit: 5)
        let grid = DisplayProfile(layout: .grid, tileLimit: 5)
        let ultraWide = CGRect(x: 0, y: 0, width: 3000, height: 1200)

        let sidePlacements = engine.placements(windows: windows, profile: side, workArea: ultraWide)
        XCTAssertEqual(sidePlacements.count, 5)
        assertNonOverlappingAndInside(sidePlacements, in: ultraWide, message: "Side ultrawide")
        XCTAssertEqual(engine.placements(windows: windows, profile: grid, workArea: area).count, 4)
    }

    func testMainRatioChangesPrimaryWindowSize() {
        let windows = (1...2).map { self.window($0) }
        var profile = DisplayProfile(layout: .grid, tileLimit: 2, mainWindowEnabled: true, mainRatio: 0.5)
        let half = engine.placements(windows: windows, profile: profile, workArea: area)[0].frame
        profile.mainRatio = 0.7
        let larger = engine.placements(windows: windows, profile: profile, workArea: area)[0].frame

        XCTAssertGreaterThan(larger.width, half.width)
        XCTAssertEqual(half.width / area.width, 0.5, accuracy: 0.01)
        XCTAssertEqual(larger.width / area.width, 0.7, accuracy: 0.01)
    }

    func testMainRatioIsClampedToSupportedRange() {
        let windows = (1...2).map { self.window($0) }
        var profile = DisplayProfile(layout: .grid, tileLimit: 2, mainWindowEnabled: true)

        profile.mainRatio = 0
        let tooSmall = engine.placements(windows: windows, profile: profile, workArea: area)[0].frame
        XCTAssertEqual(tooSmall.width / area.width, 0.4, accuracy: 0.01)

        profile.mainRatio = 2
        let tooLarge = engine.placements(windows: windows, profile: profile, workArea: area)[0].frame
        XCTAssertEqual(tooLarge.width / area.width, 0.75, accuracy: 0.01)
    }

    func testPortraitMainWindowSitsAboveRemainingWindows() {
        let portrait = CGRect(x: 0, y: 0, width: 800, height: 1200)
        let profile = DisplayProfile(layout: .grid, tileLimit: 3, mainWindowEnabled: true, mainRatio: 0.6)
        let placements = engine.placements(
            windows: (1...3).map { self.window($0) },
            profile: profile,
            workArea: portrait
        )

        XCTAssertEqual(placements.count, 3)
        XCTAssertGreaterThan(placements[0].frame.minY, placements[1].frame.maxY)
        XCTAssertGreaterThan(placements[0].frame.minY, placements[2].frame.maxY)
        assertNonOverlappingAndInside(placements, in: portrait, message: "Portrait grid")
    }

    func testTileLimitCapsPlacementsWithoutMovingExtraWindows() {
        let windows = (1...4).map { self.window($0) }
        let profile = DisplayProfile(layout: .grid, tileLimit: 2)

        let placements = engine.placements(windows: windows, profile: profile, workArea: area)

        XCTAssertEqual(placements.map(\.identity), [windows[0].identity, windows[1].identity])
    }

    func testGapIsPreservedBetweenAdjacentWindows() {
        let profile = DisplayProfile(layout: .columns, tileLimit: 2, gap: 12)
        let placements = engine.placements(
            windows: (1...2).map { self.window($0) },
            profile: profile,
            workArea: area
        )

        XCTAssertEqual(placements.count, 2)
        XCTAssertEqual(placements[1].frame.minX - placements[0].frame.maxX, 12, accuracy: 0.01)
    }

    func testPlacementsAreDeterministicAndFollowInputOrder() {
        let windows = (1...4).map { self.window($0) }
        let profile = DisplayProfile(layout: .columns, tileLimit: 4, mainWindowEnabled: true, mainRatio: 0.6)

        let first = engine.placements(windows: windows, profile: profile, workArea: area)
        let second = engine.placements(windows: windows, profile: profile, workArea: area)
        let reversed = engine.placements(windows: windows.reversed(), profile: profile, workArea: area)

        XCTAssertEqual(first.map(\.identity), second.map(\.identity))
        XCTAssertEqual(first.map(\.frame), second.map(\.frame))
        XCTAssertEqual(reversed.map(\.identity), windows.reversed().map(\.identity))
    }

    func testWindowBelowMinimumCellSizeIsLeftFloating() {
        let tooLarge = (1...2).map { index in
            self.window(index, minimumSize: CGSize(width: 700, height: 500))
        }
        let placements = engine.placements(
            windows: tooLarge,
            profile: DisplayProfile(layout: .grid, tileLimit: 2),
            workArea: area
        )

        XCTAssertTrue(placements.isEmpty)
    }

    func testOneUndersizedWindowDoesNotBlockOtherWindows() {
        let windows = [
            self.window(1, minimumSize: CGSize(width: 700, height: 500)),
            self.window(2)
        ]
        let placements = engine.placements(
            windows: windows,
            profile: DisplayProfile(layout: .grid, tileLimit: 2),
            workArea: area
        )

        XCTAssertEqual(placements.map(\.identity), [windows[1].identity])
        XCTAssertTrue(area.contains(placements[0].frame))
    }

    func testNonResizableWindowIsLeftFloating() {
        let windows = [
            self.window(1, isResizable: false),
            self.window(2)
        ]
        let placements = engine.placements(
            windows: windows,
            profile: DisplayProfile(layout: .grid, tileLimit: 2),
            workArea: area
        )

        XCTAssertEqual(placements.map(\.identity), [windows[1].identity])
    }

    func testImmovableWindowIsLeftFloating() {
        let windows = [self.window(1, isMovable: false), self.window(2)]
        let placements = engine.placements(
            windows: windows,
            profile: DisplayProfile(layout: .grid, tileLimit: 2),
            workArea: area
        )

        XCTAssertEqual(placements.map(\.identity), [windows[1].identity])
    }

    func testEmptyWindowListProducesNoPlacements() {
        XCTAssertTrue(engine.placements(
            windows: [],
            profile: DisplayProfile(),
            workArea: area
        ).isEmpty)
    }

    private func assertNonOverlappingAndInside(
        _ placements: [WindowPlacement],
        in area: CGRect,
        message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for placement in placements {
            XCTAssertTrue(area.contains(placement.frame), "\(message) placed a window outside the work area", file: file, line: line)
        }
        for left in placements.indices {
            for right in placements.indices where right > left {
                XCTAssertEqual(
                    placements[left].frame.intersection(placements[right].frame).area,
                    0,
                    "\(message) placements must not overlap",
                    file: file,
                    line: line
                )
            }
        }
    }

    private func window(
        _ index: Int,
        minimumSize: CGSize = CGSize(width: 100, height: 80),
        isMovable: Bool = true,
        isResizable: Bool = true
    ) -> ManagedWindow {
        ManagedWindow(
            identity: WindowIdentity(processID: 1000, token: UInt(index)),
            bundleIdentifier: "example.app",
            displayID: "test-display",
            frame: isResizable ? .zero : CGRect(x: 0, y: 0, width: 100, height: 100),
            minimumSize: minimumSize,
            isMovable: isMovable,
            isResizable: isResizable,
            title: nil,
            isFocused: false,
            element: AXUIElementCreateSystemWide()
        )
    }
}

private extension CGRect {
    var area: CGFloat { max(0, width) * max(0, height) }
}
