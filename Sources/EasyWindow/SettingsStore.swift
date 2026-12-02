import Foundation

@MainActor
final class SettingsStore {
    private let fileURL: URL
    private(set) var settings: UserSettings

    init(fileManager: FileManager = .default) {
        let directory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("EasyWindow", isDirectory: true)
        fileURL = directory.appendingPathComponent("settings.json")

        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(UserSettings.self, from: data),
           decoded.version == UserSettings.currentVersion {
            settings = decoded
        } else {
            settings = UserSettings()
        }
    }

    func profile(for displayID: String) -> DisplayProfile {
        settings.profiles[displayID] ?? DisplayProfile()
    }

    func updateProfile(_ profile: DisplayProfile, for displayID: String) {
        settings.profiles[displayID] = profile
        save()
    }

    func updateAppRule(_ rule: AppRule) {
        settings.appRules[rule.bundleIdentifier] = rule
        save()
    }

    func setPaused(_ paused: Bool) {
        settings.isPaused = paused
        save()
    }

    func completeOnboarding() {
        settings.hasCompletedOnboarding = true
        save()
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        settings.launchAtLogin = enabled
        save()
    }

    func setShortcuts(_ preferences: ShortcutPreferences) {
        settings.shortcuts = preferences
        save()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(settings).write(to: fileURL, options: .atomic)
        } catch {
            NSLog("EasyWindow settings could not be saved (code: %@)", String(describing: (error as NSError).code))
        }
    }
}
