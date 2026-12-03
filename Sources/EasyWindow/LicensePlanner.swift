import Foundation

/// Local, offline-safe entitlement state. No network verification is implied:
/// a key is stored through an injected secure store and the status is derived
/// from that stored reference. This is a boundary for a future real provider.
enum LicensePlanner {
    static func status(hasActivation: Bool, trialDaysRemaining: Int) -> EntitlementStatus {
        if hasActivation { return .active }
        if trialDaysRemaining > 0 { return .trial(daysRemaining: trialDaysRemaining) }
        return .needsActivation
    }

    static func trialDaysRemaining(now: Date, installedAt: Date, trialLengthDays: Int = 14) -> Int {
        let elapsed = Calendar.current.dateComponents([.day], from: installedAt, to: now).day ?? 0
        return max(0, trialLengthDays - max(0, elapsed))
    }

    static func label(for status: EntitlementStatus) -> String {
        switch status {
        case .active: "已激活"
        case .trial(let days): "试用中 · 剩余 \(days) 天"
        case .needsActivation: "需要激活"
        case .unavailable: "不可用"
        }
    }

    static func isWindowManagementAllowed(_ status: EntitlementStatus) -> Bool {
        // Core window management stays available offline and during trial.
        switch status {
        case .unavailable: false
        case .active, .trial, .needsActivation: true
        }
    }
}

/// Minimal secure-reference boundary. The production implementation can back
/// this with the Keychain without changing callers.
@MainActor
protocol LicenseKeyStoring {
    var storedKeyReference: String? { get }
    func saveKeyReference(_ reference: String)
    func clearKeyReference()
}

@MainActor
final class InMemoryLicenseKeyStore: LicenseKeyStoring {
    var storedKeyReference: String?
    var installationDate: Date

    init(installationDate: Date = Date()) {
        self.installationDate = installationDate
        self.storedKeyReference = nil
    }

    func saveKeyReference(_ reference: String) { storedKeyReference = reference }
    func clearKeyReference() { storedKeyReference = nil }
}
