import Foundation
import TilerKit

struct SettingsSearchResult: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let symbol: String
    let pane: SettingsPane
    var layoutID: UUID?
    var ruleID: UUID?
}

/// Finds settings, layouts, app rules, profiles and shortcuts by name.
enum SettingsSearch {
    private static let staticEntries: [(title: String, keywords: [String], pane: SettingsPane)] = [
        ("Snap by dragging windows", ["drag", "edge", "mouse"], .behavior),
        ("Ignored apps", ["ignore", "exclude", "disable", "vm", "remote"], .apps),
        ("Restore size when dragging out of a zone", ["unsnap", "restore", "size"], .behavior),
        ("Pressing a half again cycles sizes", ["repeat", "cycle", "two thirds", "third"], .behavior),
        ("Corner snapping", ["quarter", "corner"], .behavior),
        ("Top edge action", ["maximize", "top"], .behavior),
        ("Bottom edge action", ["thirds", "bottom"], .behavior),
        ("Activation distance", ["sensitivity", "threshold"], .behavior),
        ("Smart Snap", ["suggest", "complement", "split"], .behavior),
        ("Gap between windows", ["spacing", "gap", "padding"], .behavior),
        ("Margin from screen edge", ["spacing", "margin", "inset"], .behavior),
        ("Snap preview", ["highlight", "overlay", "zone"], .behavior),
        ("Launch at login", ["startup", "login", "boot"], .behavior),
        ("Apply app rules", ["automation", "rules"], .apps),
        ("Theme", ["dark", "light", "appearance", "mode"], .appearance),
        ("Preview style", ["glass", "outline", "transparency"], .appearance),
        ("Animation", ["motion", "animation"], .appearance),
        ("Show in Dock", ["dock", "icon"], .appearance),
        ("Wrap around displays", ["monitor", "screen", "cycle"], .displays),
        ("Restore windows when a display reconnects", ["monitor", "reconnect", "park"], .displays),
        ("Pause on a display", ["exclude", "monitor", "disable"], .displays),
        ("Accessibility permission", ["privacy", "security", "permission"], .accessibility),
        ("Test window movement", ["test", "try"], .accessibility),
        ("Export configuration", ["backup", "export", "file"], .about),
        ("Import configuration", ["restore", "import", "file"], .about),
        ("Developer diagnostics", ["debug", "diagnostic", "overlay"], .about),
        ("Reset to defaults", ["reset", "factory"], .about),
    ]

    static func results(for query: String, configuration: TilerConfiguration, limit: Int = 30) -> [SettingsSearchResult] {
        var candidates: [(result: SettingsSearchResult, keywords: [String])] = staticEntries.map {
            (SettingsSearchResult(id: "setting-\($0.title)", title: $0.title, subtitle: $0.pane.title, symbol: $0.pane.symbol, pane: $0.pane), $0.keywords)
        }
        candidates += configuration.layouts.map { layout in
            (SettingsSearchResult(id: "layout-\(layout.id)", title: layout.name, subtitle: "Layout · \(layout.summary)", symbol: layout.symbol, pane: .layouts, layoutID: layout.id),
             layout.regions.map(\.displayName))
        }
        candidates += configuration.activeProfile.appRules.map { rule in
            (SettingsSearchResult(id: "rule-\(rule.id)", title: rule.appName, subtitle: "App rule", symbol: "app.badge", pane: .apps, ruleID: rule.id),
             [rule.bundleIdentifier])
        }
        candidates += configuration.profiles.map { profile in
            (SettingsSearchResult(id: "profile-\(profile.id)", title: profile.name, subtitle: "Profile", symbol: profile.symbol, pane: .profiles), ["profile"])
        }
        candidates += CommandCatalog.standardCommands.map { command in
            let info = CommandCatalog.info(for: command)
            return (SettingsSearchResult(id: "command-\(command.id)", title: info.title, subtitle: "Shortcut", symbol: info.symbol, pane: .shortcuts),
                    info.keywords + ["shortcut", "keyboard"])
        }
        let ranked = FuzzyMatcher.rank(candidates, query: query) { ($0.result.title, $0.keywords) }
        return ranked.prefix(limit).map(\.result)
    }
}
