import XCTest
@testable import EasyWindow

@MainActor
final class ShortcutServiceTests: XCTestCase {
    func testRegisteredHotKeyIDsDispatchExpectedActions() {
        let service = ShortcutService()
        var actions: [ShortcutAction] = []
        service.onAction = { actions.append($0) }

        for id in UInt32(1)...UInt32(5) {
            service.dispatch(hotKeyID: id)
        }

        XCTAssertEqual(actions, [.left, .right, .up, .down, .togglePause])
    }

    func testUnknownHotKeyIDIsIgnored() {
        let service = ShortcutService()
        var actions: [ShortcutAction] = []
        service.onAction = { actions.append($0) }

        service.dispatch(hotKeyID: 999)

        XCTAssertTrue(actions.isEmpty)
    }
}
