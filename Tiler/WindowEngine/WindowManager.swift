import AppKit
import TilerKit

/// What Tiler remembers about a window it placed.
struct PlacementRecord {
    let displayUUID: String
    let displayName: String
    /// Where the window ended up (canonical).
    let frame: CGRect
    /// `frame` relative to the display's visible frame — used to bring windows back after
    /// a display reconnects.
    let unitRect: UnitRect
    /// The zone it was placed into (before gaps), when it was placed into one.
    let zone: UnitRect?
    let region: SnapRegion?
    /// How many times the same half was pressed in a row (for ½ → ⅔ → ⅓ cycling).
    let repeatStep: Int
}

/// Extra information about a placement, kept for cycling and display moves.
struct PlacementContext {
    var zone: UnitRect?
    var region: SnapRegion?
    var repeatStep = 0
}

enum ApplyResult: Equatable {
    case applied(CGRect)
    /// The window has a fixed size; it was moved into the zone without resizing.
    case movedWithoutResize(CGRect)
    case refused(WindowIgnoreReason)
    case failed(AXError)
}

enum HistoryResult: Equatable {
    case moved, nothingToDo
    case failed(WindowRef, AXError)
}

/// The only component that writes window frames. Records undo history and placements.
///
/// Tiler observes window *creation* only — never moves or resizes — so its own writes
/// cannot feed back into it.
@MainActor
final class WindowManager {
    static let placementLimit = 200
    static let sizeTolerance: Double = 4

    let provider: AccessibilityWindowProvider
    private var history = WindowHistory<WindowRef>(limit: 40)
    private var placements: [WindowRef: PlacementRecord] = [:]
    private var placementOrder: [WindowRef] = []

    init(provider: AccessibilityWindowProvider) {
        self.provider = provider
    }

    var canUndo: Bool { history.canUndo }

    /// - Parameter explicit: the user asked for this window directly (shortcut, menu,
    ///   palette, Snap Mode), which also allows dialogs and panels.
    func classify(_ window: WindowRef, explicit: Bool = false) -> (WindowClassification, WindowSnapshot) {
        let snapshot = provider.snapshot(of: window)
        return (WindowClassifier.classify(snapshot, explicit: explicit), snapshot)
    }

    /// Places `window` at `frame` on `display`.
    ///
    /// - Fixed-size windows, and apps that clamp their size (character cells, aspect
    ///   ratios, minimums), are pinned to the screen edges their zone touches instead of
    ///   being left floating with gaps.
    /// - If the size doesn't stick the first time (common when moving between displays),
    ///   the frame is written once more.
    @discardableResult
    func apply(
        _ frame: CGRect,
        to window: WindowRef,
        on display: DisplayDescriptor,
        margin: Double = 0,
        recordHistory: Bool = true,
        explicit: Bool = false,
        context: PlacementContext = PlacementContext()
    ) -> ApplyResult {
        let (classification, snapshot) = classify(window, explicit: explicit)
        guard case let .manageable(resizable) = classification, let current = snapshot.frame else {
            if case let .ignored(reason) = classification { return .refused(reason) }
            return .refused(.noFrame)
        }
        let edgeTolerance = margin + 2
        let target = resizable
            ? frame
            : WindowGeometry.aligned(size: current.size, inZone: frame, within: display.visibleFrame, edgeTolerance: edgeTolerance)

        var outcome = WindowMover.setFrame(target, of: window, resizable: resizable)
        if WindowMover.retriesSize, resizable, case let .moved(first) = outcome, !sizeMatches(first, target) {
            let retry = WindowMover.setFrame(target, of: window, resizable: true)
            // If the retry fails, the first write still moved the window: keep its result
            // so history and placement records match what's on screen.
            if case .moved = retry { outcome = retry }
        }
        guard case var .moved(actual) = outcome else {
            if case let .failed(error) = outcome { return .failed(error) }
            return .failed(.failure)
        }
        if resizable, !sizeMatches(actual, target) {
            let aligned = WindowGeometry.aligned(size: actual.size, inZone: target, within: display.visibleFrame, edgeTolerance: edgeTolerance)
            if case let .moved(corrected) = WindowMover.setPosition(aligned.origin, of: window) {
                actual = corrected
            }
        }
        if recordHistory {
            if let last = placements[window]?.frame, !WindowGeometry.approximatelyEqual(current, last, tolerance: Self.sizeTolerance) {
                // The user moved it since Tiler placed it: Restore should return here.
                history.recapture(window, frame: current)
            }
            history.record(window, previousFrame: current)
        }
        remember(window, frame: actual, on: display, context: context)
        return resizable ? .applied(actual) : .movedWithoutResize(actual)
    }

    /// Moves a window and puts it back, leaving Undo, Restore and placements untouched.
    func moveTemporarily(_ window: WindowRef, to frame: CGRect, for duration: Duration) async -> Bool {
        let (classification, snapshot) = classify(window, explicit: true)
        guard case let .manageable(resizable) = classification, let original = snapshot.frame,
              case .moved = WindowMover.setFrame(frame, of: window, resizable: resizable)
        else { return false }
        try? await Task.sleep(for: duration)
        guard case .moved = WindowMover.setFrame(original, of: window, resizable: resizable) else { return false }
        return true
    }

    /// Returns the most recently moved window to its previous frame. A window that couldn't be
    /// moved keeps its history, so the user can try again.
    func undo() -> HistoryResult {
        while let entry = history.popUndo() {
            guard entry.key.frame != nil else { continue } // window closed
            if case let .failed(error) = WindowMover.setFrame(entry.frame, of: entry.key, resizable: entry.key.isResizable) {
                history.record(entry.key, previousFrame: entry.frame)
                return .failed(entry.key, error)
            }
            forgetPlacement(of: entry.key)
            return .moved
        }
        return .nothingToDo
    }

    /// Returns a window to the frame it had before Tiler first moved it (or where the user
    /// last put it by hand).
    func restore(_ window: WindowRef) -> HistoryResult {
        guard let original = history.originalFrame(for: window) else { return .nothingToDo }
        if case let .failed(error) = WindowMover.setFrame(original, of: window, resizable: window.isResizable) {
            return .failed(window, error)
        }
        history.forget(window)
        forgetPlacement(of: window)
        return .moved
    }

    /// Dragging a window out of the zone Tiler put it in brings back the size it had
    /// before (Rectangle calls this "unsnap restore"). Returns true when it resized.
    func restoreSizeForUnsnap(_ window: WindowRef, dragStart: CGRect, current: CGRect, cursor: CGPoint) -> Bool {
        guard let record = placements[window],
              WindowGeometry.approximatelyEqual(dragStart, record.frame, tolerance: Self.sizeTolerance),
              let original = history.originalFrame(for: window),
              !sizeMatches(original, current),
              window.isResizable
        else { return false }
        let frame = WindowGeometry.unsnapped(current: current, restoring: original.size, cursor: cursor)
        _ = WindowMover.setFrame(frame, of: window, resizable: true)
        forgetPlacement(of: window)
        return true
    }

    func placement(of window: WindowRef) -> PlacementRecord? {
        placements[window]
    }

    /// Windows Tiler placed on a display that is not connected right now.
    func parkedWindows(connected: Set<String>) -> [String: [(WindowRef, PlacementRecord)]] {
        Dictionary(grouping: placements.filter { !connected.contains($0.value.displayUUID) }.map { ($0.key, $0.value) }, by: \.1.displayUUID)
    }

    /// Moves windows remembered for `display` back onto it. Returns how many moved.
    func restoreParkedWindows(to display: DisplayDescriptor, gap: Double, margin: Double) -> Int {
        let records = placements.filter { $0.value.displayUUID == display.uuid }
        var restored = 0
        for (window, record) in records {
            guard window.frame != nil else {
                forgetPlacement(of: window)
                continue
            }
            let frame = record.zone.map { WindowGeometry.frame(for: $0, in: display.visibleFrame, gap: gap, margin: margin) }
                ?? WindowGeometry.frame(for: record.unitRect, in: display.visibleFrame)
            let context = PlacementContext(zone: record.zone, region: record.region, repeatStep: record.repeatStep)
            if case .applied = apply(frame, to: window, on: display, margin: margin, recordHistory: false, context: context) {
                restored += 1
            }
        }
        return restored
    }

    private func sizeMatches(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.width - b.width) <= Self.sizeTolerance && abs(a.height - b.height) <= Self.sizeTolerance
    }

    /// Also drops the window from the eviction order; a stale entry there would later
    /// evict a live placement of the same window.
    private func forgetPlacement(of window: WindowRef) {
        placements[window] = nil
        placementOrder.removeAll { $0 == window }
    }

    private func remember(_ window: WindowRef, frame: CGRect, on display: DisplayDescriptor, context: PlacementContext) {
        if placements[window] == nil {
            placementOrder.append(window)
            if placementOrder.count > Self.placementLimit {
                placements[placementOrder.removeFirst()] = nil
            }
        }
        placements[window] = PlacementRecord(
            displayUUID: display.uuid,
            displayName: display.name,
            frame: frame,
            unitRect: UnitRect.relative(frame, in: display.visibleFrame),
            zone: context.zone,
            region: context.region,
            repeatStep: context.repeatStep
        )
    }
}
