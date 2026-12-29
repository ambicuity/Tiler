#if APP_STORE
import AppKit

/// A handle to another application's window: its window-server number, which stays the
/// same for as long as the window exists.
struct WindowRef: Hashable {
    let windowID: CGWindowID
    let pid: pid_t

    /// Reading bounds needs no permission.
    var frame: CGRect? {
        let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], windowID) as? [[String: Any]]
        guard let bounds = list?.first?["kCGWindowBounds"] as? NSDictionary else { return nil }
        return CGRect(dictionaryRepresentation: bounds)
    }

    /// Can't be asked in the sandbox. Windows that refuse a size are aligned afterwards.
    var isResizable: Bool { true }

    /// Reading titles would need Screen Recording access, which Tiler doesn't request.
    var title: String? { nil }

    var application: NSRunningApplication? { NSRunningApplication(processIdentifier: pid) }

    var appName: String { application?.localizedName ?? "This app" }
}
#endif
