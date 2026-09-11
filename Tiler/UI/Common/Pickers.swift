import AppKit
import SwiftUI
import TilerKit
import UniformTypeIdentifiers

/// Picking an application for rules and layout regions.
@MainActor
enum AppChooser {
    struct Choice: Hashable {
        let bundleIdentifier: String
        let name: String
    }

    static func chooseApplication() -> Choice? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications")
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url,
              let bundleIdentifier = Bundle(url: url)?.bundleIdentifier
        else { return nil }
        let name = FileManager.default.displayName(atPath: url.path(percentEncoded: false))
            .replacingOccurrences(of: ".app", with: "")
        return Choice(bundleIdentifier: bundleIdentifier, name: name)
    }

    /// The app's name for a bundle identifier (running, installed, or the id itself).
    static func displayName(for bundleIdentifier: String) -> String {
        if let name = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first?.localizedName {
            return name
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            return FileManager.default.displayName(atPath: url.path(percentEncoded: false)).replacingOccurrences(of: ".app", with: "")
        }
        return bundleIdentifier
    }

    static var runningApplications: [Choice] {
        let own = ProcessInfo.processInfo.processIdentifier
        let choices = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != own }
            .compactMap { app in app.bundleIdentifier.map { Choice(bundleIdentifier: $0, name: app.localizedName ?? $0) } }
        return Array(Set(choices)).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

/// Available display targets, including a remembered display that is disconnected.
@MainActor
func displayTargetOptions(_ env: AppEnvironment, including current: DisplayTarget?) -> [DisplayTarget] {
    var options: [DisplayTarget] = [.active, .main, .secondary]
    options += env.displays.displays.map { DisplayTarget.specific(uuid: $0.uuid, name: $0.name) }
    if let current, !options.contains(current) {
        options.append(current)
    }
    return options
}

struct DisplayTargetPicker: View {
    @Environment(AppEnvironment.self) private var env
    let title: String
    @Binding var selection: DisplayTarget

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(displayTargetOptions(env, including: selection), id: \.self) { target in
                Text(label(for: target)).tag(target)
            }
        }
    }

    private func label(for target: DisplayTarget) -> String {
        if case let .specific(uuid, name) = target, env.displays.graph.display(withUUID: uuid) == nil {
            return "\(name) (not connected)"
        }
        return target.title
    }
}
