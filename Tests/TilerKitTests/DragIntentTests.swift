import CoreGraphics
import Testing
@testable import TilerKit

@Suite("DragIntent")
struct DragIntentTests {
    let frame = CGRect(x: 100, y: 100, width: 800, height: 600)

    @Test("title-bar and body grabs are not edge grabs", arguments: [
        CGPoint(x: 500, y: 114),
        CGPoint(x: 500, y: 400),
        CGPoint(x: 110, y: 120),
    ])
    func interior(point: CGPoint) {
        #expect(!DragIntent.isEdgeGrab(point, in: frame))
    }

    @Test("presses on or just outside the border are edge grabs", arguments: [
        CGPoint(x: 101, y: 400),
        CGPoint(x: 897, y: 400),
        CGPoint(x: 500, y: 699),
        CGPoint(x: 500, y: 702),
        CGPoint(x: 96, y: 96),
    ])
    func border(point: CGPoint) {
        #expect(DragIntent.isEdgeGrab(point, in: frame))
    }

    @Test("points far outside the window are not edge grabs")
    func outside() {
        #expect(!DragIntent.isEdgeGrab(CGPoint(x: 50, y: 50), in: frame))
    }

    @Test("resizes keep at least two edges fixed", arguments: [
        CGRect(x: 100, y: 100, width: 900, height: 600),  // right edge
        CGRect(x: 50, y: 100, width: 850, height: 600),   // left edge
        CGRect(x: 100, y: 100, width: 800, height: 700),  // bottom edge
        CGRect(x: 100, y: 100, width: 950, height: 750),  // bottom-right corner
        CGRect(x: 40, y: 60, width: 860, height: 640),    // top-left corner
    ])
    func resizes(current: CGRect) {
        #expect(DragIntent.isResize(start: frame, current: current))
        #expect(!DragIntent.isMoving(start: frame, current: current))
    }

    @Test("moves and un-tiling are moves, jitter is nothing")
    func moves() {
        #expect(DragIntent.isMoving(start: frame, current: frame.offsetBy(dx: 10, dy: 0)))
        #expect(!DragIntent.isResize(start: frame, current: frame.offsetBy(dx: 10, dy: 5)))
        // Un-tiling from a macOS tile: origin and size change together (measured on macOS 26).
        let tiled = CGRect(x: -1, y: 30, width: 840, height: 464)
        #expect(DragIntent.isMoving(start: tiled, current: CGRect(x: 219, y: 109, width: 836, height: 638)))
        #expect(!DragIntent.isMoving(start: frame, current: frame.offsetBy(dx: 1, dy: 1)))
    }
}
