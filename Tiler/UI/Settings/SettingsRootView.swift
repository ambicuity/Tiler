import SwiftUI
import TilerKit

/// Settings: native sidebar navigation with search.
struct SettingsRootView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        @Bindable var navigation = env.navigation
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
        } detail: {
            NavigationStack {
                page(for: navigation.selection ?? .overview)
            }
        }
        .searchable(text: $navigation.searchText, placement: .sidebar, prompt: "Search Settings")
        .frame(minWidth: 720, minHeight: 520)
    }

    private var sidebar: some View {
        Group {
            if env.navigation.searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                paneList
            } else {
                // A list with a selection swallows mouse clicks on the result buttons.
                List { searchResults }
            }
        }
        .safeAreaInset(edge: .bottom) {
            EngineStatusCard()
                .padding(TilerMetrics.spacingM)
        }
    }

    private var paneList: some View {
        @Bindable var navigation = env.navigation
        return List(selection: $navigation.selection) {
            ForEach(SettingsPane.groups.indices, id: \.self) { index in
                Section {
                    ForEach(SettingsPane.groups[index]) { pane in
                        Label(pane.title, systemImage: pane.symbol).tag(pane)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var searchResults: some View {
        let results = SettingsSearch.results(for: env.navigation.searchText, configuration: env.settings.configuration)
        Section("Results") {
            if results.isEmpty {
                Text("No Results").foregroundStyle(.secondary)
            }
            ForEach(results) { result in
                Button {
                    open(result)
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(result.title).lineLimit(1)
                            Text(result.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    } icon: {
                        Image(systemName: result.symbol)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens \(result.pane.title)")
            }
        }
    }

    private func open(_ result: SettingsSearchResult) {
        let navigation = env.navigation
        navigation.focusedLayoutID = result.layoutID
        navigation.focusedRuleID = result.ruleID
        navigation.selection = result.pane
        navigation.searchText = ""
    }

    @ViewBuilder
    private func page(for pane: SettingsPane) -> some View {
        switch pane {
        case .overview: OverviewPage()
        case .layouts: LayoutsPage()
        case .apps: AppsPage()
        case .profiles: ProfilesPage()
        case .displays: DisplaysPage()
        case .shortcuts: ShortcutsPage()
        case .appearance: AppearancePage()
        case .behavior: BehaviorPage()
        case .accessibility: AccessibilityPage()
        case .about: AboutPage()
        }
    }
}

/// Live engine status at the foot of the sidebar.
struct EngineStatusCard: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let status = env.status
        let count = env.displays.displays.count
        Button {
            env.navigation.selection = status == .accessibilityRequired ? .accessibility : .overview
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Label(status.title, systemImage: status.symbol)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(status.tint)
                Text(env.accessibility.isGranted
                     ? "Accessibility granted · \(count) display\(count == 1 ? "" : "s") mapped"
                     : "Accessibility access needed")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: TilerMetrics.radiusM, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Snap engine: \(status.title)")
    }
}
