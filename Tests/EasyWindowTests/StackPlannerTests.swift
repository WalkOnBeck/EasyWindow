import XCTest
@testable import EasyWindow

final class StackPlannerTests: XCTestCase {
    private func id(_ token: UInt) -> WindowIdentity { WindowIdentity(processID: 100, token: token) }

    func testWindowsWithinCapacityStayInIndividualCells() {
        let order = [id(1), id(2), id(3)]
        let assignment = StackPlanner.assign(order: order, capacity: 4, enabled: true)
        XCTAssertEqual(assignment.slots.map(\.members), [[id(1)], [id(2)], [id(3)]])
        XCTAssertTrue(assignment.unassigned.isEmpty)
        XCTAssertEqual(assignment.representatives, order)
    }

    func testSurplusWindowsFoldIntoCellsRoundRobin() {
        let order = [id(1), id(2), id(3), id(4), id(5), id(6), id(7)]
        let assignment = StackPlanner.assign(order: order, capacity: 3, enabled: true)
        XCTAssertEqual(assignment.slots.map(\.members), [
            [id(1), id(4), id(7)],
            [id(2), id(5)],
            [id(3), id(6)]
        ])
        XCTAssertTrue(assignment.unassigned.isEmpty)
        XCTAssertEqual(assignment.representatives, [id(1), id(2), id(3)])
    }

    func testDisabledStacksLeaveSurplusWindowsUnassigned() {
        let order = [id(1), id(2), id(3), id(4)]
        let assignment = StackPlanner.assign(order: order, capacity: 2, enabled: false)
        XCTAssertEqual(assignment.slots.map(\.members), [[id(1)], [id(2)]])
        XCTAssertEqual(assignment.unassigned, [id(3), id(4)])
    }

    func testZeroCapacityAssignsNothing() {
        let assignment = StackPlanner.assign(order: [id(1)], capacity: 0, enabled: true)
        XCTAssertTrue(assignment.slots.isEmpty)
        XCTAssertEqual(assignment.unassigned, [id(1)])
    }

    func testRequestedActiveIndexSelectsMember() {
        let assignment = StackPlanner.assign(
            order: [id(1), id(2), id(3), id(4)],
            capacity: 2,
            enabled: true,
            activeIndices: [0: 1]
        )
        XCTAssertEqual(assignment.slots[0].activeIndex, 1)
        XCTAssertEqual(assignment.slots[0].activeMember, id(3))
        XCTAssertEqual(assignment.representatives, [id(3), id(2)])
    }

    func testStaleActiveIndexIsClampedAfterMemberCloses() {
        let assignment = StackPlanner.assign(
            order: [id(1), id(3)],
            capacity: 1,
            enabled: true,
            activeIndices: [0: 2]
        )
        XCTAssertEqual(assignment.slots[0].members, [id(1), id(3)])
        XCTAssertEqual(assignment.slots[0].activeIndex, 1)
        XCTAssertEqual(assignment.slots[0].activeMember, id(3))
    }

    func testNegativeActiveIndexIsClamped() {
        let assignment = StackPlanner.assign(
            order: [id(1), id(2)],
            capacity: 1,
            enabled: true,
            activeIndices: [0: -3]
        )
        XCTAssertEqual(assignment.slots[0].activeIndex, 0)
        XCTAssertEqual(assignment.slots[0].activeMember, id(1))
    }

    func testCyclingWrapsAndHandlesSingleMember() {
        XCTAssertEqual(StackPlanner.nextActiveIndex(current: 0, memberCount: 3), 1)
        XCTAssertEqual(StackPlanner.nextActiveIndex(current: 2, memberCount: 3), 0)
        XCTAssertEqual(StackPlanner.nextActiveIndex(current: 4, memberCount: 1), 0)
    }

    func testSlotLookupFindsMember() {
        let assignment = StackPlanner.assign(order: [id(1), id(2), id(3)], capacity: 1, enabled: true)
        XCTAssertEqual(assignment.slot(containing: id(3))?.index, 0)
        XCTAssertNil(assignment.slot(containing: id(99)))
    }
}
