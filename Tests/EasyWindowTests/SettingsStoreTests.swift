import Foundation
import XCTest
@testable import EasyWindow

@MainActor
final class SettingsStoreTests: XCTestCase {
    private var directory: URL!

    override func setUp() {
        super.setUp()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("EasyWindowSettingsTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
        super.tearDown()
    }

    func testPersistsProfilesRulesAndPreferencesAcrossLaunches() {
        let store = makeStore()
        var first = DisplayProfile(layout: .side, tileLimit: 5, mainWindowEnabled: true, mainRatio: 0.666667, gap: 12)
        var second = DisplayProfile(layout: .rows, tileLimit: 3, gap: 4)
        store.updateProfile(first, for: "display-a")
        store.updateProfile(second, for: "display-b")
        store.updateAppRule(AppRule(bundleIdentifier: "com.example.editor", tilingEnabled: false, alwaysFloating: true))
        store.setPaused(true)
        store.completeOnboarding()
        store.setLaunchAtLogin(true)
        store.setShortcuts(ShortcutPreferences(enabled: false, modifier: .controlOptionShift))

        let reopened = makeStore()
        first.gap = 12
        second.gap = 4
        XCTAssertEqual(reopened.profile(for: "display-a"), first)
        XCTAssertEqual(reopened.profile(for: "display-b"), second)
        XCTAssertEqual(reopened.settings.appRules["com.example.editor"]?.alwaysFloating, true)
        XCTAssertEqual(reopened.settings.isPaused, true)
        XCTAssertEqual(reopened.settings.hasCompletedOnboarding, true)
        XCTAssertEqual(reopened.settings.launchAtLogin, true)
        XCTAssertEqual(reopened.settings.shortcuts.enabled, false)
        XCTAssertEqual(reopened.settings.shortcuts.modifier, .controlOptionShift)
    }

    func testAppearancePersistsAndClampsOpacity() throws {
        let store = makeStore()
        var preferences = AppearancePreferences()
        preferences.mode = .dark
        preferences.accentName = "青绿"
        preferences.highlightOpacity = 9
        preferences.showBorders = false
        preferences.reduceMotion = true
        store.updateAppearance(preferences)

        let reopened = makeStore()
        XCTAssertEqual(reopened.settings.appearance.mode, .dark)
        XCTAssertEqual(reopened.settings.appearance.accentName, "青绿")
        XCTAssertEqual(reopened.settings.appearance.highlightOpacity, 0.45)
        XCTAssertFalse(reopened.settings.appearance.showBorders)
        XCTAssertTrue(reopened.settings.appearance.reduceMotion)
    }

    func testSetupsPersistWithoutTitles() throws {
        let store = makeStore()
        let profile = DisplayProfile(layout: .columns, tileLimit: 3)
        let setup = SetupDefinition(
            name: " 写作 ",
            bundleIdentifiers: ["com.example.editor", "com.example.browser"],
            displayProfiles: ["display-a": profile],
            shortcut: "1"
        )
        store.saveSetup(setup)
        let reopened = makeStore()
        XCTAssertEqual(reopened.settings.setups.count, 1)
        XCTAssertEqual(reopened.settings.setups[0].name, "写作")
        XCTAssertEqual(reopened.settings.setups[0].bundleIdentifiers, ["com.example.browser", "com.example.editor"])
        XCTAssertEqual(reopened.settings.setups[0].displayProfiles, ["display-a": profile])

        let fileURL = directory.appendingPathComponent("settings.json")
        let contents = try String(contentsOf: fileURL, encoding: .utf8)
        XCTAssertFalse(contents.contains("文档标题"))
        XCTAssertFalse(contents.lowercased().contains("title"))

        let updated = SetupDefinition(
            id: setup.id,
            name: "写作 2",
            bundleIdentifiers: ["com.example.editor"],
            displayProfiles: [:],
            shortcut: nil
        )
        store.saveSetup(updated)
        XCTAssertEqual(makeStore().settings.setups.count, 1)
        store.deleteSetup(id: setup.id)
        XCTAssertTrue(makeStore().settings.setups.isEmpty)
    }

    func testStacksPreferencePersistsAndLegacyProfileDefaultsToEnabled() throws {
        let store = makeStore()
        var legacy = DisplayProfile(layout: .grid, tileLimit: 4)
        legacy.stacksEnabled = false
        store.updateProfile(legacy, for: "display-a")
        XCTAssertEqual(makeStore().profile(for: "display-a").stacksEnabled, false)

        let fileURL = directory.appendingPathComponent("settings.json")
        var json = try XCTUnwrap(String(data: Data(contentsOf: fileURL), encoding: .utf8))
        json = json.replacingOccurrences(of: "\"stacksEnabled\" : false", with: "")
        try json.write(to: fileURL, atomically: true, encoding: .utf8)

        XCTAssertEqual(makeStore().profile(for: "display-a").stacksEnabled, true)
    }

    func testGapIsSavedPerDisplay() {
        let store = makeStore()
        store.setGap(18, for: "display-a")

        XCTAssertEqual(makeStore().profile(for: "display-a").gap, 18)
        XCTAssertEqual(makeStore().profile(for: "display-b").gap, 8)
    }

    func testVersionMismatchFallsBackToDefaults() throws {
        try Data(#"{"version":999,"isPaused":true,"profiles":{}}"#.utf8)
            .write(to: settingsURL)

        let store = makeStore()

        XCTAssertEqual(store.settings.version, UserSettings.currentVersion)
        XCTAssertFalse(store.settings.isPaused)
        XCTAssertTrue(store.settings.profiles.isEmpty)
    }

    func testMalformedSettingsFallBackToDefaults() throws {
        try Data("not json".utf8).write(to: settingsURL)

        XCTAssertFalse(makeStore().settings.hasCompletedOnboarding)
    }

    func testPersistedSettingsContainNoWindowTitlesOrDocumentPaths() throws {
        let store = makeStore()
        store.updateAppRule(AppRule(bundleIdentifier: "com.example.notes"))
        store.updateProfile(DisplayProfile(), for: "display-a")

        let json = try String(contentsOf: settingsURL, encoding: .utf8).lowercased()

        XCTAssertFalse(json.contains("title"))
        XCTAssertFalse(json.contains("document"))
        XCTAssertFalse(json.contains("/users/"))
        XCTAssertFalse(json.contains("windowframe"))
    }

    func testResetWorkspacePreferencesKeepsConsentFlags() {
        let store = makeStore()
        store.updateProfile(DisplayProfile(layout: .side), for: "display-a")
        store.updateAppRule(AppRule(bundleIdentifier: "com.example.app"))
        store.setPaused(true)
        store.completeOnboarding()
        store.setLaunchAtLogin(true)
        store.setShortcuts(ShortcutPreferences(enabled: false, modifier: .optionShift))

        store.resetWorkspacePreferences()
        let reopened = makeStore()

        XCTAssertTrue(reopened.settings.profiles.isEmpty)
        XCTAssertTrue(reopened.settings.appRules.isEmpty)
        XCTAssertFalse(reopened.settings.isPaused)
        XCTAssertEqual(reopened.settings.shortcuts, ShortcutPreferences())
        XCTAssertTrue(reopened.settings.hasCompletedOnboarding)
        XCTAssertTrue(reopened.settings.launchAtLogin)
    }

    private var settingsURL: URL {
        directory.appendingPathComponent("settings.json")
    }

    private func makeStore() -> SettingsStore {
        SettingsStore(directoryURL: directory)
    }
}
