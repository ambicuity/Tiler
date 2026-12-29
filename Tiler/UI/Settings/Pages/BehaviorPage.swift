import SwiftUI
import TilerKit

struct BehaviorPage: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let settings = env.settings
        let behavior = settings.behavior
        let loginItem = env.loginItem
        Form {
            Section("Dragging") {
                Toggle("Snap by dragging windows", isOn: settings.behaviorBinding(\.dragToSnapEnabled))
                if !Edition.canReadNativeTiling {
                    LabeledContent("If macOS also tiles windows at screen edges, turn that off") {
                        Button("Open Desktop & Dock Settings") { NativeTiling.openDesktopSettings() }
                    }
                }
                if behavior.dragToSnapEnabled, NativeTiling.isEdgeDragTilingEnabled {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("macOS window tiling is also on", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                        Text("macOS and Tiler both respond when you drag a window to a screen edge. For predictable snapping, turn off “Drag windows to screen edges to tile” and “Drag windows to menu bar to fill screen” in Desktop & Dock.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Open Desktop & Dock Settings") { NativeTiling.openDesktopSettings() }
                    }
                }
                Group {
                    Toggle("Snap to screen edges", isOn: settings.behaviorBinding(\.snap.edgeSnappingEnabled))
                    Toggle("Snap to corners", isOn: settings.behaviorBinding(\.snap.cornerSnappingEnabled))
                    Picker("Top edge", selection: settings.behaviorBinding(\.snap.topEdgeAction)) {
                        ForEach(TopEdgeAction.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Picker("Bottom edge", selection: settings.behaviorBinding(\.snap.bottomEdgeAction)) {
                        ForEach(BottomEdgeAction.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    sliderRow("Activation distance", value: settings.behaviorBinding(\.snap.activationDistance),
                              range: SnapConfiguration.activationDistanceRange, step: 1, unit: "pt")
                    sliderRow("Corner size", value: settings.behaviorBinding(\.snap.cornerSize),
                              range: SnapConfiguration.cornerSizeRange, step: 4, unit: "pt")
                    Toggle("Show preview while dragging", isOn: settings.behaviorBinding(\.showSnapPreview))
                    sliderRow("Preview delay", value: Binding(
                        get: { behavior.previewDelay * 1000 },
                        set: { value in settings.updateBehavior { var b = $0; b.previewDelay = value / 1000; return b } }
                    ), range: 0...600, step: 20, unit: "ms")
                    Toggle(isOn: settings.behaviorBinding(\.snap.smartSnapEnabled)) {
                        Text("Smart Snap")
                        Text("Next to a tiled window, suggests the space that's left (for example 60 / 40).")
                    }
                    Toggle("Thirds follow portrait displays", isOn: settings.behaviorBinding(\.snap.thirdsFollowOrientation))
                    if Edition.supportsRestoreOnUnsnap {
                        Toggle(isOn: settings.behaviorBinding(\.restoreSizeOnUnsnap)) {
                            Text("Restore size when dragging a window out of its zone")
                            Text("A snapped window gets back the size it had before Tiler placed it.")
                        }
                    }
                }
                .disabled(!behavior.dragToSnapEnabled)
            }

            Section("Keyboard") {
                Toggle(isOn: settings.behaviorBinding(\.cycleSizesOnRepeat)) {
                    Text("Pressing a half again cycles ½ → ⅔ → ⅓")
                    Text("For example, ⌃⌥← twice makes the window two thirds wide.")
                }
            }

            Section {
                Stepper(value: settings.behaviorBinding(\.windowGap), in: BehaviorSettings.gapRange, step: 2) {
                    LabeledContent("Gap between windows", value: "\(Int(behavior.windowGap)) pt")
                }
                Stepper(value: settings.behaviorBinding(\.edgeMargin), in: BehaviorSettings.marginRange, step: 2) {
                    LabeledContent("Margin from screen edge", value: "\(Int(behavior.edgeMargin)) pt")
                }
            } header: {
                Text("Spacing")
            } footer: {
                Text("Applies to snapping, layouts and app rules alike.")
            }

            Section("App Rules") {
                Toggle("Apply app rules", isOn: settings.behaviorBinding(\.appRulesEnabled))
                Button("Edit App Rules…") { env.navigation.selection = .apps }
            }

            Section("Startup") {
                Toggle("Launch Tiler at login", isOn: Binding(get: { loginItem.isEnabled }, set: { loginItem.setEnabled($0) }))
                if loginItem.needsApproval {
                    LabeledContent("Waiting for approval in System Settings") {
                        Button("Open Login Items…") { loginItem.openLoginItemsSettings() }
                    }
                }
                if let error = loginItem.lastError {
                    Text(error).font(.callout).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Behavior")
        .onAppear { loginItem.refresh() }
    }

    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, unit: String) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: value, in: range, step: step)
                    .frame(minWidth: 140, maxWidth: 220)
                    .accessibilityLabel(title)
                    .accessibilityValue("\(Int(value.wrappedValue)) \(unit)")
                Text("\(Int(value.wrappedValue)) \(unit)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 56, alignment: .trailing)
            }
        }
    }
}
