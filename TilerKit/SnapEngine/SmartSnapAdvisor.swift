import CoreGraphics

/// Suggests a complementary split when snapping next to an already-tiled window.
///
/// Deliberately conservative so it never feels unpredictable: it only refines a **left or
/// right half**, only when a neighbour spans the full usable height *and* touches the
/// opposite edge, and it never moves the neighbour.
public enum SmartSnapAdvisor {
    /// Neighbours narrower/wider than this share of the display are ignored.
    public static let acceptedNeighbourShare: ClosedRange<Double> = 0.2...0.8
    /// How far (points) an edge may be off and still count as touching.
    public static let edgeTolerance: Double = 24

    public static func refine(
        _ candidate: SnapCandidate,
        visibleFrame: CGRect,
        neighbours: [CGRect],
        gap: Double = 0,
        margin: Double = 0
    ) -> SnapCandidate {
        guard candidate.region == .leftHalf || candidate.region == .rightHalf else { return candidate }
        let inner = WindowGeometry.inset(visibleFrame, by: margin)
        guard inner.width > 0 else { return candidate }
        let isLeft = candidate.region == .leftHalf

        let complements = neighbours.compactMap { neighbour -> Double? in
            guard spansFullHeight(neighbour, of: inner) else { return nil }
            let touchesOpposite = isLeft
                ? abs(neighbour.maxX - inner.maxX) <= edgeTolerance
                : abs(neighbour.minX - inner.minX) <= edgeTolerance
            guard touchesOpposite else { return nil }
            let share = neighbour.width / inner.width
            guard acceptedNeighbourShare.contains(share) else { return nil }
            // Width that leaves exactly `gap` between the snapped window and the neighbour.
            let freeWidth = isLeft
                ? neighbour.minX - gap / 2 - inner.minX
                : inner.maxX - (neighbour.maxX + gap / 2)
            return freeWidth / inner.width
        }

        // Prefer the widest free space (the neighbour occupying the least room).
        guard let fraction = complements.max(),
              acceptedNeighbourShare.contains(fraction),
              abs(fraction - 0.5) > 0.02
        else { return candidate }

        let unit = isLeft
            ? UnitRect(x: 0, y: 0, width: fraction, height: 1)
            : UnitRect(x: 1 - fraction, y: 0, width: fraction, height: 1)
        return SnapCandidate(
            zone: candidate.zone,
            region: candidate.region,
            unitRect: unit,
            frame: WindowGeometry.frame(for: unit, in: visibleFrame, gap: gap, margin: margin),
            displayID: candidate.displayID,
            isSmartSuggestion: true
        )
    }

    private static func spansFullHeight(_ frame: CGRect, of inner: CGRect) -> Bool {
        abs(frame.minY - inner.minY) <= edgeTolerance && abs(frame.maxY - inner.maxY) <= edgeTolerance
    }
}
