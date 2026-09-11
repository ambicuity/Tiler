import CoreGraphics

/// An immutable description of one connected display in canonical coordinates.
public struct DisplayDescriptor: Identifiable, Equatable, Sendable {
    /// `CGDirectDisplayID` — stable only while connected.
    public let id: UInt32
    /// Persistent identifier (`CGDisplayCreateUUIDFromDisplayID`), used in saved settings.
    public let uuid: String
    public let name: String
    /// Full display bounds, canonical space (top-left origin, points).
    public let frame: CGRect
    /// Bounds minus menu bar and Dock, canonical space.
    public let visibleFrame: CGRect
    /// Backing scale factor (2 on Retina). Informational: placement is in points.
    public let scale: Double
    /// Rotation in degrees as reported by CoreGraphics.
    public let rotation: Double
    /// True for the primary display (the one whose top-left is the global origin).
    public let isMain: Bool

    public init(
        id: UInt32,
        uuid: String,
        name: String,
        frame: CGRect,
        visibleFrame: CGRect,
        scale: Double = 2,
        rotation: Double = 0,
        isMain: Bool = false
    ) {
        self.id = id
        self.uuid = uuid
        self.name = name
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.scale = scale
        self.rotation = rotation
        self.isMain = isMain
    }

    public var isPortrait: Bool { frame.height > frame.width }

    public var pixelSize: (width: Int, height: Int) {
        (Int((frame.width * scale).rounded()), Int((frame.height * scale).rounded()))
    }

    public var sizeDescription: String {
        "\(Int(frame.width)) × \(Int(frame.height))"
    }
}
