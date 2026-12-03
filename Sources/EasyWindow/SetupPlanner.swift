import Foundation

/// Pure rules for saving and activating named workspace scenarios. No window
/// titles or document names are ever part of a setup.
enum SetupPlanner {
    static func normalizedBundleIdentifiers(_ identifiers: [String]) -> [String] {
        Array(Set(identifiers.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }))
            .sorted()
    }

    static func normalizedName(_ name: String, fallback: String = "未命名场景") -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : String(trimmed.prefix(40))
    }

    static func normalized(_ setup: SetupDefinition) -> SetupDefinition {
        var result = setup
        result.name = normalizedName(setup.name)
        result.bundleIdentifiers = normalizedBundleIdentifiers(setup.bundleIdentifiers)
        result.displayProfiles = setup.displayProfiles
        return result
    }

    static func shortcutDigit(forHotKeyID id: UInt32) -> Int? {
        (8...16).contains(id) ? Int(id - 8) : nil
    }

    static func hotKeyID(forDigit digit: Int) -> UInt32? {
        (0..<9).contains(digit) ? UInt32(digit + 8) : nil
    }

    static func keyCode(forDigit digit: Int) -> UInt32? {
        guard (0..<9).contains(digit) else { return nil }
        return UInt32(18 + digit)
    }

    /// Bundle identifiers to hide when a setup activates: running regular apps
    /// that are not part of the scenario. EasyWindow itself is never included.
    static func hidingTargets(
        running: [(bundleIdentifier: String, processIdentifier: pid_t)],
        included: Set<String>,
        ownPID: pid_t
    ) -> [String] {
        Array(Set(running.filter {
            !included.contains($0.bundleIdentifier)
                && $0.processIdentifier != ownPID
                && !$0.bundleIdentifier.isEmpty
        }.map(\.bundleIdentifier))).sorted()
    }

    static func applicationsToLaunch(in setup: SetupDefinition, running: Set<String>) -> [String] {
        setup.bundleIdentifiers.filter { !running.contains($0) }
    }

    static func isConsistent(setup: SetupDefinition, active: Set<String>) -> Bool {
        Set(setup.bundleIdentifiers).isSubset(of: active)
    }
}
