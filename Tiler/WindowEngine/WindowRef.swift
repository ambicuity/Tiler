#if !APP_STORE
import ApplicationServices
import AppKit

/// A handle to another application's window. Equality uses `CFEqual`, so two elements
/// fetched at different times for the same window compare equal — which lets undo
/// history and parked-window records key on the real window.
struct WindowRef: Hashable {
    let element: AXUIElement
    let pid: pid_t

    static func == (lhs: WindowRef, rhs: WindowRef) -> Bool {
        lhs.pid == rhs.pid && CFEqual(lhs.element, rhs.element)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(pid)
        hasher.combine(CFHash(element))
    }

    var frame: CGRect? { AX.frame(element) }

    var isResizable: Bool { AX.isSettable(element, kAXSizeAttribute) }

    /// Used only for matching rules and layouts; never logged or stored.
    var title: String? { AX.string(element, kAXTitleAttribute) }

    var application: NSRunningApplication? { NSRunningApplication(processIdentifier: pid) }

    var appName: String { application?.localizedName ?? "This app" }
}
#endif
