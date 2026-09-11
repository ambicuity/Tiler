import AppKit
import Observation
import TilerKit

/// Transient engine state. Nothing here is persisted.
@MainActor
@Observable
final class RuntimeState {
    enum PauseState: Equatable {
        case running
        case paused(until: Date?)
    }

    private(set) var pause: PauseState = .running
    /// The most recent app the user worked in other than Tiler — the target for menu,
    /// palette and settings actions (Tiler itself becomes frontmost when they open).
    private(set) var lastExternalAppPID: pid_t?
    /// The frontmost app right now (Tiler included), for ignored-app handling.
    private(set) var frontmostBundleID: String?
    var currentLayoutID: UUID?
    var lastCommand: TilerCommand?

    // Diagnostics — updated only on events (drags, commands), never on a timer.
    var diagnosticCursor: CGPoint?
    var diagnosticZone: String?
    var diagnosticWindowFrame: CGRect?
    var diagnosticDisplayID: UInt32?

    /// Apps a layout is currently launching; app rules leave them alone.
    var layoutManagedPIDs: Set<pid_t> = []

    @ObservationIgnored private var resumeTask: Task<Void, Never>?
    @ObservationIgnored private var activationToken: NSObjectProtocol?

    init() {
        let front = NSWorkspace.shared.frontmostApplication
        frontmostBundleID = front?.bundleIdentifier
        recordExternalApp(front)
        activationToken = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let pid = app?.processIdentifier
            let bundle = app?.bundleIdentifier
            MainActor.assumeIsolated {
                self?.frontmostBundleID = bundle
                guard let pid else { return }
                self?.recordExternalApp(NSRunningApplication(processIdentifier: pid))
            }
        }
    }

    var isPaused: Bool { pause != .running }

    var lastExternalApp: NSRunningApplication? {
        lastExternalAppPID.flatMap { NSRunningApplication(processIdentifier: $0) }
    }

    func pause(for duration: TimeInterval?) {
        resumeTask?.cancel()
        let until = duration.map { Date().addingTimeInterval($0) }
        pause = .paused(until: until)
        Log.app.notice("Paused")
        guard let duration else { return }
        // One-shot timer; cancelled by resume or another pause.
        resumeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.resume()
        }
    }

    func resume() {
        resumeTask?.cancel()
        pause = .running
        Log.app.notice("Resumed")
    }

    func togglePause() {
        isPaused ? resume() : pause(for: nil)
    }

    /// Returns focus to the app the user was working in (after the menu or palette).
    func reactivateLastExternalApp() {
        lastExternalApp?.activate()
    }

    private func recordExternalApp(_ app: NSRunningApplication?) {
        guard let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              app.activationPolicy == .regular
        else { return }
        lastExternalAppPID = app.processIdentifier
    }
}
