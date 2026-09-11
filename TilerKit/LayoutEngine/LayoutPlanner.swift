import CoreGraphics
import Foundation

/// A window as the planner sees it: value type, no Accessibility references.
public struct PlannerWindow: Equatable, Sendable {
    /// Opaque index into the caller's window list.
    public let id: Int
    public let bundleIdentifier: String
    public let title: String?
    public let frame: CGRect
    public let displayID: UInt32?
    /// 0 = frontmost.
    public let zOrder: Int

    public init(id: Int, bundleIdentifier: String, title: String?, frame: CGRect, displayID: UInt32?, zOrder: Int) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.title = title
        self.frame = frame
        self.displayID = displayID
        self.zOrder = zOrder
    }
}

public struct Placement: Equatable, Sendable {
    public let regionID: UUID
    /// The window to move, or nil when the app must be launched first.
    public let windowID: Int?
    public let assignment: WindowAssignment?
    public let frame: CGRect
    public let displayID: UInt32

    public var needsLaunch: Bool { windowID == nil }
}

public struct LayoutPlan: Equatable, Sendable {
    public let placements: [Placement]
    /// Apps assigned to regions that are not running and not set to launch.
    public let waitingFor: [WindowAssignment]
    /// True when a requested display was unavailable and the main display was used.
    public let usedFallbackDisplay: Bool
    public let regionsLeftEmpty: Int

    public var isEmpty: Bool { placements.isEmpty }
}

/// Decides which window goes into which region. Pure: no side effects.
///
/// 1. Regions with an app assignment take that app's best window (matching title,
///    preferring one already on the target display, then the frontmost).
/// 2. Unassigned regions take the remaining frontmost windows on their display, skipping
///    apps that are assigned elsewhere in the layout.
public enum LayoutPlanner {
    public static func plan(
        layout: Layout,
        graph: DisplayGraph,
        activeDisplay: DisplayDescriptor?,
        windows: [PlannerWindow],
        runningBundleIdentifiers: Set<String>,
        gap: Double = 0,
        margin: Double = 0
    ) -> LayoutPlan {
        var usedFallback = false
        func display(for region: LayoutRegion) -> DisplayDescriptor? {
            let target = region.display ?? layout.display
            if let resolved = graph.resolve(target, active: activeDisplay) {
                return resolved
            }
            usedFallback = true
            return activeDisplay ?? graph.main
        }

        var used = Set<Int>()
        var placements: [(order: Int, placement: Placement)] = []
        var waiting: [WindowAssignment] = []
        let assignedBundles = Set(layout.assignedApps.map(\.bundleIdentifier))
        let byFront = windows.sorted { $0.zOrder < $1.zOrder }

        for (order, region) in layout.regions.enumerated() {
            guard let assignment = region.assignment, let target = display(for: region) else { continue }
            let frame = WindowGeometry.frame(for: region.unitRect, in: target.visibleFrame, gap: gap, margin: margin)
            let candidates = byFront.filter {
                !used.contains($0.id)
                    && $0.bundleIdentifier == assignment.bundleIdentifier
                    && (assignment.titleMatch?.matches($0.title) ?? true)
            }
            let chosen = candidates.first { $0.displayID == target.id } ?? candidates.first
            if let chosen {
                used.insert(chosen.id)
                placements.append((order, Placement(regionID: region.id, windowID: chosen.id, assignment: assignment, frame: frame, displayID: target.id)))
            } else if !runningBundleIdentifiers.contains(assignment.bundleIdentifier), assignment.launchIfNeeded {
                placements.append((order, Placement(regionID: region.id, windowID: nil, assignment: assignment, frame: frame, displayID: target.id)))
            } else {
                waiting.append(assignment)
            }
        }

        var emptyRegions = 0
        for (order, region) in layout.regions.enumerated() where region.assignment == nil {
            guard let target = display(for: region) else { continue }
            let chosen = byFront.first {
                !used.contains($0.id) && !assignedBundles.contains($0.bundleIdentifier) && $0.displayID == target.id
            }
            guard let chosen else {
                emptyRegions += 1
                continue
            }
            used.insert(chosen.id)
            let frame = WindowGeometry.frame(for: region.unitRect, in: target.visibleFrame, gap: gap, margin: margin)
            placements.append((order, Placement(regionID: region.id, windowID: chosen.id, assignment: nil, frame: frame, displayID: target.id)))
        }

        return LayoutPlan(
            placements: placements.sorted { $0.order < $1.order }.map(\.placement),
            waitingFor: waiting,
            usedFallbackDisplay: usedFallback,
            regionsLeftEmpty: emptyRegions
        )
    }

    /// Builds regions from existing window frames (Capture Windows).
    public static func capture(
        windows: [(assignment: WindowAssignment, frame: CGRect)],
        on display: DisplayDescriptor,
        margin: Double = 0,
        grid: Double = 0.01
    ) -> [LayoutRegion] {
        windows.compactMap { item in
            let clipped = item.frame.intersection(display.visibleFrame)
            guard !clipped.isNull, clipped.width > 40, clipped.height > 40 else { return nil }
            let unit = WindowGeometry.unitRect(for: clipped, in: display.visibleFrame, margin: margin)
                .snapped(to: grid)
                .clamped(minimumSide: LayoutEditing.minimumSide)
            return LayoutRegion(name: item.assignment.appName, unitRect: unit, assignment: item.assignment)
        }
    }
}
