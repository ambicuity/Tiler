import AppKit
import TilerKit

/// Drag-to-snap: watches left-mouse drags system-wide and snaps windows released over a
/// zone.
///
/// Cost model: only mouse *button* events are monitored (never mouse-moved), so nothing
/// runs while the user isn't dragging. On the first drag event Tiler hit-tests the
/// window under the press point once; it then reads that window's frame only until the
/// drag is confirmed as a window move (or clearly isn't one — text selection, resizing).
/// After that, each drag event is pure geometry.
@MainActor
final class DragSnapController {
    /// Stop checking for a window move once the cursor has travelled this far (points)
    /// without the window following. Tiled windows resist being pulled free for a
    /// short distance, so this is distance-based rather than a small event count.
    static let confirmationDistance: Double = 320
    /// Backstop on AX frame reads per press.
    static let confirmationEventLimit = 120
    /// How long after a drag snap to check that nothing re-tiled the window.
    static let settleCheckDelay: Duration = .milliseconds(450)

    private struct Session {
        let window: WindowRef
        let startFrame: CGRect
        let startCursor: CGPoint
        var eventsWithoutMove = 0
        var isMove = false
        var candidate: SnapCandidate?
        var neighbours: [CGRect] = []
        var neighboursDisplayID: UInt32?
        var windowNumber: CGWindowID?
    }

    private enum Press {
        case idle, ignored
        case tracking(Session)
    }

    private let settings: SettingsStore
    private let displays: DisplayManager
    private let provider: AccessibilityWindowProvider
    private let resolver: WindowResolver
    private let windows: WindowManager
    private let runtime: RuntimeState
    private let preview: SnapPreviewWindow
    private let executor: CommandExecutor

    private var press: Press = .idle
    /// Where the button went down — resize grabs are judged here, not at the first
    /// (possibly already far away) drag sample.
    private var pressPoint: CGPoint?
    private var monitor: Any?
    private var previewTask: Task<Void, Never>?
    /// Pending post-drop checks, one per window; replaced or cancelled when that window
    /// is dragged again so a stale check can never undo a newer placement.
    private var verifyTasks: [WindowRef: Task<Void, Never>] = [:]

    init(
        settings: SettingsStore, displays: DisplayManager, provider: AccessibilityWindowProvider,
        resolver: WindowResolver, windows: WindowManager, runtime: RuntimeState,
        preview: SnapPreviewWindow, executor: CommandExecutor
    ) {
        self.settings = settings
        self.displays = displays
        self.provider = provider
        self.resolver = resolver
        self.windows = windows
        self.runtime = runtime
        self.preview = preview
        self.executor = executor
    }

    var isRunning: Bool { monitor != nil }

    func setEnabled(_ enabled: Bool) {
        enabled ? start() : stop()
    }

    private func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            let type = event.type
            MainActor.assumeIsolated { self?.handle(type) }
        }
        Log.snap.info("Drag-to-snap started")
    }

    private func stop() {
        guard monitor != nil else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        verifyTasks.values.forEach { $0.cancel() }
        verifyTasks = [:]
        cancel()
        Log.snap.info("Drag-to-snap stopped")
    }

    private func handle(_ type: NSEvent.EventType) {
        switch type {
        case .leftMouseDown:
            cancel()
            pressPoint = cursor
        case .leftMouseDragged:
            switch press {
            case .ignored: return
            case .idle: begin()
            case let .tracking(session): update(session)
            }
        case .leftMouseUp:
            finish()
        default:
            break
        }
    }

    private var cursor: CGPoint {
        displays.converter.canonicalPoint(fromCocoa: NSEvent.mouseLocation)
    }

    private func begin() {
        let grab = pressPoint ?? cursor
        guard let window = provider.window(at: grab),
              window.pid != provider.ownPID,
              WindowClassifier.classify(provider.snapshot(of: window)).isManageable,
              let frame = window.frame,
              !DragIntent.isEdgeGrab(grab, in: frame) // resizing, not moving
        else {
            press = .ignored
            return
        }
        let bundle = window.application?.bundleIdentifier
        guard !settings.behavior.isIgnored(bundle), !KnownApps.refusesDragSnap(bundle) else {
            press = .ignored
            return
        }
        press = .tracking(Session(window: window, startFrame: frame, startCursor: grab))
        verifyTasks[window]?.cancel()
        verifyTasks[window] = nil
    }

    /// The drag is now known to be a window move: remember the window-server id (for
    /// preview ordering) and bring back the pre-snap size if Tiler had snapped it.
    private func confirmMove(_ session: inout Session, frame: CGRect, cursor point: CGPoint) {
        session.isMove = true
        session.windowNumber = WindowList.windowID(pid: session.window.pid, frame: frame)
        if Edition.supportsRestoreOnUnsnap, settings.behavior.restoreSizeOnUnsnap {
            _ = windows.restoreSizeForUnsnap(session.window, dragStart: session.startFrame, current: frame, cursor: point)
        }
    }

    private func update(_ current: Session) {
        var session = current
        let point = cursor
        if !session.isMove {
            guard let frame = session.window.frame else {
                press = .ignored // the window disappeared
                return
            }
            if DragIntent.isResize(start: session.startFrame, current: frame) {
                press = .ignored
                return
            }
            if DragIntent.isMoving(start: session.startFrame, current: frame) {
                confirmMove(&session, frame: frame, cursor: point)
            } else {
                session.eventsWithoutMove += 1
                let travelled = hypot(point.x - session.startCursor.x, point.y - session.startCursor.y)
                let givesUp = travelled > Self.confirmationDistance || session.eventsWithoutMove > Self.confirmationEventLimit
                press = givesUp ? .ignored : .tracking(session)
                return
            }
        }

        runtime.diagnosticCursor = point
        let candidate = candidate(at: point, session: &session)
        if candidate != session.candidate {
            session.candidate = candidate
            runtime.diagnosticZone = candidate.map { "\($0.zone.title) → \($0.title)" }
            updatePreview(candidate, windowNumber: session.windowNumber)
        }
        press = .tracking(session)
    }

    private func candidate(at point: CGPoint, session: inout Session) -> SnapCandidate? {
        let behavior = settings.behavior
        guard let display = displays.graph.display(containing: point), !behavior.isDisplayExcluded(display.uuid) else { return nil }
        let base = SnapEngine(configuration: behavior.snap).candidate(
            at: point, in: display, gap: behavior.windowGap, margin: behavior.edgeMargin,
            prior: session.candidate?.region
        )
        guard let base, behavior.snap.smartSnapEnabled else { return base }
        if session.neighboursDisplayID != display.id {
            session.neighbours = resolver.neighbourFrames(
                excluding: session.window.pid, frame: session.window.frame ?? session.startFrame, on: display
            )
            session.neighboursDisplayID = display.id
        }
        return SmartSnapAdvisor.refine(
            base, visibleFrame: display.visibleFrame, neighbours: session.neighbours,
            gap: behavior.windowGap, margin: behavior.edgeMargin
        )
    }

    private func updatePreview(_ candidate: SnapCandidate?, windowNumber: CGWindowID?) {
        previewTask?.cancel()
        guard let candidate else {
            preview.hide()
            return
        }
        guard settings.behavior.showSnapPreview else { return }
        let appearance = settings.appearance
        let frame = displays.cocoaRect(candidate.frame)
        let detail = appearance.showSizeInPreview ? candidate.sizeDescription : nil
        let delay = preview.isVisible ? 0 : settings.behavior.previewDelay
        previewTask = Task { [weak self] in
            if delay > 0 {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
            }
            self?.preview.show(frame: frame, title: candidate.title, detail: detail, appearance: appearance, below: windowNumber)
        }
    }

    private func finish() {
        defer { cancel() }
        guard case var .tracking(session) = press else { return }
        if !session.isMove {
            // Fast drags: the window may only have moved after the last sample.
            guard let frame = session.window.frame, DragIntent.isMoving(start: session.startFrame, current: frame) else { return }
            let point = cursor
            confirmMove(&session, frame: frame, cursor: point)
            session.candidate = candidate(at: point, session: &session)
        }
        guard let candidate = session.candidate, let display = displays.graph.display(withID: candidate.displayID) else { return }
        let context = PlacementContext(zone: candidate.unitRect, region: candidate.isSmartSuggestion ? nil : candidate.region)
        let result = executor.place(session.window, at: candidate.frame, on: display, context: context)
        Log.snap.info("Snapped to \(candidate.region.rawValue, privacy: .public)")
        if case let .applied(actual) = result {
            verifyPlacement(of: session.window, expected: actual, on: display, context: context)
        }
    }

    /// macOS's own edge tiling (if the user left it on) can re-tile the window just after
    /// the drag ends. Check once, shortly after, and restore Tiler's frame if so.
    private func verifyPlacement(of window: WindowRef, expected: CGRect, on display: DisplayDescriptor, context: PlacementContext) {
        verifyTasks[window]?.cancel()
        verifyTasks[window] = Task { [weak self] in
            try? await Task.sleep(for: Self.settleCheckDelay)
            guard !Task.isCancelled, let self else { return }
            self.verifyTasks[window] = nil
            // Only when Tiler hasn't placed this window again since (keyboard, palette…)
            // and something else moved it away from Tiler's frame.
            guard let record = self.windows.placement(of: window),
                  WindowGeometry.approximatelyEqual(record.frame, expected, tolerance: 4),
                  let frame = window.frame,
                  !WindowGeometry.approximatelyEqual(frame, expected, tolerance: 4)
            else { return }
            Log.snap.info("Window was re-tiled by the system after the drag; restoring Tiler's placement")
            self.executor.place(window, at: expected, on: display, recordHistory: false, context: context)
        }
    }

    private func cancel() {
        previewTask?.cancel()
        previewTask = nil
        preview.hide()
        press = .idle
    }
}
