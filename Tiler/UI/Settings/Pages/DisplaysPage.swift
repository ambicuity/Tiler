import AppKit
import SwiftUI
import TilerKit

struct DisplaysPage: View {
    @Environment(AppEnvironment.self) private var env
    @State private var selectedID: UInt32?

    private static let displaySettingsURL = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension")!

    var body: some View {
        let displays = env.displays.displays
        let behavior = env.settings.behavior
        Form {
            Section {
                DisplayArrangementView(
                    displays: displays,
                    excludedUUIDs: behavior.excludedDisplayUUIDs,
                    highlightedID: selectedID ?? env.displays.graph.main?.id,
                    onSelect: { selectedID = $0.id }
                )
                .frame(height: 220)
                HStack {
                    Text("Arrange displays in System Settings — Tiler follows automatically.")
                        .font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button("Displays Settings…") { NSWorkspace.shared.open(Self.displaySettingsURL) }
                }
            }

            ForEach(displays) { display in
                Section(display.name) {
                    LabeledContent("Size", value: "\(display.sizeDescription) pt · \(display.pixelSize.width) × \(display.pixelSize.height) px")
                    LabeledContent("Scale", value: display.scale >= 2 ? "Retina (×\(Int(display.scale)))" : "Standard (×1)")
                    LabeledContent("Role", value: display.isMain ? "Main display" : (display.isPortrait ? "Portrait" : "Extended"))
                    if display.rotation != 0 {
                        LabeledContent("Rotation", value: "\(Int(display.rotation))°")
                    }
                    Toggle("Tiler active on this display", isOn: Binding(
                        get: { !behavior.isDisplayExcluded(display.uuid) },
                        set: { env.setDisplay(display, excluded: !$0) }
                    ))
                }
            }

            if displays.count < 2 {
                Section {
                    ContentUnavailableView(
                        "No secondary display",
                        systemImage: "display.2",
                        description: Text("Connect another display to configure multi-display layouts.")
                    )
                }
            }

            Section("Behavior") {
                Toggle("Wrap around at the last display", isOn: env.settings.behaviorBinding(\.wrapAroundDisplays))
                Toggle("Restore windows when a display reconnects", isOn: env.settings.behaviorBinding(\.restoreWindowsOnDisplayReconnect))
            }

            let parked = env.parkedWindowCounts
            if !parked.isEmpty {
                Section("Remembered Windows") {
                    ForEach(parked, id: \.uuid) { item in
                        LabeledContent(item.name, value: "\(item.count) window\(item.count == 1 ? "" : "s") · reconnect to restore")
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Displays")
    }
}
