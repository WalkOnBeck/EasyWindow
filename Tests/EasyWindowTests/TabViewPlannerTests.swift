import XCTest
@testable import EasyWindow

final class TabViewPlannerTests: XCTestCase {
    private func snapshot(_ token: UInt, title: String? = nil, focused: Bool = false) -> TabWindowSnapshot {
        TabWindowSnapshot(
            identity: WindowIdentity(processID: 300, token: token),
            bundleIdentifier: "com.example.app\(token)",
            title: title,
            isFocused: focused
        )
    }

    func testColumnCountIsBounded() {
        XCTAssertEqual(TabViewPlanner.columnCount(for: 0), 0)
        XCTAssertEqual(TabViewPlanner.columnCount(for: 1), 1)
        XCTAssertEqual(TabViewPlanner.columnCount(for: 4), 2)
        XCTAssertEqual(TabViewPlanner.columnCount(for: 12), 4)
        XCTAssertEqual(TabViewPlanner.columnCount(for: 100), 4)
    }

    func testSelectionStartsOnFocusedWindow() {
        let windows = [snapshot(1), snapshot(2, focused: true), snapshot(3)]
        XCTAssertEqual(TabViewPlanner.initialSelection(windows), 1)
        XCTAssertNil(TabViewPlanner.initialSelection([]))
    }

    func testHorizontalNavigationStopsAtRowEdges() {
        XCTAssertEqual(TabViewPlanner.move(from: 0, direction: .right, count: 4, columns: 2), 1)
        XCTAssertNil(TabViewPlanner.move(from: 1, direction: .right, count: 4, columns: 2))
        XCTAssertNil(TabViewPlanner.move(from: 2, direction: .left, count: 4, columns: 2))
        XCTAssertEqual(TabViewPlanner.move(from: 3, direction: .left, count: 4, columns: 2), 2)
    }

    func testVerticalNavigationMovesByColumn() {
        XCTAssertEqual(TabViewPlanner.move(from: 0, direction: .down, count: 5, columns: 2), 2)
        XCTAssertNil(TabViewPlanner.move(from: 4, direction: .down, count: 5, columns: 2))
        XCTAssertEqual(TabViewPlanner.move(from: 4, direction: .up, count: 5, columns: 2), 2)
        XCTAssertNil(TabViewPlanner.move(from: 0, direction: .up, count: 5, columns: 2))
    }

    func testInvalidIndexIsIgnored() {
        XCTAssertNil(TabViewPlanner.move(from: -1, direction: .right, count: 4, columns: 2))
        XCTAssertNil(TabViewPlanner.move(from: 9, direction: .down, count: 4, columns: 2))
        XCTAssertNil(TabViewPlanner.activationTarget([snapshot(1)], at: 3))
    }

    func testDisplayTitleFallsBackToBundleName() {
        XCTAssertEqual(snapshot(1, title: "Report").displayTitle, "Report")
        XCTAssertEqual(snapshot(2, title: "").displayTitle, "com.example.app2")
    }

    func testActivationTargetUsesSelectedWindow() {
        let windows = [snapshot(1), snapshot(2)]
        XCTAssertEqual(TabViewPlanner.activationTarget(windows, at: 1), windows[1].identity)
        XCTAssertNil(TabViewPlanner.activationTarget(windows, at: nil))
    }
}
