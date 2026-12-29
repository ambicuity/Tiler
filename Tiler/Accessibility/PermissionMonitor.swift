#if !APP_STORE
import AppKit

/// Event-driven permission checks — no polling loop.
///
/// macOS posts the distributed notification `com.apple.accessibility.api` whenever the
/// Accessibility trust list changes; the TCC database settles shortly after, so each
/// event schedules two one-shot checks. App activation events add a cheap re-check so a
/// revocation is noticed the next time the user switches apps.
@MainActor
final class PermissionMonitor {
    private var tokens: [(NotificationCenter, NSObjectProtocol)] = []
    private var pending: Task<Void, Never>?
    private var handler: (@MainActor () -> Void)?

    func start(_ handler: @escaping @MainActor () -> Void) {
        self.handler = handler
        let distributed = DistributedNotificationCenter.default()
        let workspace = NSWorkspace.shared.notificationCenter
        tokens = [
            (distributed, distributed.addObserver(forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleCheck() }
            }),
            (workspace, workspace.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.handler?() }
            }),
            (NotificationCenter.default, NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleCheck() }
            }),
        ]
    }

    func scheduleCheck() {
        pending?.cancel()
        pending = Task { [weak self] in
            for delay in [0.3, 1.5] {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                self?.handler?()
            }
        }
    }

    /// How often to re-check while access is missing.
    static let awaitingGrantInterval: Duration = .milliseconds(1500)
    private var awaitingTask: Task<Void, Never>?

    /// macOS posts no reliable notification when the user *grants* access, so while access
    /// is missing — and only then — re-check periodically. Stops as soon as it's granted;
    /// with access granted Tiler runs no timers at all.
    func setAwaitingGrant(_ awaiting: Bool) {
        guard awaiting else {
            awaitingTask?.cancel()
            awaitingTask = nil
            return
        }
        guard awaitingTask == nil else { return }
        awaitingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.awaitingGrantInterval)
                guard !Task.isCancelled else { return }
                self?.handler?()
            }
        }
    }

    /// Removes every observer. Called by the owner on shutdown (not from `deinit`, which
    /// is not main-actor isolated).
    func stop() {
        pending?.cancel()
        awaitingTask?.cancel()
        awaitingTask = nil
        for (center, token) in tokens { center.removeObserver(token) }
        tokens = []
        handler = nil
    }
}
#endif
