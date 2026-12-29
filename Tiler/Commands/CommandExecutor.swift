import AppKit
import TilerKit

/// Executes every `TilerCommand`. Shortcuts, the menu bar, the command palette, Snap
/// Mode, drag-to-snap and settings buttons all come through here, so behavior is never
/// duplicated.
@MainActor
final class CommandExecutor {
    struct UIHooks {
        var openSettings: (SettingsPane?) -> Void = { _ in }
        var openMenu: () -> Void = {}
        var showSnapMode: (WindowRef?) -> Void = { _ in }
        var showPalette: (WindowRef?) -> Void = { _ in }
    }

    static let resizeStep: Double = 30

    var ui = UIHooks()

    private let settings: SettingsStore
    private let runtime: RuntimeState
    private let notices: NoticeCenter
    private let accessibility: AccessibilityManager
    private let displays: DisplayManager
    private let windows: WindowManager
    private let provider: AccessibilityWindowProvider
    private let layoutRunner: LayoutRunner

    init(
        settings: SettingsStore, runtime: RuntimeState, notices: NoticeCenter,
        accessibility: AccessibilityManager, displays: DisplayManager, windows: WindowManager,
        provider: AccessibilityWindowProvider, layoutRunner: LayoutRunner
    ) {
        self.settings = settings
        self.runtime = runtime
        self.notices = notices
        self.accessibility = accessibility
        self.displays = displays
        self.windows = windows
        self.provider = provider
        self.layoutRunner = layoutRunner
    }

    private var snapEngine: SnapEngine { SnapEngine(configuration: settings.behavior.snap) }

    // MARK: - Entry point

    func perform(_ command: TilerCommand, target: WindowRef? = nil) {
        runtime.lastCommand = command
        Log.app.debug("Command \(command.id, privacy: .public)")
        switch command {
        case .togglePause:
            runtime.togglePause()
            notices.toast(runtime.isPaused ? "Tiler paused" : "Tiler resumed", symbol: runtime.isPaused ? "pause.circle" : "play.circle")
        case .openMenu:
            ui.openMenu()
        case .openSettings:
            ui.openSettings(nil)
        case .commandPalette:
            ui.showPalette(target ?? resolveTarget())
        case .snapMode:
            guard ensureReady() else { return }
            ui.showSnapMode(target ?? resolveTarget())
        case let .applyLayout(id):
            guard ensureReady() else { return }
            applyLayout(id)
        case .nextLayout:
            guard ensureReady() else { return }
            cycleLayout(by: 1)
        case .previousLayout:
            guard ensureReady() else { return }
            cycleLayout(by: -1)
        case .undo:
            guard ensureReady() else { return }
            switch windows.undo() {
            case .moved: break
            case .nothingToDo: notices.toast("Nothing to undo", symbol: "arrow.uturn.backward")
            case let .failed(window, error): report(.failed(error), for: window)
            }
        case .snap, .center, .makeLarger, .makeSmaller, .moveToEdge, .moveToDisplay, .restore:
            guard ensureReady() else { return }
            guard let window = target ?? resolveTarget() else {
                notices.toast(WindowIgnoreReason.notAWindow.message, symbol: "macwindow")
                return
            }
            performWindowCommand(command, on: window)
        }
    }

    /// Places a window and reports problems. Used by drag-to-snap, Snap Mode and rules.
    @discardableResult
    func place(
        _ window: WindowRef,
        at frame: CGRect,
        on display: DisplayDescriptor,
        recordHistory: Bool = true,
        explicit: Bool = false,
        context: PlacementContext = PlacementContext()
    ) -> ApplyResult {
        let result = windows.apply(
            frame, to: window, on: display, margin: settings.behavior.edgeMargin,
            recordHistory: recordHistory, explicit: explicit, context: context
        )
        runtime.diagnosticWindowFrame = frame
        runtime.diagnosticDisplayID = display.id
        report(result, for: window)
        return result
    }

    /// The window commands act on: the focused window of the frontmost app, or of the
    /// app the user was in before opening Tiler's menu, palette or settings.
    func resolveTarget() -> WindowRef? {
        let own = ProcessInfo.processInfo.processIdentifier
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let pid = (front == nil || front == own) ? runtime.lastExternalAppPID : front
        guard let pid, pid != own else { return nil }
        return provider.focusedWindow(of: pid)
    }

    /// Onboarding check: moves the target window to the left half, then puts it back.
    func testWindowMovement() async -> Bool {
        guard accessibility.isGranted, let window = resolveTarget(), let frame = window.frame,
              let display = displays.graph.display(for: frame)
        else { return false }
        let behavior = settings.behavior
        let target = snapEngine.frame(for: .leftHalf, on: display, gap: behavior.windowGap, margin: behavior.edgeMargin)
        return await windows.moveTemporarily(window, to: target, for: .seconds(1.2))
    }

    // MARK: - Private

    private func ensureReady() -> Bool {
        // Ask macOS live: access may have been granted (or revoked) since the last event.
        accessibility.refresh()
        guard accessibility.isGranted else {
            notices.post(.accessibilityRequired)
            notices.toast(Edition.toast, symbol: "lock.shield")
            return false
        }
        guard !runtime.isPaused else {
            notices.toast("Tiler is paused", symbol: "pause.circle")
            return false
        }
        // The usable area changes when the Dock resizes or hides; read it fresh.
        displays.refresh()
        guard !displays.graph.isEmpty else {
            notices.toast("No displays are available.", symbol: "display")
            return false
        }
        return true
    }

    private func performWindowCommand(_ command: TilerCommand, on window: WindowRef) {
        let (classification, snapshot) = windows.classify(window, explicit: true)
        guard case .manageable = classification, let current = snapshot.frame else {
            if case let .ignored(reason) = classification {
                notices.toast(reason.message, symbol: "macwindow")
            }
            return
        }
        guard let display = displays.graph.display(for: current) else { return }
        let behavior = settings.behavior
        guard !behavior.isDisplayExcluded(display.uuid) else {
            notices.toast("Tiler is turned off for \(display.name).", symbol: "display")
            return
        }
        let container = WindowGeometry.inset(display.visibleFrame, by: behavior.edgeMargin)
        switch command {
        case let .snap(region):
            snap(window, to: region, current: current, on: display)
        case .center:
            place(window, at: WindowGeometry.centered(current.size, in: container), on: display, explicit: true)
        case .makeLarger:
            place(window, at: WindowGeometry.resized(current, by: Self.resizeStep, in: container), on: display, explicit: true)
        case .makeSmaller:
            place(window, at: WindowGeometry.resized(current, by: -Self.resizeStep, in: container), on: display, explicit: true)
        case let .moveToEdge(edge):
            place(window, at: WindowGeometry.moved(current, toEdge: edge, of: container), on: display, explicit: true)
        case let .moveToDisplay(move):
            moveWindow(window, frame: current, from: display, move: move)
        case .restore:
            switch windows.restore(window) {
            case .moved: break
            case .nothingToDo: notices.toast("Tiler hasn't moved this window yet.", symbol: "arrow.uturn.backward")
            case let .failed(window, error): report(.failed(error), for: window)
            }
        default:
            break
        }
    }

    /// Snaps to a region. Pressing the same half again (while the window is still where
    /// Tiler put it) steps ½ → ⅔ → ⅓.
    private func snap(_ window: WindowRef, to region: SnapRegion, current: CGRect, on display: DisplayDescriptor) {
        let behavior = settings.behavior
        var step = 0
        if behavior.cycleSizesOnRepeat, RepeatCycle.supports(region),
           let record = windows.placement(of: window), record.region == region, record.displayUUID == display.uuid,
           WindowGeometry.approximatelyEqual(current, record.frame, tolerance: WindowManager.sizeTolerance) {
            step = record.repeatStep + 1
        }
        let unit = RepeatCycle.unitRect(for: region, step: step)
            ?? region.unitRect(portrait: display.isPortrait, followOrientation: behavior.snap.thirdsFollowOrientation)
        let frame = WindowGeometry.frame(for: unit, in: display.visibleFrame, gap: behavior.windowGap, margin: behavior.edgeMargin)
        place(window, at: frame, on: display, explicit: true, context: PlacementContext(zone: unit, region: region, repeatStep: step))
    }

    private func moveWindow(_ window: WindowRef, frame: CGRect, from display: DisplayDescriptor, move: DisplayMove) {
        let graph = displays.graph
        let behavior = settings.behavior
        let destination: DisplayDescriptor? = switch move {
        case .next: graph.next(after: display, wrap: behavior.wrapAroundDisplays)
        case .previous: graph.previous(before: display, wrap: behavior.wrapAroundDisplays)
        case .left: graph.neighbor(of: display, toward: .left)
        case .right: graph.neighbor(of: display, toward: .right)
        case .up: graph.neighbor(of: display, toward: .up)
        case .down: graph.neighbor(of: display, toward: .down)
        }
        guard let destination else {
            let message = graph.displays.count > 1
                ? "There's no display in that direction."
                : "Connect another display to move windows between displays."
            notices.toast(message, symbol: "display.2")
            return
        }
        guard !behavior.isDisplayExcluded(destination.uuid) else {
            notices.toast("Tiler is turned off for \(destination.name).", symbol: "display")
            return
        }
        // A window still in its zone keeps that zone on the new display (exact gaps and
        // margins); a free-floating window keeps its relative position and size.
        if let record = windows.placement(of: window), let zone = record.zone,
           WindowGeometry.approximatelyEqual(frame, record.frame, tolerance: WindowManager.sizeTolerance) {
            let target = WindowGeometry.frame(for: zone, in: destination.visibleFrame, gap: behavior.windowGap, margin: behavior.edgeMargin)
            let context = PlacementContext(zone: zone, region: record.region, repeatStep: record.repeatStep)
            place(window, at: target, on: destination, explicit: true, context: context)
        } else {
            place(window, at: WindowGeometry.translated(frame, from: display.visibleFrame, to: destination.visibleFrame), on: destination, explicit: true)
        }
    }

    private func applyLayout(_ id: UUID) {
        guard let layout = settings.configuration.layout(withID: id) else {
            notices.toast("That layout no longer exists.", symbol: "rectangle.split.2x1")
            return
        }
        Task { await layoutRunner.apply(layout) }
    }

    private func cycleLayout(by offset: Int) {
        let favorites = settings.configuration.favoriteLayouts
        let pool = favorites.isEmpty ? settings.layouts : favorites
        guard !pool.isEmpty else {
            notices.toast("Create your first layout.", symbol: "rectangle.split.2x1")
            return
        }
        let count = pool.count
        let next: Int
        if let current = pool.firstIndex(where: { $0.id == runtime.currentLayoutID }) {
            next = (current + offset + count) % count
        } else {
            next = offset > 0 ? 0 : count - 1
        }
        applyLayout(pool[next].id)
    }

    private func report(_ result: ApplyResult, for window: WindowRef) {
        switch result {
        case .applied:
            break
        case .movedWithoutResize:
            notices.toast("“\(window.appName)” won't resize, so Tiler moved it into the zone.", symbol: "arrow.up.and.down.and.arrow.left.and.right")
        case let .refused(reason):
            notices.toast(reason.message, symbol: "macwindow")
        case .failed(.apiDisabled):
            // macOS stopped trusting Tiler (revoked, or a rebuilt copy).
            #if APP_STORE
            accessibility.revalidate() // posts the notice if setup really is incomplete
            #else
            accessibility.refresh()
            notices.post(.accessibilityRequired)
            #endif
            notices.toast(Edition.toast, symbol: "lock.shield")
        case .failed:
            notices.toast(WindowIgnoreReason.notMovable.message, symbol: "macwindow")
        }
    }
}
