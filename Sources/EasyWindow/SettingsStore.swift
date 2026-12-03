import Foundation

@MainActor
final class SettingsStore {
    private let fileURL: URL
    private let fileManager: FileManager
    private(set) var settings: UserSettings

    init(directoryURL: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        let directory = directoryURL ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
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

    func saveSetup(_ setup: SetupDefinition) {
        let normalized = SetupPlanner.normalized(setup)
        if let index = settings.setups.firstIndex(where: { $0.id == normalized.id }) {
            settings.setups[index] = normalized
        } else {
            settings.setups.append(normalized)
        }
        save()
    }

    func deleteSetup(id: UUID) {
        settings.setups.removeAll { $0.id == id }
        save()
    }

    func updateAppearance(_ preferences: AppearancePreferences) {
        settings.appearance = AppearancePlanner.normalized(preferences)
        save()
    }

    func setGap(_ gap: Double, for displayID: String) {
        var current = profile(for: displayID)
        current.gap = min(24, max(0, gap))
        updateProfile(current, for: displayID)
    }

    /// Clears learned workspace preferences while preserving onboarding and launch-at-login consent.
    func resetWorkspacePreferences() {
        settings.profiles = [:]
        settings.appRules = [:]
        settings.isPaused = false
        settings.shortcuts = ShortcutPreferences()
        save()
    }

    private func save() {
        do {
            try fileManager.createDirectory(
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
