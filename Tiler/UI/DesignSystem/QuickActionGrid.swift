import SwiftUI
import TilerKit

/// The eight most common placements as glass buttons, plus layout cycling and Snap
/// Mode. Used by the menu bar popover and Overview.
struct QuickActionGrid: View {
    @Environment(AppEnvironment.self) private var env
    let perform: (TilerCommand) -> Void

    static let commands: [(TilerCommand, String)] = [
        (.snap(.leftHalf), "Left"), (.snap(.rightHalf), "Right"),
        (.snap(.topHalf), "Top"), (.snap(.bottomHalf), "Bottom"),
        (.snap(.maximize), "Maximize"), (.center, "Center"),
        (.snap(.leftTwoThirds), "⅔ Left"), (.undo, "Undo"),
    ]

    var body: some View {
        GlassEffectContainer(spacing: 6) {
            VStack(spacing: 6) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(Self.commands, id: \.0) { command, label in
                        actionButton(command, label: label)
                    }
                }
                HStack(spacing: 6) {
                    wideButton(.previousLayout, title: "Previous", symbol: "chevron.left")
                    wideButton(.snapMode, title: "Snap Mode", symbol: "rectangle.dashed")
                    wideButton(.nextLayout, title: "Next", symbol: "chevron.right")
                }
            }
        }
    }

    private func actionButton(_ command: TilerCommand, label: String) -> some View {
        let info = CommandCatalog.info(for: command)
        return Button {
            perform(command)
        } label: {
            VStack(spacing: 4) {
                if info.glyph != nil {
                    LayoutGlyph(command: command)
                } else {
                    Image(systemName: info.symbol).frame(height: TilerMetrics.glyphSize.height)
                }
                Text(label).font(.caption).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
        .buttonStyle(.glass)
        .help(helpText(info))
        .accessibilityLabel(info.title)
        .accessibilityHint(shortcutHint(command))
    }

    private func wideButton(_ command: TilerCommand, title: String, symbol: String) -> some View {
        let info = CommandCatalog.info(for: command)
        return Button {
            perform(command)
        } label: {
            Label(title, systemImage: symbol)
                .font(.callout)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .help(helpText(info))
        .accessibilityLabel(info.title)
    }

    private func helpText(_ info: CommandInfo) -> String {
        guard let combo = env.settings.activeProfile.combo(for: info.command) else { return info.title }
        return "\(info.title)  \(combo.displayString(keyName: KeyNames.name))"
    }

    private func shortcutHint(_ command: TilerCommand) -> String {
        env.settings.activeProfile.combo(for: command).map { "Shortcut: \($0.spokenDescription())" } ?? ""
    }
}
