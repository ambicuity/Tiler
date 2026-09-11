import AppKit
import SwiftUI

@MainActor
final class OnboardingWindowController: NSWindowController, NSWindowDelegate {
    private let onVisibilityChange: () -> Void

    init(environment: AppEnvironment, onVisibilityChange: @escaping () -> Void) {
        self.onVisibilityChange = onVisibilityChange
        let host = NSHostingController(rootView: OnboardingView().environment(environment))
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "Welcome to Tiler"
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 580, height: 580))
        window.center()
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
