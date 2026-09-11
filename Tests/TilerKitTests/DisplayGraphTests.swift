import CoreGraphics
import Testing
@testable import TilerKit

@Suite("DisplayGraph")
struct DisplayGraphTests {
    let graph = Fixtures.threeDisplays

    @Test("orders displays left to right regardless of input order")
    func ordering() {
        #expect(graph.ordered.map(\.id) == [2, 1, 3])
    }

    @Test("finds the display under a point, including negative coordinates")
    func containingPoint() {
        #expect(graph.display(containing: CGPoint(x: -10, y: 500))?.id == 2)
        #expect(graph.display(containing: CGPoint(x: 2000, y: -500))?.id == 3)
        #expect(graph.display(containing: CGPoint(x: 100, y: 100))?.id == 1)
    }

    @Test("falls back to the nearest display for points in a gap")
    func nearest() {
        // Below the laptop, where no display exists.
        #expect(graph.display(containing: CGPoint(x: 700, y: 1500))?.id == 1)
    }

    @Test("picks the display showing most of a window")
    func windowDisplay() {
        let straddling = CGRect(x: -300, y: 100, width: 1000, height: 600)
        #expect(graph.display(for: straddling)?.id == 1)
        let mostlyLeft = CGRect(x: -900, y: 100, width: 1000, height: 600)
        #expect(graph.display(for: mostlyLeft)?.id == 2)
    }

    @Test("next and previous follow the ordering and wrap when asked")
    func nextPrevious() {
        let left = Fixtures.leftExternal, portrait = Fixtures.rightPortrait
        #expect(graph.next(after: left, wrap: false)?.id == 1)
        #expect(graph.next(after: portrait, wrap: false) == nil)
        #expect(graph.next(after: portrait, wrap: true)?.id == 2)
        #expect(graph.previous(before: left, wrap: true)?.id == 3)
    }

    @Test("single display has no next display")
    func single() {
        let single = DisplayGraph(displays: [Fixtures.laptop])
        #expect(single.next(after: Fixtures.laptop, wrap: true) == nil)
    }

    @Test("spatial neighbours")
    func neighbours() {
        #expect(graph.neighbor(of: Fixtures.laptop, toward: .left)?.id == 2)
        #expect(graph.neighbor(of: Fixtures.laptop, toward: .right)?.id == 3)
        #expect(graph.neighbor(of: Fixtures.leftExternal, toward: .left) == nil)
        let stacked = DisplayGraph(displays: [Fixtures.laptop, Fixtures.above])
        #expect(stacked.neighbor(of: Fixtures.laptop, toward: .up)?.id == 4)
        #expect(stacked.neighbor(of: Fixtures.above, toward: .down)?.id == 1)
    }

    @Test("resolves display targets")
    func targets() {
        #expect(graph.resolve(.main, active: nil)?.id == 1)
        #expect(graph.resolve(.active, active: Fixtures.rightPortrait)?.id == 3)
        #expect(graph.resolve(.secondary, active: nil)?.id == 2)
        #expect(graph.resolve(.specific(uuid: "PORTRAIT", name: "Portrait"), active: nil)?.id == 3)
        #expect(graph.resolve(.specific(uuid: "GONE", name: "Gone"), active: nil) == nil)
        #expect(DisplayGraph(displays: [Fixtures.laptop]).resolve(.secondary, active: nil) == nil)
    }

    @Test("portrait detection")
    func portrait() {
        #expect(Fixtures.rightPortrait.isPortrait)
        #expect(!Fixtures.laptop.isPortrait)
        #expect(Fixtures.laptop.pixelSize.width == 3024)
        #expect(Fixtures.leftExternal.pixelSize.width == 2560)
    }
}
