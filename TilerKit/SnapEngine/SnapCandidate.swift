import CoreGraphics

/// A resolved snap target: which zone was hit and the exact frame the window would get.
public struct SnapCandidate: Equatable, Sendable {
    public let zone: SnapZone
    public let region: SnapRegion
    public let unitRect: UnitRect
    /// Target frame in canonical coordinates.
    public let frame: CGRect
    public let displayID: UInt32
    /// True when Smart Snap replaced the default half with a complementary split.
    public let isSmartSuggestion: Bool

    public init(
        zone: SnapZone,
        region: SnapRegion,
        unitRect: UnitRect,
        frame: CGRect,
        displayID: UInt32,
        isSmartSuggestion: Bool = false
    ) {
        self.zone = zone
        self.region = region
        self.unitRect = unitRect
        self.frame = frame
        self.displayID = displayID
        self.isSmartSuggestion = isSmartSuggestion
    }

    public var title: String {
        isSmartSuggestion ? unitRect.percentDescription : region.title
    }

    public var sizeDescription: String {
        "\(Int(frame.width)) × \(Int(frame.height))"
    }
}
