import SwiftUI
import TilerKit

struct ProfilesPage: View {
    @Environment(AppEnvironment.self) private var env
    @State private var confirmingDelete = false

    private static let symbols = ["person.crop.rectangle.stack"] + Profile.suggestions.map(\.symbol)

    var body: some View {
        let config = env.settings.configuration
        let active = config.activeProfile
        Form {
            Section {
                Text("A profile bundles app rules, shortcuts and behavior. Layouts are shared by every profile. Profiles are stored only on this Mac.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section("Profiles") {
                ForEach(config.profiles) { profile in
                    HStack {
                        Label(profile.name, systemImage: profile.symbol)
                        Spacer()
                        if profile.id == config.activeProfileID {
                            Label("Active", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                                .labelStyle(.titleAndIcon)
                        } else {
                            Button("Make Active") { env.switchProfile(to: profile.id) }
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                Menu("New Profile") {
                    ForEach(Profile.suggestions, id: \.name) { suggestion in
                        Button {
                            create(name: suggestion.name, symbol: suggestion.symbol)
                        } label: {
                            Label(suggestion.name, systemImage: suggestion.symbol)
                        }
                    }
                    Divider()
                    Button("Custom") { create(name: "New Profile", symbol: "person.crop.rectangle.stack") }
                }
                .fixedSize()
            }

            Section("\(active.name) Profile") {
                TextField("Name", text: Binding(
                    get: { active.name },
                    set: { name in env.settings.updateProfile { var p = $0; p.name = name; return p } }
                ))
                Picker("Symbol", selection: Binding(
                    get: { active.symbol },
                    set: { symbol in env.settings.updateProfile { var p = $0; p.symbol = symbol; return p } }
                )) {
                    ForEach(Self.symbols, id: \.self) { Label($0, systemImage: $0).labelStyle(.iconOnly).tag($0) }
                }
                Picker("Default layout", selection: Binding<UUID?>(
                    get: { active.defaultLayoutID },
                    set: { id in env.settings.updateProfile { var p = $0; p.defaultLayoutID = id; return p } }
                )) {
                    Text("None").tag(UUID?.none)
                    ForEach(config.layouts) { Text($0.name).tag(Optional($0.id)) }
                }
                LabeledContent("App rules", value: "\(active.appRules.count)")
                LabeledContent("Shortcuts", value: "\(active.shortcuts.count)")
                Button("Delete Profile…", role: .destructive) { confirmingDelete = true }
                    .disabled(config.profiles.count < 2)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Profiles")
        .confirmationDialog("Delete the “\(active.name)” profile?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) { deleteActive() }
        } message: {
            Text("Its app rules and shortcuts will be removed. Layouts are not affected.")
        }
    }

    private func create(name: String, symbol: String) {
        env.settings.update { config in
            var copy = config
            let profile = config.activeProfile.duplicated(name: name, symbol: symbol)
            copy.profiles.append(profile)
            copy.activeProfileID = profile.id
            return copy
        }
    }

    private func deleteActive() {
        env.settings.update { config in
            guard config.profiles.count > 1 else { return config }
            var copy = config
            copy.profiles.removeAll { $0.id == config.activeProfileID }
            copy.activeProfileID = copy.profiles[0].id
            return copy
        }
    }
}
