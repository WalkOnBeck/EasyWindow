import XCTest
@testable import EasyWindow

final class SetupPlannerTests: XCTestCase {
    func testBundleIdentifiersAreTrimmedDeduplicatedAndSorted() {
        let result = SetupPlanner.normalizedBundleIdentifiers([" com.b ", "com.a", "", "com.b"])
        XCTAssertEqual(result, ["com.a", "com.b"])
    }

    func testNameFallsBackAndIsBounded() {
        XCTAssertEqual(SetupPlanner.normalizedName("  工作场景  "), "工作场景")
        XCTAssertEqual(SetupPlanner.normalizedName("   "), "未命名场景")
        XCTAssertEqual(SetupPlanner.normalizedName(String(repeating: "x", count: 100)).count, 40)
    }

    func testNormalizeKeepsProfilesButCleansNamesAndApps() {
        let profile = DisplayProfile(layout: .side, tileLimit: 3)
        let setup = SetupDefinition(
            name: " Dev ",
            bundleIdentifiers: ["com.b", "com.a", "com.b"],
            displayProfiles: ["display-a": profile]
        )
        let normalized = SetupPlanner.normalized(setup)
        XCTAssertEqual(normalized.name, "Dev")
        XCTAssertEqual(normalized.bundleIdentifiers, ["com.a", "com.b"])
        XCTAssertEqual(normalized.displayProfiles, ["display-a": profile])
        XCTAssertEqual(normalized.id, setup.id)
    }

    func testShortcutDigitMappingIsBoundedAndReversible() {
        XCTAssertNil(SetupPlanner.shortcutDigit(forHotKeyID: 7))
        XCTAssertEqual(SetupPlanner.shortcutDigit(forHotKeyID: 8), 0)
        XCTAssertEqual(SetupPlanner.shortcutDigit(forHotKeyID: 16), 8)
        XCTAssertNil(SetupPlanner.shortcutDigit(forHotKeyID: 17))
        XCTAssertEqual(SetupPlanner.hotKeyID(forDigit: 0), 8)
        XCTAssertNil(SetupPlanner.hotKeyID(forDigit: 9))
        XCTAssertEqual(SetupPlanner.keyCode(forDigit: 8), 26)
        XCTAssertNil(SetupPlanner.keyCode(forDigit: -1))
    }

    func testHidingTargetsExcludeScenarioAppsAndOwnProcess() {
        let running: [(String, pid_t)] = [
            ("com.a", 100), ("com.b", 101), ("com.editor", 102), ("", 103), ("com.easywindow", 999)
        ]
        let targets = SetupPlanner.hidingTargets(
            running: running,
            included: ["com.a", "com.b"],
            ownPID: 999
        )
        XCTAssertEqual(targets, ["com.editor"])
    }

    func testLaunchListContainsOnlyMissingApplications() {
        let setup = SetupDefinition(name: "Dev", bundleIdentifiers: ["com.a", "com.b"], displayProfiles: [:])
        XCTAssertEqual(
            SetupPlanner.applicationsToLaunch(in: setup, running: ["com.a"]),
            ["com.b"]
        )
    }

    func testConsistencyRequiresEveryScenarioAppActive() {
        let setup = SetupDefinition(name: "Dev", bundleIdentifiers: ["com.a", "com.b"], displayProfiles: [:])
        XCTAssertTrue(SetupPlanner.isConsistent(setup: setup, active: ["com.a", "com.b", "com.c"]))
        XCTAssertFalse(SetupPlanner.isConsistent(setup: setup, active: ["com.a"]))
    }
}
