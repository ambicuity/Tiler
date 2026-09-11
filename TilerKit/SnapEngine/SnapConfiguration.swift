/// What dragging to the top edge of a display does.
public enum TopEdgeAction: String, Codable, CaseIterable, Sendable {
    case maximize, topHalf, none

    public var title: String {
        switch self {
        case .maximize: "Maximize"
        case .topHalf: "Top Half"
        case .none: "Nothing"
        }
    }
}

/// What dragging to the bottom edge of a display does.
public enum BottomEdgeAction: String, Codable, CaseIterable, Sendable {
    /// The bottom edge is split into left, center and right thirds.
    case thirds, bottomHalf, none

    public var title: String {
        switch self {
        case .thirds: "Thirds"
        case .bottomHalf: "Bottom Half"
        case .none: "Nothing"
        }
    }
}

/// Tunables for drag-to-snap hit testing.
public struct SnapConfiguration: Codable, Hashable, Sendable {
    public static let activationDistanceRange: ClosedRange<Double> = 2...40
    public static let cornerSizeRange: ClosedRange<Double> = 24...200

    public var edgeSnappingEnabled: Bool
    public var cornerSnappingEnabled: Bool
    /// How close (in points) the cursor must get to an edge to activate it.
    public var activationDistance: Double
    /// Length along each edge that belongs to a corner zone.
    public var cornerSize: Double
    public var topEdgeAction: TopEdgeAction
    public var bottomEdgeAction: BottomEdgeAction
    /// Suggest the complement of a neighbouring window (e.g. 60/40) for edge halves.
    public var smartSnapEnabled: Bool
    /// Rotate thirds on portrait displays.
    public var thirdsFollowOrientation: Bool

    public init(
        edgeSnappingEnabled: Bool = true,
        cornerSnappingEnabled: Bool = true,
        activationDistance: Double = 6,
        cornerSize: Double = 72,
        topEdgeAction: TopEdgeAction = .maximize,
        bottomEdgeAction: BottomEdgeAction = .thirds,
        smartSnapEnabled: Bool = true,
        thirdsFollowOrientation: Bool = true
    ) {
        self.edgeSnappingEnabled = edgeSnappingEnabled
        self.cornerSnappingEnabled = cornerSnappingEnabled
        self.activationDistance = activationDistance
        self.cornerSize = cornerSize
        self.topEdgeAction = topEdgeAction
        self.bottomEdgeAction = bottomEdgeAction
        self.smartSnapEnabled = smartSnapEnabled
        self.thirdsFollowOrientation = thirdsFollowOrientation
    }
}

extension SnapConfiguration {
    private enum CodingKeys: String, CodingKey {
        case edgeSnappingEnabled, cornerSnappingEnabled, activationDistance, cornerSize
        case topEdgeAction, bottomEdgeAction, smartSnapEnabled, thirdsFollowOrientation
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = SnapConfiguration()
        self.init(
            edgeSnappingEnabled: c.value(.edgeSnappingEnabled, default: d.edgeSnappingEnabled),
            cornerSnappingEnabled: c.value(.cornerSnappingEnabled, default: d.cornerSnappingEnabled),
            activationDistance: c.value(.activationDistance, default: d.activationDistance)
                .clamped(to: Self.activationDistanceRange),
            cornerSize: c.value(.cornerSize, default: d.cornerSize).clamped(to: Self.cornerSizeRange),
            topEdgeAction: c.value(.topEdgeAction, default: d.topEdgeAction),
            bottomEdgeAction: c.value(.bottomEdgeAction, default: d.bottomEdgeAction),
            smartSnapEnabled: c.value(.smartSnapEnabled, default: d.smartSnapEnabled),
            thirdsFollowOrientation: c.value(.thirdsFollowOrientation, default: d.thirdsFollowOrientation)
        )
    }
}
