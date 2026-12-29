import AppKit
import SwiftUI
import TilerKit

struct AccessibilityPage: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var testResult: String?
    @State private var isTesting = false

    var body: some View {
        let granted = env.accessibility.isGranted
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: granted ? "checkmark.shield.fill" : "lock.shield")
                        .font(.largeTitle)
                        .foregroundStyle(granted ? .green : .red)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(granted ? "Tiler can arrange windows" : Edition.offTitle)
                            .font(.title3.weight(.semibold))
                        Text(granted
                             ? Edition.grantedMessage
                             : Edition.missingMessage)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack {
                    if granted {
                        #if !APP_STORE
                        Button(Edition.setupButton) { env.accessibility.openSystemSettings() }
                        #endif
                    } else {
                        Button(Edition.setupButton) {
                            env.accessibility.requestPermission()
                            env.accessibility.openSystemSettings()
                        }
                        .buttonStyle(.glassProminent)
                    }
                    Button("Check Again") { env.accessibility.refresh() }
                }
                if !granted, env.accessibility.suggestsReAdding {
                    Text(AccessibilityManager.reAddHint)
                        .font(.callout)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section(Edition.whyHeader) {
                Label(Edition.whyMessage, systemImage: "macwindow")
                Label(Edition.whySymbolText, systemImage: "lock.shield")
                Label("Tiler needs no network access. Nothing about your windows leaves this Mac.", systemImage: "hand.raised")
                Label(Edition.permissions, systemImage: "checkmark.circle")
            }

            Section {
                Button(isTesting ? "Testing…" : "Test Window Movement") {
                    isTesting = true
                    Task {
                        let moved = await env.executor.testWindowMovement()
                        testResult = moved
                            ? "Moved the frontmost window to the left half and back."
                            : "Open a regular app window, then try again."
                        isTesting = false
                    }
                }
                .disabled(!granted || isTesting)
                if let testResult {
                    Text(testResult).font(.callout).foregroundStyle(.secondary)
                }
            } header: {
                Text("Try It")
            } footer: {
                Text("Moves the window of \(env.runtime.lastExternalApp?.localizedName ?? "the app you used last") and then puts it back.")
            }

            Section("Your Accessibility Settings") {
                LabeledContent("Reduce Motion", value: reduceMotion ? "On — previews appear without animation" : "Off")
                LabeledContent("Reduce Transparency", value: reduceTransparency ? "On — previews use outlines" : "Off")
                LabeledContent("Increase Contrast", value: contrast == .increased ? "On — stronger preview edges" : "Off")
                LabeledContent("VoiceOver", value: NSWorkspace.shared.isVoiceOverEnabled ? "On — snap targets are announced" : "Off")
            }

            Section("Keyboard") {
                Text("Every Tiler action works from the keyboard.").foregroundStyle(.secondary)
                keyRow("Snap Mode — pick a zone with number keys", .snapMode)
                keyRow("Command Palette — search every action", .commandPalette)
                keyRow("Undo Last Tiling", .undo)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Edition.setupPaneTitle)
        .onAppear { env.accessibility.refresh() }
    }

    private func keyRow(_ title: String, _ command: TilerCommand) -> some View {
        LabeledContent(title) {
            if let combo = env.settings.activeProfile.combo(for: command) {
                KeyCapsView(combo: combo)
            } else {
                Text("Not set").foregroundStyle(.secondary)
            }
        }
    }
}
