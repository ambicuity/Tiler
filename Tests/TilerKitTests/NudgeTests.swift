import Foundation
import Testing
@testable import TilerKit

@Suite("Keyboard editing (nudge)")
struct NudgeTests {
    private func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.0001 }

    @Test("arrow keys move the region, keeping its size")
    func move() {
        let regions = LayoutPresets.threeColumns().regions
        let right = LayoutEditing.nudge(regions, id: regions[0].id, toward: .right, by: 0.01, resize: false)
        #expect(close(right[0].unitRect.x, 0.01) && close(right[0].unitRect.width, 0.33))
        #expect(right[1].unitRect == regions[1].unitRect, "moving doesn't push neighbours")

        let grid = LayoutPresets.fourGrid().regions
        let down = LayoutEditing.nudge(grid, id: grid[0].id, toward: .down, by: 0.1, resize: false)
        #expect(close(down[0].unitRect.y, 0.1) && close(down[0].unitRect.height, 0.5))
    }

    @Test("moving stops at the canvas edge")
    func clampedMove() {
        let regions = LayoutPresets.twoColumns().regions
        let result = LayoutEditing.nudge(regions, id: regions[0].id, toward: .left, by: 0.1, resize: false)
        #expect(close(result[0].unitRect.x, 0))
        #expect(close(result[0].unitRect.width, 0.5))
    }

    @Test("option-arrows resize by moving the right or bottom edge; the neighbour follows")
    func resize() {
        let regions = LayoutPresets.twoColumns().regions
        let wider = LayoutEditing.nudge(regions, id: regions[0].id, toward: .right, by: 0.01, resize: true)
        #expect(close(wider[0].unitRect.maxX, 0.51) && close(wider[1].unitRect.x, 0.51))
        let narrower = LayoutEditing.nudge(regions, id: regions[0].id, toward: .left, by: 0.01, resize: true)
        #expect(close(narrower[0].unitRect.maxX, 0.49) && close(narrower[1].unitRect.x, 0.49))

        let grid = LayoutPresets.fourGrid().regions
        let taller = LayoutEditing.nudge(grid, id: grid[0].id, toward: .down, by: 0.1, resize: true)
        #expect(close(taller[0].unitRect.maxY, 0.6) && close(taller[2].unitRect.y, 0.6))
        let shorter = LayoutEditing.nudge(grid, id: grid[0].id, toward: .up, by: 0.1, resize: true)
        #expect(close(shorter[0].unitRect.maxY, 0.4) && close(shorter[2].unitRect.y, 0.4))
    }

    @Test("unknown regions and the input are left alone")
    func safety() {
        let regions = LayoutPresets.twoColumns().regions
        #expect(LayoutEditing.nudge(regions, id: UUID(), toward: .right, by: 0.1, resize: false) == regions)
        _ = LayoutEditing.nudge(regions, id: regions[0].id, toward: .right, by: 0.1, resize: true)
        #expect(close(regions[0].unitRect.maxX, 0.5))
    }
}
