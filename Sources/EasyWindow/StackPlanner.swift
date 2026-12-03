import Foundation

/// Describes one visible cell that can host several windows.
struct StackSlotAssignment {
    let index: Int
    let members: [WindowIdentity]
    let activeIndex: Int

    var activeMember: WindowIdentity? {
        guard !members.isEmpty else { return nil }
        return members.indices.contains(activeIndex) ? members[activeIndex] : members[0]
    }

    func contains(_ identity: WindowIdentity) -> Bool { members.contains(identity) }
}

/// Deterministic result of folding surplus windows into visible cells.
struct StackAssignment {
    let slots: [StackSlotAssignment]
    let unassigned: [WindowIdentity]

    /// One representative per slot, used to compute cell frames.
    var representatives: [WindowIdentity] { slots.compactMap(\.activeMember) }

    func slot(containing identity: WindowIdentity) -> StackSlotAssignment? {
        slots.first { $0.contains(identity) }
    }
}

/// Keeps the first `capacity` windows in stable primary cells and folds extra
/// windows into those cells in round-robin order. All decisions are pure so the
/// preview and the applied layout cannot disagree.
enum StackPlanner {
    static func assign(
        order: [WindowIdentity],
        capacity: Int,
        enabled: Bool,
        activeIndices: [Int: Int] = [:]
    ) -> StackAssignment {
        let cap = max(0, capacity)
        guard cap > 0, !order.isEmpty else {
            return StackAssignment(slots: [], unassigned: order)
        }

        let primary = Array(order.prefix(cap))
        let extras = Array(order.dropFirst(cap))
        var membersBySlot: [[WindowIdentity]] = primary.map { [$0] }
        if enabled {
            for (offset, extra) in extras.enumerated() {
                membersBySlot[offset % cap].append(extra)
            }
        }

        let slots = membersBySlot.enumerated().map { index, members -> StackSlotAssignment in
            let requested = activeIndices[index] ?? 0
            let clamped = members.isEmpty ? 0 : min(max(0, requested), members.count - 1)
            return StackSlotAssignment(index: index, members: members, activeIndex: clamped)
        }
        return StackAssignment(slots: slots, unassigned: enabled ? [] : extras)
    }

    static func nextActiveIndex(current: Int, memberCount: Int) -> Int {
        guard memberCount > 1 else { return 0 }
        return (current + 1) % memberCount
    }
}
