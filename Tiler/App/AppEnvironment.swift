import AppKit
import Observation
import TilerKit

/// What the popover shows under "Current Window".
struct WindowSummary: Equatable {
    let appName: String
    let bundleIdentifier: String?
    let displayName: String?
    let problem: String?
}

@MainActor
@Observable
final class SettingsNavigation {
    var selection: SettingsPane? = .overview
    var searchText = ""
    var focusedLayoutID: UUID?
    var focusedRuleID: UUID?
}

/// Composition root: owns every service, wires them together and reacts to state
/// changes. Views receive it through the SwiftUI environment.
@MainActor
@Observable
final class AppEnvironment {
    /// Commands that keep working while an ignored app is frontmost.
    static let commandsKeptForIgnoredApps: Set<TilerCommand> = [.togglePause, .commandPalette, .openMenu, .openSettings]

    let settings: SettingsStore
    let runtime: RuntimeState
    let notices: NoticeCenter
    let accessibility: AccessibilityManager
    let displays: DisplayManager
    let loginItem: LoginItemManager
    let hotKeys: HotKeyCenter
    let appRules: AppRuleEngine
    let navigation = SettingsNavigation()
    private(set) var currentWindow: WindowSummary?

    @ObservationIgnored let provider: AccessibilityWindowProvider
    @ObservationIgnored let resolver: WindowResolver
    @ObservationIgnored let windows: WindowManager
    @ObservationIgnored let observer: WindowObserver
    @ObservationIgnored let layoutRunner: LayoutRunner
    @ObservationIgnored let executor: CommandExecutor
    @ObservationIgnored let dragSnap: DragSnapController
    @ObservationIgnored let preview: SnapPreviewWindow
    @ObservationIgnored let toasts: ToastPresenter
    @ObservationIgnored private(set) var conflictDetector: ShortcutConflictDetector

    @ObservationIgnored private var menuBar: MenuBarController?
    @ObservationIgnored private var settingsWindow: SettingsWindowController?
    @ObservationIgnored private var onboardingWindow: OnboardingWindowController?
    @ObservationIgnored private var snapMode: SnapModeController?
    @ObservationIgnored private var palette: CommandPaletteController?
    @ObservationIgnored private var diagnostics: DiagnosticsOverlay?
    @ObservationIgnored private var registeredShortcuts: [ShortcutBinding]?
    @ObservationIgnored private var appliedAppearance: AppearanceSettings?
    @ObservationIgnored private var lastDragToSnapEnabled: Bool?
    @ObservationIgnored private var activationToken: NSObjectProtocol?

    init(store: ConfigurationStore) {
        settings = SettingsStore(store: store)
        runtime = RuntimeState()
        notices = NoticeCenter()
        accessibility = AccessibilityManager()
        displays = DisplayManager()
        loginItem = LoginItemManager()
        hotKeys = HotKeyCenter()
        provider = AccessibilityWindowProvider()
        resolver = WindowResolver(provider: provider)
        windows = WindowManager(provider: provider)
        observer = WindowObserver()
        layoutRunner = LayoutRunner(
            settings: settings, displays: displays, resolver: resolver, provider: provider,
            windows: windows, observer: observer, notices: notices, runtime: runtime
        )
        executor = CommandExecutor(
            settings: settings, runtime: runtime, notices: notices, accessibility: accessibility,
            displays: displays, windows: windows, provider: provider, layoutRunner: layoutRunner
        )
        preview = SnapPreviewWindow()
        toasts = ToastPresenter(displays: displays)
        dragSnap = DragSnapController(
            settings: settings, displays: displays, provider: provider, resolver: resolver,
            windows: windows, runtime: runtime, preview: preview, executor: executor
        )
        appRules = AppRuleEngine(
            settings: settings, runtime: runtime, provider: provider, observer: observer,
            displays: displays, executor: executor, notices: notices
        )
        conflictDetector = ShortcutConflictDetector(systemReserved: SystemHotKeys.reserved())
    }

    // MARK: - Lifecycle

    func start() {
        #if !APP_STORE
        AX.configureTimeout()
        #endif
        appRules.layoutRunner = layoutRunner
        notices.onToast = { [weak self] message, symbol in self?.toasts.show(message, symbol: symbol) }
        hotKeys.onCommand = { [weak self] command in self?.perform(command) }
        executor.ui = CommandExecutor.UIHooks(
            openSettings: { [weak self] pane in self?.openSettings(pane) },
            openMenu: { [weak self] in self?.openMenu() },
            showSnapMode: { [weak self] target in self?.showSnapMode(target: target) },
            showPalette: { [weak self] target in self?.showPalette(target: target) }
        )
        accessibility.onChange = { [weak self] state in self?.accessibilityChanged(state) }
        displays.onChange = { [weak self] added, removed in self?.displaysChanged(added: added, removed: removed) }
        menuBar = MenuBarController(environment: self)
        MainMenuBuilder.install(environment: self)
        observeContinuously { [weak self] in self?.reconcile() }
        // Settings may have been changed in System Settings while Tiler was in the background.
        activationToken = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkNativeTiling() }
        }

        if let problem = settings.loadProblem {
            notices.post(.init(id: "settings", kind: .warning, title: "Problem with saved settings", message: problem, action: nil))
        }
        checkNativeTiling()
        checkOtherWindowManagers()
        if !settings.configuration.hasCompletedOnboarding {
            showOnboarding()
        } else if accessibility.state == .denied {
            notices.post(.accessibilityRequired)
            openSettings(.accessibility)
        } else if settings.appearance.showSettingsOnLaunch {
            openSettings(nil)
        }
        Log.app.notice("Tiler started")
    }

    func shutdown() {
        settings.saveNow()
        hotKeys.invalidate()
        dragSnap.setEnabled(false)
        observer.stopAll()
        accessibility.stopMonitoring()
        if let activationToken { NotificationCenter.default.removeObserver(activationToken) }
    }

    // MARK: - Status

    var status: EngineStatus {
        if !accessibility.isGranted { return .accessibilityRequired }
        if displays.graph.isEmpty { return .noDisplays }
        if case let .paused(until) = runtime.pause { return .paused(until: until) }
        if let problem = settings.saveProblem { return .error(problem) }
        return .active
    }

    // MARK: - Commands & navigation

    func perform(_ command: TilerCommand, target: WindowRef? = nil) {
        executor.perform(command, target: target)
    }

    func openSettings(_ pane: SettingsPane?) {
        if let pane { navigation.selection = pane }
        let controller = settingsWindow ?? SettingsWindowController(environment: self) { [weak self] in
            self?.updateActivationPolicy()
        }
        settingsWindow = controller
        controller.show()
    }

    func openMenu() {
        menuBar?.show()
    }

    func showOnboarding() {
        let controller = onboardingWindow ?? OnboardingWindowController(environment: self) { [weak self] in
            self?.updateActivationPolicy()
        }
        onboardingWindow = controller
        controller.show()
    }

    func completeOnboarding() {
        settings.update { config in
            var copy = config
            copy.hasCompletedOnboarding = true
            return copy
        }
        onboardingWindow?.close()
    }

    func showSnapMode(target: WindowRef?) {
        guard let target else {
            notices.toast(WindowIgnoreReason.notAWindow.message, symbol: "macwindow")
            return
        }
        let controller = snapMode ?? SnapModeController(environment: self)
        snapMode = controller
        controller.show(target: target)
    }

    func showPalette(target: WindowRef?) {
        let controller = palette ?? CommandPaletteController(environment: self)
        palette = controller
        controller.show(target: target)
    }

    func refreshCurrentWindow() {
        guard accessibility.isGranted, let window = executor.resolveTarget() else {
            currentWindow = nil
            return
        }
        let (classification, snapshot) = windows.classify(window, explicit: true)
        var problem: String?
        if case let .ignored(reason) = classification { problem = reason.message }
        currentWindow = WindowSummary(
            appName: window.appName,
            bundleIdentifier: snapshot.bundleIdentifier,
            displayName: snapshot.frame.flatMap { displays.graph.display(for: $0)?.name },
            problem: problem
        )
    }

    func switchProfile(to id: UUID) {
        guard id != settings.configuration.activeProfileID else { return }
        settings.update { config in
            var copy = config
            copy.activeProfileID = id
            return copy
        }
        let profile = settings.activeProfile
        notices.toast("Profile: \(profile.name)", symbol: profile.symbol)
        if let layoutID = profile.defaultLayoutID, accessibility.isGranted {
            perform(.applyLayout(layoutID))
        }
    }

    func performNoticeAction(_ action: NoticeCenter.Action) {
        switch action {
        case .openAccessibilitySettings:
            accessibility.requestPermission()
            accessibility.openSystemSettings()
        case let .restoreParkedWindows(uuid):
            guard let display = displays.graph.display(withUUID: uuid) else {
                notices.toast("That display isn't connected.", symbol: "display")
                return
            }
            let count = windows.restoreParkedWindows(to: display, gap: settings.behavior.windowGap, margin: settings.behavior.edgeMargin)
            notices.dismiss("parked-\(uuid)")
            notices.toast("Restored \(count) window\(count == 1 ? "" : "s") to \(display.name)", symbol: "display")
        case let .openSettings(pane):
            openSettings(pane)
        case .openDesktopSettings:
            NativeTiling.openDesktopSettings()
        }
    }

    func setDisplay(_ display: DisplayDescriptor, excluded: Bool) {
        settings.updateBehavior { $0.settingDisplay(display.uuid, excluded: excluded) }
    }

    func setApp(_ bundleIdentifier: String, ignored: Bool) {
        settings.updateBehavior { $0.settingApp(bundleIdentifier, ignored: ignored) }
        let name = AppChooser.displayName(for: bundleIdentifier)
        notices.toast(ignored ? "Tiler now ignores \(name)" : "Tiler works in \(name) again", symbol: ignored ? "hand.raised" : "checkmark.circle")
    }

    /// Number of windows Tiler remembers for each disconnected display.
    var parkedWindowCounts: [(name: String, uuid: String, count: Int)] {
        let connected = Set(displays.displays.map(\.uuid))
        return windows.parkedWindows(connected: connected).map { uuid, items in
            (items.first?.1.displayName ?? "Display", uuid, items.count)
        }
    }

    // MARK: - Reactions

    /// Runs whenever any observed state changes. Idempotent.
    private func reconcile() {
        let config = settings.configuration
        let behavior = config.activeProfile.behavior
        let isActive = accessibility.isGranted && !runtime.isPaused && !displays.graph.isEmpty
        // While an ignored app is frontmost, Tiler steps aside: its window shortcuts are
        // released (so the app receives those keys) and drags aren't snapped.
        let frontIgnored = behavior.isIgnored(runtime.frontmostBundleID)
        dragSnap.setEnabled(isActive && behavior.dragToSnapEnabled && !frontIgnored)
        appRules.setActive(isActive)
        if !isActive { preview.hide() }

        let all = config.activeProfile.shortcuts
        let shortcuts = frontIgnored ? all.filter { Self.commandsKeptForIgnoredApps.contains($0.command) } : all
        if shortcuts != registeredShortcuts {
            registeredShortcuts = shortcuts
            hotKeys.register(shortcuts)
        }
        if config.appearance != appliedAppearance {
            appliedAppearance = config.appearance
            applyAppearance(config.appearance)
        }
        if behavior.dragToSnapEnabled != lastDragToSnapEnabled {
            lastDragToSnapEnabled = behavior.dragToSnapEnabled
            checkNativeTiling()
        }
        setDiagnostics(visible: config.diagnosticsEnabled)
    }

    private func accessibilityChanged(_ state: AccessibilityManager.State) {
        switch state {
        case .granted:
            notices.dismiss(NoticeCenter.Notice.accessibilityID)
            notices.toast("Tiler can now arrange windows.", symbol: "checkmark.circle")
        case .denied, .unknown:
            notices.post(.accessibilityRequired)
            preview.hide()
            #if APP_STORE
            // The first check finishes after launch, so `start()` couldn't show this.
            if settings.configuration.hasCompletedOnboarding { openSettings(.accessibility) }
            #endif
        }
    }

    private func displaysChanged(added: [DisplayDescriptor], removed: [DisplayDescriptor]) {
        let connected = Set(displays.displays.map(\.uuid))
        let parked = windows.parkedWindows(connected: connected)
        for display in removed {
            guard let count = parked[display.uuid]?.count, count > 0 else { continue }
            notices.post(.init(
                id: "parked-\(display.uuid)", kind: .info, title: "\(display.name) disconnected",
                message: "\(count) window\(count == 1 ? " was" : "s were") placed there. Reconnect the display to put them back.",
                action: nil
            ))
        }
        let behavior = settings.behavior
        for display in added {
            notices.dismiss("parked-\(display.uuid)")
            guard accessibility.isGranted, !runtime.isPaused else { continue }
            if behavior.restoreWindowsOnDisplayReconnect {
                let count = windows.restoreParkedWindows(to: display, gap: behavior.windowGap, margin: behavior.edgeMargin)
                if count > 0 {
                    notices.toast("Restored \(count) window\(count == 1 ? "" : "s") to \(display.name)", symbol: "display")
                }
            } else if windows.parkedWindows(connected: []).keys.contains(display.uuid) {
                notices.post(.init(
                    id: "parked-\(display.uuid)", kind: .info, title: "\(display.name) reconnected",
                    message: "Tiler can put its windows back where they were.",
                    action: .restoreParkedWindows(displayUUID: display.uuid)
                ))
            }
        }
        if !added.isEmpty || !removed.isEmpty {
            notices.toast("Display configuration changed", symbol: "display.2")
        }
    }

    private func applyAppearance(_ appearance: AppearanceSettings) {
        switch appearance.theme {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
        updateActivationPolicy()
    }

    private func updateActivationPolicy() {
        let needsDock = settings.appearance.showInDock
            || (settingsWindow?.isVisible ?? false)
            || (onboardingWindow?.isVisible ?? false)
        let policy: NSApplication.ActivationPolicy = needsDock ? .regular : .accessory
        if NSApp.activationPolicy() != policy {
            NSApp.setActivationPolicy(policy)
        }
    }

    private func setDiagnostics(visible: Bool) {
        if visible {
            let overlay = diagnostics ?? DiagnosticsOverlay(environment: self)
            diagnostics = overlay
            overlay.show()
        } else {
            diagnostics?.hide()
        }
    }

    func refreshSystemShortcuts() {
        conflictDetector = ShortcutConflictDetector(systemReserved: SystemHotKeys.reserved())
    }
}
