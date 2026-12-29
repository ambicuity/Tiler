#if APP_STORE
import CoreGraphics
import Foundation
import TilerKit

/// Notices new windows by comparing window lists. macOS sends sandboxed apps no
/// notification for this, so it checks on a timer, only while a rule or layout is waiting.
@MainActor
final class WindowObserver {
    typealias Handler = @MainActor (WindowRef) -> Void

    private struct Registration {
        var known: Set<CGWindowID>
        var handlers: [String: Handler]
    }

    private static let pollInterval: Duration = .milliseconds(700)

    private let provider = AccessibilityWindowProvider()
    private var registrations: [pid_t: Registration] = [:]
    private var pollTask: Task<Void, Never>?

    @discardableResult
    func observeWindowCreation(pid: pid_t, key: String, handler: @escaping Handler) -> Bool {
        var registration = registrations[pid] ?? Registration(known: WindowList.allIDs(of: pid), handlers: [:])
        registration.handlers[key] = handler
        registrations[pid] = registration
        startPolling()
        return true
    }

    func stopObserving(pid: pid_t, key: String) {
        registrations[pid]?.handlers[key] = nil
        if registrations[pid]?.handlers.isEmpty == true { stopObserving(pid: pid) }
    }

    func stopObserving(pid: pid_t) {
        registrations[pid] = nil
        if registrations.isEmpty { stopAll() }
    }

    func stopAll() {
        registrations = [:]
        pollTask?.cancel()
        pollTask = nil
    }

    func isObserving(pid: pid_t, key: String) -> Bool {
        registrations[pid]?.handlers[key] != nil
    }

    private func startPolling() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.pollInterval)
                guard !Task.isCancelled else { return }
                self?.poll()
            }
        }
    }

    private func poll() {
        for (pid, registration) in registrations {
            let added = provider.windows(of: pid).filter { !registration.known.contains($0.windowID) }
            guard !added.isEmpty else { continue }
            registrations[pid]?.known.formUnion(added.map(\.windowID))
            for window in added {
                for handler in registration.handlers.values { handler(window) }
            }
        }
    }
}
#endif
