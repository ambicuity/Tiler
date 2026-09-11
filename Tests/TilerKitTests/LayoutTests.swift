import CoreGraphics
import Foundation
import Testing
@testable import TilerKit

@Suite("LayoutEditing")
struct LayoutEditingTests {
    let base = LayoutPresets.twoColumns().regions

    @Test("split divides a region without overlap")
    func split() {
        let result = LayoutEditing.split(base, id: base[1].id, axis: .horizontal)
        #expect(result.count == 3)
        #expect(result[1].unitRect.isApproximatelyEqual(to: UnitRect(x: 0.5, y: 0, width: 0.5, height: 0.5)))
        #expect(result[2].unitRect.isApproximatelyEqual(to: UnitRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)))
        #expect(base.count == 2, "input must not be mutated")
    }

    @Test("split refuses to create slivers")
    func splitTooSmall() {
        let tiny = [LayoutRegion(name: "Tiny", unitRect: UnitRect(x: 0, y: 0, width: 0.06, height: 1))]
        #expect(LayoutEditing.split(tiny, id: tiny[0].id, axis: .vertical) == tiny)
    }

    @Test("merge joins adjacent regions that form a rectangle")
    func merge() throws {
        let merged = try #require(LayoutEditing.merge(base, base[0].id, base[1].id))
        #expect(merged.count == 1)
        #expect(merged[0].unitRect.isApproximatelyEqual(to: .full))
    }

    @Test("merge rejects regions that do not form a rectangle")
    func mergeRejected() {
        let grid = LayoutPresets.fourGrid().regions
        #expect(LayoutEditing.merge(grid, grid[0].id, grid[3].id) == nil)
        #expect(LayoutEditing.canMerge(grid[0], grid[1]))
        #expect(LayoutEditing.canMerge(grid[0], grid[2]))
        #expect(LayoutEditing.mergeCandidates(grid, for: grid[0].id).count == 2)
    }

    @Test("delete removes only the region")
    func delete() {
        #expect(LayoutEditing.delete(base, id: base[0].id).map(\.id) == [base[1].id])
    }

    @Test("add fills the largest free area")
    func add() {
        let one = [LayoutRegion(name: "Left", unitRect: UnitRect(x: 0, y: 0, width: 0.5, height: 1))]
        let result = LayoutEditing.add(one)
        #expect(result.count == 2)
        #expect(result[1].unitRect.isApproximatelyEqual(to: UnitRect(x: 0.5, y: 0, width: 0.5, height: 1)))
    }

    @Test("moving an edge clamps and keeps a minimum size")
    func moveEdge() {
        let moved = LayoutEditing.moveEdge(base, id: base[0].id, edge: .right, to: 0.62, grid: 0.01)
        #expect(abs(moved[0].unitRect.width - 0.62) < 0.0001)
        let collapsed = LayoutEditing.moveEdge(base, id: base[0].id, edge: .right, to: -1)
        #expect(collapsed[0].unitRect.width >= LayoutEditing.minimumSide - 0.0001)
    }

    @Test("move keeps the region inside the unit square")
    func move() {
        let moved = LayoutEditing.move(base, id: base[1].id, by: (dx: 0.4, dy: 0.2))
        #expect(moved[1].unitRect.isWithinUnitSquare)
        #expect(abs(moved[1].unitRect.width - 0.5) < 0.0001)
    }

    @Test("reorder moves regions")
    func reorder() {
        let grid = LayoutPresets.fourGrid().regions
        let result = LayoutEditing.reorder(grid, from: IndexSet(integer: 3), to: 0)
        #expect(result.first?.id == grid[3].id)
        #expect(result.count == 4)
    }

    @Test("every preset and Snap Mode set has valid, non-overlapping regions")
    func presetsValid() {
        #expect(!LayoutPresets.snapModeSets().isEmpty)
        for layout in LayoutPresets.makeDefaults() + LayoutPresets.snapModeSets() {
            for region in layout.regions {
                #expect(region.unitRect.isWithinUnitSquare, "\(layout.name) / \(region.name)")
            }
            for (i, a) in layout.regions.enumerated() {
                for b in layout.regions.dropFirst(i + 1) {
                    #expect(a.unitRect.intersectionArea(with: b.unitRect) < 0.0001, "\(layout.name) overlaps")
                }
            }
        }
    }
}

@Suite("LayoutPlanner")
struct LayoutPlannerTests {
    let graph = DisplayGraph(displays: [Fixtures.laptop, Fixtures.leftExternal])

    private func window(_ id: Int, _ bundle: String, title: String? = nil, display: UInt32 = 1, z: Int) -> PlannerWindow {
        PlannerWindow(id: id, bundleIdentifier: bundle, title: title, frame: CGRect(x: 100, y: 100, width: 500, height: 400), displayID: display, zOrder: z)
    }

    @Test("assigned regions take their app's frontmost window")
    func assigned() {
        let layout = LayoutPresets.developer()
        let windows = [
            window(0, "com.apple.Safari", z: 0),
            window(1, "com.apple.dt.Xcode", z: 1),
            window(2, "com.apple.Terminal", z: 2),
            window(3, "com.apple.Terminal", z: 3),
        ]
        let plan = LayoutPlanner.plan(layout: layout, graph: graph, activeDisplay: Fixtures.laptop, windows: windows, runningBundleIdentifiers: ["com.apple.Safari", "com.apple.dt.Xcode", "com.apple.Terminal"])
        #expect(plan.placements.map(\.windowID) == [1, 2, 0])
        #expect(plan.placements[0].frame == WindowGeometry.frame(for: layout.regions[0].unitRect, in: Fixtures.laptop.visibleFrame))
        #expect(plan.waitingFor.isEmpty)
    }

    @Test("title matching selects the right window")
    func titleMatch() {
        var layout = LayoutPresets.twoColumns()
        layout.regions[0].assignment = WindowAssignment(bundleIdentifier: "com.apple.Safari", appName: "Safari", titleMatch: TitleMatch(mode: .contains, pattern: "docs"))
        let windows = [window(0, "com.apple.Safari", title: "News", z: 0), window(1, "com.apple.Safari", title: "Swift Docs", z: 1)]
        let plan = LayoutPlanner.plan(layout: layout, graph: graph, activeDisplay: Fixtures.laptop, windows: windows, runningBundleIdentifiers: ["com.apple.Safari"])
        #expect(plan.placements.first?.windowID == 1)
    }

    @Test("unassigned regions take remaining frontmost windows on the target display")
    func unassigned() {
        let layout = LayoutPresets.twoColumns()
        let windows = [
            window(0, "a", display: 2, z: 0),
            window(1, "b", z: 1),
            window(2, "c", z: 2),
            window(3, "d", z: 3),
        ]
        let plan = LayoutPlanner.plan(layout: layout, graph: graph, activeDisplay: Fixtures.laptop, windows: windows, runningBundleIdentifiers: [])
        #expect(plan.placements.map(\.windowID) == [1, 2])
    }

    @Test("apps that are not running launch only when requested")
    func launching() {
        var layout = LayoutPresets.developer()
        layout.regions[0].assignment?.launchIfNeeded = true
        let plan = LayoutPlanner.plan(layout: layout, graph: graph, activeDisplay: Fixtures.laptop, windows: [], runningBundleIdentifiers: [])
        #expect(plan.placements.count == 1)
        #expect(plan.placements[0].needsLaunch)
        #expect(plan.waitingFor.map(\.appName) == ["Terminal", "Safari"])
    }

    @Test("region display overrides and fallback when a display is missing")
    func displays() {
        var layout = LayoutPresets.twoColumns()
        layout.regions[1].display = .secondary
        let windows = [window(0, "a", z: 0), window(1, "b", display: 2, z: 1)]
        let plan = LayoutPlanner.plan(layout: layout, graph: graph, activeDisplay: Fixtures.laptop, windows: windows, runningBundleIdentifiers: [])
        #expect(plan.placements[1].displayID == 2)
        #expect(!plan.usedFallbackDisplay)

        layout.display = .specific(uuid: "MISSING", name: "Gone")
        let fallback = LayoutPlanner.plan(layout: layout, graph: DisplayGraph(displays: [Fixtures.laptop]), activeDisplay: Fixtures.laptop, windows: windows, runningBundleIdentifiers: [])
        #expect(fallback.usedFallbackDisplay)
    }

    @Test("capture turns window frames into regions")
    func capture() {
        let visible = Fixtures.laptop.visibleFrame
        let frame = WindowGeometry.frame(for: SnapRegion.leftHalf.unitRect, in: visible)
        let regions = LayoutPlanner.capture(windows: [(WindowAssignment(bundleIdentifier: "x", appName: "X"), frame)], on: Fixtures.laptop)
        #expect(regions.count == 1)
        #expect(regions[0].unitRect.isApproximatelyEqual(to: SnapRegion.leftHalf.unitRect, tolerance: 0.01))
        #expect(regions[0].assignment?.appName == "X")
    }
}
