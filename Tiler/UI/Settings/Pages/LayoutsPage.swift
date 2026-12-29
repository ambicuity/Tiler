import SwiftUI
import TilerKit

struct LayoutsPage: View {
    @Environment(AppEnvironment.self) private var env
    @State private var selection: UUID?

    var body: some View {
        let layouts = env.settings.layouts
        HStack(spacing: 0) {
            list(layouts)
                .frame(minWidth: 210, idealWidth: 230, maxWidth: 260)
            Divider()
            if let id = selection ?? layouts.first?.id, layouts.contains(where: { $0.id == id }) {
                LayoutEditorView(layoutID: id)
                    .id(id)
            } else {
                ContentUnavailableView {
                    Label("No layouts yet", systemImage: "rectangle.split.2x1")
                } description: {
                    Text("Create your first layout. Arrange a few windows the way you like, then capture them — or start from a preset.")
                } actions: {
                    newLayoutMenu
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("Layouts")
        .toolbar { newLayoutMenu }
        // Not onAppear: search can point here while this page is already open.
        .onChange(of: env.navigation.focusedLayoutID, initial: true) { _, focused in
            guard let focused else { return }
            selection = focused
            env.navigation.focusedLayoutID = nil
        }
    }

    private func list(_ layouts: [Layout]) -> some View {
        List(selection: $selection) {
            ForEach(layouts) { layout in
                HStack(spacing: 10) {
                    LayoutGlyph(layout: layout)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(layout.name).lineLimit(1)
                        Text("\(layout.regions.count) region\(layout.regions.count == 1 ? "" : "s")")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if layout.isFavorite {
                        Image(systemName: "star.fill").foregroundStyle(.yellow).accessibilityLabel("Favorite")
                    }
                }
                .tag(layout.id)
                .contextMenu {
                    Button(layout.isFavorite ? "Remove from Favorites" : "Add to Favorites") {
                        env.settings.updateLayout(layout.id) { var l = $0; l.isFavorite.toggle(); return l }
                    }
                    Button("Duplicate") { add(layout.duplicated(name: "\(layout.name) Copy")) }
                    Divider()
                    Button("Delete", role: .destructive) { delete(layout.id) }
                }
            }
            .onMove { source, destination in
                env.settings.update { config in
                    var copy = config
                    copy.layouts.move(fromOffsets: source, toOffset: destination)
                    return copy
                }
            }
        }
    }

    private var newLayoutMenu: some View {
        Menu {
            Button("Blank Layout") {
                add(Layout(name: "New Layout", regions: [LayoutRegion(name: "Main", unitRect: .full)]))
            }
            Menu("From Preset") {
                ForEach(LayoutPresets.makeDefaults()) { preset in
                    Button(preset.name) { add(preset.duplicated(name: preset.name)) }
                }
            }
            Menu("Capture Windows") {
                ForEach(env.displays.displays) { display in
                    Button("On \(display.name)") { capture(on: display) }
                }
            }
            .disabled(!env.accessibility.isGranted)
        } label: {
            Label("New Layout", systemImage: "plus")
        }
        .accessibilityLabel("New Layout")
    }

    private func add(_ layout: Layout) {
        env.settings.update { config in
            var copy = config
            copy.layouts.append(layout)
            return copy
        }
        selection = layout.id
    }

    private func capture(on display: DisplayDescriptor) {
        let name = "Captured \(Date().formatted(date: .abbreviated, time: .shortened))"
        guard let layout = env.layoutRunner.capture(on: display, name: name) else {
            env.notices.toast("No windows to capture on \(display.name).", symbol: "macwindow")
            return
        }
        add(layout)
    }

    private func delete(_ id: UUID) {
        env.settings.update { config in
            var copy = config
            copy.layouts.removeAll { $0.id == id }
            return copy.validated()
        }
        if selection == id { selection = nil }
    }
}
