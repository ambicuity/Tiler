import AppKit
import TilerKit
import UniformTypeIdentifiers

/// Export and import of the whole configuration as a local JSON file.
@MainActor
enum ConfigurationTransfer {
    /// Returns false when the user cancelled.
    static func export(_ configuration: TilerConfiguration) throws -> Bool {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Tiler Configuration.json"
        panel.message = "Zones, layouts, rules and shortcuts stay on this Mac unless you export them."
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        try ConfigurationCoder.encode(configuration).write(to: url, options: .atomic)
        return true
    }

    /// Returns nil when the user cancelled. `issues` counts entries that couldn't be read.
    static func importConfiguration() throws -> (value: TilerConfiguration, issues: Int)? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        let data = try Data(contentsOf: url)
        return try DecodingIssues.counting { try ConfigurationCoder.decode(data) }
    }

    static func revealConfigurationFile() {
        guard let store = try? FileConfigurationStore.applicationSupport() else { return }
        NSWorkspace.shared.activateFileViewerSelecting([store.fileURL])
    }
}
