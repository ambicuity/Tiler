import CoreGraphics

/// A rectangle expressed as fractions (0…1) of a container, origin at the top-left.
///
/// This is the single relative-geometry type shared by snap regions, layouts, app rules,
/// the layout editor and every preview glyph, so what the UI draws is exactly what the
/// engine applies.
public struct UnitRect: Codable, Hashable, Sendable {
    public static let tolerance = 0.0005

    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public static let full = UnitRect(x: 0, y: 0, width: 1, height: 1)

    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var midX: Double { x + width / 2 }
    public var midY: Double { y + height / 2 }
    public var area: Double { width * height }

    public var isWithinUnitSquare: Bool {
        width > 0 && height > 0
            && x >= -Self.tolerance && y >= -Self.tolerance
            && maxX <= 1 + Self.tolerance && maxY <= 1 + Self.tolerance
    }

    public func isApproximatelyEqual(to other: UnitRect, tolerance: Double = UnitRect.tolerance) -> Bool {
        abs(x - other.x) <= tolerance && abs(y - other.y) <= tolerance
            && abs(width - other.width) <= tolerance && abs(height - other.height) <= tolerance
    }

    public func intersectionArea(with other: UnitRect) -> Double {
        let w = min(maxX, other.maxX) - max(x, other.x)
        let h = min(maxY, other.maxY) - max(y, other.y)
        return w > 0 && h > 0 ? w * h : 0
    }

    /// Clamps into the unit square, keeping at least `minimumSide` on each axis.
    public func clamped(minimumSide: Double = 0.05) -> UnitRect {
        let w = min(max(width, minimumSide), 1)
        let h = min(max(height, minimumSide), 1)
        return UnitRect(
            x: min(max(x, 0), 1 - w),
            y: min(max(y, 0), 1 - h),
            width: w,
            height: h
        )
    }

    /// Unchanged when valid; otherwise clamped (for hand-edited or damaged files).
    var repaired: UnitRect { isWithinUnitSquare ? self : clamped() }

    /// Rounds each *edge* to a multiple of `step`, so neighbouring regions stay flush.
    public func snapped(to step: Double) -> UnitRect {
        guard step > 0 else { return self }
        func round(_ value: Double) -> Double { (value / step).rounded() * step }
        let minX = round(x), minY = round(y), newMaxX = round(maxX), newMaxY = round(maxY)
        guard newMaxX > minX, newMaxY > minY else { return self }
        return UnitRect(x: minX, y: minY, width: newMaxX - minX, height: newMaxY - minY)
    }

    /// Swaps the axes. Used so thirds follow the long edge of a portrait display.
    public var transposed: UnitRect {
        UnitRect(x: y, y: x, width: height, height: width)
    }

    /// Expresses `frame` relative to `container`; both must share a coordinate space.
    public static func relative(_ frame: CGRect, in container: CGRect) -> UnitRect {
        guard container.width > 0, container.height > 0 else { return .full }
        return UnitRect(
            x: (frame.minX - container.minX) / container.width,
            y: (frame.minY - container.minY) / container.height,
            width: frame.width / container.width,
            height: frame.height / container.height
        )
    }

    /// Short human description, e.g. "Left 60%".
    public var percentDescription: String {
        let w = Int((width * 100).rounded())
        let h = Int((height * 100).rounded())
        if abs(height - 1) < 0.01 {
            let side = x < Self.tolerance ? "Left" : (abs(maxX - 1) < Self.tolerance ? "Right" : "Column")
            return "\(side) \(w)%"
        }
        if abs(width - 1) < 0.01 {
            let side = y < Self.tolerance ? "Top" : (abs(maxY - 1) < Self.tolerance ? "Bottom" : "Row")
            return "\(side) \(h)%"
        }
        return "\(w)% × \(h)%"
    }
}
