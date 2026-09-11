import CoreGraphics

/// Canonical point-space geometry. All frames are in the global Quartz/Accessibility
/// space: origin at the top-left of the primary display, y grows downward.
public enum WindowGeometry {
    /// Smallest size Tiler will shrink a window to with Make Smaller.
    public static let minimumWindowSize = CGSize(width: 240, height: 160)

    /// Converts a unit rect into a frame inside `container` (a display's visible frame).
    ///
    /// `margin` is applied once at the container boundary; `gap` is split in half on every
    /// edge that is shared with a neighbouring region, so two adjacent regions end up
    /// exactly `gap` apart. Edges are rounded to whole points so neighbours stay flush.
    public static func frame(
        for unit: UnitRect,
        in container: CGRect,
        gap: Double = 0,
        margin: Double = 0
    ) -> CGRect {
        let inner = inset(container, by: margin)
        let halfGap = max(gap, 0) / 2
        var minX = inner.minX + unit.x * inner.width
        var maxX = inner.minX + unit.maxX * inner.width
        var minY = inner.minY + unit.y * inner.height
        var maxY = inner.minY + unit.maxY * inner.height
        if unit.x > UnitRect.tolerance { minX += halfGap }
        if unit.maxX < 1 - UnitRect.tolerance { maxX -= halfGap }
        if unit.y > UnitRect.tolerance { minY += halfGap }
        if unit.maxY < 1 - UnitRect.tolerance { maxY -= halfGap }
        let x0 = minX.rounded(), x1 = max(maxX.rounded(), x0 + 1)
        let y0 = minY.rounded(), y1 = max(maxY.rounded(), y0 + 1)
        return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    /// Inverse of `frame(for:in:gap:margin:)`: the unit rect a frame occupies, ignoring
    /// the gap. Used to capture existing windows into layouts.
    public static func unitRect(for frame: CGRect, in container: CGRect, margin: Double = 0) -> UnitRect {
        UnitRect.relative(frame, in: inset(container, by: margin))
    }

    /// Insets by `margin`, never collapsing the rect (margin is capped at a quarter side).
    public static func inset(_ rect: CGRect, by margin: Double) -> CGRect {
        let safeMargin = max(0, min(margin, rect.width / 4, rect.height / 4))
        return rect.insetBy(dx: safeMargin, dy: safeMargin)
    }

    /// A frame of `size` centered in `container`, shrunk to fit if necessary.
    public static func centered(_ size: CGSize, in container: CGRect) -> CGRect {
        let width = min(size.width, container.width)
        let height = min(size.height, container.height)
        return CGRect(
            x: (container.midX - width / 2).rounded(),
            y: (container.midY - height / 2).rounded(),
            width: width,
            height: height
        )
    }

    /// Moves (and if needed shrinks) `frame` so it lies fully inside `container`.
    public static func clamped(_ frame: CGRect, to container: CGRect) -> CGRect {
        let width = min(frame.width, container.width)
        let height = min(frame.height, container.height)
        return CGRect(
            x: min(max(frame.minX, container.minX), container.maxX - width),
            y: min(max(frame.minY, container.minY), container.maxY - height),
            width: width,
            height: height
        )
    }

    /// Grows (positive `step`) or shrinks (negative) a frame around its center.
    public static func resized(_ frame: CGRect, by step: Double, in container: CGRect) -> CGRect {
        let width = min(max(frame.width + step * 2, minimumWindowSize.width), container.width)
        let height = min(max(frame.height + step * 2, minimumWindowSize.height), container.height)
        let proposed = CGRect(
            x: (frame.midX - width / 2).rounded(),
            y: (frame.midY - height / 2).rounded(),
            width: width.rounded(),
            height: height.rounded()
        )
        return clamped(proposed, to: container)
    }

    /// Keeps the window's size and pushes it flush against one edge of the container.
    public static func moved(_ frame: CGRect, toEdge edge: Direction, of container: CGRect) -> CGRect {
        let fitted = clamped(frame, to: container)
        var origin = fitted.origin
        switch edge {
        case .left: origin.x = container.minX
        case .right: origin.x = container.maxX - fitted.width
        case .up: origin.y = container.minY
        case .down: origin.y = container.maxY - fitted.height
        }
        return CGRect(origin: origin, size: fitted.size)
    }

    /// Maps a frame from one container to another, preserving its relative position and
    /// proportional size. Used when moving a free-floating window between displays.
    public static func translated(_ frame: CGRect, from source: CGRect, to destination: CGRect) -> CGRect {
        let unit = UnitRect.relative(frame, in: source)
        let width = min(unit.width * destination.width, destination.width)
        let height = min(unit.height * destination.height, destination.height)
        let proposed = CGRect(
            x: (destination.minX + unit.x * destination.width).rounded(),
            y: (destination.minY + unit.y * destination.height).rounded(),
            width: width.rounded(),
            height: height.rounded()
        )
        return clamped(proposed, to: destination)
    }

    /// Centers an unchangeable `size` inside `target` and keeps it on `display`.
    /// Used for windows that refuse to resize: they are moved into the zone only.
    public static func fitting(size: CGSize, into target: CGRect, within display: CGRect) -> CGRect {
        let proposed = CGRect(
            x: (target.midX - size.width / 2).rounded(),
            y: (target.midY - size.height / 2).rounded(),
            width: size.width,
            height: size.height
        )
        return clamped(proposed, to: display)
    }

    /// Places a window whose size differs from its zone — fixed-size windows, or apps
    /// that clamp to character cells or aspect ratios. On each axis, if the zone touches
    /// exactly one edge of the container it is pinned to that edge (so a Terminal in the
    /// left half stays flush left); otherwise it is centered in the zone.
    ///
    /// `edgeTolerance` should cover the edge margin, since zones are inset by it.
    public static func aligned(size: CGSize, inZone zone: CGRect, within container: CGRect, edgeTolerance: Double) -> CGRect {
        func axis(_ zoneMin: Double, _ zoneMax: Double, _ lower: Double, _ upper: Double, _ length: Double) -> Double {
            let touchesLower = abs(zoneMin - lower) <= edgeTolerance
            let touchesUpper = abs(zoneMax - upper) <= edgeTolerance
            if touchesLower, !touchesUpper { return zoneMin }
            if touchesUpper, !touchesLower { return zoneMax - length }
            return (zoneMin + zoneMax) / 2 - length / 2
        }
        let proposed = CGRect(
            x: axis(zone.minX, zone.maxX, container.minX, container.maxX, size.width).rounded(),
            y: axis(zone.minY, zone.maxY, container.minY, container.maxY, size.height).rounded(),
            width: size.width,
            height: size.height
        )
        return clamped(proposed, to: container)
    }

    /// Frame for a snapped window being dragged back out of its zone with its pre-snap
    /// `size` restored: keep the current right edge if the cursor stays inside, otherwise
    /// center the window horizontally on the cursor, so it stays under the pointer.
    public static func unsnapped(current: CGRect, restoring size: CGSize, cursor: CGPoint) -> CGRect {
        var frame = CGRect(origin: current.origin, size: size)
        if !frame.contains(cursor) {
            frame.origin.x = current.maxX - size.width
        }
        if !frame.contains(cursor) {
            frame.origin.x = cursor.x - size.width / 2
        }
        return CGRect(x: frame.minX.rounded(), y: frame.minY.rounded(), width: size.width, height: size.height)
    }

    /// True when two frames match within `tolerance` points (apps often round sizes).
    public static func approximatelyEqual(_ a: CGRect, _ b: CGRect, tolerance: Double = 2) -> Bool {
        abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance
            && abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
    }
}
