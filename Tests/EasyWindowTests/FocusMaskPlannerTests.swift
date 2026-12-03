import XCTest
@testable import EasyWindow

final class FocusMaskPlannerTests: XCTestCase {
    func testHoleInCenterProducesFourNonOverlappingMasks() {
        let area = CGRect(x: 0, y: 0, width: 100, height: 100)
        let masks = FocusMaskPlanner.masks(for: area, excluding: CGRect(x: 20, y: 20, width: 60, height: 60))
        XCTAssertEqual(masks.count, 4)
        let coveredArea = masks.reduce(CGFloat(0)) { $0 + $1.area }
        XCTAssertEqual(coveredArea, CGFloat(100 * 100 - 60 * 60), accuracy: 0.001)
        for lhs in masks.indices {
            for rhs in masks.indices where lhs != rhs {
                XCTAssertLessThan(masks[lhs].intersection(masks[rhs]).area, 0.001)
            }
        }
    }

    func testHoleTouchingEdgeProducesThreeMasks() {
        let masks = FocusMaskPlanner.masks(
            for: CGRect(x: 0, y: 0, width: 100, height: 100),
            excluding: CGRect(x: 0, y: 0, width: 100, height: 40)
        )
        XCTAssertEqual(masks.count, 1)
        XCTAssertEqual(masks[0], CGRect(x: 0, y: 40, width: 100, height: 60))
    }

    func testFullAreaHoleProducesNoMasks() {
        let area = CGRect(x: 0, y: 0, width: 100, height: 100)
        XCTAssertTrue(FocusMaskPlanner.masks(for: area, excluding: area).isEmpty)
    }

    func testDisjointHoleCoversWholeArea() {
        let area = CGRect(x: 0, y: 0, width: 100, height: 100)
        XCTAssertEqual(FocusMaskPlanner.masks(for: area, excluding: CGRect(x: 500, y: 500, width: 10, height: 10)), [area])
    }
}

private extension CGRect {
    var area: CGFloat { max(0, width) * max(0, height) }
}
