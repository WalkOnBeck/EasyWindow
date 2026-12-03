import AppKit

/// Pure appearance decisions shared by settings, panels, and highlight layers.
enum AppearancePlanner {
    static func accent(for preferences: AppearancePreferences) -> AccentChoice {
        AccentChoice.presets.first { $0.name == preferences.accentName } ?? AccentChoice.presets[0]
    }

    static func color(for accent: AccentChoice) -> NSColor? {
        // The system accent sentinel is (-1, -1, -1); other out-of-range
        // components are clamped into a valid calibrated color.
        if accent.red == -1, accent.green == -1, accent.blue == -1 { return nil }
        let bounded = { (value: Double) in min(1, max(0, value)) }
        return NSColor(
            calibratedRed: bounded(accent.red),
            green: bounded(accent.green),
            blue: bounded(accent.blue),
            alpha: 1
        )
    }

    static func appearance(for mode: AppearanceMode) -> NSAppearance? {
        switch mode {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    static func boundedOpacity(_ value: Double) -> Double {
        min(0.45, max(0.06, value))
    }

    static func normalized(_ preferences: AppearancePreferences) -> AppearancePreferences {
        var result = preferences
        result.accentName = accent(for: preferences).name
        result.highlightOpacity = boundedOpacity(preferences.highlightOpacity)
        return result
    }
}
