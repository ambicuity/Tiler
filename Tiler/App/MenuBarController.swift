import AppKit
import SwiftUI
import TilerKit

/// The status item and its Liquid Glass popover (`NSPopover` adopts the system material
/// on macOS 26). The popover's SwiftUI content reads already-computed observable state,
/// so opening it is immediate.
@MainActor
final class MenuBarController: NSObject, NSPopoverDelegate {
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private unowned let environment: AppEnvironment

    init(environment: AppEnvironment) {
        self.environment = environment
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        popover.behavior = .transient
        popover.delegate = self
        let host = NSHostingController(rootView: MenuBarView(close: { [weak self] in self?.close() }).environment(environment))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(clicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.setAccessibilityLabel("Tiler")
        }
        observeContinuously { [weak self] in self?.updateIcon() }
    }

    func show() {
        guard let button = statusItem.button else { return }
        environment.refreshCurrentWindow()
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate()
        popover.contentViewController?.view.window?.makeKey()
    }

    func close() {
        popover.performClose(nil)
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showContextMenu()
        } else if popover.isShown {
            close()
        } else {
            show()
        }
    }

    private func showContextMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Open Tiler", action: #selector(openPopover), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: environment.runtime.isPaused ? "Resume Tiler" : "Pause Tiler", action: #selector(togglePause), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Tiler", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func openPopover() { show() }
    @objc private func openSettings() { environment.openSettings(nil) }
    @objc private func togglePause() { environment.perform(.togglePause) }

    private func updateIcon() {
        let status = environment.status
        guard let button = statusItem.button else { return }
        let symbol: String = switch status {
        case .accessibilityRequired, .error: "exclamationmark.triangle"
        case .noDisplays: "rectangle.dashed"
        case .active, .paused: "rectangle.split.2x2"
        }
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Tiler — \(status.title)")
        image?.isTemplate = true
        button.image = image
        button.appearsDisabled = status != .active
        button.toolTip = "Tiler — \(status.title)"
        button.setAccessibilityValue(status.title)
    }
}
