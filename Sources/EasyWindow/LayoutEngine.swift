import AppKit

struct LayoutEngine {
    func placements(windows: [ManagedWindow], profile: DisplayProfile, workArea: CGRect) -> [WindowPlacement] {
        guard !windows.isEmpty else { return [] }
        let sideCapacity = profile.layout == .side && workArea.width / max(1, workArea.height) >= 2
        let maximum = sideCapacity ? 5 : 4
        let tiled = Array(windows.prefix(max(1, min(profile.tileLimit, maximum))))
        let gap = CGFloat(max(0, profile.gap))
        let frames: [CGRect]

        switch profile.layout {
        case .grid:
            frames = profile.mainWindowEnabled
                ? emphasizedFrames(count: tiled.count, in: workArea, ratio: profile.mainRatio, gap: gap, portrait: workArea.height > workArea.width, restLayout: .grid)
                : gridFrames(count: tiled.count, in: workArea, gap: gap)
        case .columns:
            frames = profile.mainWindowEnabled
                ? emphasizedFrames(count: tiled.count, in: workArea, ratio: profile.mainRatio, gap: gap, portrait: false, restLayout: .columns)
                : columnFrames(count: tiled.count, in: workArea, gap: gap)
        case .rows:
            frames = profile.mainWindowEnabled
                ? emphasizedFrames(count: tiled.count, in: workArea, ratio: profile.mainRatio, gap: gap, portrait: true, restLayout: .rows)
                : rowFrames(count: tiled.count, in: workArea, gap: gap)
        case .side:
            frames = sideFrames(count: tiled.count, in: workArea, ratio: profile.mainRatio, gap: gap)
        }

        return zip(tiled, frames).compactMap { window, frame in
            // Expanding an undersized cell could overlap neighbors or leave the display.
            // Keep that window at its current frame until a feasible split is available.
            guard window.isMovable else { return nil }
            if !window.isResizable && (abs(frame.width - window.frame.width) >= 2 || abs(frame.height - window.frame.height) >= 2) {
                return nil
            }
            guard frame.width >= window.minimumSize.width,
                  frame.height >= window.minimumSize.height else { return nil }
            return WindowPlacement(identity: window.identity, frame: frame)
        }
    }

    private func gridFrames(count: Int, in rect: CGRect, gap: CGFloat) -> [CGRect] {
        if count == 1 { return [rect] }
        let aspectScaledCount = Double(count) * Double(rect.width) / max(1, Double(rect.height))
        let columns = min(count, max(1, Int(ceil(sqrt(aspectScaledCount)))))
        let rows = Int(ceil(Double(count) / Double(columns)))
        let cellWidth = (rect.width - CGFloat(columns - 1) * gap) / CGFloat(columns)
        let cellHeight = (rect.height - CGFloat(rows - 1) * gap) / CGFloat(rows)
        return (0..<count).map { index in
            let column = index % columns
            let row = index / columns
            return CGRect(
                x: rect.minX + CGFloat(column) * (cellWidth + gap),
                y: rect.maxY - CGFloat(row + 1) * cellHeight - CGFloat(row) * gap,
                width: cellWidth,
                height: cellHeight
            )
        }
    }

    private func columnFrames(count: Int, in rect: CGRect, gap: CGFloat) -> [CGRect] {
        guard count > 1 else { return [rect] }
        let columnCount = min(3, count)
        let width = (rect.width - CGFloat(columnCount - 1) * gap) / CGFloat(columnCount)
        return (0..<count).map { index in
            let column = index % columnCount
            let row = index / columnCount
            let rowsInColumn = (count - column + columnCount - 1) / columnCount
            let height = (rect.height - CGFloat(rowsInColumn - 1) * gap) / CGFloat(rowsInColumn)
            return CGRect(
                x: rect.minX + CGFloat(column) * (width + gap),
                y: rect.maxY - CGFloat(row + 1) * height - CGFloat(row) * gap,
                width: width,
                height: height
            )
        }
    }

    private func rowFrames(count: Int, in rect: CGRect, gap: CGFloat) -> [CGRect] {
        guard count > 1 else { return [rect] }
        let rowCount = min(3, count)
        let height = (rect.height - CGFloat(rowCount - 1) * gap) / CGFloat(rowCount)
        return (0..<count).map { index in
            let row = index % rowCount
            let column = index / rowCount
            let columnsInRow = (count - row + rowCount - 1) / rowCount
            let width = (rect.width - CGFloat(columnsInRow - 1) * gap) / CGFloat(columnsInRow)
            return CGRect(
                x: rect.minX + CGFloat(column) * (width + gap),
                y: rect.maxY - CGFloat(row + 1) * height - CGFloat(row) * gap,
                width: width,
                height: height
            )
        }
    }

    private func sideFrames(count: Int, in rect: CGRect, ratio: Double, gap: CGFloat) -> [CGRect] {
        guard count > 1 else { return [rect] }
        let boundedRatio = min(0.75, max(0.4, ratio))
        if rect.height > rect.width {
            let mainHeight = rect.height * boundedRatio - gap / 2
            let rest = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height - mainHeight - gap)
            return [CGRect(x: rect.minX, y: rect.maxY - mainHeight, width: rect.width, height: mainHeight)]
                + gridFrames(count: count - 1, in: rest, gap: gap)
        }
        let mainWidth = rect.width * boundedRatio - gap / 2
        let rest = CGRect(x: rect.minX + mainWidth + gap, y: rect.minY, width: rect.width - mainWidth - gap, height: rect.height)
        let main = CGRect(x: rect.minX, y: rect.minY, width: mainWidth, height: rect.height)
        return [main] + gridFrames(count: count - 1, in: rest, gap: gap)
    }

    private func emphasizedFrames(
        count: Int,
        in rect: CGRect,
        ratio: Double,
        gap: CGFloat,
        portrait: Bool,
        restLayout: LayoutKind
    ) -> [CGRect] {
        guard count > 1 else { return [rect] }
        let boundedRatio = CGFloat(min(0.75, max(0.4, ratio)))
        if portrait {
            let mainHeight = rect.height * boundedRatio - gap / 2
            let rest = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height - mainHeight - gap)
            let main = CGRect(x: rect.minX, y: rect.maxY - mainHeight, width: rect.width, height: mainHeight)
            let remaining = count - 1
            let restFrames = restLayout == .rows
                ? rowFrames(count: remaining, in: rest, gap: gap)
                : gridFrames(count: remaining, in: rest, gap: gap)
            return [main] + restFrames
        }
        let mainWidth = rect.width * boundedRatio - gap / 2
        let rest = CGRect(x: rect.minX + mainWidth + gap, y: rect.minY, width: rect.width - mainWidth - gap, height: rect.height)
        let main = CGRect(x: rect.minX, y: rect.minY, width: mainWidth, height: rect.height)
        let remaining = count - 1
        let restFrames = restLayout == .columns
            ? columnFrames(count: remaining, in: rest, gap: gap)
            : gridFrames(count: remaining, in: rest, gap: gap)
        return [main] + restFrames
    }
}
