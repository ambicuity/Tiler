#if !APP_STORE
import AppKit
import ApplicationServices
import TilerKit

/// Reads windows through Accessibility. Never reads window contents — only role,
/// state flags and frames.
@MainActor
struct AccessibilityWindowProvider {
    let ownPID = ProcessInfo.processInfo.processIdentifier

    func focusedWindow(of pid: pid_t) -> WindowRef? {
        let app = AXUIElementCreateApplication(pid)
        if let window = AX.element(app, kAXFocusedWindowAttribute) {
            return WindowRef(element: window, pid: pid)
        }
        if let window = AX.element(app, kAXMainWindowAttribute) {
            return WindowRef(element: window, pid: pid)
        }
        return windows(of: pid).first
    }

    /// The app's windows. `AXWindows` has been seen to come back empty while the same
    /// windows were still listed in `AXChildren`, so an empty list falls back to the
    /// window-role children.
    func windows(of pid: pid_t) -> [WindowRef] {
        let app = AXUIElementCreateApplication(pid)
        var elements = AX.elements(app, kAXWindowsAttribute)
        if elements.isEmpty {
            elements = AX.elements(app, kAXChildrenAttribute).filter { AX.string($0, kAXRoleAttribute) == kAXWindowRole }
        }
        return elements.map { WindowRef(element: $0, pid: pid) }
    }

    /// The window under a canonical point (hit-tests through the system-wide element).
    func window(at point: CGPoint) -> WindowRef? {
        var hit: AXUIElement?
        let status = AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit)
        guard status == .success, let hit else { return nil }
        let window: AXUIElement
        if AX.string(hit, kAXRoleAttribute) == kAXWindowRole {
            window = hit
        } else if let container = AX.element(hit, kAXWindowAttribute) {
            window = container
        } else {
            return nil
        }
        guard let pid = AX.pid(window) else { return nil }
        return WindowRef(element: window, pid: pid)
    }

    func snapshot(of window: WindowRef) -> WindowSnapshot {
        let app = NSRunningApplication(processIdentifier: window.pid)
        let element = window.element
        return WindowSnapshot(
            role: AX.string(element, kAXRoleAttribute),
            subrole: AX.string(element, kAXSubroleAttribute),
            isMinimized: AX.bool(element, kAXMinimizedAttribute) ?? false,
            isFullscreen: AX.bool(element, "AXFullScreen") ?? false,
            isPositionSettable: AX.isSettable(element, kAXPositionAttribute),
            isSizeSettable: AX.isSettable(element, kAXSizeAttribute),
            frame: AX.frame(element),
            bundleIdentifier: app?.bundleIdentifier,
            processIdentifier: window.pid,
            isAppHidden: app?.isHidden ?? false,
            isOwnProcess: window.pid == ownPID
        )
    }
}
#endif
