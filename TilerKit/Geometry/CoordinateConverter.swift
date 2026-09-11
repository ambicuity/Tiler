import CoreGraphics

/// Converts between AppKit's Cocoa space and Tiler's canonical space.
///
/// - Cocoa: origin at the bottom-left of the primary display, y grows **up**.
/// - Canonical (Quartz / Accessibility): origin at the top-left of the primary display,
///   y grows **down**.
///
/// Both spaces share the x axis, and both allow negative coordinates for displays placed
/// left of or above/below the primary display. The only value needed to convert is the
/// height of the primary display.
public struct CoordinateConverter: Equatable, Sendable {
    public let primaryDisplayHeight: Double

    public init(primaryDisplayHeight: Double) {
        self.primaryDisplayHeight = primaryDisplayHeight
    }

    public func canonicalRect(fromCocoa rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: primaryDisplayHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    public func cocoaRect(fromCanonical rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: primaryDisplayHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    public func canonicalPoint(fromCocoa point: CGPoint) -> CGPoint {
        CGPoint(x: point.x, y: primaryDisplayHeight - point.y)
    }

    public func cocoaPoint(fromCanonical point: CGPoint) -> CGPoint {
        CGPoint(x: point.x, y: primaryDisplayHeight - point.y)
    }
}
