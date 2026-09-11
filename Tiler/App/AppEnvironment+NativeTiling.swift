import AppKit
import TilerKit

extension AppEnvironment {
    static let nativeTilingNoticeID = "native-tiling"
    static let otherWindowManagersNoticeID = "other-window-managers"

    /// Warns when macOS's own edge tiling would compete with Tiler's drag-to-snap. Runs at
    /// launch, when drag-to-snap is switched on, and whenever Tiler becomes active (the
    /// user may just have changed it in Desktop & Dock).
    func checkNativeTiling() {
        guard settings.behavior.dragToSnapEnabled, NativeTiling.isEdgeDragTilingEnabled else {
            notices.dismiss(Self.nativeTilingNoticeID)
            return
        }
        notices.post(.init(
            id: Self.nativeTilingNoticeID,
            kind: .warning,
            title: "macOS window tiling is also on",
            message: "macOS and Tiler both respond when you drag a window to a screen edge. Turn off “Drag windows to screen edges to tile” in Desktop & Dock for predictable snapping.",
            action: .openDesktopSettings
        ))
    }

    /// Other window managers grab the same shortcuts and drags.
    func checkOtherWindowManagers() {
        let running = NSWorkspace.shared.runningApplications
            .compactMap { $0.bundleIdentifier.flatMap { KnownApps.otherWindowManagers[$0] } }
        guard !running.isEmpty else {
            notices.dismiss(Self.otherWindowManagersNoticeID)
            return
        }
        let names = Array(Set(running)).sorted().joined(separator: ", ")
        notices.post(.init(
            id: Self.otherWindowManagersNoticeID,
            kind: .warning,
            title: "\(names) is also running",
            message: "Two window managers respond to the same shortcuts and drags. Quit \(names), or turn off its shortcuts, for predictable results.",
            action: nil
        ))
    }
}
