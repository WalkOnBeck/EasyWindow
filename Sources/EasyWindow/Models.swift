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

enum AppearanceMode: String, CaseIterable, Codable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }
}

struct AccentChoice: Hashable, Codable, Identifiable {
    var id: String { name }

    let name: String
    let red: Double
    let green: Double
    let blue: Double

    static let presets: [AccentChoice] = [
        AccentChoice(name: "系统强调色", red: -1, green: -1, blue: -1),
        AccentChoice(name: "蓝色", red: 0.20, green: 0.48, blue: 0.95),
        AccentChoice(name: "青绿", red: 0.12, green: 0.68, blue: 0.60),
        AccentChoice(name: "橙色", red: 0.95, green: 0.52, blue: 0.18),
        AccentChoice(name: "紫色", red: 0.62, green: 0.40, blue: 0.90)
    ]
}

struct AppearancePreferences: Codable, Equatable {
    var mode: AppearanceMode = .system
    var accentName: String = AccentChoice.presets[0].name
    var highlightOpacity: Double = 0.18
    var showBorders = true
    var reduceMotion = false

    private enum CodingKeys: String, CodingKey {
        case mode, accentName, highlightOpacity, showBorders, reduceMotion
    }

    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        mode = try values.decodeIfPresent(AppearanceMode.self, forKey: .mode) ?? .system
        accentName = try values.decodeIfPresent(String.self, forKey: .accentName) ?? AccentChoice.presets[0].name
        highlightOpacity = try values.decodeIfPresent(Double.self, forKey: .highlightOpacity) ?? 0.18
        showBorders = try values.decodeIfPresent(Bool.self, forKey: .showBorders) ?? true
        reduceMotion = try values.decodeIfPresent(Bool.self, forKey: .reduceMotion) ?? false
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
    var appearance = AppearancePreferences()

    private enum CodingKeys: String, CodingKey {
        case version, isPaused, hasCompletedOnboarding, launchAtLogin, profiles, appRules, shortcuts, setups, appearance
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
        appearance = try values.decodeIfPresent(AppearancePreferences.self, forKey: .appearance) ?? AppearancePreferences()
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
