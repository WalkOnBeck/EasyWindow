import XCTest
@testable import EasyWindow

final class WorkspaceModePlannerTests: XCTestCase {
    private func id(_ token: UInt) -> WindowIdentity { WindowIdentity(processID: 200, token: token) }

    func testSelectingSameModeExitsIt() {
        XCTAssertEqual(WorkspaceModePlanner.toggled(.noPeek, from: .noPeek), .none)
        XCTAssertEqual(WorkspaceModePlanner.toggled(.cleanSpace, from: .cleanSpace), .none)
    }

    func testSelectingDifferentModeReplacesIt() {
        XCTAssertEqual(WorkspaceModePlanner.toggled(.cleanSpace, from: .noPeek), .cleanSpace)
        XCTAssertEqual(WorkspaceModePlanner.toggled(.focus(window: id(1)), from: .noPeek), .focus(window: id(1)))
    }

    func testOnlyFocusLocksAutomaticLayout() {
        XCTAssertTrue(WorkspaceModePlanner.isLayoutLocked(.focus(window: id(1))))
        XCTAssertFalse(WorkspaceModePlanner.isLayoutLocked(.noPeek))
        XCTAssertFalse(WorkspaceModePlanner.isLayoutLocked(.cleanSpace))
        XCTAssertFalse(WorkspaceModePlanner.isLayoutLocked(.none))
    }

    func testFocusFrameStaysInsideWorkAreaAndEnlargesWindow() {
        let workArea = CGRect(x: 0, y: 25, width: 1600, height: 1000)
        let small = CGRect(x: 100, y: 100, width: 400, height: 300)
        let focused = WorkspaceModePlanner.focusFrame(windowFrame: small, in: workArea)
        XCTAssertEqual(focused.width, 1600 * 0.82, accuracy: 0.001)
        XCTAssertEqual(focused.height, 1000 * 0.82, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(focused.minX, workArea.minX)
        XCTAssertLessThanOrEqual(focused.maxX, workArea.maxX)
        XCTAssertGreaterThanOrEqual(focused.minY, workArea.minY)
        XCTAssertLessThanOrEqual(focused.maxY, workArea.maxY)
        XCTAssertEqual(focused.midX, workArea.midX, accuracy: 0.001)
        XCTAssertEqual(focused.midY, workArea.midY, accuracy: 0.001)
    }

    func testFocusFrameClampsScaleAndFallsBackForTinyDisplay() {
        let workArea = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let wide = WorkspaceModePlanner.focusFrame(windowFrame: .zero, in: workArea, scale: 5)
        XCTAssertEqual(wide.width, workArea.width * 0.95, accuracy: 0.001)
        let narrow = WorkspaceModePlanner.focusFrame(windowFrame: .zero, in: workArea, scale: 0.01)
        XCTAssertEqual(narrow.width, workArea.width * 0.5, accuracy: 0.001)
        let tiny = CGRect(x: 5, y: 5, width: 100, height: 100)
        XCTAssertEqual(WorkspaceModePlanner.focusFrame(windowFrame: .zero, in: tiny), tiny)
    }

    func testCaptureStoresFramesAndOrder() {
        let snapshot = WorkspaceModePlanner.capture(
            windows: [
                (id(1), CGRect(x: 0, y: 0, width: 100, height: 100), "a"),
                (id(2), CGRect(x: 120, y: 0, width: 100, height: 100), "a")
            ],
            order: ["a": [id(1), id(2)]]
        )
        XCTAssertEqual(snapshot.frames[id(1)], CGRect(x: 0, y: 0, width: 100, height: 100))
        XCTAssertEqual(snapshot.order["a"], [id(1), id(2)])
    }

    func testRestorationDropsWindowsThatClosedDuringMode() {
        let snapshot = WorkspaceModeSnapshot(
            frames: [id(1): CGRect(x: 1, y: 1, width: 10, height: 10),
                     id(2): CGRect(x: 2, y: 2, width: 10, height: 10)],
            order: [:]
        )
        let restored = WorkspaceModePlanner.restoredFrames(snapshot, present: [id(1)])
        XCTAssertEqual(restored, [id(1): CGRect(x: 1, y: 1, width: 10, height: 10)])
    }

    func testInterruptionFlagCoversAllActiveModes() {
        XCTAssertTrue(WorkspaceModePlanner.shouldExitOnInterruption(.focus(window: id(1))))
        XCTAssertTrue(WorkspaceModePlanner.shouldExitOnInterruption(.noPeek))
        XCTAssertTrue(WorkspaceModePlanner.shouldExitOnInterruption(.cleanSpace))
        XCTAssertFalse(WorkspaceModePlanner.shouldExitOnInterruption(.none))
    }
}
