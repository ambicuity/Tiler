import CoreGraphics
import Testing
@testable import TilerKit

@Suite("UnitRect")
struct UnitRectTests {
    @Test("clamps into the unit square with a minimum side")
    func clamping() {
        let clamped = UnitRect(x: 0.9, y: -0.2, width: 0.5, height: 0.01).clamped(minimumSide: 0.05)
        #expect(clamped.isApproximatelyEqual(to: UnitRect(x: 0.5, y: 0, width: 0.5, height: 0.05)))
        #expect(clamped.isWithinUnitSquare)
    }

    @Test("snaps edges, not sizes, to a grid")
    func snapping() {
        let snapped = UnitRect(x: 0.32, y: 0.01, width: 0.36, height: 0.98).snapped(to: 0.05)
        #expect(snapped.isApproximatelyEqual(to: UnitRect(x: 0.3, y: 0, width: 0.4, height: 1)))
    }

    @Test("relative frame round-trips with WindowGeometry")
    func relativeRoundTrip() {
        let container = CGRect(x: -2560, y: 25, width: 2560, height: 1415)
        let unit = UnitRect(x: 0.25, y: 0.1, width: 0.5, height: 0.8)
        let frame = WindowGeometry.frame(for: unit, in: container)
        #expect(UnitRect.relative(frame, in: container).isApproximatelyEqual(to: unit, tolerance: 0.001))
    }

    @Test("transposing swaps axes")
    func transpose() {
        #expect(SnapRegion.leftThird.unitRect.transposed.isApproximatelyEqual(to: UnitRect(x: 0, y: 0, width: 1, height: 1.0 / 3.0)))
    }

    @Test("describes percentages")
    func percent() {
        #expect(UnitRect(x: 0, y: 0, width: 0.6, height: 1).percentDescription == "Left 60%")
        #expect(UnitRect(x: 0.4, y: 0, width: 0.6, height: 1).percentDescription == "Right 60%")
        #expect(UnitRect(x: 0, y: 0.5, width: 1, height: 0.5).percentDescription == "Bottom 50%")
    }
}

@Suite("WindowGeometry")
struct WindowGeometryTests {
    let visible = Fixtures.laptop.visibleFrame

    @Test("left half fills the left half of the visible frame")
    func leftHalf() {
        let frame = WindowGeometry.frame(for: SnapRegion.leftHalf.unitRect, in: visible)
        #expect(frame == CGRect(x: 0, y: 33, width: 756, height: 879))
    }

    @Test("gap is split between neighbours and margin applies at the display edge")
    func gapAndMargin() {
        let left = WindowGeometry.frame(for: SnapRegion.leftHalf.unitRect, in: visible, gap: 10, margin: 12)
        let right = WindowGeometry.frame(for: SnapRegion.rightHalf.unitRect, in: visible, gap: 10, margin: 12)
        #expect(left.minX == 12)
        #expect(left.minY == 45)
        #expect(right.maxX == visible.maxX - 12)
        #expect(right.minX - left.maxX == 10)
        #expect(left.height == visible.height - 24)
    }

    @Test("thirds tile without overlaps or holes")
    func thirdsAreFlush() {
        let frames = [SnapRegion.leftThird, .centerThird, .rightThird].map {
            WindowGeometry.frame(for: $0.unitRect, in: visible)
        }
        #expect(frames[0].maxX == frames[1].minX)
        #expect(frames[1].maxX == frames[2].minX)
        #expect(frames[2].maxX == visible.maxX)
    }

    @Test("works with negative display coordinates")
    func negativeCoordinates() {
        let display = Fixtures.leftExternal
        let frame = WindowGeometry.frame(for: SnapRegion.bottomRight.unitRect, in: display.visibleFrame)
        #expect(frame.maxX == 0)
        #expect(frame.minX == -1280)
        #expect(frame.maxY == display.visibleFrame.maxY)
    }

    @Test("margin never collapses a tiny container")
    func hugeMargin() {
        let frame = WindowGeometry.frame(for: .full, in: CGRect(x: 0, y: 0, width: 100, height: 100), margin: 500)
        #expect(frame.width > 0 && frame.height > 0)
    }

    @Test("clamping keeps a window inside its display")
    func clamp() {
        let clamped = WindowGeometry.clamped(CGRect(x: 1400, y: 900, width: 400, height: 300), to: visible)
        #expect(visible.contains(clamped))
        #expect(clamped.size == CGSize(width: 400, height: 300))
    }

    @Test("resizing grows around the center and respects bounds")
    func resize() {
        let start = CGRect(x: 500, y: 300, width: 400, height: 300)
        let larger = WindowGeometry.resized(start, by: 30, in: visible)
        #expect(larger.width == 460 && larger.height == 360)
        #expect(abs(larger.midX - start.midX) <= 1)
        let smaller = WindowGeometry.resized(CGRect(x: 0, y: 40, width: 250, height: 170), by: -30, in: visible)
        #expect(smaller.width == WindowGeometry.minimumWindowSize.width)
        let huge = WindowGeometry.resized(visible, by: 100, in: visible)
        #expect(huge == visible)
    }

    @Test("moving to an edge keeps size")
    func moveToEdge() {
        let frame = CGRect(x: 300, y: 300, width: 400, height: 300)
        #expect(WindowGeometry.moved(frame, toEdge: .right, of: visible).maxX == visible.maxX)
        #expect(WindowGeometry.moved(frame, toEdge: .up, of: visible).minY == visible.minY)
        #expect(WindowGeometry.moved(frame, toEdge: .left, of: visible).size == frame.size)
    }

    @Test("translating between displays preserves relative placement")
    func translate() {
        let source = Fixtures.laptop.visibleFrame
        let destination = Fixtures.leftExternal.visibleFrame
        let frame = WindowGeometry.frame(for: SnapRegion.rightHalf.unitRect, in: source)
        let moved = WindowGeometry.translated(frame, from: source, to: destination)
        #expect(UnitRect.relative(moved, in: destination).isApproximatelyEqual(to: SnapRegion.rightHalf.unitRect, tolerance: 0.002))
    }

    @Test("non-resizable windows are centered in the target zone")
    func fitting() {
        let target = WindowGeometry.frame(for: SnapRegion.leftHalf.unitRect, in: visible)
        let fitted = WindowGeometry.fitting(size: CGSize(width: 500, height: 400), into: target, within: visible)
        #expect(abs(fitted.midX - target.midX) <= 1)
        #expect(fitted.size == CGSize(width: 500, height: 400))
    }
}

@Suite("CoordinateConverter")
struct CoordinateConverterTests {
    let converter = CoordinateConverter(primaryDisplayHeight: 982)

    @Test("converts the primary display's menu bar area")
    func primary() {
        let cocoa = CGRect(x: 0, y: 949, width: 1512, height: 33)
        #expect(converter.canonicalRect(fromCocoa: cocoa) == CGRect(x: 0, y: 0, width: 1512, height: 33))
    }

    @Test("round-trips displays above and below the primary")
    func stacked() {
        // A display above the primary: Cocoa y starts at the primary's top.
        let aboveCocoa = CGRect(x: 0, y: 982, width: 1920, height: 1080)
        let canonical = converter.canonicalRect(fromCocoa: aboveCocoa)
        #expect(canonical == Fixtures.above.frame)
        #expect(converter.cocoaRect(fromCanonical: canonical) == aboveCocoa)

        // A display below the primary has negative Cocoa y.
        let belowCocoa = CGRect(x: 200, y: -1080, width: 1920, height: 1080)
        let belowCanonical = converter.canonicalRect(fromCocoa: belowCocoa)
        #expect(belowCanonical.minY == 982)
        #expect(converter.cocoaRect(fromCanonical: belowCanonical) == belowCocoa)
    }

    @Test("converts points, including negative x")
    func points() {
        let cocoa = CGPoint(x: -100, y: 10)
        let canonical = converter.canonicalPoint(fromCocoa: cocoa)
        #expect(canonical == CGPoint(x: -100, y: 972))
        #expect(converter.cocoaPoint(fromCanonical: canonical) == cocoa)
    }
}
