import Foundation
import XCTest
@testable import EasyWindow

final class ModelsTests: XCTestCase {
    func testMainWindowRatioNearestPicksConfiguredValues() {
        XCTAssertEqual(MainWindowRatio.nearest(to: 0.48), .half)
        XCTAssertEqual(MainWindowRatio.nearest(to: 0.58), .threeFifths)
        XCTAssertEqual(MainWindowRatio.nearest(to: 0.69), .twoThirds)
        XCTAssertEqual(MainWindowRatio.nearest(to: 0.1), .half)
    }

    func testRatioLabelsMatchRequirement() {
        XCTAssertEqual(MainWindowRatio.half.label, "50%")
        XCTAssertEqual(MainWindowRatio.threeFifths.label, "60%")
        XCTAssertEqual(MainWindowRatio.twoThirds.label, "66%")
    }

    func testShortcutModifierLabelsAreStable() {
        XCTAssertEqual(GlobalShortcutModifier.controlOption.label, "⌃⌥")
        XCTAssertEqual(GlobalShortcutModifier.controlShift.label, "⌃⇧")
        XCTAssertEqual(GlobalShortcutModifier.optionShift.label, "⌥⇧")
        XCTAssertEqual(GlobalShortcutModifier.controlOptionShift.label, "⌃⌥⇧")
    }

    func testDefaultProfileMatchesProductBaseline() throws {
        let profile = DisplayProfile()
        XCTAssertEqual(profile.layout, .grid)
        XCTAssertEqual(profile.tileLimit, 4)
        XCTAssertEqual(profile.gap, 8)
        XCTAssertFalse(profile.mainWindowEnabled)

        let data = try JSONEncoder().encode(profile)
        let decoded = try JSONDecoder().decode(DisplayProfile.self, from: data)
        XCTAssertEqual(decoded, profile)
    }

    func testSettingsDecodeFillsMissingFieldsWithDefaults() throws {
        let json = #"{"version":1,"hasCompletedOnboarding":true}"#
        let settings = try JSONDecoder().decode(UserSettings.self, from: Data(json.utf8))

        XCTAssertTrue(settings.hasCompletedOnboarding)
        XCTAssertFalse(settings.isPaused)
        XCTAssertFalse(settings.launchAtLogin)
        XCTAssertTrue(settings.profiles.isEmpty)
        XCTAssertTrue(settings.appRules.isEmpty)
        XCTAssertEqual(settings.shortcuts, ShortcutPreferences())
    }

    func testSettingsRoundTripKeepsProfilesAndRules() throws {
        var settings = UserSettings()
        settings.profiles["display-a"] = DisplayProfile(layout: .side, tileLimit: 5, mainRatio: 0.666667)
        settings.appRules["com.example.app"] = AppRule(bundleIdentifier: "com.example.app", tilingEnabled: false)
        settings.shortcuts = ShortcutPreferences(enabled: false, modifier: .controlShift)

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(UserSettings.self, from: data)

        XCTAssertEqual(decoded.profiles["display-a"], settings.profiles["display-a"])
        XCTAssertEqual(decoded.appRules["com.example.app"], settings.appRules["com.example.app"])
        XCTAssertEqual(decoded.shortcuts, settings.shortcuts)
    }

    func testWindowIdentityIsStableForSamePIDAndToken() {
        XCTAssertEqual(
            WindowIdentity(processID: 42, token: 7),
            WindowIdentity(processID: 42, token: 7)
        )
        XCTAssertNotEqual(
            WindowIdentity(processID: 42, token: 7),
            WindowIdentity(processID: 43, token: 7)
        )
    }
}
