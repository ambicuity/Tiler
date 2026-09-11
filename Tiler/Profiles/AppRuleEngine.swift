import AppKit
import Observation
import TilerKit

/// Evaluates per-app rules when apps launch or open windows.
///
/// Observers are attached only to apps that have a matching rule, and only while the
/// engine is active (permission granted, not paused, rules enabled).
@MainActor
@Observable
final class AppRuleEngine {
    enum RuleStatus: Equatable {
        case active, waiting, notInstalled, disabled, layoutMissing

        var title: String {
            switch self {
            case .active: "Active"
            case .waiting: "Waiting for application"
            case .notInstalled: "Not installed"
            case .disabled: "Off"
            case .layoutMissing: "Layout missing"
            }
        }

        var symbol: String {
            switch self {
            case .active: "checkmark.circle.fill"
            case .waiting: "clock"
            case .notInstalled: "questionmark.app"
            case .disabled: "pause.circle"
            case .layoutMissing: "exclamationmark.triangle"
            }
        }
    }

    private static let observerKey = "rules"
    private static let launchFallbackDelay: Duration = .seconds(1)

    private(set) var runningBundleIDs: Set<String> = []

    @ObservationIgnored var layoutRunner: LayoutRunner?
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let runtime: RuntimeState
    @ObservationIgnored private let provider: AccessibilityWindowProvider
    @ObservationIgnored private let observer: WindowObserver
    @ObservationIgnored private let displays: DisplayManager
    @ObservationIgnored private let executor: CommandExecutor
    @ObservationIgnored private let notices: NoticeCenter
    @ObservationIgnored private var isActive = false
    @ObservationIgnored private var firstWindowHandled: Set<pid_t> = []
    @ObservationIgnored private var tokens: [NSObjectProtocol] = []

    init(
        settings: SettingsStore, runtime: RuntimeState, provider: AccessibilityWindowProvider,
        observer: WindowObserver, displays: DisplayManager, executor: CommandExecutor, notices: NoticeCenter
    ) {
        self.settings = settings
        self.runtime = runtime
        self.provider = provider
        self.observer = observer
        self.displays = displays
        self.executor = executor
        self.notices = notices
        runningBundleIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        firstWindowHandled = Set(NSWorkspace.shared.runningApplications.map(\.processIdentifier))
        let center = NSWorkspace.shared.notificationCenter
        tokens = [
            center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                let pid = app?.processIdentifier, bundle = app?.bundleIdentifier
                let optionHeld = NSEvent.modifierFlags.contains(.option)
                MainActor.assumeIsolated {
                    guard let pid, let bundle else { return }
                    self?.appLaunched(pid: pid, bundleID: bundle, optionHeld: optionHeld)
                }
            },
            center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                let pid = app?.processIdentifier, bundle = app?.bundleIdentifier
                MainActor.assumeIsolated {
                    guard let pid else { return }
                    self?.appTerminated(pid: pid, bundleID: bundle)
                }
            },
        ]
    }

    private var rules: [AppRule] { settings.activeProfile.appRules }

    func setActive(_ active: Bool) {
        isActive = active
        refreshWatches()
    }

    /// Re-attaches observers after rules or state change.
    func refreshWatches() {
        let wantsEveryWindow = Set(rules.filter { $0.isEnabled && $0.trigger == .everyNewWindow }.map(\.bundleIdentifier))
        for app in NSWorkspace.shared.runningApplications {
            guard let bundle = app.bundleIdentifier else { continue }
            let pid = app.processIdentifier
            if isActive, settings.behavior.appRulesEnabled, wantsEveryWindow.contains(bundle) {
                observe(pid: pid)
            } else if observer.isObserving(pid: pid, key: Self.observerKey), firstWindowHandled.contains(pid) {
                observer.stopObserving(pid: pid, key: Self.observerKey)
            }
        }
    }

    func status(for rule: AppRule) -> RuleStatus {
        guard rule.isEnabled else { return .disabled }
        if case let .layout(id) = rule.action, settings.configuration.layout(withID: id) == nil {
            return .layoutMissing
        }
        if runningBundleIDs.contains(rule.bundleIdentifier) { return .active }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: rule.bundleIdentifier) == nil ? .notInstalled : .waiting
    }

    // MARK: - Events

    private func appLaunched(pid: pid_t, bundleID: String, optionHeld: Bool) {
        runningBundleIDs.insert(bundleID)
        guard isActive, settings.behavior.appRulesEnabled,
              rules.contains(where: { $0.isEnabled && $0.bundleIdentifier == bundleID })
        else {
            firstWindowHandled.insert(pid)
            return
        }
        guard !optionHeld else {
            firstWindowHandled.insert(pid)
            let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "this app"
            notices.toast("Skipped the rule for \(name) once.", symbol: "option")
            return
        }
        observe(pid: pid)
        // Some apps create their first window before the observer attaches.
        Task { [weak self] in
            try? await Task.sleep(for: Self.launchFallbackDelay)
            guard let self, !self.firstWindowHandled.contains(pid),
                  let window = self.provider.focusedWindow(of: pid)
            else { return }
            self.windowCreated(window)
        }
    }

    private func appTerminated(pid: pid_t, bundleID: String?) {
        if let bundleID { runningBundleIDs.remove(bundleID) }
        firstWindowHandled.remove(pid)
        observer.stopObserving(pid: pid, key: Self.observerKey)
    }

    private func observe(pid: pid_t) {
        observer.observeWindowCreation(pid: pid, key: Self.observerKey) { [weak self] window in
            self?.windowCreated(window)
        }
    }

    private func windowCreated(_ window: WindowRef) {
        let pid = window.pid
        let event: RuleEvent = firstWindowHandled.contains(pid) ? .newWindow : .firstWindowAfterLaunch
        firstWindowHandled.insert(pid)
        Task { [weak self] in
            // Let the app finish positioning the window itself first.
            try? await Task.sleep(for: LayoutRunner.newWindowSettleDelay)
            self?.evaluate(window, event: event)
            self?.refreshWatches()
        }
    }

    private func evaluate(_ window: WindowRef, event: RuleEvent) {
        guard isActive, !runtime.isPaused, settings.behavior.appRulesEnabled,
              !runtime.layoutManagedPIDs.contains(window.pid),
              let bundle = window.application?.bundleIdentifier,
              !settings.behavior.isIgnored(bundle),
              let rule = AppRuleMatcher.firstMatch(in: rules, bundleIdentifier: bundle, title: window.title, event: event),
              WindowClassifier.classify(provider.snapshot(of: window)).isManageable
        else { return }

        let graph = displays.graph
        guard let display = graph.resolve(rule.display, active: displays.displayUnderCursor) ?? graph.main,
              !settings.behavior.isDisplayExcluded(display.uuid)
        else { return }
        let behavior = settings.behavior
        switch rule.action {
        case let .snap(region):
            let frame = SnapEngine(configuration: behavior.snap).frame(for: region, on: display, gap: behavior.windowGap, margin: behavior.edgeMargin)
            executor.place(window, at: frame, on: display)
        case let .custom(unit):
            let frame = WindowGeometry.frame(for: unit, in: display.visibleFrame, gap: behavior.windowGap, margin: behavior.edgeMargin)
            executor.place(window, at: frame, on: display)
        case let .layout(id):
            guard let layout = settings.configuration.layout(withID: id), let layoutRunner else { return }
            Task { await layoutRunner.apply(layout) }
        }
        Log.app.info("Applied app rule")
    }
}
