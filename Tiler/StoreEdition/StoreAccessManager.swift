#if APP_STORE
import AppKit
import Observation
import TilerKit

/// Tracks whether Tiler may arrange windows. In this edition that means the companion
/// shortcut is installed and the user allowed Tiler to run it.
@MainActor
@Observable
final class AccessibilityManager {
    enum State: Equatable {
        case unknown, denied, granted
    }

    static let reAddHint = "Tiler isn't allowed to use Shortcuts. In System Settings › Privacy & Security › Automation, switch on Shortcuts Events under Tiler."
    /// How long to look for the shortcut after offering it. Returning to Tiler checks again.
    private static let recheckLimit = 200
    private static let recheckInterval: Duration = .milliseconds(1500)

    private(set) var state: State = .unknown
    private(set) var setup: ShortcutsBridge.Setup = .needsConsent
    @ObservationIgnored var onChange: ((State) -> Void)?
    @ObservationIgnored private var checkTask: Task<Void, Never>?
    @ObservationIgnored private var recheckTask: Task<Void, Never>?

    @ObservationIgnored private var activationToken: NSObjectProtocol?

    init() {
        check(ask: false)
        activationToken = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    var isGranted: Bool { state == .granted }
    /// The user declined the alert, so only System Settings can turn it on.
    var suggestsReAdding: Bool { setup == .consentDenied }

    /// Cheap while everything works; a failed move is what triggers a new check.
    func refresh() {
        guard state != .granted else { return }
        check(ask: false)
    }

    /// Checks again even though it worked before, after a move failed.
    func revalidate() {
        check(ask: false)
    }

    /// The setup button: asks for consent, then offers the shortcut.
    func requestPermission() {
        check(ask: true) { [weak self] setup in
            guard setup == .needsShortcut else { return }
            _ = ShortcutsBridge.offerShortcut()
            self?.recheckUntilReady()
        }
    }

    func openSystemSettings() {
        guard setup == .consentDenied else { return }
        NSWorkspace.shared.open(ShortcutsBridge.automationSettingsURL)
        recheckUntilReady()
    }

    func stopMonitoring() {
        checkTask?.cancel()
        recheckTask?.cancel()
        recheckTask = nil
        if let activationToken { NotificationCenter.default.removeObserver(activationToken) }
        activationToken = nil
    }

    private func check(ask: Bool, then: ((ShortcutsBridge.Setup) -> Void)? = nil) {
        // A waiting consent alert must not be cancelled by a background check.
        if checkTask != nil, !ask { return }
        checkTask?.cancel()
        checkTask = Task { [weak self] in
            let setup = await ShortcutsBridge.checkSetup(ask: ask)
            guard !Task.isCancelled, let self else { return }
            self.checkTask = nil
            self.apply(setup)
            then?(setup)
        }
    }

    private func apply(_ setup: ShortcutsBridge.Setup) {
        self.setup = setup
        let next: State = setup == .ready ? .granted : .denied
        if next == .granted {
            recheckTask?.cancel()
            recheckTask = nil
        }
        guard next != state else { return }
        let previous = state
        state = next
        Log.app.notice("Window access: \(String(describing: setup), privacy: .public)")
        // Being ready at launch is the normal case, so it isn't announced.
        if previous != .unknown || next == .denied { onChange?(next) }
    }

    /// Shortcuts doesn't announce when one is added, so look while the user is adding it.
    private func recheckUntilReady() {
        guard recheckTask == nil else { return }
        recheckTask = Task { [weak self] in
            for _ in 0..<Self.recheckLimit {
                try? await Task.sleep(for: Self.recheckInterval)
                guard !Task.isCancelled else { return }
                self?.check(ask: false)
            }
            self?.recheckTask = nil
        }
    }
}
#endif
