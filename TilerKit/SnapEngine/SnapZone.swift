/// A hot area along the border of a display that activates while dragging.
public enum SnapZone: Equatable, Sendable {
    case edge(Direction)
    case corner(Corner)
    /// One of the three segments of the bottom edge (0 = left, 1 = center, 2 = right).
    case bottomSegment(Int)

    public enum Corner: String, Sendable {
        case topLeft, topRight, bottomLeft, bottomRight
    }

    public var title: String {
        switch self {
        case let .edge(direction): "\(direction.title) edge"
        case let .corner(corner): "\(corner.rawValue) corner"
        case let .bottomSegment(index): "Bottom edge segment \(index + 1)"
        }
    }
}
