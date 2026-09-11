import AppKit
import TilerKit

/// A manageable window with everything layout code needs.
struct ResolvedWindow {
    let window: WindowRef
    let snapshot: WindowSnapshot
    let frame: CGRect
    let zOrder: Int
    let bundleIdentifier: String
    let appName: String
}

/// Finds windows for commands, layouts and capture.
@MainActor
struct WindowResolver {
    let provider: AccessibilityWindowProvider

    /// Visible, manageable windows ordered front to back. Z-order comes from the window
    /// server; AX windows are matched to it by owner and frame.
    func visibleWindows() -> [ResolvedWindow] {
        let entries = WindowList.onScreen()
        var seenPIDs: [pid_t] = []
        for entry in entries where !seenPIDs.contains(entry.pid) {
            seenPIDs.append(entry.pid)
        }
        var result: [ResolvedWindow] = []
        for pid in seenPIDs where pid != provider.ownPID {
            guard let app = NSRunningApplication(processIdentifier: pid),
                  app.activationPolicy == .regular,
                  let bundle = app.bundleIdentifier
            else { continue }
            for window in provider.windows(of: pid) {
                let snapshot = provider.snapshot(of: window)
                guard WindowClassifier.classify(snapshot).isManageable, let frame = snapshot.frame else { continue }
                guard let entry = entries.first(where: { $0.pid == pid && WindowGeometry.approximatelyEqual($0.bounds, frame) }) else { continue }
                result.append(ResolvedWindow(
                    window: window, snapshot: snapshot, frame: frame, zOrder: entry.zOrder,
                    bundleIdentifier: bundle, appName: app.localizedName ?? bundle
                ))
            }
        }
        return result.sorted { $0.zOrder < $1.zOrder }
    }

    /// Frames of other on-screen windows (for Smart Snap). Window server only — no AX.
    func neighbourFrames(excluding pid: pid_t, frame: CGRect, on display: DisplayDescriptor) -> [CGRect] {
        WindowList.onScreen()
            .filter { !($0.pid == pid && WindowGeometry.approximatelyEqual($0.bounds, frame, tolerance: 40)) }
            .filter { $0.pid != provider.ownPID }
            .map(\.bounds)
            .filter { display.visibleFrame.intersects($0) }
    }
}
