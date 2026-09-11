import AppKit
import SwiftUI

/// Brief glass capsule near the bottom of the active display, e.g. "No movable window
/// is currently active." Also announced to VoiceOver. Hides itself after a moment via a
/// one-shot task.
@MainActor
final class ToastPresenter {
    static let visibleDuration: Duration = .milliseconds(2200)

    private let displays: DisplayManager
    private var panel: NSPanel?
    private var hideTask: Task<Void, Never>?

    init(displays: DisplayManager) {
        self.displays = displays
    }

    func show(_ message: String, symbol: String) {
        NSAccessibility.post(
            element: NSApp as Any,
            notification: .announcementRequested,
            userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.high.rawValue]
        )
        guard let display = displays.displayUnderCursor ?? displays.graph.main else { return }
        let host = NSHostingView(rootView: ToastView(message: message, symbol: symbol))
        let size = host.fittingSize
        let visible = displays.cocoaRect(display.visibleFrame)
        let frame = CGRect(x: (visible.midX - size.width / 2).rounded(), y: visible.minY + 72, width: size.width, height: size.height)

        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.contentView = host
        panel.setFrame(frame, display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: Self.visibleDuration)
            guard !Task.isCancelled else { return }
            self?.panel?.orderOut(nil)
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        return panel
    }
}

private struct ToastView: View {
    let message: String
    let symbol: String

    var body: some View {
        Label(message, systemImage: symbol)
            .font(.callout.weight(.medium))
            .lineLimit(2)
            .frame(maxWidth: 420)
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .glassEffect(.regular, in: .capsule)
            .padding(12)
            .fixedSize()
            .accessibilityHidden(true)
    }
}
