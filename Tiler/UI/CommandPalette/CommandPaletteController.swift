import AppKit
import Observation
import SwiftUI
import TilerKit

/// One searchable entry: an action, layout, profile or settings page.
struct PaletteItem: Identifiable {
    enum Kind: String {
        case action = "Action", layout = "Layout", profile = "Profile", settings = "Settings"
    }

    let id: String
    let title: String
    let kind: Kind
    let symbol: String
    let glyph: [UnitRect]?
    let combo: KeyCombo?
    let keywords: [String]
    let run: @MainActor () -> Void
}

@MainActor
@Observable
final class CommandPaletteModel {
    var query = "" {
        didSet { selected = 0 }
    }
    var selected = 0
    var items: [PaletteItem] = []
    var targetName: String?

    var results: [PaletteItem] {
        FuzzyMatcher.rank(items, query: query) { ($0.title, $0.keywords + [$0.kind.rawValue]) }
    }

    func moveSelection(by offset: Int) {
        let count = results.count
        guard count > 0 else { return }
        selected = min(max(selected + offset, 0), count - 1)
    }
}

/// ⌃⌥/ — search every action, layout, profile and settings page.
@MainActor
final class CommandPaletteController {
    static let size = CGSize(width: 600, height: 430)

    private unowned let environment: AppEnvironment
    private let model = CommandPaletteModel()
    private var panel: FloatingPanel?
    private var monitor: Any?
    private var target: WindowRef?
    private var isClosing = false

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    func show(target: WindowRef?) {
        self.target = target
        model.query = ""
        model.items = makeItems()
        model.targetName = target?.appName

        let panel = self.panel ?? FloatingPanel(contentRect: .zero)
        self.panel = panel
        panel.onCancel = { [weak self] in self?.close(run: nil) }
        panel.onResignKey = { [weak self] in self?.close(run: nil) }
        panel.contentView = NSHostingView(rootView: CommandPaletteView(model: model) { [weak self] item in
            self?.close(run: item)
        }.environment(environment))

        let display = environment.displays.displayUnderCursor ?? environment.displays.graph.main
        let visible = display.map { environment.displays.cocoaRect($0.visibleFrame) } ?? NSScreen.main?.visibleFrame ?? .zero
        panel.setFrame(CGRect(
            x: (visible.midX - Self.size.width / 2).rounded(),
            y: (visible.maxY - visible.height * 0.22 - Self.size.height).rounded(),
            width: Self.size.width, height: Self.size.height
        ), display: true)
        isClosing = false
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        installKeyMonitor()
    }

    private func installKeyMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let code = UInt32(event.keyCode)
            let handled = MainActor.assumeIsolated { self?.handleKey(code) ?? false }
            return handled ? nil : event
        }
    }

    private func handleKey(_ code: UInt32) -> Bool {
        switch code {
        case KeyCodes.upArrow: model.moveSelection(by: -1)
        case KeyCodes.downArrow: model.moveSelection(by: 1)
        case KeyCodes.returnKey, 76:
            let results = model.results
            close(run: results.indices.contains(model.selected) ? results[model.selected] : nil)
        case KeyCodes.escape: close(run: nil)
        default: return false
        }
        return true
    }

    private func close(run item: PaletteItem?) {
        guard !isClosing else { return }
        isClosing = true
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        panel?.orderOut(nil)
        guard let item else {
            if target != nil { environment.runtime.reactivateLastExternalApp() }
            return
        }
        if item.kind == .action || item.kind == .layout {
            environment.runtime.reactivateLastExternalApp()
        }
        item.run()
    }

    private func makeItems() -> [PaletteItem] {
        let env = environment
        let profile = env.settings.activeProfile
        let actions = CommandCatalog.standardCommands.filter { $0 != .commandPalette }.map { command -> PaletteItem in
            let info = CommandCatalog.info(for: command)
            return PaletteItem(
                id: command.id, title: info.title, kind: .action, symbol: info.symbol,
                glyph: info.glyph.map { [$0] }, combo: profile.combo(for: command), keywords: info.keywords
            ) { [weak self] in env.perform(command, target: self?.target) }
        }
        let layouts = env.settings.layouts.map { layout in
            PaletteItem(
                id: "layout-\(layout.id)", title: layout.name, kind: .layout, symbol: layout.symbol,
                glyph: layout.regions.map(\.unitRect), combo: profile.combo(for: .applyLayout(layout.id)),
                keywords: layout.regions.map(\.displayName)
            ) { env.perform(.applyLayout(layout.id)) }
        }
        let profiles = env.settings.configuration.profiles.map { item in
            PaletteItem(
                id: "profile-\(item.id)", title: "Switch to \(item.name)", kind: .profile, symbol: item.symbol,
                glyph: nil, combo: nil, keywords: ["profile"]
            ) { env.switchProfile(to: item.id) }
        }
        let panes = SettingsPane.allCases.map { pane in
            PaletteItem(
                id: "pane-\(pane.rawValue)", title: "Open \(pane.title) Settings", kind: .settings, symbol: pane.symbol,
                glyph: nil, combo: nil, keywords: ["settings", "preferences"]
            ) { env.openSettings(pane) }
        }
        return layouts + actions + profiles + panes
    }
}
