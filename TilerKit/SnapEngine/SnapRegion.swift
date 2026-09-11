/// Every predefined region a window can be snapped to.
public enum SnapRegion: String, Codable, CaseIterable, Sendable, Identifiable {
    case leftHalf, rightHalf, topHalf, bottomHalf, centerHalf
    case topLeft, topRight, bottomLeft, bottomRight
    case leftThird, centerThird, rightThird
    case leftTwoThirds, centerTwoThirds, rightTwoThirds
    case topLeftSixth, topCenterSixth, topRightSixth
    case bottomLeftSixth, bottomCenterSixth, bottomRightSixth
    case maximize, almostMaximize

    public var id: String { rawValue }

    public var unitRect: UnitRect {
        let third = 1.0 / 3.0
        switch self {
        case .leftHalf: return UnitRect(x: 0, y: 0, width: 0.5, height: 1)
        case .rightHalf: return UnitRect(x: 0.5, y: 0, width: 0.5, height: 1)
        case .topHalf: return UnitRect(x: 0, y: 0, width: 1, height: 0.5)
        case .bottomHalf: return UnitRect(x: 0, y: 0.5, width: 1, height: 0.5)
        case .centerHalf: return UnitRect(x: 0.25, y: 0, width: 0.5, height: 1)
        case .topLeft: return UnitRect(x: 0, y: 0, width: 0.5, height: 0.5)
        case .topRight: return UnitRect(x: 0.5, y: 0, width: 0.5, height: 0.5)
        case .bottomLeft: return UnitRect(x: 0, y: 0.5, width: 0.5, height: 0.5)
        case .bottomRight: return UnitRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
        case .leftThird: return UnitRect(x: 0, y: 0, width: third, height: 1)
        case .centerThird: return UnitRect(x: third, y: 0, width: third, height: 1)
        case .rightThird: return UnitRect(x: 2 * third, y: 0, width: third, height: 1)
        case .leftTwoThirds: return UnitRect(x: 0, y: 0, width: 2 * third, height: 1)
        case .centerTwoThirds: return UnitRect(x: third / 2, y: 0, width: 2 * third, height: 1)
        case .rightTwoThirds: return UnitRect(x: third, y: 0, width: 2 * third, height: 1)
        case .topLeftSixth: return UnitRect(x: 0, y: 0, width: third, height: 0.5)
        case .topCenterSixth: return UnitRect(x: third, y: 0, width: third, height: 0.5)
        case .topRightSixth: return UnitRect(x: 2 * third, y: 0, width: third, height: 0.5)
        case .bottomLeftSixth: return UnitRect(x: 0, y: 0.5, width: third, height: 0.5)
        case .bottomCenterSixth: return UnitRect(x: third, y: 0.5, width: third, height: 0.5)
        case .bottomRightSixth: return UnitRect(x: 2 * third, y: 0.5, width: third, height: 0.5)
        case .maximize: return .full
        case .almostMaximize: return UnitRect(x: 0.05, y: 0.05, width: 0.9, height: 0.9)
        }
    }

    /// Thirds and sixths rotate on portrait displays so columns follow the long edge.
    public var followsOrientation: Bool {
        switch self {
        case .leftThird, .centerThird, .rightThird,
             .leftTwoThirds, .centerTwoThirds, .rightTwoThirds,
             .topLeftSixth, .topCenterSixth, .topRightSixth,
             .bottomLeftSixth, .bottomCenterSixth, .bottomRightSixth:
            true
        default:
            false
        }
    }

    public func unitRect(portrait: Bool, followOrientation: Bool = true) -> UnitRect {
        portrait && followOrientation && followsOrientation ? unitRect.transposed : unitRect
    }

    public var title: String {
        switch self {
        case .leftHalf: "Left Half"
        case .rightHalf: "Right Half"
        case .topHalf: "Top Half"
        case .bottomHalf: "Bottom Half"
        case .centerHalf: "Center Half"
        case .topLeft: "Top Left"
        case .topRight: "Top Right"
        case .bottomLeft: "Bottom Left"
        case .bottomRight: "Bottom Right"
        case .leftThird: "Left Third"
        case .centerThird: "Center Third"
        case .rightThird: "Right Third"
        case .leftTwoThirds: "Left Two Thirds"
        case .centerTwoThirds: "Center Two Thirds"
        case .rightTwoThirds: "Right Two Thirds"
        case .topLeftSixth: "Top Left Sixth"
        case .topCenterSixth: "Top Center Sixth"
        case .topRightSixth: "Top Right Sixth"
        case .bottomLeftSixth: "Bottom Left Sixth"
        case .bottomCenterSixth: "Bottom Center Sixth"
        case .bottomRightSixth: "Bottom Right Sixth"
        case .maximize: "Maximize"
        case .almostMaximize: "Almost Maximize"
        }
    }
}
