import AppKit
import Foundation

enum LayoutKind: String, CaseIterable, Codable, Identifiable {
    case grid = "Grid"
    case columns = "Columns"
    case rows = "Rows"
    case side = "Side"

    var id: String { rawValue }
}

enum MainWindowRatio: Double, CaseIterable, Codable, Identifiable {
    case half = 0.5
    case threeFifths = 0.6
    case twoThirds = 0.666667

    var id: Double { rawValue }

    var label: String {
        switch self {
        case .half: "50%"
        case .threeFifths: "60%"
        case .twoThirds: "66%"
        }
    }

    static func nearest(to value: Double) -> MainWindowRatio {
        allCases.min { abs($0.rawValue - value) < abs($1.rawValue - value) } ?? .threeFifths
    }
}

enum GlobalShortcutModifier: String, CaseIterable, Codable, Identifiable {
    case controlOption
    case controlShift
    case optionShift
    case controlOptionShift

    var id: String { rawValue }

    var label: String {
        switch self {
        case .controlOption: "⌃⌥"
        case .controlShift: "⌃⇧"
        case .optionShift: "⌥⇧"
        case .controlOptionShift: "⌃⌥⇧"
        }
    }
}

struct ShortcutPreferences: Codable, Equatable {
    var enabled = true
    var modifier: GlobalShortcutModifier = .controlOption
}

struct DisplayProfile: Codable, Equatable {
    var layout: LayoutKind = .grid
    var tileLimit: Int = 4
    var mainWindowEnabled = false
    var mainRatio: Double = MainWindowRatio.threeFifths.rawValue
    var gap: Double = 8
    var stacksEnabled = true

    private enum CodingKeys: String, CodingKey {
        case layout, tileLimit, mainWindowEnabled, mainRatio, gap, stacksEnabled
    }

    init() {}

    init(
        layout: LayoutKind = .grid,
        tileLimit: Int = 4,
        mainWindowEnabled: Bool = false,
        mainRatio: Double = MainWindowRatio.threeFifths.rawValue,
        gap: Double = 8,
        stacksEnabled: Bool = true
    ) {
        self.layout = layout
        self.tileLimit = tileLimit
        self.mainWindowEnabled = mainWindowEnabled
        self.mainRatio = mainRatio
        self.gap = gap
        self.stacksEnabled = stacksEnabled
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        layout = try values.decodeIfPresent(LayoutKind.self, forKey: .layout) ?? .grid
        tileLimit = try values.decodeIfPresent(Int.self, forKey: .tileLimit) ?? 4
        mainWindowEnabled = try values.decodeIfPresent(Bool.self, forKey: .mainWindowEnabled) ?? false
        mainRatio = try values.decodeIfPresent(Double.self, forKey: .mainRatio) ?? MainWindowRatio.threeFifths.rawValue
        gap = try values.decodeIfPresent(Double.self, forKey: .gap) ?? 8
        stacksEnabled = try values.decodeIfPresent(Bool.self, forKey: .stacksEnabled) ?? true
    }
}

struct AppRule: Codable, Equatable {
    var bundleIdentifier: String
    var tilingEnabled: Bool = true
    var alwaysFloating: Bool = false
}

struct UserSettings: Codable {
    static let currentVersion = 1

    var version = currentVersion
    var isPaused = false
    var hasCompletedOnboarding = false
    var launchAtLogin = false
    var profiles: [String: DisplayProfile] = [:]
    var appRules: [String: AppRule] = [:]
    var shortcuts = ShortcutPreferences()
    var setups: [SetupDefinition] = []

    private enum CodingKeys: String, CodingKey {
        case version, isPaused, hasCompletedOnboarding, launchAtLogin, profiles, appRules, shortcuts, setups
    }

    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        version = try values.decodeIfPresent(Int.self, forKey: .version) ?? Self.currentVersion
        isPaused = try values.decodeIfPresent(Bool.self, forKey: .isPaused) ?? false
        hasCompletedOnboarding = try values.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
        launchAtLogin = try values.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        profiles = try values.decodeIfPresent([String: DisplayProfile].self, forKey: .profiles) ?? [:]
        appRules = try values.decodeIfPresent([String: AppRule].self, forKey: .appRules) ?? [:]
        shortcuts = try values.decodeIfPresent(ShortcutPreferences.self, forKey: .shortcuts) ?? ShortcutPreferences()
        setups = try values.decodeIfPresent([SetupDefinition].self, forKey: .setups) ?? []
    }
}

struct WindowIdentity: Hashable, Codable, CustomStringConvertible {
    let processID: pid_t
    let token: UInt

    var description: String { "\(processID):\(token)" }
}

struct ManagedWindow {
    let identity: WindowIdentity
    let bundleIdentifier: String
    let displayID: String
    let frame: CGRect
    let minimumSize: CGSize
    let isMovable: Bool
    let isResizable: Bool
    let title: String?
    let isFocused: Bool
    let element: AXUIElement
}

struct WindowPlacement {
    let identity: WindowIdentity
    let frame: CGRect
}

struct DisplayDescriptor: Identifiable {
    let id: String
    let screen: NSScreen
    let workArea: CGRect

    static func current() -> [DisplayDescriptor] {
        NSScreen.screens.compactMap { screen -> DisplayDescriptor? in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey(rawValue: "NSScreenNumber")] as? NSNumber else {
                return nil
            }
            let displayID = CGDirectDisplayID(number.uint32Value)
            guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() else { return nil }
            let stableID = CFUUIDCreateString(kCFAllocatorDefault, uuid) as String
            return DisplayDescriptor(id: stableID, screen: screen, workArea: screen.visibleFrame)
        }
    }
}

enum CoordinateMapper {
    static func cocoaToAccessibility(_ rect: CGRect) -> CGRect {
        let primaryTop = NSScreen.screens.first?.frame.maxY ?? 0
        return CGRect(x: rect.minX, y: primaryTop - rect.maxY, width: rect.width, height: rect.height)
    }

    static func accessibilityToCocoa(_ rect: CGRect) -> CGRect {
        let primaryTop = NSScreen.screens.first?.frame.maxY ?? 0
        return CGRect(x: rect.minX, y: primaryTop - rect.maxY, width: rect.width, height: rect.height)
    }
}
