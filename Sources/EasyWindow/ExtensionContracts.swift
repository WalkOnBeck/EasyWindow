import Foundation

struct SetupDefinition: Codable, Identifiable {
    var id: UUID = UUID()
    var name: String
    var bundleIdentifiers: [String]
    var displayProfiles: [String: DisplayProfile]
    var shortcut: String?
}

enum EntitlementStatus: Equatable {
    case unavailable
    case active
    case trial(daysRemaining: Int)
    case needsActivation
}

@MainActor
protocol LicenseProvider {
    var status: EntitlementStatus { get }
    func refreshStatus() async
}

@MainActor
protocol Updater {
    func checkForUpdates() async
    func installApprovedUpdate() async throws
}
