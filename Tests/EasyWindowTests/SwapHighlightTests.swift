import CoreGraphics
import XCTest
@testable import EasyWindow

final class SwapHighlightTests: XCTestCase {
    private let source = WindowIdentity(processID: 1, token: 1)
    private let left = WindowIdentity(processID: 2, token: 2)
    private let right = WindowIdentity(processID: 3, token: 3)
    private let otherDisplay = WindowIdentity(processID: 4, token: 4)

    private var candidates: [SwapWindowSnapshot] {
        [
            SwapWindowSnapshot(identity: source, displayID: "main", frame: CGRect(x: 0, y: 0, width: 400, height: 600)),
            SwapWindowSnapshot(identity: left, displayID: "main", frame: CGRect(x: 0, y: 0, width: 400, height: 600)),
            SwapWindowSnapshot(identity: right, displayID: "main", frame: CGRect(x: 400, y: 0, width: 400, height: 600)),
            SwapWindowSnapshot(identity: otherDisplay, displayID: "external", frame: CGRect(x: 800, y: 0, width: 400, height: 600))
        ]
    }

    func testPointerInsideTargetShowsTargetFrame() throws {
        let target = try XCTUnwrap(SwapTargetPlanner.destination(
            sourceID: source,
            sourceDisplayID: "main",
            draggedFrame: CGRect(x: 420, y: 0, width: 400, height: 600),
            pointer: CGPoint(x: 500, y: 300),
            candidates: candidates
        ))

        XCTAssertEqual(target.identity, right)
        XCTAssertEqual(target.frame, CGRect(x: 400, y: 0, width: 400, height: 600))
    }

    func testDraggedWindowCenterAlsoSelectsTarget() {
        let target = SwapTargetPlanner.destination(
            sourceID: source,
            sourceDisplayID: "main",
            draggedFrame: CGRect(x: 420, y: 0, width: 400, height: 600),
            pointer: CGPoint(x: 1500, y: 300),
            candidates: candidates
        )

        XCTAssertEqual(target?.identity, right)
    }

    func testNoTargetWhenPointerAndCenterAreOutsideCandidates() {
        let target = SwapTargetPlanner.destination(
            sourceID: source,
            sourceDisplayID: "main",
            draggedFrame: CGRect(x: 1000, y: 0, width: 400, height: 600),
            pointer: CGPoint(x: 1500, y: 300),
            candidates: candidates
        )

        XCTAssertNil(target)
    }

    func testFloatingWindowIsNotHighlighted() {
        var candidates = self.candidates
        candidates[2].isTilingEnabled = false

        let target = SwapTargetPlanner.destination(
            sourceID: source,
            sourceDisplayID: "main",
            draggedFrame: CGRect(x: 420, y: 0, width: 400, height: 600),
            pointer: CGPoint(x: 500, y: 300),
            candidates: candidates
        )

        XCTAssertNotEqual(target?.identity, right)
    }

    func testOtherDisplayWindowIsNotHighlighted() {
        let target = SwapTargetPlanner.destination(
            sourceID: source,
            sourceDisplayID: "main",
            draggedFrame: CGRect(x: 820, y: 0, width: 400, height: 600),
            pointer: CGPoint(x: 900, y: 300),
            candidates: candidates
        )

        XCTAssertNil(target)
    }

    func testLargerOverlapWinsDeterministically() {
        let small = SwapWindowSnapshot(identity: left, displayID: "main", frame: CGRect(x: 400, y: 0, width: 100, height: 600))
        let large = SwapWindowSnapshot(identity: right, displayID: "main", frame: CGRect(x: 400, y: 0, width: 400, height: 600))

        let target = SwapTargetPlanner.destination(
            sourceID: source,
            sourceDisplayID: "main",
            draggedFrame: CGRect(x: 410, y: 0, width: 400, height: 600),
            pointer: CGPoint(x: 500, y: 300),
            candidates: [small, large]
        )

        XCTAssertEqual(target?.identity, right)
    }
}
