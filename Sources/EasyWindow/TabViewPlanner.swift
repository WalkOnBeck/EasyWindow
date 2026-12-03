import Foundation

/// A window shown in Tab View. Titles live only in this in-memory snapshot;
/// they are never persisted or logged.
struct TabWindowSnapshot: Identifiable, Hashable {
    let identity: WindowIdentity
    let bundleIdentifier: String
    let title: String?
    let isFocused: Bool

    var id: WindowIdentity { identity }

    var displayTitle: String {
        if let title, !title.isEmpty { return title }
        return (bundleIdentifier as NSString).lastPathComponent
    }
}

enum TabNavigationDirection: Equatable {
    case left, right, up, down
}

/// Pure grid navigation and selection rules for the Tab View overlay.
enum TabViewPlanner {
    static func columnCount(for count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(4, max(1, Int(ceil(sqrt(Double(count))))))
    }

    static func initialSelection(_ windows: [TabWindowSnapshot]) -> Int? {
        if let focused = windows.firstIndex(where: \.isFocused) { return focused }
        return windows.isEmpty ? nil : 0
    }

    static func move(
        from index: Int,
        direction: TabNavigationDirection,
        count: Int,
        columns: Int
    ) -> Int? {
        guard count > 0, columns > 0, index >= 0, index < count else { return nil }
        switch direction {
        case .left:
            return index % columns == 0 ? nil : index - 1
        case .right:
            let next = index + 1
            return next < count && next % columns != 0 ? next : nil
        case .up:
            let previous = index - columns
            return previous >= 0 ? previous : nil
        case .down:
            let next = index + columns
            return next < count ? next : nil
        }
    }

    /// Builds snapshots from windows at presentation time. No state is written
    /// to disk, and the returned titles are the only title copy kept in memory.
    static func snapshots(from windows: [ManagedWindow]) -> [TabWindowSnapshot] {
        windows.map {
            TabWindowSnapshot(
                identity: $0.identity,
                bundleIdentifier: $0.bundleIdentifier,
                title: $0.title,
                isFocused: $0.isFocused
            )
        }
    }

    static func activationTarget(_ windows: [TabWindowSnapshot], at index: Int?) -> WindowIdentity? {
        guard let index, index >= 0, index < windows.count else { return nil }
        return windows[index].identity
    }
}
