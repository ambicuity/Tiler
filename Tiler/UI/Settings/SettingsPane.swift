/// Sections of the Settings window.
enum SettingsPane: String, CaseIterable, Identifiable, Hashable {
    case overview, layouts, apps, profiles, displays, shortcuts, appearance, behavior, accessibility, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .layouts: "Layouts"
        case .apps: "Apps"
        case .profiles: "Profiles"
        case .displays: "Displays"
        case .shortcuts: "Shortcuts"
        case .appearance: "Appearance"
        case .behavior: "Behavior"
        case .accessibility: Edition.setupPaneTitle
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .layouts: "rectangle.split.2x1"
        case .apps: "app.badge"
        case .profiles: "person.crop.rectangle.stack"
        case .displays: "display.2"
        case .shortcuts: "keyboard"
        case .appearance: "paintbrush"
        case .behavior: "slider.horizontal.3"
        case .accessibility: Edition.setupPaneSymbol
        case .about: "info.circle"
        }
    }

    /// Sidebar grouping.
    static let groups: [[SettingsPane]] = [
        [.overview],
        [.layouts, .apps, .profiles, .displays, .shortcuts],
        [.appearance, .behavior, .accessibility],
        [.about],
    ]
}
