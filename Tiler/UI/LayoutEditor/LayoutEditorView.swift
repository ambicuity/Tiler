import SwiftUI
import TilerKit

/// Edits one layout. Every change goes through the pure `LayoutEditing` functions, and
/// the canvas draws with the same unit rects the engine applies.
struct LayoutEditorView: View {
    @Environment(AppEnvironment.self) private var env
    let layoutID: UUID
    @State private var selectedRegionID: UUID?
    @State private var confirmingDelete = false
    /// The Settings window's undo manager: ⌘Z / ⇧⌘Z in the Edit menu reach it.
    @Environment(\.undoManager) private var undoManager

    private var layout: Layout? { env.settings.configuration.layout(withID: layoutID) }

    var body: some View {
        if let layout {
            Form {
                header(layout)
                canvasSection(layout)
                if let region = layout.regions.first(where: { $0.id == selectedRegionID }) {
                    RegionInspector(region: region, index: layout.regions.firstIndex(of: region) ?? 0) { transform in
                        updateRegions("Change Region") { regions in regions.map { $0.id == region.id ? transform($0) : $0 } }
                    }
                }
                orderSection(layout)
                Section {
                    Button("Delete Layout…", role: .destructive) { confirmingDelete = true }
                }
            }
            .formStyle(.grouped)
            .confirmationDialog("Delete “\(layout.name)”?", isPresented: $confirmingDelete) {
                Button("Delete", role: .destructive) {
                    env.settings.update { config in
                        var copy = config
                        copy.layouts.removeAll { $0.id == layoutID }
                        return copy.validated()
                    }
                }
            }
        }
    }

    // MARK: - Sections

    private func header(_ layout: Layout) -> some View {
        Section {
            // Typing keeps the text field's own undo; it isn't registered per keystroke.
            TextField("Name", text: Binding(get: { layout.name }, set: { name in update(nil) { var l = $0; l.name = name; return l } }))
            Toggle("Show in menu bar favorites", isOn: Binding(get: { layout.isFavorite }, set: { value in update("Change Favorite") { var l = $0; l.isFavorite = value; return l } }))
            DisplayTargetPicker(title: "Display", selection: Binding(get: { layout.display }, set: { target in update("Change Display") { var l = $0; l.display = target; return l } }))
            LabeledContent("Shortcut") {
                ShortcutRecorderField(command: .applyLayout(layout.id), title: layout.name)
            }
            HStack {
                Menu("Capture Windows") {
                    ForEach(env.displays.displays) { display in
                        Button("On \(display.name)") { capture(on: display) }
                    }
                }
                .fixedSize()
                .disabled(!env.accessibility.isGranted)
                .help("Replaces the regions with the windows currently on that display")
                Spacer()
                Button("Apply Layout") { env.perform(.applyLayout(layout.id)) }
                    .buttonStyle(.glassProminent)
                    .disabled(!env.accessibility.isGranted)
            }
        }
    }

    private func canvasSection(_ layout: Layout) -> some View {
        Section {
            LayoutCanvas(
                regions: layout.regions,
                aspectRatio: aspectRatio(for: layout),
                selection: $selectedRegionID,
                onChange: { regions, action in updateRegions(action) { _ in regions } },
                latestRegions: { self.layout?.regions ?? [] }
            )
            .frame(maxWidth: .infinity)
            .frame(height: 260)
            regionToolbar(layout)
        } header: {
            Text("Regions")
        } footer: {
            Text("Drag a region to move it, or its edges to resize; the neighbour across an edge follows. Keyboard: arrows move, ⌥-arrows resize, ⇧ for bigger steps, Tab selects the next region, ⌫ deletes. ⌘Z undoes. Regions without an app take the frontmost remaining windows on the display.")
        }
    }

    private func regionToolbar(_ layout: Layout) -> some View {
        let selected = selectedRegionID
        let candidates = selected.map { LayoutEditing.mergeCandidates(layout.regions, for: $0) } ?? []
        return HStack(spacing: 12) {
            Button {
                let updated = LayoutEditing.add(layout.regions)
                updateRegions("Add Region") { _ in updated }
                selectedRegionID = updated.last?.id
            } label: {
                Label("Add", systemImage: "plus.rectangle.on.rectangle")
            }
            Button {
                if let selected { updateRegions("Split Region") { LayoutEditing.split($0, id: selected, axis: .vertical) } }
            } label: {
                Label("Split Side by Side", systemImage: "rectangle.split.2x1")
            }
            .disabled(selected == nil)
            Button {
                if let selected { updateRegions("Split Region") { LayoutEditing.split($0, id: selected, axis: .horizontal) } }
            } label: {
                Label("Split Stacked", systemImage: "rectangle.split.1x2")
            }
            .disabled(selected == nil)
            Menu {
                ForEach(candidates) { other in
                    Button("With \(other.displayName)") {
                        if let selected { updateRegions("Merge Regions") { LayoutEditing.merge($0, selected, other.id) ?? $0 } }
                    }
                }
            } label: {
                Label("Merge", systemImage: "rectangle.on.rectangle")
            }
            .disabled(candidates.isEmpty)
            .fixedSize()
            Spacer()
            Button(role: .destructive) {
                if let selected {
                    updateRegions("Delete Region") { LayoutEditing.delete($0, id: selected) }
                    selectedRegionID = nil
                }
            } label: {
                Label("Delete Region", systemImage: "trash")
            }
            .disabled(selected == nil)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }

    private func orderSection(_ layout: Layout) -> some View {
        Section {
            ForEach(Array(layout.regions.enumerated()), id: \.element.id) { index, region in
                HStack(spacing: 10) {
                    Text("\(index + 1)").monospacedDigit().foregroundStyle(.secondary).frame(width: 18)
                    if let assignment = region.assignment {
                        AppIconView(bundleIdentifier: assignment.bundleIdentifier, size: 18)
                    }
                    Text(region.displayName).lineLimit(1)
                    Spacer()
                    Text(region.unitRect.percentDescription).font(.callout).foregroundStyle(.secondary)
                    Text((region.display ?? layout.display).title).font(.callout).foregroundStyle(.tertiary).lineLimit(1)
                    Button { move(index, by: -1) } label: { Image(systemName: "chevron.up") }
                        .disabled(index == 0)
                        .accessibilityLabel("Move \(region.displayName) up")
                    Button { move(index, by: 1) } label: { Image(systemName: "chevron.down") }
                        .disabled(index == layout.regions.count - 1)
                        .accessibilityLabel("Move \(region.displayName) down")
                }
                .buttonStyle(.borderless)
                .contentShape(Rectangle())
                .onTapGesture { selectedRegionID = region.id }
            }
        } header: {
            Text("Order")
        } footer: {
            Text("Regions are applied top to bottom. Apps set to launch open first when they aren't running.")
        }
    }

    // MARK: - Helpers

    /// Applies an edit and, when `actionName` is given, registers it with the window's
    /// undo manager ("Undo Move Region" in the Edit menu). A nil name skips undo
    /// registration (text typing, which the field undoes itself).
    private func update(_ actionName: String?, _ transform: (Layout) -> Layout) {
        guard let before = layout else { return }
        env.settings.updateLayout(layoutID, transform)
        guard let actionName, let undoManager, let after = layout, after != before else { return }
        Self.registerUndo(on: undoManager, store: env.settings, id: layoutID, restoring: before, current: after, name: actionName)
    }

    private func updateRegions(_ actionName: String?, _ transform: ([LayoutRegion]) -> [LayoutRegion]) {
        update(actionName) { layout in
            var copy = layout
            copy.regions = transform(layout.regions)
            return copy
        }
    }

    /// Undo puts `previous` back and registers the reverse, which UndoManager files as
    /// Redo — so ⌘Z / ⇧⌘Z step back and forth through the same snapshots.
    private static func registerUndo(
        on manager: UndoManager, store: SettingsStore, id: UUID,
        restoring previous: Layout, current: Layout, name: String
    ) {
        manager.registerUndo(withTarget: store) { store in
            store.updateLayout(id) { _ in previous }
            registerUndo(on: manager, store: store, id: id, restoring: current, current: previous, name: name)
        }
        manager.setActionName(name)
    }

    private func move(_ index: Int, by offset: Int) {
        updateRegions("Reorder Regions") { regions in
            let destination = offset > 0 ? index + 2 : index - 1
            return LayoutEditing.reorder(regions, from: IndexSet(integer: index), to: destination)
        }
    }

    private func capture(on display: DisplayDescriptor) {
        guard let captured = env.layoutRunner.capture(on: display, name: layout?.name ?? "Layout") else {
            env.notices.toast("No windows to capture on \(display.name).", symbol: "macwindow")
            return
        }
        update("Capture Windows") { layout in
            var copy = layout
            copy.regions = captured.regions
            copy.display = captured.display
            return copy
        }
    }

    private func aspectRatio(for layout: Layout) -> CGFloat {
        let graph = env.displays.graph
        let display = graph.resolve(layout.display, active: graph.main) ?? graph.main
        guard let frame = display?.visibleFrame, frame.height > 0 else { return 16 / 10 }
        return frame.width / frame.height
    }
}

/// Details for the selected region: name, app, title match, launch, display, exact size.
private struct RegionInspector: View {
    @Environment(AppEnvironment.self) private var env
    let region: LayoutRegion
    let index: Int
    let update: ((LayoutRegion) -> LayoutRegion) -> Void

    var body: some View {
        Section("Region \(index + 1)") {
            TextField("Name", text: Binding(get: { region.name }, set: { name in update { var r = $0; r.name = name; return r } }))
            appPicker
            if let assignment = region.assignment {
                if Edition.supportsWindowTitles || assignment.titleMatch != nil {
                    TextField("Window title contains", text: Binding(
                        get: { assignment.titleMatch?.pattern ?? "" },
                        set: { text in
                            update { r in
                                var copy = r
                                copy.assignment?.titleMatch = text.isEmpty ? nil : TitleMatch(mode: .contains, pattern: text)
                                return copy
                            }
                        }
                    ), prompt: Text("Optional"))
                    if !Edition.supportsWindowTitles { Text(Edition.titleFilterNote).font(.callout).foregroundStyle(.secondary) }
                }
                Toggle("Launch if not running", isOn: Binding(
                    get: { assignment.launchIfNeeded },
                    set: { value in update { var r = $0; r.assignment?.launchIfNeeded = value; return r } }
                ))
            }
            Picker("Display", selection: Binding<DisplayTarget?>(
                get: { region.display },
                set: { value in update { var r = $0; r.display = value; return r } }
            )) {
                Text("Same as layout").tag(DisplayTarget?.none)
                ForEach(displayTargetOptions(env, including: region.display), id: \.self) { target in
                    Text(target.title).tag(Optional(target))
                }
            }
            HStack {
                percentField("X", \.x)
                percentField("Y", \.y)
                percentField("Width", \.width)
                percentField("Height", \.height)
            }
        }
    }

    private var appPicker: some View {
        let running = AppChooser.runningApplications
        return LabeledContent("App") {
            Menu {
                Button("Any window (frontmost)") { assign(nil) }
                if !running.isEmpty {
                    Divider()
                    ForEach(running, id: \.self) { app in
                        Button(app.name) { assign(app) }
                    }
                }
                Divider()
                Button("Choose App…") { assign(AppChooser.chooseApplication()) }
            } label: {
                Text(region.assignment?.appName ?? "Any window (frontmost)")
            }
            .fixedSize()
        }
    }

    private func assign(_ choice: AppChooser.Choice?) {
        update { r in
            var copy = r
            copy.assignment = choice.map { WindowAssignment(bundleIdentifier: $0.bundleIdentifier, appName: $0.name) }
            if let choice, r.name.hasPrefix("Region") || r.assignment != nil {
                copy.name = choice.name
            }
            return copy
        }
    }

    private func percentField(_ title: String, _ keyPath: WritableKeyPath<UnitRect, Double>) -> some View {
        TextField(title, value: Binding(
            get: { region.unitRect[keyPath: keyPath] },
            set: { value in
                update { r in
                    var copy = r
                    var rect = r.unitRect
                    rect[keyPath: keyPath] = value
                    copy.unitRect = rect.clamped(minimumSide: LayoutEditing.minimumSide)
                    return copy
                }
            }
        ), format: .percent.precision(.fractionLength(0)))
        .accessibilityLabel("\(title) percent")
    }
}
