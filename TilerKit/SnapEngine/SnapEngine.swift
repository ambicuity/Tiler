import CoreGraphics

/// Pure hit testing for drag-to-snap. Given the cursor and the display under it, decides
/// which zone (if any) is active and what frame the window would receive.
public struct SnapEngine: Sendable {
    public var configuration: SnapConfiguration

    public init(configuration: SnapConfiguration = SnapConfiguration()) {
        self.configuration = configuration
    }

    /// The zone and region under `cursor`, using the display's full frame for hit testing
    /// (the cursor can reach the menu bar and Dock areas).
    ///
    /// - Parameter prior: the region hit on the previous drag event. Moving from a side
    ///   third into the middle of a thirds edge widens to two thirds on that side.
    public func hit(at cursor: CGPoint, in display: DisplayDescriptor, prior: SnapRegion? = nil) -> (zone: SnapZone, region: SnapRegion)? {
        let f = display.frame
        let reach = configuration.activationDistance
        let corner = configuration.cornerSize

        let nearLeft = cursor.x <= f.minX + reach
        let nearRight = cursor.x >= f.maxX - reach - 1
        let nearTop = cursor.y <= f.minY + reach
        let nearBottom = cursor.y >= f.maxY - reach - 1
        guard nearLeft || nearRight || nearTop || nearBottom else { return nil }

        if configuration.cornerSnappingEnabled {
            let inTopBand = cursor.y <= f.minY + corner
            let inBottomBand = cursor.y >= f.maxY - corner
            let inLeftBand = cursor.x <= f.minX + corner
            let inRightBand = cursor.x >= f.maxX - corner
            if (nearLeft && inTopBand) || (nearTop && inLeftBand) { return (.corner(.topLeft), .topLeft) }
            if (nearRight && inTopBand) || (nearTop && inRightBand) { return (.corner(.topRight), .topRight) }
            if (nearLeft && inBottomBand) || (nearBottom && inLeftBand) { return (.corner(.bottomLeft), .bottomLeft) }
            if (nearRight && inBottomBand) || (nearBottom && inRightBand) { return (.corner(.bottomRight), .bottomRight) }
        }

        guard configuration.edgeSnappingEnabled else { return nil }
        // On a portrait display the long sides carry the thirds (rows) and the short
        // bottom edge offers the two halves.
        let portrait = display.isPortrait && configuration.thirdsFollowOrientation
        if nearLeft || nearRight {
            let side: Direction = nearLeft ? .left : .right
            guard portrait else { return (.edge(side), nearLeft ? .leftHalf : .rightHalf) }
            let (_, region) = Self.third(for: (cursor.y - f.minY) / max(f.height, 1), prior: prior)
            return (.edge(side), region)
        }
        if nearTop {
            switch configuration.topEdgeAction {
            case .maximize: return (.edge(.up), .maximize)
            case .topHalf: return (.edge(.up), .topHalf)
            case .none: return nil
            }
        }
        let fraction = (cursor.x - f.minX) / max(f.width, 1)
        switch configuration.bottomEdgeAction {
        case .bottomHalf:
            return (.edge(.down), .bottomHalf)
        case .thirds where portrait:
            return fraction < 0.5 ? (.bottomSegment(0), .leftHalf) : (.bottomSegment(2), .rightHalf)
        case .thirds:
            let (segment, region) = Self.third(for: fraction, prior: prior)
            return (.bottomSegment(segment), region)
        case .none:
            return nil
        }
    }

    /// Full candidate including the target frame inside the display's visible frame.
    public func candidate(
        at cursor: CGPoint,
        in display: DisplayDescriptor,
        gap: Double = 0,
        margin: Double = 0,
        prior: SnapRegion? = nil
    ) -> SnapCandidate? {
        guard let hit = hit(at: cursor, in: display, prior: prior) else { return nil }
        let unit = hit.region.unitRect(
            portrait: display.isPortrait,
            followOrientation: configuration.thirdsFollowOrientation
        )
        return SnapCandidate(
            zone: hit.zone,
            region: hit.region,
            unitRect: unit,
            frame: WindowGeometry.frame(for: unit, in: display.visibleFrame, gap: gap, margin: margin),
            displayID: display.id
        )
    }

    /// Frame for a region on a display (used by keyboard commands and menus).
    public func frame(
        for region: SnapRegion,
        on display: DisplayDescriptor,
        gap: Double = 0,
        margin: Double = 0
    ) -> CGRect {
        let unit = region.unitRect(portrait: display.isPortrait, followOrientation: configuration.thirdsFollowOrientation)
        return WindowGeometry.frame(for: unit, in: display.visibleFrame, gap: gap, margin: margin)
    }

    /// Thirds along an edge (`fraction` 0…1). The middle segment widens to two thirds
    /// toward the side the drag came from, so ⅔ layouts are reachable by dragging.
    static func third(for fraction: Double, prior: SnapRegion?) -> (segment: Int, region: SnapRegion) {
        if fraction < 1.0 / 3.0 { return (0, .leftThird) }
        if fraction >= 2.0 / 3.0 { return (2, .rightThird) }
        switch prior {
        case .leftThird, .leftTwoThirds: return (1, .leftTwoThirds)
        case .rightThird, .rightTwoThirds: return (1, .rightTwoThirds)
        default: return (1, .centerThird)
        }
    }
}
