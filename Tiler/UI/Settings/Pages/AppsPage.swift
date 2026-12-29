import SwiftUI
import TilerKit

struct AppsPage: View {
    @Environment(AppEnvironment.self) private var env
    @State private var editing: AppRule?

    var body: some View {
        let rules = env.settings.activeProfile.appRules
        Form {
            Section {
                Toggle("Apply app rules", isOn: env.settings.behaviorBinding(\.appRulesEnabled))
            } footer: {
                Text("Rules run top to bottom; the first match wins. Hold ⌥ while opening an app to skip its rule once.")
            }

            Section {
                let ignored = env.settings.behavior.ignoredBundleIDs
                if ignored.isEmpty {
                    Text("No ignored apps.").foregroundStyle(.secondary)
                }
                ForEach(ignored, id: \.self) { bundle in
                    HStack(spacing: 10) {
                        AppIconView(bundleIdentifier: bundle, size: 22)
                        Text(AppChooser.displayName(for: bundle))
                        Spacer()
                        Button("Remove") { env.setApp(bundle, ignored: false) }
                            .accessibilityLabel("Stop ignoring \(AppChooser.displayName(for: bundle))")
                    }
                }
                Menu("Add App") {
                    ForEach(AppChooser.runningApplications, id: \.self) { app in
                        Button(app.name) { env.setApp(app.bundleIdentifier, ignored: true) }
                    }
                    Divider()
                    Button("Choose…") {
                        if let choice = AppChooser.chooseApplication() { env.setApp(choice.bundleIdentifier, ignored: true) }
                    }
                }
                .fixedSize()
            } header: {
                Text("Ignored Apps")
            } footer: {
                Text("While an ignored app is frontmost, Tiler releases its window shortcuts so the app receives those keys, doesn't snap drags and doesn't apply rules. Pause and the Command Palette keep working.")
            }

            Section("Rules — \(env.settings.activeProfile.name) profile") {
                if rules.isEmpty {
                    ContentUnavailableView(
                        "No app rules",
                        systemImage: "app.badge",
                        description: Text("App rules let Tiler automatically place specific applications.")
                    )
                }
                ForEach(Array(rules.enumerated()), id: \.element.id) { index, rule in
                    row(rule, index: index, count: rules.count)
                }
                Button("New Rule…") {
                    editing = AppRule(bundleIdentifier: "", appName: "")
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Apps")
        .sheet(item: $editing) { rule in
            AppRuleEditor(rule: rule) { save($0) }
                .environment(env)
        }
        // Not onAppear: search can point here while this page is already open.
        .onChange(of: env.navigation.focusedRuleID, initial: true) { _, focused in
            guard let focused else { return }
            editing = rules.first { $0.id == focused }
            env.navigation.focusedRuleID = nil
        }
    }

    private func row(_ rule: AppRule, index: Int, count: Int) -> some View {
        let status = env.appRules.status(for: rule)
        return HStack(spacing: 10) {
            Toggle("Enabled", isOn: Binding(get: { rule.isEnabled }, set: { value in modify(rule.id) { var r = $0; r.isEnabled = value; return r } }))
                .labelsHidden()
                .accessibilityLabel("Enable rule for \(rule.appName)")
            AppIconView(bundleIdentifier: rule.bundleIdentifier, size: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(rule.appName).font(.body.weight(.semibold)).lineLimit(1)
                Text("\(rule.trigger.title) → \(describe(rule.action)) · \(rule.display.title)")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Label(status.title, systemImage: status.symbol)
                .font(.caption)
                .foregroundStyle(status == .active ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
            Button("Edit") { editing = rule }
            Menu {
                Button("Move Up") { move(index, to: index - 1) }.disabled(index == 0)
                Button("Move Down") { move(index, to: index + 2) }.disabled(index == count - 1)
                Divider()
                Button("Delete", role: .destructive) {
                    env.settings.updateProfile { var p = $0; p.appRules.removeAll { $0.id == rule.id }; return p }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("More actions for \(rule.appName)")
        }
    }

    private func describe(_ action: RuleAction) -> String {
        switch action {
        case let .snap(region): region.title
        case let .layout(id): env.settings.configuration.layout(withID: id).map { "Layout “\($0.name)”" } ?? "Missing layout"
        case let .custom(unit): unit.percentDescription
        }
    }

    private func modify(_ id: UUID, _ transform: @escaping (AppRule) -> AppRule) {
        env.settings.updateProfile { profile in
            var copy = profile
            copy.appRules = profile.appRules.map { $0.id == id ? transform($0) : $0 }
            return copy
        }
    }

    private func move(_ index: Int, to destination: Int) {
        env.settings.updateProfile { profile in
            var copy = profile
            copy.appRules.move(fromOffsets: IndexSet(integer: index), toOffset: destination)
            return copy
        }
    }

    private func save(_ rule: AppRule) {
        env.settings.updateProfile { profile in
            var copy = profile
            if let index = copy.appRules.firstIndex(where: { $0.id == rule.id }) {
                copy.appRules[index] = rule
            } else {
                copy.appRules.append(rule)
            }
            return copy
        }
        env.appRules.refreshWatches()
    }
}

/// Sheet for creating or editing a rule.
struct AppRuleEditor: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    private enum ActionKind: String, CaseIterable {
        case region = "Region", layout = "Layout", custom = "Custom"
    }

    @State private var rule: AppRule
    @State private var kind: ActionKind
    @State private var region: SnapRegion
    @State private var layoutID: UUID?
    @State private var custom: UnitRect
    @State private var titlePattern: String
    let onSave: (AppRule) -> Void

    init(rule: AppRule, onSave: @escaping (AppRule) -> Void) {
        self.onSave = onSave
        _rule = State(initialValue: rule)
        _titlePattern = State(initialValue: rule.titleMatch?.pattern ?? "")
        var kind = ActionKind.region, region = SnapRegion.leftHalf, layoutID: UUID?, custom = UnitRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8)
        switch rule.action {
        case let .snap(value): region = value
        case let .layout(id): kind = .layout; layoutID = id
        case let .custom(unit): kind = .custom; custom = unit
        }
        _kind = State(initialValue: kind)
        _region = State(initialValue: region)
        _layoutID = State(initialValue: layoutID)
        _custom = State(initialValue: custom)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Application") {
                    HStack {
                        if rule.bundleIdentifier.isEmpty {
                            Text("Choose an app").foregroundStyle(.secondary)
                        } else {
                            AppIconView(bundleIdentifier: rule.bundleIdentifier, size: 24)
                            Text(rule.appName)
                        }
                        Spacer()
                        Menu("Running Apps") {
                            ForEach(AppChooser.runningApplications, id: \.self) { app in
                                Button(app.name) { choose(app) }
                            }
                        }
                        .fixedSize()
                        Button("Choose…") { AppChooser.chooseApplication().map(choose) }
                    }
                }
                Section("When") {
                    Picker("Trigger", selection: $rule.trigger) {
                        ForEach(RuleTrigger.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    if Edition.supportsWindowTitles || !titlePattern.isEmpty {
                        TextField("Window title contains", text: $titlePattern, prompt: Text("Optional"))
                        if !Edition.supportsWindowTitles { Text(Edition.titleFilterNote).font(.callout).foregroundStyle(.secondary) }
                    }
                }
                Section("Do This") {
                    Picker("Action", selection: $kind) {
                        ForEach(ActionKind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    switch kind {
                    case .region:
                        Picker("Region", selection: $region) {
                            ForEach(SnapRegion.allCases) { Text($0.title).tag($0) }
                        }
                    case .layout:
                        Picker("Layout", selection: $layoutID) {
                            Text("Choose a layout").tag(UUID?.none)
                            ForEach(env.settings.layouts) { Text($0.name).tag(Optional($0.id)) }
                        }
                    case .custom:
                        HStack {
                            TextField("X", value: $custom.x, format: .percent.precision(.fractionLength(0)))
                            TextField("Y", value: $custom.y, format: .percent.precision(.fractionLength(0)))
                            TextField("Width", value: $custom.width, format: .percent.precision(.fractionLength(0)))
                            TextField("Height", value: $custom.height, format: .percent.precision(.fractionLength(0)))
                        }
                    }
                    DisplayTargetPicker(title: "Display", selection: $rule.display)
                    if let preview = previewRect {
                        LayoutGlyph(regions: [preview], emphasized: true, size: TilerMetrics.largeGlyphSize)
                    }
                }
                Section {
                    Toggle("Enabled", isOn: $rule.isEnabled)
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    onSave(builtRule)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(rule.bundleIdentifier.isEmpty || (kind == .layout && layoutID == nil))
            }
            .padding()
        }
        .frame(width: 500, height: 640)
    }

    private var previewRect: UnitRect? {
        switch kind {
        case .region: region.unitRect
        case .custom: custom.clamped()
        case .layout: nil
        }
    }

    private var builtRule: AppRule {
        var result = rule
        result.titleMatch = titlePattern.trimmingCharacters(in: .whitespaces).isEmpty ? nil : TitleMatch(mode: .contains, pattern: titlePattern)
        switch kind {
        case .region: result.action = .snap(region)
        case .layout: result.action = .layout(layoutID ?? UUID())
        case .custom: result.action = .custom(custom.clamped())
        }
        return result
    }

    private func choose(_ app: AppChooser.Choice) {
        rule.bundleIdentifier = app.bundleIdentifier
        rule.appName = app.name
    }
}
