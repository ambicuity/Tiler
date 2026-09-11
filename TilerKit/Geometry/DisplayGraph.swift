import CoreGraphics

public enum Direction: String, Codable, CaseIterable, Sendable {
    case left, right, up, down

    public var title: String {
        switch self {
        case .left: "Left"
        case .right: "Right"
        case .up: "Top"
        case .down: "Bottom"
        }
    }
}

/// Where a layout, region or rule should be placed.
public enum DisplayTarget: Codable, Hashable, Sendable {
    /// The display that holds the focused window (falls back to main).
    case active
    /// The primary display.
    case main
    /// The first non-primary display in left-to-right order.
    case secondary
    /// A particular display, remembered by its persistent UUID.
    case specific(uuid: String, name: String)

    public var title: String {
        switch self {
        case .active: "Active Display"
        case .main: "Main Display"
        case .secondary: "Secondary Display"
        case let .specific(_, name): name
        }
    }
}

/// Spatial queries over the current display arrangement. Pure and cheap to rebuild.
public struct DisplayGraph: Equatable, Sendable {
    public let displays: [DisplayDescriptor]

    public init(displays: [DisplayDescriptor]) {
        self.displays = displays
    }

    public var isEmpty: Bool { displays.isEmpty }

    public var main: DisplayDescriptor? {
        displays.first(where: \.isMain) ?? displays.first
    }

    /// Left-to-right, then top-to-bottom. Defines "next" and "previous" display.
    public var ordered: [DisplayDescriptor] {
        displays.sorted {
            $0.frame.minX != $1.frame.minX ? $0.frame.minX < $1.frame.minX : $0.frame.minY < $1.frame.minY
        }
    }

    public func display(withID id: UInt32) -> DisplayDescriptor? {
        displays.first { $0.id == id }
    }

    public func display(withUUID uuid: String) -> DisplayDescriptor? {
        displays.first { $0.uuid == uuid }
    }

    /// The display under `point`, or the nearest one when the point is in a gap.
    public func display(containing point: CGPoint) -> DisplayDescriptor? {
        if let hit = displays.first(where: { $0.frame.contains(point) }) {
            return hit
        }
        return displays.min { distance(from: point, to: $0.frame) < distance(from: point, to: $1.frame) }
    }

    /// The display showing most of `frame`.
    public func display(for frame: CGRect) -> DisplayDescriptor? {
        let best = displays
            .map { ($0, area($0.frame.intersection(frame))) }
            .max { $0.1 < $1.1 }
        if let best, best.1 > 0 {
            return best.0
        }
        return display(containing: CGPoint(x: frame.midX, y: frame.midY))
    }

    public func next(after display: DisplayDescriptor, wrap: Bool) -> DisplayDescriptor? {
        step(from: display, by: 1, wrap: wrap)
    }

    public func previous(before display: DisplayDescriptor, wrap: Bool) -> DisplayDescriptor? {
        step(from: display, by: -1, wrap: wrap)
    }

    /// The closest display in a direction, preferring ones that overlap on the other axis.
    public func neighbor(of display: DisplayDescriptor, toward direction: Direction) -> DisplayDescriptor? {
        let origin = display.frame
        let candidates = displays.filter { other in
            guard other.id != display.id else { return false }
            switch direction {
            case .left: return other.frame.midX < origin.midX
            case .right: return other.frame.midX > origin.midX
            case .up: return other.frame.midY < origin.midY
            case .down: return other.frame.midY > origin.midY
            }
        }
        let overlapping = candidates.filter { other in
            switch direction {
            case .left, .right:
                return other.frame.minY < origin.maxY && other.frame.maxY > origin.minY
            case .up, .down:
                return other.frame.minX < origin.maxX && other.frame.maxX > origin.minX
            }
        }
        let pool = overlapping.isEmpty ? candidates : overlapping
        let center = CGPoint(x: origin.midX, y: origin.midY)
        return pool.min {
            distance(center, CGPoint(x: $0.frame.midX, y: $0.frame.midY))
                < distance(center, CGPoint(x: $1.frame.midX, y: $1.frame.midY))
        }
    }

    /// Resolves a target. Returns nil when a specific or secondary display is absent so
    /// callers can decide how to fall back (and tell the user).
    public func resolve(_ target: DisplayTarget, active: DisplayDescriptor?) -> DisplayDescriptor? {
        switch target {
        case .active:
            return active ?? main
        case .main:
            return main
        case .secondary:
            return ordered.first { !$0.isMain }
        case let .specific(uuid, _):
            return display(withUUID: uuid)
        }
    }

    // MARK: - Private

    private func step(from display: DisplayDescriptor, by offset: Int, wrap: Bool) -> DisplayDescriptor? {
        let list = ordered
        guard list.count > 1, let index = list.firstIndex(where: { $0.id == display.id }) else {
            return nil
        }
        let target = index + offset
        if list.indices.contains(target) {
            return list[target]
        }
        guard wrap else { return nil }
        return list[(target + list.count) % list.count]
    }

    private func area(_ rect: CGRect) -> Double {
        rect.isNull || rect.isEmpty ? 0 : rect.width * rect.height
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> Double {
        let dx = a.x - b.x, dy = a.y - b.y
        return (dx * dx + dy * dy).squareRoot()
    }

    private func distance(from point: CGPoint, to rect: CGRect) -> Double {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return (dx * dx + dy * dy).squareRoot()
    }
}
