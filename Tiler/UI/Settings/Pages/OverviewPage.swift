import SwiftUI
import TilerKit

struct OverviewPage: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    TilerMark(size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tiler").font(.title.weight(.semibold))
                        Text("Effortless window layouts for macOS.").foregroundStyle(.secondary)
                    }
                    Spacer()
                    StatusBadge(status: env.status)
                }
                if !env.accessibility.isGranted {
                    PermissionCallout()
                }
            }

            if !env.notices.notices.isEmpty {
                Section("Notices") {
                    ForEach(env.notices.notices) { NoticeRow(notice: $0) }
                }
            }

            if env.accessibility.isGranted {
                Section {
                    QuickActionGrid { env.perform($0) }
                } header: {
                    Text("Quick Actions")
                } footer: {
                    Text("Acts on the frontmost window of \(env.runtime.lastExternalApp?.localizedName ?? "the app you were using").")
                }
            }

            Section("Displays") {
                DisplayArrangementView(
                    displays: env.displays.displays,
                    excludedUUIDs: env.settings.behavior.excludedDisplayUUIDs,
                    highlightedID: env.displays.graph.main?.id
                )
                .frame(height: 150)
                Button("Manage Displays…") { env.navigation.selection = .displays }
            }

            Section("Favorite Layouts") {
                let favorites = env.settings.configuration.favoriteLayouts
                if favorites.isEmpty {
                    Button("Create your first layout.") { env.navigation.selection = .layouts }
                }
                ForEach(favorites) { layout in
                    LabeledContent {
                        Button("Apply") { env.perform(.applyLayout(layout.id)) }
                            .disabled(!env.accessibility.isGranted)
                            .accessibilityLabel("Apply \(layout.name)")
                    } label: {
                        HStack(spacing: 10) {
                            LayoutGlyph(layout: layout)
                            VStack(alignment: .leading) {
                                Text(layout.name)
                                Text(layout.summary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                }
            }

            Section("Get Started") {
                Label("Drag a window toward an edge or corner of the screen.", systemImage: "cursorarrow.motionlines")
                Label {
                    HStack {
                        Text("Use shortcuts for instant placement.")
                        if let combo = env.settings.activeProfile.combo(for: .snap(.leftHalf)) {
                            KeyCapsView(combo: combo, compact: true)
                        }
                    }
                } icon: {
                    Image(systemName: "keyboard")
                }
                Label("Build complete layouts for your workflow.", systemImage: "rectangle.split.3x1")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Overview")
    }
}
