import Foundation

/// Splits a display area into the pieces that remain visible when one window
/// is focused. Used to dim everything except the focused window without
/// resizing or hiding any application window.
enum FocusMaskPlanner {
    static func masks(for area: CGRect, excluding hole: CGRect) -> [CGRect] {
        let cut = area.intersection(hole)
        guard !cut.isNull, cut.width > 0, cut.height > 0 else { return [area] }
        var result: [CGRect] = []
        if cut.maxY < area.maxY {
            result.append(CGRect(x: area.minX, y: cut.maxY, width: area.width, height: area.maxY - cut.maxY))
        }
        if cut.minY > area.minY {
            result.append(CGRect(x: area.minX, y: area.minY, width: area.width, height: cut.minY - area.minY))
        }
        if cut.minX > area.minX {
            result.append(CGRect(x: area.minX, y: cut.minY, width: cut.minX - area.minX, height: cut.height))
        }
        if cut.maxX < area.maxX {
            result.append(CGRect(x: cut.maxX, y: cut.minY, width: area.maxX - cut.maxX, height: cut.height))
        }
        return result
    }
}
