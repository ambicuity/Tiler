#if APP_STORE
import AppKit
import TilerKit

/// Reads windows from the window server's list: owner, order and frame only.
@MainActor
struct AccessibilityWindowProvider {
    /// Smaller windows are tooltips, badges and other helpers, not something to arrange.
    static let minimumSize = CGSize(width: 120, height: 80)

    let ownPID = ProcessInfo.processInfo.processIdentifier

    func focusedWindow(of pid: pid_t) -> WindowRef? { windows(of: pid).first }

    /// Front to back, without sheets: those move with the window they belong to.
    func windows(of pid: pid_t) -> [WindowRef] {
        let owned = WindowList.onScreen().filter { $0.pid == pid && Self.isLargeEnough($0.bounds) }
        return owned.enumerated()
            .filter { index, entry in !Self.isSheet(entry, at: index, in: owned) }
            .map { WindowRef(windowID: $0.element.windowID, pid: pid) }
    }

    private static func isSheet(_ entry: WindowListEntry, at index: Int, in owned: [WindowListEntry]) -> Bool {
        owned.indices.contains(index + 1) && SheetHeuristic.isSheet(entry.bounds, over: owned[index + 1].bounds)
    }

    func window(at point: CGPoint) -> WindowRef? {
        WindowList.onScreen().first { $0.bounds.contains(point) }
            .flatMap { Self.isLargeEnough($0.bounds) ? WindowRef(windowID: $0.windowID, pid: $0.pid) : nil }
    }

    func snapshot(of window: WindowRef) -> WindowSnapshot {
        let app = window.application
        let frame = window.frame
        let isListed = windows(of: window.pid).contains(window)
        return WindowSnapshot(
            role: isListed || frame == nil ? "AXWindow" : "AXSheet",
            isFullscreen: frame.map(Self.isFullscreen) ?? false,
            frame: frame,
            bundleIdentifier: app?.bundleIdentifier,
            processIdentifier: window.pid,
            isAppHidden: app?.isHidden ?? false,
            isOwnProcess: window.pid == ownPID
        )
    }

    private static func isLargeEnough(_ bounds: CGRect) -> Bool {
        bounds.width >= minimumSize.width && bounds.height >= minimumSize.height
    }

    private static func isFullscreen(_ frame: CGRect) -> Bool {
        guard let primary = NSScreen.screens.first else { return false }
        func canonical(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX, y: primary.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
        }
        return NSScreen.screens.contains {
            FullscreenHeuristic.isFullscreen(frame, displayFrame: canonical($0.frame), visibleFrame: canonical($0.visibleFrame))
        }
    }
}
#endif
