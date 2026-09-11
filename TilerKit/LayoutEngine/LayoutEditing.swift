import Foundation

public enum SplitAxis: String, CaseIterable, Sendable {
    /// Side by side — divides the width.
    case vertical
    /// Stacked — divides the height.
    case horizontal
}

public enum RegionEdge: String, CaseIterable, Sendable {
    case left, right, top, bottom

    /// The edge facing this one across a shared line.
    public var opposite: RegionEdge {
        switch self {
        case .left: .right
        case .right: .left
        case .top: .bottom
        case .bottom: .top
        }
    }
}

/// Pure, non-mutating operations used by the layout editor. Every function returns a new
/// region list; the input is never modified.
public enum LayoutEditing {
    public static let minimumSide = 0.05

    public static func add(_ regions: [LayoutRegion], named name: String? = nil) -> [LayoutRegion] {
        let rect = largestFreeRect(in: regions) ?? UnitRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        let newRegion = LayoutRegion(name: name ?? "Region \(regions.count + 1)", unitRect: rect)
        return regions + [newRegion]
    }

    public static func delete(_ regions: [LayoutRegion], id: UUID) -> [LayoutRegion] {
        regions.filter { $0.id != id }
    }

    public static func split(
        _ regions: [LayoutRegion],
        id: UUID,
        axis: SplitAxis,
        ratio: Double = 0.5
    ) -> [LayoutRegion] {
        guard let index = regions.firstIndex(where: { $0.id == id }) else { return regions }
        let original = regions[index]
        let r = original.unitRect
        let share = min(max(ratio, 0.1), 0.9)
        let (first, second): (UnitRect, UnitRect)
        switch axis {
        case .vertical:
            let w = r.width * share
            guard w >= minimumSide, r.width - w >= minimumSide else { return regions }
            first = UnitRect(x: r.x, y: r.y, width: w, height: r.height)
            second = UnitRect(x: r.x + w, y: r.y, width: r.width - w, height: r.height)
        case .horizontal:
            let h = r.height * share
            guard h >= minimumSide, r.height - h >= minimumSide else { return regions }
            first = UnitRect(x: r.x, y: r.y, width: r.width, height: h)
            second = UnitRect(x: r.x, y: r.y + h, width: r.width, height: r.height - h)
        }
        var kept = original
        kept.unitRect = first
        let sibling = LayoutRegion(name: "\(original.name) 2", unitRect: second, display: original.display)
        var result = regions
        result[index] = kept
        result.insert(sibling, at: index + 1)
        return result
    }

    /// Two regions can merge when together they form an exact rectangle.
    public static func canMerge(_ a: LayoutRegion, _ b: LayoutRegion) -> Bool {
        mergedRect(a.unitRect, b.unitRect) != nil
    }

    /// Merges `b` into `a`. Returns nil when they do not share a full edge.
    public static func merge(_ regions: [LayoutRegion], _ a: UUID, _ b: UUID) -> [LayoutRegion]? {
        guard a != b,
              let ia = regions.firstIndex(where: { $0.id == a }),
              let ib = regions.firstIndex(where: { $0.id == b }),
              let rect = mergedRect(regions[ia].unitRect, regions[ib].unitRect)
        else { return nil }
        var merged = regions[ia]
        merged.unitRect = rect
        merged.assignment = merged.assignment ?? regions[ib].assignment
        var result = regions
        result[ia] = merged
        result.remove(at: ib)
        return result
    }

    /// Adjacent regions that `id` could merge with.
    public static func mergeCandidates(_ regions: [LayoutRegion], for id: UUID) -> [LayoutRegion] {
        guard let region = regions.first(where: { $0.id == id }) else { return [] }
        return regions.filter { $0.id != id && canMerge(region, $0) }
    }

    /// Replaces a region's rect, clamped to the unit square and optionally grid snapped.
    public static func resize(
        _ regions: [LayoutRegion],
        id: UUID,
        to rect: UnitRect,
        grid: Double? = nil
    ) -> [LayoutRegion] {
        regions.map { region in
            guard region.id == id else { return region }
            var updated = region
            let snapped = grid.map { rect.snapped(to: $0) } ?? rect
            updated.unitRect = snapped.clamped(minimumSide: minimumSide)
            return updated
        }
    }

    /// Moves one edge of a region to `value` (0…1), keeping the opposite edge fixed.
    public static func moveEdge(
        _ regions: [LayoutRegion],
        id: UUID,
        edge: RegionEdge,
        to value: Double,
        grid: Double? = nil
    ) -> [LayoutRegion] {
        guard let region = regions.first(where: { $0.id == id }) else { return regions }
        let v = grid.map { (value / $0).rounded() * $0 } ?? value
        let r = region.unitRect
        var minX = r.x, minY = r.y, maxX = r.maxX, maxY = r.maxY
        switch edge {
        case .left: minX = min(max(v, 0), maxX - minimumSide)
        case .right: maxX = max(min(v, 1), minX + minimumSide)
        case .top: minY = min(max(v, 0), maxY - minimumSide)
        case .bottom: maxY = max(min(v, 1), minY + minimumSide)
        }
        let rect = UnitRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        return resize(regions, id: id, to: rect)
    }

    /// Moves one edge of a region like a splitter: every region whose facing edge lies on
    /// the same line — and actually borders it (they overlap along the line) — moves that
    /// facing edge too, so neighbours grow or shrink together with no gap or overlap.
    /// The new position is clamped so no affected region gets smaller than
    /// `minimumSide`. Regions that only touch at a corner are left alone.
    public static func moveSharedEdge(
        _ regions: [LayoutRegion],
        id: UUID,
        edge: RegionEdge,
        to value: Double,
        grid: Double? = nil
    ) -> [LayoutRegion] {
        guard let region = regions.first(where: { $0.id == id }) else { return regions }
        let r = region.unitRect
        let tolerance = UnitRect.tolerance * 4
        let alongVerticalLine = edge == .left || edge == .right

        func borders(_ other: UnitRect) -> Bool {
            let overlap = alongVerticalLine
                ? min(r.maxY, other.maxY) - max(r.y, other.y)
                : min(r.maxX, other.maxX) - max(r.x, other.x)
            guard overlap > tolerance else { return false }
            switch edge {
            case .left: return abs(other.maxX - r.x) <= tolerance
            case .right: return abs(other.x - r.maxX) <= tolerance
            case .top: return abs(other.maxY - r.y) <= tolerance
            case .bottom: return abs(other.y - r.maxY) <= tolerance
            }
        }
        let neighbours = regions.filter { $0.id != id && borders($0.unitRect) }

        let snapped = grid.map { (value / $0).rounded() * $0 } ?? value
        let lower: Double, upper: Double
        switch edge {
        case .left:
            lower = neighbours.map { $0.unitRect.x + minimumSide }.max() ?? 0
            upper = r.maxX - minimumSide
        case .right:
            lower = r.x + minimumSide
            upper = neighbours.map { $0.unitRect.maxX - minimumSide }.min() ?? 1
        case .top:
            lower = neighbours.map { $0.unitRect.y + minimumSide }.max() ?? 0
            upper = r.maxY - minimumSide
        case .bottom:
            lower = r.y + minimumSide
            upper = neighbours.map { $0.unitRect.maxY - minimumSide }.min() ?? 1
        }
        let position = min(max(snapped, lower), upper)

        let neighbourIDs = Set(neighbours.map(\.id))
        return regions.map { item in
            var copy = item
            if item.id == id {
                copy.unitRect = setting(edge, of: item.unitRect, to: position)
            } else if neighbourIDs.contains(item.id) {
                copy.unitRect = setting(edge.opposite, of: item.unitRect, to: position)
            }
            return copy
        }
    }

    private static func setting(_ edge: RegionEdge, of rect: UnitRect, to value: Double) -> UnitRect {
        switch edge {
        case .left: UnitRect(x: value, y: rect.y, width: rect.maxX - value, height: rect.height)
        case .right: UnitRect(x: rect.x, y: rect.y, width: value - rect.x, height: rect.height)
        case .top: UnitRect(x: rect.x, y: value, width: rect.width, height: rect.maxY - value)
        case .bottom: UnitRect(x: rect.x, y: rect.y, width: rect.width, height: value - rect.y)
        }
    }

    /// Keyboard editing. Without `resize`, moves the region `step` toward `direction`,
    /// keeping its size and staying inside the canvas. With `resize`, grows or shrinks it
    /// by moving its right edge (← →) or bottom edge (↑ ↓) like a splitter, so the
    /// neighbour across that edge follows.
    public static func nudge(
        _ regions: [LayoutRegion],
        id: UUID,
        toward direction: Direction,
        by step: Double,
        resize: Bool
    ) -> [LayoutRegion] {
        guard let region = regions.first(where: { $0.id == id }) else { return regions }
        let r = region.unitRect
        if resize {
            switch direction {
            case .right: return moveSharedEdge(regions, id: id, edge: .right, to: r.maxX + step)
            case .left: return moveSharedEdge(regions, id: id, edge: .right, to: r.maxX - step)
            case .down: return moveSharedEdge(regions, id: id, edge: .bottom, to: r.maxY + step)
            case .up: return moveSharedEdge(regions, id: id, edge: .bottom, to: r.maxY - step)
            }
        }
        let offset: (dx: Double, dy: Double) = switch direction {
        case .left: (-step, 0)
        case .right: (step, 0)
        case .up: (0, -step)
        case .down: (0, step)
        }
        return move(regions, id: id, by: offset)
    }

    /// Moves a region keeping its size, clamped inside the unit square.
    public static func move(
        _ regions: [LayoutRegion],
        id: UUID,
        by offset: (dx: Double, dy: Double),
        grid: Double? = nil
    ) -> [LayoutRegion] {
        guard let region = regions.first(where: { $0.id == id }) else { return regions }
        let r = region.unitRect
        var x = r.x + offset.dx, y = r.y + offset.dy
        if let grid {
            x = (x / grid).rounded() * grid
            y = (y / grid).rounded() * grid
        }
        return resize(regions, id: id, to: UnitRect(x: x, y: y, width: r.width, height: r.height))
    }

    public static func reorder(_ regions: [LayoutRegion], from source: IndexSet, to destination: Int) -> [LayoutRegion] {
        var result = regions
        let moving = source.sorted().map { result[$0] }
        for index in source.sorted(by: >) { result.remove(at: index) }
        let adjusted = destination - source.filter { $0 < destination }.count
        result.insert(contentsOf: moving, at: min(max(adjusted, 0), result.count))
        return result
    }

    // MARK: - Private

    private static func mergedRect(_ a: UnitRect, _ b: UnitRect) -> UnitRect? {
        let t = UnitRect.tolerance * 4
        let sameRow = abs(a.y - b.y) <= t && abs(a.height - b.height) <= t
        let sameColumn = abs(a.x - b.x) <= t && abs(a.width - b.width) <= t
        if sameRow, abs(a.maxX - b.x) <= t || abs(b.maxX - a.x) <= t {
            let x = min(a.x, b.x)
            return UnitRect(x: x, y: a.y, width: max(a.maxX, b.maxX) - x, height: a.height)
        }
        if sameColumn, abs(a.maxY - b.y) <= t || abs(b.maxY - a.y) <= t {
            let y = min(a.y, b.y)
            return UnitRect(x: a.x, y: y, width: a.width, height: max(a.maxY, b.maxY) - y)
        }
        return nil
    }

    /// Coarse search on a 4×4 grid for the largest rect not covered by existing regions.
    private static func largestFreeRect(in regions: [LayoutRegion]) -> UnitRect? {
        let steps = 4
        let cell = 1.0 / Double(steps)
        var best: UnitRect?
        for x0 in 0..<steps {
            for y0 in 0..<steps {
                for x1 in (x0 + 1)...steps {
                    for y1 in (y0 + 1)...steps {
                        let rect = UnitRect(
                            x: Double(x0) * cell, y: Double(y0) * cell,
                            width: Double(x1 - x0) * cell, height: Double(y1 - y0) * cell
                        )
                        let overlaps = regions.contains { $0.unitRect.intersectionArea(with: rect) > UnitRect.tolerance }
                        if !overlaps, rect.area > (best?.area ?? 0) {
                            best = rect
                        }
                    }
                }
            }
        }
        return best
    }
}
