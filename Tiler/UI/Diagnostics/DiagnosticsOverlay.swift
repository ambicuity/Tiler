import AppKit
import SwiftUI
import TilerKit

/// Developer overlay (About › Developer). Off by default. Values update from events —
/// drags and commands — never from a timer. Window titles are never shown.
@MainActor
final class DiagnosticsOverlay {
    private unowned let environment: AppEnvironment
    private var panel: NSPanel?

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    func show() {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        guard let main = environment.displays.graph.main else { return }
        let visible = environment.displays.cocoaRect(main.visibleFrame)
        let size = CGSize(width: 380, height: 250)
        panel.setFrame(CGRect(x: visible.maxX - size.width - 16, y: visible.maxY - size.height - 16, width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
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
        panel.contentView = NSHostingView(rootView: DiagnosticsView().environment(environment))
        return panel
    }
}

private struct DiagnosticsView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let runtime = env.runtime
        let graph = env.displays.graph
        let display = runtime.diagnosticDisplayID.flatMap(graph.display(withID:)) ?? env.displays.displayUnderCursor
        VStack(alignment: .leading, spacing: 4) {
            Text("Tiler Diagnostics").font(.caption.weight(.bold))
            row("Active Display", display.map { "\($0.name) (#\($0.id))" })
            row("Display Frame", display.map { format($0.frame) })
            row("Visible Frame", display.map { format($0.visibleFrame) })
            row("Window Frame", runtime.diagnosticWindowFrame.map(format))
            row("Cursor", runtime.diagnosticCursor.map { "\(Int($0.x)), \(Int($0.y))" })
            row("Snap Zone", runtime.diagnosticZone)
            row(Edition.setupPaneTitle, String(describing: env.accessibility.state))
            row("Current Command", runtime.lastCommand?.id)
            row("Displays", "\(graph.displays.count) · \(env.status.title)")
        }
        .font(.caption.monospaced())
        .padding(12)
        .frame(width: 380, height: 250, alignment: .topLeading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func row(_ title: String, _ value: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).foregroundStyle(.secondary).frame(width: 118, alignment: .leading)
            Text(value ?? "—").lineLimit(1)
        }
    }

    private func format(_ rect: CGRect) -> String {
        "\(Int(rect.minX)), \(Int(rect.minY))  \(Int(rect.width))×\(Int(rect.height))"
    }
}
