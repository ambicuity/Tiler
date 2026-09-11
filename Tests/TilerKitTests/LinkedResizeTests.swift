import Foundation
import Testing
@testable import TilerKit

@Suite("Linked edge resizing")
struct LinkedResizeTests {
    private func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.0001 }

    @Test("moving a shared edge resizes the neighbour on the other side")
    func twoColumns() {
        let regions = LayoutPresets.twoColumns().regions
        let result = LayoutEditing.moveSharedEdge(regions, id: regions[0].id, edge: .right, to: 0.62, grid: 0.01)
        #expect(close(result[0].unitRect.x, 0) && close(result[0].unitRect.maxX, 0.62))
        #expect(close(result[1].unitRect.x, 0.62) && close(result[1].unitRect.maxX, 1))
    }

    @Test("works when dragged from the other region's side")
    func fromTheRight() {
        let regions = LayoutPresets.twoColumns().regions
        let result = LayoutEditing.moveSharedEdge(regions, id: regions[1].id, edge: .left, to: 0.3)
        #expect(close(result[0].unitRect.maxX, 0.3))
        #expect(close(result[1].unitRect.x, 0.3) && close(result[1].unitRect.maxX, 1))
    }

    @Test("three columns: an edge moves only the column that borders it")
    func threeColumns() {
        let regions = LayoutPresets.threeColumns().regions
        let result = LayoutEditing.moveSharedEdge(regions, id: regions[1].id, edge: .right, to: 0.8)
        #expect(result[0].unitRect == regions[0].unitRect)
        #expect(close(result[1].unitRect.maxX, 0.8))
        #expect(close(result[2].unitRect.x, 0.8) && close(result[2].unitRect.maxX, 1))
    }

    @Test("four grid: only regions that actually border the edge follow")
    func fourGrid() {
        let grid = LayoutPresets.fourGrid().regions // TL, TR, BL, BR
        let vertical = LayoutEditing.moveSharedEdge(grid, id: grid[0].id, edge: .right, to: 0.6)
        #expect(close(vertical[1].unitRect.x, 0.6), "top-right follows")
        #expect(vertical[2].unitRect == grid[2].unitRect && vertical[3].unitRect == grid[3].unitRect, "bottom row untouched")

        let horizontal = LayoutEditing.moveSharedEdge(grid, id: grid[0].id, edge: .bottom, to: 0.7)
        #expect(close(horizontal[0].unitRect.maxY, 0.7))
        #expect(close(horizontal[2].unitRect.y, 0.7) && close(horizontal[2].unitRect.maxY, 1), "bottom-left follows")
        #expect(horizontal[1].unitRect == grid[1].unitRect, "top-right untouched")
    }

    @Test("an edge on the canvas border has no neighbour and just moves")
    func borderEdge() {
        let regions = LayoutPresets.twoColumns().regions
        let result = LayoutEditing.moveSharedEdge(regions, id: regions[0].id, edge: .left, to: 0.1)
        #expect(close(result[0].unitRect.x, 0.1) && close(result[0].unitRect.maxX, 0.5))
        #expect(result[1].unitRect == regions[1].unitRect)
    }

    @Test("clamped so neither region collapses")
    func clamped() {
        let regions = LayoutPresets.twoColumns().regions
        let result = LayoutEditing.moveSharedEdge(regions, id: regions[0].id, edge: .right, to: 0.999)
        #expect(close(result[1].unitRect.width, LayoutEditing.minimumSide))
        #expect(close(result[0].unitRect.maxX, 1 - LayoutEditing.minimumSide))
        let other = LayoutEditing.moveSharedEdge(regions, id: regions[0].id, edge: .right, to: -1)
        #expect(close(other[0].unitRect.width, LayoutEditing.minimumSide))
    }

    @Test("does not mutate its input")
    func immutable() {
        let regions = LayoutPresets.twoColumns().regions
        _ = LayoutEditing.moveSharedEdge(regions, id: regions[0].id, edge: .right, to: 0.7)
        #expect(close(regions[0].unitRect.maxX, 0.5))
    }
}
