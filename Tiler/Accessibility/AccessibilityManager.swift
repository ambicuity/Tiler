#if !APP_STORE
import AppKit
import ApplicationServices
import Observation
import TilerKit

/// Tracks whether Tiler may control windows, and helps the user grant it.
@MainActor
@Observable
final class AccessibilityManager {
    enum State: Equatable {
        case unknown, denied, granted
    }

    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
    /// How long after sending the user to System Settings to suggest re-adding Tiler.
    static let reAddHintDelay: Duration = .seconds(12)
    static let reAddHint = "If Tiler already appears switched on, macOS may be remembering an earlier copy of Tiler. Select Tiler in the list, remove it with −, then add it again with +."

    private(set) var state: State = .unknown
    /// True when the user was sent to System Settings a while ago and access still isn't
    /// granted — usually a stale entry from an earlier build.
    private(set) var suggestsReAdding = false
    @ObservationIgnored var onChange: ((State) -> Void)?
    @ObservationIgnored private let monitor = PermissionMonitor()
    @ObservationIgnored private var hintTask: Task<Void, Never>?

    init() {
        refresh()
        monitor.start { [weak self] in self?.refresh() }
    }

    var isGranted: Bool { state == .granted }

    func refresh() {
        let next: State = AXIsProcessTrusted() ? .granted : .denied
        monitor.setAwaitingGrant(next != .granted)
        guard next != state else { return }
        let previous = state
        state = next
        if next == .granted {
            suggestsReAdding = false
            hintTask?.cancel()
        }
        Log.accessibility.notice("Accessibility permission: \(String(describing: next), privacy: .public)")
        if previous != .unknown || next == .granted {
            onChange?(next)
        }
    }

    /// Shows the system prompt (first time only) and starts watching for the grant.
    func requestPermission() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        monitor.scheduleCheck()
    }

    func stopMonitoring() {
        monitor.stop()
        hintTask?.cancel()
    }

    func openSystemSettings() {
        NSWorkspace.shared.open(Self.settingsURL)
        monitor.scheduleCheck()
        scheduleReAddHint()
    }

    private func scheduleReAddHint() {
        guard state != .granted else { return }
        hintTask?.cancel()
        hintTask = Task { [weak self] in
            try? await Task.sleep(for: Self.reAddHintDelay)
            guard let self, !Task.isCancelled, self.state != .granted else { return }
            self.suggestsReAdding = true
        }
    }
}
#endif
