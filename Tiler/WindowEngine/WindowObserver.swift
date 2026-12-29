#if !APP_STORE
import ApplicationServices
import TilerKit

/// Per-application `AXObserver` for new windows. Created on demand, torn down when the
/// app quits or nobody needs it — Tiler never observes every app at all times.
@MainActor
final class WindowObserver {
    typealias Handler = @MainActor (WindowRef) -> Void

    private final class Registration {
        let pid: pid_t
        let observer: AXObserver
        var handlers: [String: Handler] = [:]

        init(pid: pid_t, observer: AXObserver) {
            self.pid = pid
            self.observer = observer
        }
    }

    private var registrations: [pid_t: Registration] = [:]

    /// Calls `handler` for each window `pid` creates. `key` lets independent clients
    /// (rules, layouts) observe the same app and stop independently.
    @discardableResult
    func observeWindowCreation(pid: pid_t, key: String, handler: @escaping Handler) -> Bool {
        if let existing = registrations[pid] {
            existing.handlers[key] = handler
            return true
        }
        var created: AXObserver?
        let callback: AXObserverCallback = { _, element, _, refcon in
            guard let refcon else { return }
            let registration = Unmanaged<Registration>.fromOpaque(refcon).takeUnretainedValue()
            MainActor.assumeIsolated {
                let window = WindowRef(element: element, pid: registration.pid)
                for handler in registration.handlers.values { handler(window) }
            }
        }
        guard AXObserverCreate(pid, callback, &created) == .success, let created else {
            Log.window.error("Could not create window observer")
            return false
        }
        let registration = Registration(pid: pid, observer: created)
        registration.handlers[key] = handler
        let refcon = Unmanaged.passUnretained(registration).toOpaque()
        let status = AXObserverAddNotification(created, AXUIElementCreateApplication(pid), kAXWindowCreatedNotification as CFString, refcon)
        guard status == .success else {
            Log.window.error("Could not observe new windows: \(status.rawValue)")
            return false
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .defaultMode)
        registrations[pid] = registration
        return true
    }

    func stopObserving(pid: pid_t, key: String) {
        guard let registration = registrations[pid] else { return }
        registration.handlers[key] = nil
        if registration.handlers.isEmpty { remove(registration) }
    }

    func stopObserving(pid: pid_t) {
        registrations[pid].map(remove)
    }

    func stopAll() {
        registrations.values.forEach(remove)
    }

    func isObserving(pid: pid_t, key: String) -> Bool {
        registrations[pid]?.handlers[key] != nil
    }

    private func remove(_ registration: Registration) {
        AXObserverRemoveNotification(registration.observer, AXUIElementCreateApplication(registration.pid), kAXWindowCreatedNotification as CFString)
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(registration.observer), .defaultMode)
        registrations[registration.pid] = nil
    }
}
#endif
