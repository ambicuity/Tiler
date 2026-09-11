import CoreGraphics

/// Classifies a mouse drag on a window before Tiler commits to snapping it.
public enum DragIntent {
    /// Width (points) of the band around a window's border where a press is a resize.
    /// macOS resize areas extend slightly outside the window, so the band straddles it.
    public static let edgeTolerance: Double = 6

    /// True when a press at `point` grabs the window's resize border rather than its
    /// body. Such drags are never snapped.
    public static func isEdgeGrab(_ point: CGPoint, in frame: CGRect, tolerance: Double = edgeTolerance) -> Bool {
        let outer = frame.insetBy(dx: -tolerance, dy: -tolerance)
        let inner = frame.insetBy(dx: tolerance, dy: tolerance)
        return outer.contains(point) && !inner.contains(point)
    }

    /// A resize changes the size while keeping at least two edges where they were (one
    /// edge for a side resize: three stay; a corner resize: two stay). Works no matter
    /// where the drag started, even if the first sampled point was off the border.
    public static func isResize(start: CGRect, current: CGRect, tolerance: Double = 1) -> Bool {
        let sizeChanged = abs(current.width - start.width) > tolerance || abs(current.height - start.height) > tolerance
        guard sizeChanged else { return false }
        let edges = [
            abs(current.minX - start.minX), abs(current.maxX - start.maxX),
            abs(current.minY - start.minY), abs(current.maxY - start.maxY),
        ]
        return edges.filter { $0 <= tolerance }.count >= 2
    }

    /// The window is being moved: its frame changed and it isn't a resize. This includes
    /// un-tiling, where macOS restores the pre-tile size while the window moves.
    public static func isMoving(start: CGRect, current: CGRect, threshold: Double = 2) -> Bool {
        let changed = abs(current.minX - start.minX) > threshold || abs(current.minY - start.minY) > threshold
            || abs(current.width - start.width) > threshold || abs(current.height - start.height) > threshold
        return changed && !isResize(start: start, current: current)
    }
}
