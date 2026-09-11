import AppKit
import SwiftUI

/// The resizable Settings window. While it is open Tiler appears in the Dock and ⌘-Tab
/// like a regular app; it returns to menu-bar-only when closed (unless "Show in Dock").
@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let onVisibilityChange: () -> Void

    init(environment: AppEnvironment, onVisibilityChange: @escaping () -> Void) {
        self.onVisibilityChange = onVisibilityChange
        let host = NSHostingController(rootView: SettingsRootView().environment(environment))
        let window = NSWindow(contentViewController: host)
        window.title = "Tiler Settings"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.toolbarStyle = .unified
        window.minSize = NSSize(width: 720, height: 520)
        window.setContentSize(NSSize(width: 920, height: 660))
        window.isReleasedWhenClosed = false
        window.identifier = NSUserInterfaceItemIdentifier("TilerSettings")
        if !window.setFrameUsingName("TilerSettings") {
            window.center()
        }
        window.setFrameAutosaveName("TilerSettings")
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) {
        nil
    }

    var isVisible: Bool { window?.isVisible ?? false }

    func show() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        onVisibilityChange()
        NSApp.activate()
    }

    func windowWillClose(_ notification: Notification) {
        Task { @MainActor [weak self] in self?.onVisibilityChange() }
    }
}
