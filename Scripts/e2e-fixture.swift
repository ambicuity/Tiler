// A tiny app the end-to-end runner drives instead of the user's own windows.
// Built by Scripts/e2e.swift into a temporary .app (bundle id app.tiler.e2e-fixture).
//
// Windows:
//   "Tiler E2E Main"    — ordinary resizable window (800×500)
//   "Tiler E2E MinSize" — resizable, but at least 700×300 (like Terminal/iTerm clamping)
//   "Tiler E2E Fixed"   — not resizable (600×400)
import AppKit

final class FixtureDelegate: NSObject, NSApplicationDelegate {
    var windows: [NSWindow] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        windows = [
            makeWindow("Tiler E2E Fixed", NSRect(x: 360, y: 260, width: 600, height: 400), resizable: false),
            makeWindow("Tiler E2E MinSize", NSRect(x: 300, y: 220, width: 760, height: 480), resizable: true, minimum: NSSize(width: 700, height: 300)),
            makeWindow("Tiler E2E Main", NSRect(x: 240, y: 180, width: 800, height: 500), resizable: true),
        ]
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func makeWindow(_ title: String, _ rect: NSRect, resizable: Bool, minimum: NSSize? = nil) -> NSWindow {
        var style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable]
        if resizable { style.insert(.resizable) }
        let window = NSWindow(contentRect: rect, styleMask: style, backing: .buffered, defer: false)
        window.title = title
        // The runner finds windows by accessibility identifier: this unbundled-signature
        // fixture's windows report the process name as their AX title.
        window.setAccessibilityIdentifier(title)
        window.isReleasedWhenClosed = false
        if let minimum { window.contentMinSize = minimum }
        window.makeKeyAndOrderFront(nil)
        return window
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = FixtureDelegate()
app.delegate = delegate
app.run()
