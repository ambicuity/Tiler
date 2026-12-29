import SwiftUI
import TilerKit

struct AboutPage: View {
    @Environment(AppEnvironment.self) private var env
    @State private var confirmingReset = false
    @State private var errorMessage: String?

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 8) {
                    TilerMark(size: 64)
                    Text("Tiler").font(.title.weight(.semibold))
                    Text(version).foregroundStyle(.secondary)
                    Text("Effortless window layouts for macOS.")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            Section("Privacy") {
                Label("No account, no analytics, no advertising, no tracking.", systemImage: "hand.raised")
                Label("No network access. Information about your windows and apps never leaves your Mac.", systemImage: "lock.shield")
                Label("Settings are stored locally in Application Support.", systemImage: "square.and.arrow.down")
            }

            Section("Configuration") {
                Button("Export…") {
                    run { _ = try ConfigurationTransfer.export(env.settings.configuration) }
                }
                Button("Import…") {
                    run {
                        guard let imported = try ConfigurationTransfer.importConfiguration() else { return }
                        env.settings.replace(with: imported.value)
                        let skipped = imported.issues == 0 ? "" : " · \(imported.issues) unreadable setting\(imported.issues == 1 ? "" : "s") skipped"
                        env.notices.toast("Configuration imported\(skipped)", symbol: "square.and.arrow.down")
                    }
                }
                Button("Show Configuration File in Finder") { ConfigurationTransfer.revealConfigurationFile() }
                Button("Reset to Defaults…", role: .destructive) { confirmingReset = true }
            }

            Section {
                Toggle("Show diagnostics overlay", isOn: env.settings.binding(\.diagnosticsEnabled))
                Button("Show Onboarding Again") { env.showOnboarding() }
            } header: {
                Text("Developer")
            } footer: {
                Text("The overlay shows display frames, the window frame, cursor, snap zone, permission state and the last command. Nothing is recorded or sent anywhere.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("About")
        .confirmationDialog("Reset Tiler to its defaults?", isPresented: $confirmingReset) {
            Button("Reset", role: .destructive) {
                var fresh = TilerConfiguration.makeDefault()
                fresh.hasCompletedOnboarding = true
                env.settings.replace(with: fresh)
            }
        } message: {
            Text("All layouts, profiles, app rules and shortcuts will be replaced. Consider exporting first.")
        }
        .alert("Couldn't complete that", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func run(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
