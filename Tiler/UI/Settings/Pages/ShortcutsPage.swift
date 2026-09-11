import SwiftUI
import TilerKit

struct ShortcutsPage: View {
    @Environment(AppEnvironment.self) private var env
    @State private var confirmingReset = false

    var body: some View {
        Form {
            Section {
                Text("Shortcuts belong to the “\(env.settings.activeProfile.name)” profile. Tiler never overwrites shortcuts reserved by macOS.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(CommandCategory.allCases.filter { $0 != .layouts }) { category in
                let commands = CommandCatalog.standardCommands.filter { CommandCatalog.info(for: $0).category == category }
                if !commands.isEmpty {
                    Section(category.title) {
                        ForEach(commands, id: \.id) { command in
                            row(command, title: CommandCatalog.info(for: command).title, glyph: CommandCatalog.info(for: command).glyph.map { [$0] })
                        }
                    }
                }
            }
            Section("Layouts") {
                row(.nextLayout, title: "Next Layout", glyph: nil)
                row(.previousLayout, title: "Previous Layout", glyph: nil)
                ForEach(env.settings.layouts) { layout in
                    row(.applyLayout(layout.id), title: layout.name, glyph: layout.regions.map(\.unitRect))
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Shortcuts")
        .toolbar {
            Button("Restore Defaults") { confirmingReset = true }
        }
        .confirmationDialog("Restore the default shortcuts?", isPresented: $confirmingReset) {
            Button("Restore Defaults", role: .destructive) {
                env.settings.updateProfile { profile in
                    var copy = profile
                    copy.shortcuts = DefaultShortcuts.bindings()
                    return copy
                }
            }
        } message: {
            Text("Custom shortcuts in this profile, including layout shortcuts, will be replaced.")
        }
        .onAppear { env.refreshSystemShortcuts() }
    }

    private func row(_ command: TilerCommand, title: String, glyph: [UnitRect]?) -> some View {
        LabeledContent {
            ShortcutRecorderField(command: command, title: title)
        } label: {
            HStack(spacing: 10) {
                if let glyph {
                    LayoutGlyph(regions: glyph)
                } else {
                    Image(systemName: CommandCatalog.info(for: command).symbol)
                        .frame(width: TilerMetrics.glyphSize.width)
                        .foregroundStyle(.secondary)
                }
                Text(title)
            }
        }
    }
}
