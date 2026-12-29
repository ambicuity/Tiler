#if APP_STORE
import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import TilerKit

/// Applies frames through the companion shortcut.
@MainActor
enum WindowMover {
    enum Outcome: Equatable {
        case moved(CGRect)
        case failed(AXError)
    }

    /// The shortcut already sets the size twice, and each run takes noticeable time.
    static let retriesSize = false

    private static let tolerance: Double = 2
    /// The window server can report the old frame for a moment after the shortcut returns.
    private static let settleTimeout: TimeInterval = 0.4
    private static let settleInterval: TimeInterval = 0.02

    static func setFrame(_ frame: CGRect, of window: WindowRef, resizable: Bool) -> Outcome {
        guard let name = window.application?.localizedName, let before = window.frame else { return .failed(.invalidUIElement) }
        if WindowGeometry.approximatelyEqual(before, frame, tolerance: tolerance) { return .moved(before) }
        let pids = Set(NSWorkspace.shared.runningApplications.filter { $0.localizedName == name }.map(\.processIdentifier))
        let entries = WindowList.onScreen()
        guard let index = ShortcutMoveRequest.index(of: window.windowID, pids: pids, in: entries.map { (id: $0.windowID, pid: $0.pid) })
        else { return .failed(.invalidUIElement) } // minimized, or on another Space

        switch ShortcutsBridge.move(ShortcutMoveRequest(appName: name, index: index, frame: frame)) {
        case .setupLost: return .failed(.apiDisabled)
        case .failed: return .failed(.failure)
        case .succeeded: break
        }
        guard let after = settledFrame(of: window, expected: frame) else { return .failed(.invalidUIElement) }
        if after == before {
            // Already in place at the only size it accepts.
            if abs(before.minX - frame.minX) <= tolerance, abs(before.minY - frame.minY) <= tolerance { return .moved(before) }
            putBackStrayWindow(movedTo: frame, from: entries.filter { pids.contains($0.pid) && $0.windowID != window.windowID }, appName: name)
            return .failed(.failure)
        }
        return .moved(after)
    }

    /// A window opened or came forward while the shortcut was starting, so it moved that one
    /// instead. Return it to where it was.
    private static func putBackStrayWindow(movedTo frame: CGRect, from others: [WindowListEntry], appName: String) {
        let now = WindowList.onScreen()
        guard let stray = others.first(where: { old in
            now.contains {
                $0.windowID == old.windowID && !WindowGeometry.approximatelyEqual($0.bounds, old.bounds, tolerance: tolerance)
                    && WindowGeometry.approximatelyEqual($0.bounds, frame, tolerance: tolerance)
            }
        }) else { return }
        let pids = Set(NSWorkspace.shared.runningApplications.filter { $0.localizedName == appName }.map(\.processIdentifier))
        guard let index = ShortcutMoveRequest.index(of: stray.windowID, pids: pids, in: now.map { (id: $0.windowID, pid: $0.pid) }) else { return }
        Log.window.error("The shortcut moved another window; putting it back")
        _ = ShortcutsBridge.move(ShortcutMoveRequest(appName: appName, index: index, frame: stray.bounds))
    }

    static func setPosition(_ origin: CGPoint, of window: WindowRef) -> Outcome {
        guard let frame = window.frame else { return .failed(.invalidUIElement) }
        return setFrame(CGRect(origin: origin, size: frame.size), of: window, resizable: false)
    }

    /// Waits until the window reaches `expected` or stops changing.
    private static func settledFrame(of window: WindowRef, expected: CGRect) -> CGRect? {
        let deadline = Date().addingTimeInterval(settleTimeout)
        var latest = window.frame
        while let frame = latest, Date() < deadline,
              !WindowGeometry.approximatelyEqual(frame, expected, tolerance: tolerance) {
            Thread.sleep(forTimeInterval: settleInterval)
            latest = window.frame
        }
        return latest
    }
}
#endif
