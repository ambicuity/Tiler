import SwiftUI
import TilerKit

struct AppearancePage: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let settings = env.settings
        Form {
            Section {
                Picker("Appearance", selection: settings.appearanceBinding(\.theme)) {
                    ForEach(AppearanceSettings.Theme.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            } footer: {
                Text("Tiler always follows your Accent Color and Increase Contrast settings.")
            }

            Section("Snap Preview") {
                Picker("Style", selection: settings.appearanceBinding(\.previewStyle)) {
                    ForEach(AppearanceSettings.PreviewStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Toggle("Show size while dragging", isOn: settings.appearanceBinding(\.showSizeInPreview))
                PreviewSample(style: reduceTransparency ? .outline : settings.appearance.previewStyle)
                    .frame(height: 120)
                if reduceTransparency {
                    Text("Reduce Transparency is on, so previews use the outline style.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }

            Section {
                Picker("Animation", selection: settings.appearanceBinding(\.motion)) {
                    ForEach(AppearanceSettings.MotionStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            } header: {
                Text("Motion")
            } footer: {
                Text(reduceMotion
                     ? "Reduce Motion is on — Tiler removes non-essential movement."
                     : "Windows are always placed instantly; animation only affects previews and panels.")
            }

            Section("App") {
                Toggle("Show Tiler in the Dock", isOn: settings.appearanceBinding(\.showInDock))
                Toggle("Show Settings when Tiler opens", isOn: settings.appearanceBinding(\.showSettingsOnLaunch))
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Appearance")
    }
}

/// A live sample of the snap preview style.
private struct PreviewSample: View {
    let style: AppearanceSettings.PreviewStyle

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        HStack(spacing: 10) {
            Group {
                switch style {
                case .glass:
                    shape.fill(.clear)
                        .glassEffect(.regular.tint(Color.accentColor.opacity(0.22)), in: shape)
                case .outline:
                    shape.fill(Color.accentColor.opacity(0.16))
                        .overlay(shape.strokeBorder(Color.accentColor, lineWidth: 2))
                }
            }
            .overlay(alignment: .bottomLeading) {
                Text("Left Half  ·  756 × 879").font(.callout.weight(.semibold)).padding(10)
            }
            shape.fill(.quaternary)
        }
        .padding(10)
        .background(.quinary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of the \(style.title) snap preview style")
    }
}
