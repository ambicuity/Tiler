import AppKit
import Combine
import SwiftUI
import TilerKit

/// Native shortcut recorder. Click (or press Space) to record; Esc cancels; Delete clears.
/// Conflicts with other Tiler commands offer "Reassign"; macOS-reserved chords are
/// refused and never overwritten. Only one recorder records at a time, and recording
/// stops when the window loses focus.
struct ShortcutRecorderField: View {
    @Environment(AppEnvironment.self) private var env
    let command: TilerCommand
    let title: String

    @State private var isRecording = false
    @State private var monitor: Any?
    @State private var message: String?
    @State private var pendingReassign: PendingReassign?

    private struct PendingReassign: Identifiable {
        let combo: KeyCombo
        let owner: TilerCommand
        var id: String { owner.id }
    }

    private var combo: KeyCombo? { env.settings.activeProfile.combo(for: command) }

    var body: some View {
        HStack(spacing: 6) {
            if let message {
                Text(message).font(.caption).foregroundStyle(.orange).lineLimit(2)
            }
            if env.hotKeys.failures[command] != nil, !isRecording {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .help("Another app is using this shortcut, so Tiler couldn't register it.")
                    .accessibilityLabel("Shortcut unavailable: another app is using it")
            }
            Button(action: toggleRecording) {
                Group {
                    if isRecording {
                        Text("Type Shortcut…").foregroundStyle(Color.accentColor)
                    } else if let combo {
                        KeyCapsView(combo: combo)
                    } else {
                        Text("Record Shortcut").foregroundStyle(.secondary)
                    }
                }
                .frame(minWidth: 110)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Shortcut for \(title)")
            .accessibilityValue(isRecording ? "Recording" : (combo?.spokenDescription() ?? "None"))
            .accessibilityHint(isRecording ? "Press the key combination. Escape cancels." : "Records a new shortcut")

            if combo != nil, !isRecording {
                Button {
                    assign(nil)
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Clear shortcut for \(title)")
            }
        }
        .alert(item: $pendingReassign) { pending in
            let ownerTitle = CommandCatalog.info(for: pending.owner, layoutName: layoutName(for: pending.owner)).title
            return Alert(
                title: Text("This shortcut is already in use."),
                message: Text("\(pending.combo.displayString(keyName: KeyNames.name)) is already used by \(ownerTitle). Assigning it here will clear the other shortcut."),
                primaryButton: .default(Text("Reassign")) { assign(pending.combo) },
                secondaryButton: .cancel()
            )
        }
        .onChange(of: env.hotKeys.recordingOwner) { _, owner in
            // Another recorder took over.
            if isRecording, owner != command.id { abandonRecording() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            if isRecording { stopRecording() }
        }
        .onDisappear { stopRecording() }
    }

    private func toggleRecording() {
        isRecording ? stopRecording() : startRecording()
    }

    private func startRecording() {
        message = nil
        env.hotKeys.beginRecording(owner: command.id)
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let keyCode = UInt32(event.keyCode)
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let handled = MainActor.assumeIsolated { handleKey(keyCode, modifiers: ModifierSet(flags)) }
            // A recorder that lost ownership lets the key through to the new owner.
            return handled ? nil : event
        }
    }

    private func stopRecording() {
        guard isRecording || monitor != nil else { return }
        abandonRecording()
        env.hotKeys.endRecording(owner: command.id)
    }

    /// Stops listening without touching hotkey registration (used when another recorder
    /// has taken over).
    private func abandonRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        isRecording = false
    }

    /// Returns false when this recorder no longer owns recording (another recorder took
    /// over): it stops listening at once and lets the key through, synchronously —
    /// without waiting for SwiftUI to deliver the ownership change.
    private func handleKey(_ keyCode: UInt32, modifiers: ModifierSet) -> Bool {
        guard isRecording, env.hotKeys.recordingOwner == command.id else {
            abandonRecording()
            return false
        }
        if keyCode == KeyCodes.escape, modifiers.isEmpty {
            stopRecording()
            return true
        }
        if keyCode == KeyCodes.delete || keyCode == KeyCodes.forwardDelete, modifiers.isEmpty {
            stopRecording()
            assign(nil)
            return true
        }
        let candidate = KeyCombo(keyCode: keyCode, modifiers: modifiers)
        switch env.conflictDetector.conflict(for: candidate, assigningTo: command, in: env.settings.activeProfile.shortcuts) {
        case .none:
            stopRecording()
            assign(candidate)
        case let .command(owner):
            stopRecording()
            pendingReassign = PendingReassign(combo: candidate, owner: owner)
        case .system:
            message = "Used by macOS"
            NSSound.beep()
        case .invalid:
            message = "Include ⌃, ⌥ or ⌘"
            NSSound.beep()
        }
        return true
    }

    private func assign(_ newCombo: KeyCombo?) {
        message = nil
        let detector = env.conflictDetector
        env.settings.updateProfile { profile in
            guard let newCombo else { return profile.settingShortcut(nil, for: command) }
            var copy = profile
            if let updated = detector.reassigning(newCombo, to: command, in: profile.shortcuts) {
                copy.shortcuts = updated
            }
            return copy
        }
    }

    private func layoutName(for command: TilerCommand) -> String? {
        guard case let .applyLayout(id) = command else { return nil }
        return env.settings.configuration.layout(withID: id)?.name
    }
}
