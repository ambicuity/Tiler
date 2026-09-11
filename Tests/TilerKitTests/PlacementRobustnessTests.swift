import CoreGraphics
import Foundation
import Testing
@testable import TilerKit

@Suite("Edge-aligned placement")
struct AlignedPlacementTests {
    let container = CGRect(x: 0, y: 33, width: 1512, height: 879)
    let margin = 8.0

    private func zone(_ region: SnapRegion) -> CGRect {
        WindowGeometry.frame(for: region.unitRect, in: container, gap: 8, margin: margin)
    }

    @Test("a clamped window in the left half stays flush left, vertically centered")
    func leftHalf() {
        let target = zone(.leftHalf)
        let placed = WindowGeometry.aligned(size: CGSize(width: 700, height: 860), inZone: target, within: container, edgeTolerance: margin + 2)
        #expect(placed.minX == target.minX)
        #expect(abs(placed.midY - target.midY) <= 1)
    }

    @Test("right half pins to the right edge; top-right quarter pins to the top and right")
    func rightSide() {
        let right = zone(.rightHalf)
        let placedRight = WindowGeometry.aligned(size: CGSize(width: 700, height: 500), inZone: right, within: container, edgeTolerance: margin + 2)
        #expect(placedRight.maxX == right.maxX)
        let corner = zone(.topRight)
        let placedCorner = WindowGeometry.aligned(size: CGSize(width: 700, height: 400), inZone: corner, within: container, edgeTolerance: margin + 2)
        #expect(placedCorner.maxX == corner.maxX)
        #expect(placedCorner.minY == corner.minY)
    }

    @Test("zones touching both or neither edge center the window")
    func centered() {
        for region in [SnapRegion.maximize, .centerThird] {
            let target = zone(region)
            let placed = WindowGeometry.aligned(size: CGSize(width: 400, height: 300), inZone: target, within: container, edgeTolerance: margin + 2)
            #expect(abs(placed.midX - target.midX) <= 1, "\(region)")
        }
    }

    @Test("a window larger than its zone is kept on the display")
    func oversized() {
        let placed = WindowGeometry.aligned(size: CGSize(width: 1000, height: 600), inZone: zone(.rightThird), within: container, edgeTolerance: margin + 2)
        #expect(container.contains(placed))
    }
}

@Suite("Unsnap restore")
struct UnsnapTests {
    @Test("keeps the cursor inside the restored window")
    func cursorInside() {
        let snapped = CGRect(x: 8, y: 38, width: 828, height: 913)
        let restored = WindowGeometry.unsnapped(current: snapped, restoring: CGSize(width: 600, height: 400), cursor: CGPoint(x: 700, y: 52))
        #expect(restored.size == CGSize(width: 600, height: 400))
        #expect(restored.contains(CGPoint(x: 700, y: 52)))
        #expect(restored.maxX == snapped.maxX, "right edge kept when that keeps the cursor inside")
    }

    @Test("centers on the cursor when neither edge works")
    func centersOnCursor() {
        let snapped = CGRect(x: 0, y: 30, width: 1680, height: 929)
        let restored = WindowGeometry.unsnapped(current: snapped, restoring: CGSize(width: 400, height: 300), cursor: CGPoint(x: 840, y: 44))
        #expect(abs(restored.midX - 840) <= 1)
    }
}

@Suite("Repeat cycling")
struct RepeatCycleTests {
    @Test("halves cycle ½ → ⅔ → ⅓ → ½ on the same side")
    func cycle() throws {
        let widths = try (0..<4).map { try #require(RepeatCycle.unitRect(for: .leftHalf, step: $0)).width }
        #expect(widths.map { ($0 * 1000).rounded() } == [500, 667, 333, 500])
        let right = try #require(RepeatCycle.unitRect(for: .rightHalf, step: 1))
        #expect(abs(right.maxX - 1) < 0.0001)
        let bottom = try #require(RepeatCycle.unitRect(for: .bottomHalf, step: 2))
        #expect(abs(bottom.maxY - 1) < 0.0001)
        #expect(abs(bottom.height - 1.0 / 3.0) < 0.0001)
    }

    @Test("only halves cycle")
    func support() {
        #expect(RepeatCycle.supports(.topHalf))
        #expect(!RepeatCycle.supports(.maximize))
        #expect(RepeatCycle.unitRect(for: .topLeft, step: 1) == nil)
    }
}

@Suite("Restore re-capture")
struct RestoreRecaptureTests {
    @Test("a user move after placement becomes the restore frame")
    func recapture() {
        var history = WindowHistory<String>()
        history.record("w", previousFrame: CGRect(x: 1, y: 1, width: 10, height: 10))
        history.recapture("w", frame: CGRect(x: 50, y: 50, width: 300, height: 200))
        #expect(history.originalFrame(for: "w") == CGRect(x: 50, y: 50, width: 300, height: 200))
        #expect(history.canUndo, "undo steps are kept")
    }

    @Test("recapture respects the bound")
    func bounded() {
        var history = WindowHistory<Int>(limit: 2)
        for key in 0..<5 { history.recapture(key, frame: .zero) }
        #expect(history.originalFrame(for: 0) == nil)
        #expect(history.originalFrame(for: 4) != nil)
    }
}

@Suite("Explicit commands")
struct ExplicitClassificationTests {
    @Test("shortcuts may move dialogs, panels and unknown subroles; automation may not", arguments: [
        "AXDialog", "AXSystemDialog", "AXFloatingWindow", "AXUnknown",
    ])
    func explicitAllows(subrole: String) {
        let window = WindowSnapshot(subrole: subrole)
        #expect(WindowClassifier.classify(window, explicit: true).isManageable)
        #expect(!WindowClassifier.classify(window).isManageable)
    }

    @Test("sheets, minimized and full-screen windows are refused even when explicit")
    func stillRefused() {
        #expect(!WindowClassifier.classify(WindowSnapshot(role: "AXSheet"), explicit: true).isManageable)
        #expect(!WindowClassifier.classify(WindowSnapshot(isMinimized: true), explicit: true).isManageable)
        #expect(!WindowClassifier.classify(WindowSnapshot(isFullscreen: true), explicit: true).isManageable)
    }
}

@Suite("Ignored apps")
struct IgnoredAppsTests {
    @Test("ignoring and un-ignoring returns copies")
    func toggling() {
        let base = BehaviorSettings()
        let ignored = base.settingApp("com.example.vm", ignored: true)
        #expect(ignored.isIgnored("com.example.vm"))
        #expect(!base.isIgnored("com.example.vm"))
        #expect(!ignored.settingApp("com.example.vm", ignored: false).isIgnored("com.example.vm"))
        #expect(!ignored.isIgnored(nil))
    }

    @Test("older settings files get the new defaults")
    func decodingDefaults() throws {
        let behavior = try JSONDecoder().decode(BehaviorSettings.self, from: Data(#"{"windowGap": 4}"#.utf8))
        #expect(behavior.ignoredBundleIDs.isEmpty)
        #expect(behavior.restoreSizeOnUnsnap)
        #expect(behavior.cycleSizesOnRepeat)
        #expect(behavior.windowGap == 4)
    }
}
