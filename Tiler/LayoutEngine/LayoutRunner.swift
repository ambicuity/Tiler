import AppKit
import TilerKit

/// Applies saved layouts to real windows and captures current arrangements.
@MainActor
final class LayoutRunner {
    static let launchTimeout: Duration = .seconds(15)
    static let newWindowSettleDelay: Duration = .milliseconds(150)
    private static let observerKey = "layout"

    private let settings: SettingsStore
    private let displays: DisplayManager
    private let resolver: WindowResolver
    private let provider: AccessibilityWindowProvider
    private let windows: WindowManager
    private let observer: WindowObserver
    private let notices: NoticeCenter
    private let runtime: RuntimeState

    init(
        settings: SettingsStore, displays: DisplayManager, resolver: WindowResolver,
        provider: AccessibilityWindowProvider, windows: WindowManager, observer: WindowObserver,
        notices: NoticeCenter, runtime: RuntimeState
    ) {
        self.settings = settings
        self.displays = displays
        self.resolver = resolver
        self.provider = provider
        self.windows = windows
        self.observer = observer
        self.notices = notices
        self.runtime = runtime
    }

    /// The display holding the user's current window, else the one under the cursor.
    func activeDisplay() -> DisplayDescriptor? {
        let own = provider.ownPID
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let pid = (front == nil || front == own) ? runtime.lastExternalAppPID : front
        if let pid, let frame = provider.focusedWindow(of: pid)?.frame {
            return displays.graph.display(for: frame)
        }
        return displays.displayUnderCursor ?? displays.graph.main
    }

    func apply(_ layout: Layout) async {
        let visible = resolver.visibleWindows()
        let needsTitles = layout.regions.contains { $0.assignment?.titleMatch != nil }
        let plannerWindows = visible.enumerated().map { index, item in
            PlannerWindow(
                id: index,
                bundleIdentifier: item.bundleIdentifier,
                title: needsTitles ? item.window.title : nil,
                frame: item.frame,
                displayID: displays.graph.display(for: item.frame)?.id,
                zOrder: item.zOrder
            )
        }
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let behavior = settings.behavior
        let plan = LayoutPlanner.plan(
            layout: layout, graph: displays.graph, activeDisplay: activeDisplay(),
            windows: plannerWindows, runningBundleIdentifiers: running,
            gap: behavior.windowGap, margin: behavior.edgeMargin
        )
        runtime.currentLayoutID = layout.id

        var placed = 0
        var launching: [String] = []
        for placement in plan.placements {
            guard let display = displays.graph.display(withID: placement.displayID),
                  !behavior.isDisplayExcluded(display.uuid)
            else { continue }
            if let id = placement.windowID {
                switch windows.apply(placement.frame, to: visible[id].window, on: display) {
                case .applied, .movedWithoutResize: placed += 1
                case .refused, .failed: break
                }
                await Task.yield() // keep Tiler responsive while several windows move
            } else if let assignment = placement.assignment {
                launching.append(assignment.appName)
                launch(assignment, frame: placement.frame, displayID: display.id)
            }
        }
        report(layout: layout, plan: plan, placed: placed, launching: launching)
    }

    /// A new layout from the visible windows on `display`, front to back.
    func capture(on display: DisplayDescriptor, name: String) -> Layout? {
        let items = resolver.visibleWindows()
            .filter { displays.graph.display(for: $0.frame)?.id == display.id }
            .map { (assignment: WindowAssignment(bundleIdentifier: $0.bundleIdentifier, appName: $0.appName), frame: $0.frame) }
        let regions = LayoutPlanner.capture(windows: items, on: display, margin: settings.behavior.edgeMargin)
        guard !regions.isEmpty else { return nil }
        return Layout(name: name, symbol: "macwindow.on.rectangle", display: .specific(uuid: display.uuid, name: display.name), regions: regions)
    }

    // MARK: - Launching

    private func launch(_ assignment: WindowAssignment, frame: CGRect, displayID: UInt32) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: assignment.bundleIdentifier) else {
            notices.post(.init(
                id: "missing-\(assignment.bundleIdentifier)", kind: .warning,
                title: "\(assignment.appName) isn't installed",
                message: "The layout skipped its region. Choose another app in the layout editor.",
                action: .openSettings(.layouts)
            ))
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { [weak self] app, error in
            let pid = app?.processIdentifier
            let failure = error?.localizedDescription
            Task { @MainActor in
                self?.didLaunch(pid: pid, failure: failure, assignment: assignment, frame: frame, displayID: displayID)
            }
        }
    }

    private func didLaunch(pid: pid_t?, failure: String?, assignment: WindowAssignment, frame: CGRect, displayID: UInt32) {
        guard let pid else {
            notices.toast("\(assignment.appName) couldn't be opened. \(failure ?? "")", symbol: "exclamationmark.triangle")
            return
        }
        runtime.layoutManagedPIDs.insert(pid)
        let matches: (WindowRef) -> Bool = { [provider] window in
            WindowClassifier.classify(provider.snapshot(of: window)).isManageable
                && (assignment.titleMatch?.matches(window.title) ?? true)
        }
        let finish: () -> Void = { [weak self] in
            self?.observer.stopObserving(pid: pid, key: Self.observerKey)
            self?.runtime.layoutManagedPIDs.remove(pid)
        }
        let placeWindow: (WindowRef) -> Void = { [weak self] window in
            guard let self, let display = self.displays.graph.display(withID: displayID) ?? self.displays.graph.main else { return }
            self.windows.apply(frame, to: window, on: display)
        }
        if let existing = provider.windows(of: pid).first(where: matches) {
            placeWindow(existing)
            finish()
            return
        }
        observer.observeWindowCreation(pid: pid, key: Self.observerKey) { window in
            guard matches(window) else { return }
            finish()
            Task { @MainActor in
                try? await Task.sleep(for: Self.newWindowSettleDelay)
                placeWindow(window)
            }
        }
        Task { [weak self] in
            try? await Task.sleep(for: Self.launchTimeout)
            guard let self, self.observer.isObserving(pid: pid, key: Self.observerKey) else { return }
            finish()
            self.notices.toast("\(assignment.appName) didn't open a window in time.", symbol: "clock")
        }
    }

    private func report(layout: Layout, plan: LayoutPlan, placed: Int, launching: [String]) {
        if plan.usedFallbackDisplay {
            notices.post(.init(
                id: "layout-display", kind: .info, title: "Display configuration changed",
                message: "A display used by “\(layout.name)” isn't connected, so its regions were placed on the main display.",
                action: nil
            ))
        }
        if !plan.waitingFor.isEmpty {
            let names = plan.waitingFor.map(\.appName).joined(separator: ", ")
            notices.post(.init(
                id: "layout-waiting-\(layout.id)", kind: .info, title: "Waiting for \(names)",
                message: "These apps aren't running. Turn on “Launch if not running” for a region to open them automatically.",
                action: .openSettings(.layouts)
            ))
        }
        if placed == 0, launching.isEmpty {
            notices.toast("No windows to arrange for “\(layout.name)”.", symbol: layout.symbol)
        } else {
            let opening = launching.isEmpty ? "" : " · opening \(launching.joined(separator: ", "))"
            notices.toast("\(layout.name) · \(placed) window\(placed == 1 ? "" : "s")\(opening)", symbol: layout.symbol)
        }
    }
}
