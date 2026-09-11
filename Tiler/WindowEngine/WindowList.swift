import CoreGraphics
import Foundation
import TilerKit

/// On-screen windows from the window server, front to back.
///
/// Only bounds, owner pid and window number are read — these need no Screen Recording
/// permission. Window names are never requested.
struct WindowListEntry: Equatable {
    let windowID: CGWindowID
    let pid: pid_t
    let bounds: CGRect
    let zOrder: Int
}

enum WindowList {
    static func onScreen() -> [WindowListEntry] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let raw = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
        var entries: [WindowListEntry] = []
        for info in raw {
            guard (info["kCGWindowLayer"] as? Int) == 0,
                  let pid = info["kCGWindowOwnerPID"] as? pid_t,
                  let number = info["kCGWindowNumber"] as? CGWindowID,
                  let boundsInfo = info["kCGWindowBounds"] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsInfo),
                  (info["kCGWindowAlpha"] as? Double ?? 1) > 0.01,
                  bounds.width > 1, bounds.height > 1
            else { continue }
            entries.append(WindowListEntry(windowID: number, pid: pid, bounds: bounds, zOrder: entries.count))
        }
        return entries
    }

    /// The window-server id of a window, matched by owner and frame. While a window is
    /// being dragged the window server's origin can lag the AX frame, but the size is
    /// stable, so size is the fallback (frontmost match wins).
    static func windowID(pid: pid_t, frame: CGRect, in entries: [WindowListEntry] = onScreen()) -> CGWindowID? {
        let owned = entries.filter { $0.pid == pid }
        return owned.first { WindowGeometry.approximatelyEqual($0.bounds, frame) }?.windowID
            ?? owned.first { abs($0.bounds.width - frame.width) <= 2 && abs($0.bounds.height - frame.height) <= 2 }?.windowID
    }
}
