import CoreGraphics
import XCTest
@testable import EasyWindow

final class WindowToolbarTests: XCTestCase {
    private let first = WindowIdentity(processID: 1, token: 1)
    private let second = WindowIdentity(processID: 2, token: 2)
    private let third = WindowIdentity(processID: 3, token: 3)

    func testToolbarCentersInTitleBar() throws {
        let frame = try XCTUnwrap(WindowToolbarGeometry.frame(for: CGRect(x: 0, y: 0, width: 800, height: 600)))

        XCTAssertEqual(frame.midX, 400)
        XCTAssertEqual(frame.maxY, 603)
        XCTAssertEqual(frame.size, WindowToolbarGeometry.size)
    }

    func testToolbarClampsAwayFromWindowControls() throws {
        let frame = try XCTUnwrap(WindowToolbarGeometry.frame(for: CGRect(x: 100, y: 100, width: 300, height: 300)))

        XCTAssertEqual(frame.minX, 152)
        XCTAssertGreaterThanOrEqual(frame.minX, 152)
        XCTAssertLessThanOrEqual(frame.maxX, 388)
    }

    func testToolbarHidesForWindowTooSmallToFitIt() {
        XCTAssertNil(WindowToolbarGeometry.frame(for: CGRect(x: 0, y: 0, width: 180, height: 300)))
        XCTAssertNil(WindowToolbarGeometry.frame(for: CGRect(x: 0, y: 0, width: 500, height: 40)))
    }

    func testSwapWithNextSkipsFloatingWindows() {
        let result = WindowOrderPlanner.swappingWithNext(
            [first, second, third],
            source: first,
            eligible: [first, third]
        )

        XCTAssertEqual(result, [third, second, first])
    }

    func testSwapWithNextWrapsAroundAndRejectsSingleWindow() {
        XCTAssertEqual(
            WindowOrderPlanner.swappingWithNext([first, second], source: second, eligible: [first, second]),
            [second, first]
        )
        XCTAssertNil(WindowOrderPlanner.swappingWithNext([first], source: first, eligible: [first]))
    }

    func testMakingMainPreservesRelativeOrderOfOtherWindows() {
        XCTAssertEqual(WindowOrderPlanner.makingMain([first, second, third], source: second), [second, first, third])
        XCTAssertNil(WindowOrderPlanner.makingMain([first], source: second))
    }
}
