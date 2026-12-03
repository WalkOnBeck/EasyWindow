import XCTest
@testable import EasyWindow

final class AppearancePlannerTests: XCTestCase {
    func testUnknownAccentFallsBackToSystem() {
        var preferences = AppearancePreferences()
        preferences.accentName = "missing"
        XCTAssertEqual(AppearancePlanner.accent(for: preferences).name, "系统强调色")
        XCTAssertEqual(AppearancePlanner.normalized(preferences).accentName, "系统强调色")
    }

    func testSystemAccentHasNoFixedColor() {
        XCTAssertNil(AppearancePlanner.color(for: AccentChoice.presets[0]))
        XCTAssertNotNil(AppearancePlanner.color(for: AccentChoice.presets[1]))
    }

    func testAccentComponentsAreBounded() {
        let accent = AccentChoice(name: "out of range", red: 4, green: -2, blue: 0.5)
        let color = AppearancePlanner.color(for: accent)
        XCTAssertNotNil(color)
        XCTAssertGreaterThanOrEqual(color?.blueComponent ?? 0, 0)
        XCTAssertLessThanOrEqual(color?.redComponent ?? 1, 1)
    }

    func testAppearanceMapping() {
        XCTAssertNil(AppearancePlanner.appearance(for: .system))
        XCTAssertEqual(AppearancePlanner.appearance(for: .light)?.name, .aqua)
        XCTAssertEqual(AppearancePlanner.appearance(for: .dark)?.name, .darkAqua)
    }

    func testOpacityIsClamped() {
        XCTAssertEqual(AppearancePlanner.boundedOpacity(-1), 0.06)
        XCTAssertEqual(AppearancePlanner.boundedOpacity(9), 0.45)
        XCTAssertEqual(AppearancePlanner.boundedOpacity(0.2), 0.2)
    }

    func testLegacyPreferencesDecodeWithDefaults() throws {
        let json = "{}".data(using: .utf8)!
        let decoded = try JSONDecoder().decode(AppearancePreferences.self, from: json)
        XCTAssertEqual(decoded, AppearancePreferences())
    }
}
